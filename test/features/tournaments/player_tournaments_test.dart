import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sports_services/core/constants/app_constants.dart';
import 'package:sports_services/core/strings/app_strings.dart';
import 'package:sports_services/core/utils/price_utils.dart';
import 'package:sports_services/shared/models/tournament.dart';

import '../../helpers/fakes.dart';

// Players organize their own tournaments: they choose any ground and ask its
// manager for it on their days; the manager agrees or declines from the
// tournament's page; once agreed, the player publishes and runs it.

/// Brings [finder] into the middle of the screen's vertical list, building
/// it first if it's further down.
Future<void> scrollTo(WidgetTester tester, Finder finder) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
  if (finder.evaluate().isEmpty) {
    final list = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first;
    for (final step in [-250.0, 250.0]) {
      for (var i = 0; i < 40 && finder.evaluate().isEmpty; i++) {
        await tester.drag(list, Offset(0, step));
        await tester.pump();
      }
    }
  }
  await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
  await tester.pumpAndSettle();
}

Future<void> scrollToAndTap(WidgetTester tester, Finder finder) async {
  await scrollTo(tester, finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// A required field's label, as it shows: 'Your mobile *'.
String required(String label) => '$label *';

/// A fact in a card: 'Label: value'.
Finder fact(String label, String value) => find.text('$label: $value', findRichText: true);

/// Karma's tournament at Changli Futsal, asking its manager for the ground.
Tournament karmaCup({String organizer = 'karma', String request = GroundRequestStatus.pending, String? status}) => cup(
      status: status ?? TournamentStatus.draft,
      organizerId: organizer,
      groundRequest: request,
    );

void main() {
  final changli = venue(); // run by Tashi
  final court = ground();

  Future<Fakes> openAsPlayer(WidgetTester tester, {List<Tournament> tournaments = const []}) => pumpApp(
        tester,
        role: UserRole.player,
        loggedIn: true,
        hasPassword: true,
        venues: [changli],
        grounds: [court],
        tournaments: tournaments,
      );

  Future<Fakes> openAsManager(WidgetTester tester, {List<Tournament> tournaments = const []}) => pumpApp(
        tester,
        role: UserRole.groundManager,
        loggedIn: true,
        hasPassword: true,
        venues: [venue(manager: me)],
        grounds: [court],
        tournaments: tournaments,
      );

  group('players', () {
    testWidgets('organize a tournament at a ground: the request goes to its manager', (tester) async {
      final fakes = await openAsPlayer(tester);
      await scrollAndTap(tester, find.text(AppStrings.tournaments));
      await tapAndSettle(tester, AppStrings.organizeTournament);

      // Which ground: the grounds players can book.
      expect(find.text(AppStrings.chooseGroundTitle), findsOneWidget);
      await tester.tap(find.text('Changli Futsal').last);
      await tester.pumpAndSettle();

      // The form says what saving does, and asks for their mobile.
      expect(find.text(AppStrings.organizeTournament), findsOneWidget); // the bar
      expect(find.text(AppStrings.askGroundNote('Changli Futsal')), findsOneWidget);
      await enterField(tester, required(AppStrings.tournamentName), 'Karma Cup');
      await scrollTo(tester, find.text(required(AppStrings.yourMobile)));
      await enterField(tester, required(AppStrings.yourMobile), '17123456');
      await enterField(tester, AppStrings.groundMessageLabel, 'Eight village teams');
      await scrollToAndTap(tester, find.text(AppStrings.sendRequest));

      final draft = fakes.tournaments.savedDrafts.single;
      expect(draft.venueId, 'venue-1');
      expect(draft.pitchIds, ['ground-1']); // its only ground, chosen to start with
      expect((draft.organizerPhone, draft.groundMessage), ('+97517123456', 'Eight village teams'));
      final t = fakes.tournaments.tournaments.single;
      expect((t.organizerId, t.groundRequest), (me, GroundRequestStatus.pending));

      // Running it: waiting for the ground, so not published yet.
      expect(find.text(AppStrings.requestSentTo('Changli Futsal')), findsOneWidget);
      expect(find.text(AppStrings.publishAfterGround), findsOneWidget);
      expect(find.text(AppStrings.publish), findsNothing);
      await scrollTo(tester, find.text(AppStrings.groundPendingTitle('Changli Futsal')));
      expect(fact(AppStrings.yourMessage, 'Eight village teams'), findsOneWidget);
    });

    testWidgets('without an account, they log in first', (tester) async {
      await pumpApp(tester, venues: [changli], grounds: [court]);
      await scrollAndTap(tester, find.text(AppStrings.tournaments));
      await tapAndSettle(tester, AppStrings.organizeTournament);
      expect(find.text(AppStrings.logInToOrganize), findsOneWidget);
      expect(find.text(AppStrings.createAccountToOrganize), findsOneWidget);
    });

    testWidgets("from a ground's page: Hold a tournament here", (tester) async {
      await openAsPlayer(tester);
      await tapAndSettle(tester, 'Changli Futsal');
      await scrollAndTap(tester, find.text(AppStrings.organizeHere));
      expect(find.text(AppStrings.askGroundNote('Changli Futsal')), findsOneWidget);
    });

    testWidgets('declined: they see why, change it and ask again', (tester) async {
      final fakes = await openAsPlayer(tester, tournaments: [karmaCup(organizer: me, request: GroundRequestStatus.declined)]);
      fakes.tournaments.groundRequests['cup'] = const GroundRequest(note: 'We have a school event that week');
      await scrollAndTap(tester, find.text(AppStrings.tournaments));

      // Theirs, on top, with where the ground stands.
      expect(find.text(AppStrings.yourTournaments), findsOneWidget);
      expect(find.text(AppStrings.groundRequestLabel(karmaCup(request: GroundRequestStatus.declined))), findsOneWidget);
      await tapAndSettle(tester, 'Thimphu Futsal Cup');
      await scrollTo(tester, find.text(AppStrings.groundDeclinedTitle('Changli Futsal')));
      expect(fact(AppStrings.managerNote, 'We have a school event that week'), findsOneWidget);

      await scrollToAndTap(tester, find.text(AppStrings.changeAndAskAgain));
      await scrollToAndTap(tester, find.text(AppStrings.save));
      expect(fakes.tournaments.tournaments.single.groundRequest, GroundRequestStatus.pending);
      expect(fakes.tournaments.savedDrafts.single.organizerPhone, '+97517123456'); // as it was
    });

    testWidgets('agreed: they publish it', (tester) async {
      final fakes = await openAsPlayer(tester, tournaments: [karmaCup(organizer: me, request: GroundRequestStatus.approved)]);
      fakes.tournaments.groundRequests['cup'] = const GroundRequest(note: 'Pay half before', priceNu: 15000);
      await scrollAndTap(tester, find.text(AppStrings.tournaments));
      await tapAndSettle(tester, 'Thimphu Futsal Cup');
      await scrollTo(tester, find.text(AppStrings.groundBookedTitle('Changli Futsal')));
      expect(fact(AppStrings.groundCostLabel, PriceUtils.nu(15000)), findsOneWidget);

      await scrollToAndTap(tester, find.text(AppStrings.publish));
      expect(find.text(AppStrings.publishTitle), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, AppStrings.publish).last);
      await tester.pumpAndSettle();
      expect(fakes.tournaments.statusChanges.single.status, TournamentStatus.published);
    });

    testWidgets('teams see who organizes it, and can call them', (tester) async {
      await pumpApp(
        tester,
        venues: [changli],
        grounds: [court],
        tournaments: [karmaCup(request: GroundRequestStatus.approved, status: TournamentStatus.published)],
      );
      await scrollAndTap(tester, find.text(AppStrings.tournaments));
      await tapAndSettle(tester, 'Thimphu Futsal Cup');
      await scrollTo(tester, find.text(AppStrings.organizedBy('Karma Dorji')));
      expect(find.text(AppStrings.whatsapp), findsOneWidget);
    });
  });

  group("the ground's manager", () {
    testWidgets('sees the request waiting, and agrees from its page', (tester) async {
      final fakes = await openAsManager(tester, tournaments: [karmaCup()]);
      fakes.tournaments.groundRequests['cup'] = const GroundRequest(message: 'Eight village teams');

      // On their home, how many ask.
      await scrollTo(tester, find.text(AppStrings.groundRequestsWaiting(1)));
      await scrollToAndTap(tester, find.text(AppStrings.tournaments));
      expect(find.text(AppStrings.playersAskingTitle), findsOneWidget);
      expect(find.text(AppStrings.asksForYourGround), findsOneWidget);

      await tapAndSettle(tester, 'Thimphu Futsal Cup');
      expect(find.text(AppStrings.groundRequestFrom('Karma Dorji')), findsOneWidget);
      await scrollTo(tester, fact(AppStrings.theirMessage, 'Eight village teams'));
      expect(find.text(AppStrings.runTournament), findsNothing); // Karma runs it

      await scrollToAndTap(tester, find.widgetWithText(FilledButton, AppStrings.agree));
      expect(find.text(AppStrings.agreeTitle), findsOneWidget);
      await enterField(tester, AppStrings.groundCostLabel, '15000');
      await enterField(tester, AppStrings.noteForOrganizer, 'Pay half before the first day');
      await tester.tap(find.widgetWithText(FilledButton, AppStrings.agree).last);
      await tester.pumpAndSettle();

      final answer = fakes.tournaments.groundAnswers.single;
      expect((answer.approve, answer.priceNu, answer.note), (true, 15000, 'Pay half before the first day'));
      expect(find.text(AppStrings.requestAgreed), findsOneWidget);
      await scrollTo(tester, fact(AppStrings.yourAnswer, '${AppStrings.agreed} · ${AppStrings.groundCost(15000)}'));
    });

    testWidgets('declines, saying why', (tester) async {
      final fakes = await openAsManager(tester, tournaments: [karmaCup()]);
      await scrollToAndTap(tester, find.text(AppStrings.tournaments));
      await tapAndSettle(tester, 'Thimphu Futsal Cup');

      await scrollToAndTap(tester, find.widgetWithText(OutlinedButton, AppStrings.decline));
      expect(find.text(AppStrings.declineTitle), findsOneWidget);
      expect(find.text(AppStrings.groundCostLabel), findsNothing); // only when agreeing
      await enterField(tester, AppStrings.noteForOrganizer, 'We have a school event that week');
      await tester.tap(find.widgetWithText(FilledButton, AppStrings.decline).last);
      await tester.pumpAndSettle();

      final answer = fakes.tournaments.groundAnswers.single;
      expect((answer.approve, answer.note), (false, 'We have a school event that week'));
      expect(fakes.tournaments.tournaments.single.groundRequest, GroundRequestStatus.declined);
    });

    testWidgets("a request's notification opens it", (tester) async {
      await pumpApp(
        tester,
        role: UserRole.groundManager,
        loggedIn: true,
        hasPassword: true,
        venues: [venue(manager: me)],
        grounds: [court],
        tournaments: [karmaCup()],
        notifications: [
          notice(NotificationTypes.tournamentGroundRequest, data: {
            'tournament_id': 'cup',
            'tournament_name': 'Thimphu Futsal Cup',
            'venue_id': 'venue-1',
            'venue_name': 'Changli Futsal',
            'organizer_name': 'Karma Dorji',
          }),
        ],
      );
      await tester.tap(find.byTooltip(AppStrings.notifications));
      await tester.pumpAndSettle();
      await tapAndSettle(tester, 'Karma Dorji wants your ground for a tournament');
      expect(find.text(AppStrings.groundRequestFrom('Karma Dorji')), findsOneWidget);
    });
  });

  // Tournaments are football and futsal's (TournamentSport): grounds for
  // other sports don't offer them.
  group('a badminton ground', () {
    final hall = venue(id: 'venue-hall', name: 'Riverside Badminton', sports: const [Sport.badminton]);
    final hallCourt = ground(id: 'ground-hall', venueId: hall.id);

    Future<void> openAsPlayerWithHall(WidgetTester tester) => pumpApp(
          tester,
          role: UserRole.player,
          loggedIn: true,
          hasPassword: true,
          venues: [changli, hall],
          grounds: [court, hallCourt],
        );

    testWidgets('is not offered when organizing a tournament', (tester) async {
      await openAsPlayerWithHall(tester);
      await scrollAndTap(tester, find.text(AppStrings.tournaments));
      await tapAndSettle(tester, AppStrings.organizeTournament);
      final sheet = find.byType(BottomSheet);
      expect(find.descendant(of: sheet, matching: find.text('Changli Futsal')), findsOneWidget);
      expect(find.descendant(of: sheet, matching: find.text('Riverside Badminton')), findsNothing);
    });

    testWidgets('its page has no Hold a tournament here', (tester) async {
      await openAsPlayerWithHall(tester);
      await scrollAndTap(tester, find.text('Riverside Badminton'));
      expect(find.text(AppStrings.shareThisGround), findsOneWidget);
      expect(find.text(AppStrings.organizeHere), findsNothing);
    });

    testWidgets("its manager's home has no Tournaments", (tester) async {
      await pumpApp(
        tester,
        role: UserRole.groundManager,
        loggedIn: true,
        hasPassword: true,
        venues: [venue(manager: me, sports: const [Sport.badminton])],
        grounds: [court],
      );
      expect(find.text(AppStrings.opponentsCardHint), findsOneWidget); // the cards are there
      expect(find.text(AppStrings.runTournamentsHint, skipOffstage: false), findsNothing);
    });
  });
}
