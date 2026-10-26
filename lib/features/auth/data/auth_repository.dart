import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/env.dart';
import '../../../core/supabase/supabase_client.dart';

/// The only place in this feature that talks to Supabase.
/// New users confirm their email with a one-time code (build guide, Phase 2),
/// then set a password (A5) and log in with it from then on. Codes are also
/// how a forgotten password is reset. Or they continue with Google, or with
/// Apple on iPhones, which need neither.
class AuthRepository {
  final SupabaseClient _db;
  AuthRepository(this._db);

  static const _hasPasswordKey = 'has_password';

  /// Supabase keeps the session on the phone, so this stays true after a restart.
  bool get isLoggedIn => _db.auth.currentSession != null;

  /// The logged-in user's ID (profiles.id), or null.
  String? get userId => _db.auth.currentUser?.id;

  /// False until the user sets a password (A5); kept in their user metadata.
  bool get hasPassword => _db.auth.currentUser?.userMetadata?[_hasPasswordKey] == true;

  /// Whether 'Continue with Google' can be offered: config/dev.json has the
  /// Google client IDs for this phone (Env.googleClientIds); on the website,
  /// the Web client's (Env.googleOnWeb).
  bool get canUseGoogle => kIsWeb ? Env.googleOnWeb : Env.googleClientIds != null;

  /// 'Continue with Apple' is offered on iPhones only: App Review asks for it
  /// there next to Google (guideline 4.8), and Android has no Apple sheet. On
  /// the website, once it's set up there (Env.appleOnWeb).
  bool get canUseApple => kIsWeb ? Env.appleOnWeb : defaultTargetPlatform == TargetPlatform.iOS;

  /// The website's 'Continue with Apple': to Apple's own page, through
  /// Supabase, and back here, where the page reloads logged in (Supabase
  /// finds the session in the address as it starts). Apple's sheet isn't
  /// there in a browser. Supabase's Redirect URLs need the website's address
  /// (see the README). Returns once the page is leaving. Google has its own
  /// button there instead ([googleAccountsOnWeb]).
  Future<bool> signInOnWeb(OAuthProvider provider) => _db.auth.signInWithOAuth(
        provider,
        redirectTo: '${Uri.base.origin}${Uri.base.path}',
      );

  /// The logged-in account signs in with Google, so it needn't have a password.
  bool get usesGoogle => _providers.contains('google');

  /// The same for Apple.
  bool get usesApple => _providers.contains('apple');

  List<dynamic> get _providers => [...?_db.auth.currentUser?.appMetadata['providers'] as List?];

  /// Google and Apple put the hash of a random nonce in the ID token, and
  /// Supabase checks it against the nonce itself.
  static String _newNonce() => base64Url.encode(List.generate(32, (_) => Random.secure().nextInt(256)));
  static String _hash(String nonce) => sha256.convert(utf8.encode(nonce)).toString();

  /// Google Sign-In is set up once per run of the app, with one nonce.
  static final _nonce = _newNonce();
  static Future<void>? _googleReady;
  static const _googleScopes = ['email', 'profile'];

  /// The longest logging out waits for Google's picker to forget the account.
  static const _googleSignOutLimit = Duration(seconds: 3);

  Future<void> _setUpGoogle() {
    if (kIsWeb) {
      // The website has the Web client only. Never tried again: the web
      // package allows one setup per page, and it waits for Google's script,
      // which never comes when the browser blocks it (WebGoogleButton then
      // says so).
      return _googleReady ??=
          GoogleSignIn.instance.initialize(clientId: Env.googleWebClientIdOnWeb, nonce: _hash(_nonce));
    }
    final ids = Env.googleClientIds!;
    return _googleReady ??= GoogleSignIn.instance
        .initialize(clientId: ids.iosClientId, serverClientId: ids.webClientId, nonce: _hash(_nonce))
        .catchError((Object e, StackTrace stack) {
      _googleReady = null; // the next tap tries again
      Error.throwWithStackTrace(e, stack);
    });
  }

