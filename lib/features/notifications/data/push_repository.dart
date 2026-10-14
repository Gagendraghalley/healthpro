import 'dart:async';
import 'dart:convert';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/env.dart';
import '../../../core/supabase/supabase_client.dart';
import '../../../core/theme/app_colors.dart';

/// Push notifications through Firebase Cloud Messaging (Android, and iPhones
/// through Apple's push service): each notification in the bell also reaches
/// the phone, open or closed. The database sends
/// them (supabase/updates.sql section 12, and the send-push Edge Function);
/// this keeps each phone's token, opens the ones tapped, and keeps the number
/// on the iPhone's app icon.
/// Does nothing when config/dev.json has no Firebase keys for this platform,
/// and never stops the app working: problems are only logged.
class PushRepository {
  final SupabaseClient _db;
  PushRepository(this._db);

  static bool _enabled = false;
  StreamSubscription<String>? _tokenChanges;

  /// Each push the user taps while the app is running.
  static final _taps = StreamController<Map<String, dynamic>>.broadcast();

  /// Android: shows the pushes that arrive while the app is open, which
  /// Firebase only shows while it's closed. (iPhones show them themselves.)
  static final _local = FlutterLocalNotificationsPlugin();
  static bool _localLaunchChecked = false;

  /// The number on the iPhone's app icon (ios/Runner/AppDelegate.swift).
  static const _badge = MethodChannel('kuzu_help/badge');

  /// Called once from main(), before the app starts.
  static Future<void> initialize() async {
    final options = Env.firebaseOptions;
    if (options == null) return;
    try {
      await Firebase.initializeApp(options: options);
      _enabled = true;
    } catch (e) {
      debugPrint('Push notifications are off: $e');
      return;
    }
    FirebaseMessaging.onMessageOpenedApp.listen((message) => _taps.add(message.data));
    if (defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _local.initialize(
        settings: const InitializationSettings(android: AndroidInitializationSettings('ic_notification')),
        onDidReceiveNotificationResponse: (response) {
          final data = _decode(response.payload);
          if (data != null) _taps.add(data);
        },
      );
      FirebaseMessaging.onMessage.listen((message) => _showWhileOpen(message).catchError(_log));
    } catch (e) {
      _log(e);
    }
  }

  /// Asks to show notifications (Android 13+ and iPhones show a prompt), then
  /// saves this phone's token for the logged-in user, and again whenever it
  /// changes.
  Future<void> register() async {
    if (!_enabled) return;
    try {
      final messaging = FirebaseMessaging.instance;
      final settings = await messaging.requestPermission();
      if (settings.authorizationStatus == AuthorizationStatus.denied) return;
      // iPhones: show the banner and play the sound while the app is open too.
      // (Android ignores this; there _showWhileOpen does it.)
      await messaging.setForegroundNotificationPresentationOptions(alert: true, sound: true);
      // Listening first, so a token that only comes later is saved too.
      _tokenChanges ??= messaging.onTokenRefresh.listen((token) => _save(token).catchError(_log));
      // iPhones: Firebase needs Apple's push token first, which can take a moment.
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        for (var i = 0; i < 10 && await messaging.getAPNSToken() == null; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 500));
        }
      }
      final token = await messaging.getToken();
      if (token != null) await _save(token);
    } catch (e) {
      _log(e);
    }
  }

  /// Before logging out: this phone stops getting the user's notifications,
  /// and its app icon loses the number.
  /// Gives up after a few seconds, so logging out works offline.
  Future<void> unregister() async {
    if (!_enabled) return;
    await showUnread(0);
    try {
      final token = await FirebaseMessaging.instance.getToken().timeout(const Duration(seconds: 3));
      if (token == null) return;
      await _db
          .rpc('unregister_push_token', params: {'push_token': token})
          .timeout(const Duration(seconds: 3));
    } catch (e) {
      // The next user to log in on this phone takes the token over anyway.
      _log(e);
    }
  }

  /// iPhones: the number on the app icon, the same as on the bell. Each push
  /// sets it too (send-push), so it's right while the app is closed.
  Future<void> showUnread(int count) async {
    if (!_enabled || defaultTargetPlatform != TargetPlatform.iOS) return;
    try {
      await _badge.invokeMethod<void>('set', count);
    } catch (e) {
      _log(e);
    }
  }

  /// The data of each push notification the user taps: first the one that
  /// opened the app, if any, then any tapped while it's running.
  Stream<Map<String, dynamic>> get openedNotifications async* {
    if (!_enabled) return;
    final initial = await FirebaseMessaging.instance.getInitialMessage();
    if (initial != null) yield initial.data;
    // Android: one shown while the app was open, then tapped once it was
    // closed. Only asked once: unlike Firebase, it gives the same answer
    // every time.
    if (defaultTargetPlatform == TargetPlatform.android && !_localLaunchChecked) {
      _localLaunchChecked = true;
      try {
        final launch = await _local.getNotificationAppLaunchDetails();
        final data = launch?.didNotificationLaunchApp == true ? _decode(launch?.notificationResponse?.payload) : null;
        if (data != null) yield data;
      } catch (e) {
        _log(e);
      }
    }
    yield* _taps.stream;
  }

  Future<void> _save(String token) => _db.rpc('register_push_token', params: {
        'push_token': token,
        'device_platform': defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android',
      });

  /// Android, with the app open: the push as Firebase would show it while
  /// it's closed, on the same channel (MainActivity.kt) with the same icon
  /// and colour (AndroidManifest.xml).
  static Future<void> _showWhileOpen(RemoteMessage message) async {
    final notification = message.notification;
    if (notification == null) return;
    final id = message.data['notification_id'] as String? ?? message.messageId ?? '';
    await _local.show(
      id: id.hashCode & 0x7fffffff, // Android wants a 32-bit number
      title: notification.title,
      body: notification.body,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails('kuzu_help', 'Kuzu Help',
            importance: Importance.high, priority: Priority.high, color: AppColors.primaryDeep),
      ),
      payload: jsonEncode(message.data),
    );
  }

  static Map<String, dynamic>? _decode(String? payload) {
    if (payload == null) return null;
    try {
      return (jsonDecode(payload) as Map).cast<String, dynamic>();
    } catch (_) {
      return null;
    }
  }

  static void _log(Object e) => debugPrint('Push notifications: $e');
}

final pushRepositoryProvider = Provider<PushRepository>((ref) => PushRepository(ref.watch(supabaseProvider)));

/// Registers this phone for the logged-in user's push notifications. Home
/// screens watch it (through the bell); logging out resets it.
final pushRegistrationProvider = FutureProvider<void>((ref) => ref.watch(pushRepositoryProvider).register());
