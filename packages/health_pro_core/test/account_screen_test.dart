import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:health_pro_core/health_pro_core.dart';
import 'package:health_pro_core/src/profiles/account_screens.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Account extends Fake implements ProfileRepository {
  final saved = <String?>[];
  final removed = <String>[];

  @override
  Future<({String? primary, String? accent})?> theme(String userId) async => (primary: null, accent: null);

  @override
  Future<void> update(String userId,
      {required String fullName, String? phone, String? dzongkhag, required String? avatarUrl}) async {
    saved.add(avatarUrl);
  }

  @override
  Future<void> removePhoto(String userId, String url) async => removed.add(url);
}

void main() {
  const me = Profile(id: 'u1', fullName: 'Pema Dorji', role: 'user', memberCode: '4K7P9Q', email: 'pema@sportshub.bt');

  Future<void> show(WidgetTester tester, Widget page, Size size,
      {Profile profile = me, _Account? account, bool router = false, ThemeData? theme}) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        myProfileProvider.overrideWith((ref) async => profile),
        currentUserIdProvider.overrideWithValue('u1'),
        profileRepositoryProvider.overrideWithValue(account ?? _Account()),
        myPersonProvider.overrideWith((ref) async => const MyPerson(id: 'p1', qrToken: 'abc', name: 'Pema Dorji')),
        enabledModulesProvider.overrideWith((ref) async => const <HealthProModule>[]),
      ],
      child: router
          ? MaterialApp.router(
              theme: AppTheme.light,
              routerConfig: GoRouter(routes: [
                GoRoute(path: '/', builder: (_, __) => page),
                GoRoute(path: CoreRoutes.account, builder: (_, __) => const Text('Account page')),
              ]),
            )
          : MaterialApp(theme: theme ?? AppTheme.light, home: page),
    ));
    await tester.pumpAndSettle();
  }

  // Side by side, the details and preferences cards share a height. A row
  // that measured its wrapping subtitle as one line once spilled out of it.
  for (final width in [1180.0, 960.0, 390.0]) {
    testWidgets('Account lays out without spilling at $width wide', (tester) async {
      await show(tester, const AccountScreen(), Size(width, 1800));
      expect(tester.takeException(), isNull);
      expect(find.text('Reduce motion'), findsOneWidget);
      expect(find.text('Sounds'), findsOneWidget);
      expect(find.byType(Slider), findsOneWidget);
      expect(find.text('4K7P9Q'), findsOneWidget);
      expect(find.text('PD'), findsOneWidget);
    });
  }

  testWidgets('Account: the Sounds volume under its switch, kept on the device and heard at its new level',
      (tester) async {
    UiSounds.debugReset();
    final played = <UiSound>[];
    UiSounds.debugPlayed = played.add;
    addTearDown(() {
      UiSounds.debugPlayed = null;
      UiSounds.debugReset();
    });
    await show(tester, const AccountScreen(), const Size(1180, 1800));
    expect(find.text('100%'), findsOneWidget);
    await tester.ensureVisible(find.byType(Slider));
    played.clear(); // the page's own loading
    await tester.drag(find.byType(Slider), const Offset(-1000, 0));
    await tester.pumpAndSettle();
    expect(UiSounds.volume.value, UiSounds.quietest);
    expect(find.text('10%'), findsOneWidget);
    expect(played, [UiSound.success]);
    expect((await SharedPreferences.getInstance()).getDouble('ui_sounds_volume'), UiSounds.quietest);
    // Sounds off: the volume stays, greyed, not to be set.
    await tester.tap(find.text('Sounds'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(UiSounds.on.value, isFalse);
    expect(tester.widget<Slider>(find.byType(Slider)).onChanged, isNull);
  });

  testWidgets('Account: their QR code on white in both themes, to enlarge, copy, share or save', (tester) async {
    for (final (theme, size) in [(AppTheme.light, const Size(390, 1800)), (AppTheme.dark, const Size(1440, 1800))]) {
      await show(tester, const AccountScreen(), size, theme: theme);
      final qr = tester.widget<QrImageView>(find.byType(QrImageView));
      expect(qr.backgroundColor, Colors.white);
      expect(tester.getSize(find.byType(QrImageView)).width, 176, reason: 'small on the page; Enlarge shows it big');
      for (final label in ['Enlarge', 'Copy', 'Share', 'Save', 'Using your QR code', 'Get a new QR code']) {
        expect(find.text(label), findsWidgets, reason: label);
      }
      expect(tester.takeException(), isNull);
    }
    // Enlarge: the code big, for the desk's scanner.
    await tester.ensureVisible(find.text('Enlarge'));
    await tester.tap(find.text('Enlarge'));
    await tester.pumpAndSettle();
    expect(find.text('Show this at the front desk'), findsOneWidget);
    expect(tester.getSize(find.byType(QrImageView).last).width, greaterThanOrEqualTo(260), reason: 'big enough to scan');
  });

  for (final width in [1180.0, 390.0]) {
    testWidgets('Account: the terms and privacy row opens each over the page at $width wide', (tester) async {
      await show(tester, const AccountScreen(), Size(width, 1800));
      // Under the QR code, further down on a phone.
      await tester.scrollUntilVisible(find.text('Terms and privacy'), 300, scrollable: find.byType(Scrollable).first);
      expect(find.text('Terms and privacy'), findsOneWidget);
      final privacy = find.widgetWithText(OutlinedButton, 'Privacy policy');
      await tester.ensureVisible(privacy);
      await tester.pumpAndSettle();
      await tester.tap(privacy);
      await tester.pumpAndSettle();
      expect(find.text('In short'), findsOneWidget);
      expect(find.text('Terms and privacy'), findsOneWidget, reason: 'the account page stays underneath');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Edit profile: the initials follow the name being typed', (tester) async {
    await show(tester, const EditProfileScreen(), const Size(390, 900));
    expect(tester.takeException(), isNull);
    expect(find.text('PD'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).first, 'Karma Wangmo');
    await tester.pump();
    expect(find.text('KW'), findsOneWidget);
  });

  for (final width in [1440.0, 900.0, 390.0]) {
    testWidgets('Edit profile lays out across the page without spilling at $width wide', (tester) async {
      await show(tester, const EditProfileScreen(), Size(width, 1100));
      expect(tester.takeException(), isNull);
      expect(find.text('Upload photo'), findsOneWidget);
      expect(find.text('Remove'), findsNothing);
      expect(find.text('Save changes'), findsOneWidget);
    });
  }

  testWidgets('Edit profile: taking the photo off saves none and clears the old file', (tester) async {
    const pictured = Profile(
        id: 'u1',
        fullName: 'Pema Dorji',
        role: 'user',
        memberCode: '4K7P9Q',
        email: 'pema@sportshub.bt',
        avatarUrl: 'https://x.supabase.co/storage/v1/object/public/profile-photos/u1/1.jpg');
    final account = _Account();
    await show(tester, const EditProfileScreen(), const Size(1280, 1000),
        profile: pictured, account: account, router: true);
    expect(find.text('Change photo'), findsOneWidget);
    double unsaved() => tester
        .widget<AnimatedOpacity>(find.ancestor(of: find.text('You have unsaved changes'), matching: find.byType(AnimatedOpacity)))
        .opacity;
    expect(unsaved(), 0);

    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(find.text('Upload photo'), findsOneWidget);
    expect(find.text('PD'), findsOneWidget);
    expect(unsaved(), 1);

    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();
    expect(account.saved, [null]);
    expect(account.removed, [pictured.avatarUrl]);
    expect(find.text('Account page'), findsOneWidget);
  });
}
