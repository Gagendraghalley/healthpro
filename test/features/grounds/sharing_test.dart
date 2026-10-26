import 'package:flutter_test/flutter_test.dart';
import 'package:sports_services/core/constants/app_constants.dart';
import 'package:sports_services/core/sharing/share_links.dart';
import 'package:sports_services/core/strings/app_strings.dart';

import '../../helpers/fakes.dart';

// Sharing brings players in: a ground, a match that needs an opponent, sent on
// WhatsApp or anywhere, each with a link to its page on the website; and a
// ground's poster, whose QR code opens that page.

/// For this test, the website's address is [site] (as SITE_URL gives it).
void websiteAt(String? site) {
  ShareLinks.debugSite = site;
  addTearDown(() => ShareLinks.debugSite = null);
}

/// Opens the share sheet with [button], then sends the message to More apps.
Future<void> shareToMoreApps(WidgetTester tester, Finder button) async {
  await scrollAndTap(tester, button);
  expect(find.text(AppStrings.shareOnWhatsapp), findsOneWidget);
  expect(find.text(AppStrings.copyMessage), findsOneWidget);
  await tapAndSettle(tester, AppStrings.moreApps);
}

void main() {
  final changli = venue();
  final court = ground();

  Future<Fakes> openPlayer(WidgetTester tester) => pumpApp(tester,
      role: UserRole.player, loggedIn: true, hasPassword: true, venues: [changli], grounds: [court],
      opponentPosts: [opponentPost(note: 'Friendly.')]);

  testWidgets("a ground's page shares it, with a link to its page", (tester) async {
    websiteAt('https://kuzuhelp.com');
    final fakes = await openPlayer(tester);
    await scrollAndTap(tester, find.text('Changli Futsal').first);

    await shareToMoreApps(tester, find.text(AppStrings.shareThisGround));
    final message = fakes.files.messages.single;
    expect(message, startsWith('Book Changli Futsal'));
    expect(message, contains('from Nu. 1,000 an hour'));
    expect(message, endsWith('https://kuzuhelp.com/#/grounds/venue/venue-1'));
  });

  testWidgets("without the website's address, the message says where to get the app", (tester) async {
    websiteAt(null);
    final fakes = await openPlayer(tester);
    await scrollAndTap(tester, find.text('Changli Futsal').first);

    await shareToMoreApps(tester, find.text(AppStrings.shareThisGround));
    expect(fakes.files.messages.single, contains('Google Play'));
    expect(fakes.files.messages.single, isNot(contains('#/grounds')));
  });

  testWidgets('a match that needs an opponent is shared from Find a match', (tester) async {
    websiteAt('https://kuzuhelp.com');
    final fakes = await openPlayer(tester);
    await scrollAndTap(tester, find.text(AppStrings.findMatch));

    await shareToMoreApps(tester, find.byTooltip(AppStrings.share));
    final message = fakes.files.messages.single;
    expect(message, startsWith('Karma FC needs an opponent at Changli Futsal'));
    expect(message, contains(AppStrings.willPlay));
    expect(message, endsWith('https://kuzuhelp.com/#/grounds/venue/venue-1'));
  });

  group('ground managers', () {
    Future<Fakes> openManager(WidgetTester tester) => pumpApp(tester,
        role: UserRole.groundManager, loggedIn: true, hasPassword: true, venues: [venue(manager: me)], grounds: [court]);

    testWidgets('print a poster whose QR code opens their ground, once the address is set', (tester) async {
      websiteAt('https://kuzuhelp.com');
      final fakes = await openManager(tester);

      await scrollAndTap(tester, find.text(AppStrings.posterTitle));
      final poster = fakes.files.shared.single;
      expect((poster.fileName, poster.mimeType), (AppStrings.posterFileName('Changli Futsal'), 'application/pdf'));
      expect(String.fromCharCodes(poster.bytes.take(5)), '%PDF-');
    });

    testWidgets('without the address that stays there is no poster, but they can share their ground', (tester) async {
      websiteAt(null);
      final fakes = await openManager(tester);

      await shareToMoreApps(tester, find.text(AppStrings.shareMyGround));
      expect(fakes.files.messages.single, startsWith('Book Changli Futsal'));
      expect(find.text(AppStrings.posterTitle), findsNothing); // the links' card, scrolled to
    });
  });
}