  /// The website's Google: done once Google Sign-In is set up there, for its
  /// own button (WebGoogleButton).
  Future<void> get googleReadyOnWeb => _setUpGoogle();

  /// The website's 'Continue with Google': in a browser Google has its own
  /// button (WebGoogleButton) rather than the phones' picker, which opens
  /// Google's window. Each account picked there arrives here, for
  /// [signInWithGoogleAccount]. Closing the window isn't an error.
  Stream<GoogleSignInAccount> get googleAccountsOnWeb async* {
    await _setUpGoogle();
    yield* GoogleSignIn.instance.authenticationEvents
        .where((event) => event is GoogleSignInAuthenticationEventSignIn)
        .map((event) => (event as GoogleSignInAuthenticationEventSignIn).user)
        .handleError((_) {},
            test: (e) => e is GoogleSignInException && e.code == GoogleSignInExceptionCode.canceled);
  }

  /// Shows Google's account picker, then logs in with the account picked
  /// ([signInWithGoogleAccount]). Returns false when the picker is closed.
  Future<bool> signInWithGoogle({Future<void> Function(String? email)? beforeSignIn}) async {
    await _setUpGoogle();
    final GoogleSignInAccount account;
    try {
      account = await GoogleSignIn.instance.authenticate(scopeHint: _googleScopes);
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) return false;
      rethrow;
    }
    return signInWithGoogleAccount(account, beforeSignIn: beforeSignIn);
  }

  /// Logs in with the Google [account] picked, on the phones or the website.
  /// The first time, Supabase makes the account and the database its profile,
  /// named as on Google (handle_new_user). [beforeSignIn] gets the account's
  /// email first, and can stop it by throwing: then nothing is made and the
  /// picker forgets the account. On success Supabase saves the session and
  /// [authChanges] fires.
  Future<bool> signInWithGoogleAccount(GoogleSignInAccount account,
      {Future<void> Function(String? email)? beforeSignIn}) async {
    final idToken = account.authentication.idToken;
    if (idToken == null) throw const AuthException('Google sent no ID token');
    if (beforeSignIn != null) {
      try {
        await beforeSignIn(account.email);
      } catch (_) {
        // So the picker asks again next time, and another account can be picked.
        await GoogleSignIn.instance.signOut().catchError((_) {});
        rethrow;
      }
    }
    // Where the picker granted it already, the access token lets Supabase
    // check the ID token further. Never asks the user again for it (on the
    // website, there is none), and logging in goes on without it: some
    // Android phones' Google Play services fail to give it.
    String? accessToken;
    try {
      accessToken = (await account.authorizationClient.authorizationForScopes(_googleScopes))?.accessToken;
    } catch (_) {
      accessToken = null;
    }
    try {
      await _db.auth.signInWithIdToken(
        provider: OAuthProvider.google,
        idToken: idToken,
        accessToken: accessToken,
        nonce: _nonce,
      );
    } on AuthRetryableFetchException {
      rethrow; // no internet: said as for everything else
    } on AuthException catch (e) {
      if (e.code == ErrorCode.providerDisabled.code) rethrow;
      // Supabase turned the token down (e.g. a client ID it doesn't list):
      // a Google problem, not one with the email form below it.
      throw GoogleSignInException(code: GoogleSignInExceptionCode.unknownError, description: e.message);
    }
    return true;
  }

  /// Shows Apple's sign-in sheet, then logs in with that Apple ID. The first
  /// time, Supabase makes the account and the database its profile, without a
  /// name: Apple shares the name only then, and not in the ID token, so
  /// [onName] gets it before Supabase logs in. [beforeSignIn] is as for
  /// Google. Returns false when the sheet is closed. On success Supabase saves
  /// the session and [authChanges] fires.
  Future<bool> signInWithApple({
    required void Function(String fullName) onName,
    Future<void> Function(String? email)? beforeSignIn,
  }) async {
    final nonce = _newNonce();
    final AuthorizationCredentialAppleID credential;
    try {
      credential = await SignInWithApple.getAppleIDCredential(
        scopes: [AppleIDAuthorizationScopes.email, AppleIDAuthorizationScopes.fullName],
        nonce: _hash(nonce),
      );
    } on SignInWithAppleAuthorizationException catch (e) {
      if (e.code == AuthorizationErrorCode.canceled) return false;
      rethrow;
    }
    final idToken = credential.identityToken;
    if (idToken == null) throw const AuthException('Apple sent no ID token');
    // Apple puts the email in the credential only the first time; the token has it every time.
    await beforeSignIn?.call(credential.email ?? _emailIn(idToken));
    final name = [credential.givenName, credential.familyName]
        .map((part) => part?.trim() ?? '')
        .where((part) => part.isNotEmpty)
        .join(' ');
    if (name.isNotEmpty) onName(name);
    await _db.auth.signInWithIdToken(provider: OAuthProvider.apple, idToken: idToken, nonce: nonce);
    return true;
  }

  /// The email in an ID token, or null. Only read here: Supabase checks the
  /// token's signature when it logs in with it.
  static String? _emailIn(String idToken) {
    try {
      final payload = utf8.decode(base64Url.decode(base64Url.normalize(idToken.split('.')[1])));
      return (jsonDecode(payload) as Map<String, dynamic>)['email'] as String?;
    } on Object {
      return null;
    }
  }

  /// Fires when the user logs in or out. Not on token refreshes or password
  /// changes: the router re-checks on each event, and one arriving just as a
  /// screen closes can bring that screen back.
  Stream<void> get authChanges =>
      _db.auth.onAuthStateChange.map((state) => state.session != null).distinct();

  /// Emails a 6-digit code. Sign-ups pass [fullName] and [role]; the database
  /// creates their profile from them (supabase/schema.sql, section 3).
  /// Password resets pass neither, and fail if no account uses [email].
  Future<void> sendOtp({required String email, String? fullName, String? role}) {
    final isSignUp = role != null;
    return _db.auth.signInWithOtp(
      email: email,
      shouldCreateUser: isSignUp,
      data: isSignUp ? {'full_name': fullName, 'role': role} : null,
    );
  }

  /// On success Supabase saves the session and [authChanges] fires.
  Future<void> verifyOtp({required String email, required String code}) =>
      _db.auth.verifyOTP(type: OtpType.email, email: email, token: code);

  /// Whether a confirmed account uses [email] (supabase/updates.sql).
  /// Works before logging in.
  Future<bool> isEmailRegistered(String email) async =>
      await _db.rpc('is_email_registered', params: {'check_email': email}) as bool;

  /// On success Supabase saves the session and [authChanges] fires.
  Future<void> signInWithPassword({required String email, required String password}) async {
    await _db.auth.signInWithPassword(email: email, password: password);
  }

  /// Sets the password and records that the user has one.
  Future<void> setPassword(String password) async {
    try {
      await _db.auth.updateUser(UserAttributes(password: password, data: {_hasPasswordKey: true}));
    } on AuthException catch (e) {
      // It already is their password: a reset back to the old one, or a phone
      // whose saved login is from before they set it. Just record it.
      if (e.code != ErrorCode.samePassword.code) rethrow;
      await _db.auth.updateUser(UserAttributes(data: {_hasPasswordKey: true}));
    }
  }

  /// Supabase removes the session from the phone before telling the server,
  /// so logging out works offline and the router moves on at once; the
  /// server's error is ignored. Then Google's picker forgets the account,
  /// so someone else can pick theirs: only after, and for a few seconds at
  /// most, as Google can be slow or, in a browser that blocks it, never answer.
  Future<void> signOut() async {
    final forgetGoogle = usesGoogle && canUseGoogle;
    try {
      await _db.auth.signOut();
    } on AuthException {
      // Already logged out on this phone.
    }
    if (!forgetGoogle) return;
    try {
      await _setUpGoogle().timeout(_googleSignOutLimit);
      await GoogleSignIn.instance.signOut().timeout(_googleSignOutLimit);
    } catch (_) {
      // Only the picker's memory; logging out of Kuzu Help is done.
    }
  }
}

final authRepositoryProvider = Provider<AuthRepository>((ref) => AuthRepository(ref.watch(supabaseProvider)));
