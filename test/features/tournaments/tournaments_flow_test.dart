import 'package:archive/archive.dart';
import 'package:bhutan_services/core/constants/app_constants.dart';
import 'package:bhutan_services/core/router/route_names.dart';
import 'package:bhutan_services/core/strings/app_strings.dart';
import 'package:bhutan_services/core/utils/bhutan_time.dart';
import 'package:bhutan_services/core/utils/price_utils.dart';
import 'package:bhutan_services/shared/models/tournament.dart';
import 'package:bhutan_services/shared/models/tournament_extras.dart';
import 'package:bhutan_services/shared/models/tournament_match.dart';
import 'package:bhutan_services/shared/models/tournament_team.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/fakes.dart';

// Tournaments: everyone follows them from Welcome and the grounds; players
// register a team; the ground's manager sets one up, answers entries,
// records payments, draws groups, publishes fixtures and enters results.

/// The ground's manager, at home on their venue (Changli Futsal).
Future<Fakes> openAsManager(
  WidgetTester tester, {
  List<Tournament> tournaments = const [],
  List<TournamentTeam> teams = const [],
  List<TournamentMatch> matches = const [],
  Map<String, List<TournamentGroup>> groups = const {},
  List<BusySpan> busy = const [],
}) =>
    pumpApp(
      tester,
      role: UserRole.groundManager,
      loggedIn: true,
      hasPassword: true,
      venues: [venue(manager: me)],
      grounds: [ground()],
      tournaments: tournaments,
      tournamentTeams: teams,
      tournamentMatches: matches,
      tournamentGroups: groups,
      busy: busy,
    );

/// From the manager's home to running the Thimphu Futsal Cup.
Future<void> runCup(WidgetTester tester) async {
  await scrollAndTap(tester, find.text(AppStrings.tournaments));
  await tapAndSettle(tester, 'Thimphu Futsal Cup');
  expect(find.text(AppStrings.teamsAndEntries), findsOneWidget);
}

/// Brings [finder] into the middle of the screen's vertical list (a
/// tournament's page has a scrollable tab bar too), building it first if
/// it's further down, or further up on a list scrolled before.
Future<void> scrollTo(WidgetTester tester, Finder finder) async {
  // Done typing: a focused field would keep scrolling itself back into view.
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
  // The middle, not the top: a tournament page's pinned bar and tabs cover its list's top.
  await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
  await tester.pumpAndSettle();
}

Future<void> scrollToAndTap(WidgetTester tester, Finder finder) async {
  await scrollTo(tester, finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> openTab(WidgetTester tester, String tab) async {
  await tester.ensureVisible(find.widgetWithText(Tab, tab));
  await tester.pumpAndSettle();
  await tapAndSettle(tester, tab);
}

/// A required field's label, as it shows: 'Team name *'.
String required(String label) => '$label *';

Future<void> tapFilled(WidgetTester tester, String label) async {
  await tester.tap(find.widgetWithText(FilledButton, label).last);
  await tester.pumpAndSettle();
}

void main() {
  group('everyone', () {
    testWidgets('visitors find published tournaments from Welcome, and log in to register', (tester) async {
      await pumpApp(
        tester,
        venues: [venue()],
        grounds: [ground()],
        tournaments: [cup(), cup(id: 'draft', name: 'Secret Cup', status: TournamentStatus.draft)],
        tournamentTeams: [cupTeam('Druk Stars'), cupTeam('Pending FC', status: TeamStatus.pending)],
      );
      await scrollAndTap(tester, find.text(AppStrings.tournaments));
      expect(find.text('Thimphu Futsal Cup'), findsOneWidget);
      expect(find.text('Secret Cup'), findsNothing); // drafts are the manager's
      expect(find.text(AppStrings.tournamentsComingUp), findsOneWidget);

      await tapAndSettle(tester, 'Thimphu Futsal Cup');
      expect(find.text('${AppStrings.placesTaken(1, 8)} · ${AppStrings.entryFeeLine(1000)}'), findsOneWidget);
      await scrollTo(tester, find.textContaining(AppStrings.formatSummary(cup())));

      // Only confirmed teams are listed.
      await openTab(tester, AppStrings.teams);
      expect(find.text('Druk Stars'), findsOneWidget);
      expect(find.text('Pending FC'), findsNothing);

      await openTab(tester, AppStrings.overview);
      await scrollToAndTap(tester, find.text(AppStrings.registerTeam));
      expect(find.text(AppStrings.createAccountToRegister), findsOneWidget);
      expect(find.text(AppStrings.logInToBook), findsOneWidget);
    });

    testWidgets('fixtures and tables show results, with knockout places still to come', (tester) async {
      final day = BhutanTime.today().add(const Duration(days: 14));
      await pumpApp(
        tester,
        venues: [venue()],
        grounds: [ground()],
        tournaments: [cup(groupCount: 1)],
        tournamentTeams: [cupTeam('Druk Stars', groupId: 'A'), cupTeam('Karma FC', groupId: 'A')],
        tournamentGroups: {
          'cup': [const TournamentGroup(id: 'A', name: 'A')],
        },
        tournamentMatches: [
          TournamentMatch(
            id: 'm1',
            tournamentId: 'cup',
            number: 1,
            stage: MatchStage.group,
            groupId: 'A',
            homeTeamId: 'team-druk-stars',
            awayTeamId: 'team-karma-fc',
            groundId: 'ground-1',
            startsAt: BhutanTime.at(day, 9),
            endsAt: BhutanTime.at(day, 9).add(const Duration(minutes: 45)),
            status: MatchStatus.completed,
            homeScore: 2,
            awayScore: 1,
          ),
          TournamentMatch(
            id: 'm2',
            tournamentId: 'cup',
            number: 2,
            stage: MatchStage.knockout,
            homeSource: 'group:A:1',
            awaySource: 'group:A:2',
            groundId: 'ground-1',
            startsAt: BhutanTime.at(day, 15),
            endsAt: BhutanTime.at(day, 16),
          ),
        ],
      );
      await scrollAndTap(tester, find.text(AppStrings.tournaments));
      await tapAndSettle(tester, 'Thimphu Futsal Cup');

      await openTab(tester, AppStrings.fixtures);
      expect(find.text(AppStrings.groupPlaceLabel(1, 'A')), findsOneWidget);
      expect(find.text(AppStrings.groupPlaceLabel(2, 'A')), findsOneWidget);

      await openTab(tester, AppStrings.tables);
      expect(find.text(AppStrings.groupName('A')), findsWidgets);
      expect(find.text(AppStrings.knockoutRound(0)), findsWidgets); // the final: its round, and its match

      await openTab(tester, AppStrings.stats);
      expect(find.text(AppStrings.matchesPlayed), findsOneWidget);
      expect(find.text(AppStrings.goals), findsOneWidget);
    });
  });

  group('players', () {
    testWidgets('a player registers a team from the grounds; it waits for the manager', (tester) async {
      final fakes = await pumpApp(
        tester,
        role: UserRole.player,
        loggedIn: true,
        hasPassword: true,
        venues: [venue()],
        grounds: [ground()],
        tournaments: [cup()],
      );
      await scrollAndTap(tester, find.text(AppStrings.tournaments));
      await tapAndSettle(tester, 'Thimphu Futsal Cup');
      await scrollToAndTap(tester, find.text(AppStrings.registerTeam));

      expect(find.textContaining(AppStrings.requiredNote), findsOneWidget);
      await enterField(tester, required(AppStrings.tournamentTeamName), 'Changzamtog FC');
      await enterField(tester, required(AppStrings.captainPhone), '17123456');
      for (final (i, name) in ['Sonam', 'Pema'].indexed) {
        final field = find.widgetWithText(TextField, AppStrings.playerNumbered(i + 1));
        await scrollTo(tester, field);
        await tester.enterText(field, name);
      }
      await scrollToAndTap(tester, find.text('Jerseys'));
      expect(find.text(PriceUtils.nu(1500)), findsOneWidget); // entry and jerseys

      // The terms come first: said under them, and above the button.
      await scrollToAndTap(tester, find.text(AppStrings.sendRegistration));
      expect(find.text(AppStrings.acceptTermsFirst), findsOneWidget);
      expect(find.text(AppStrings.fixFieldsMarked), findsOneWidget);
      expect(fakes.tournaments.teams, isEmpty);

      await scrollToAndTap(tester, find.text(required(AppStrings.acceptTerms)));
      await scrollToAndTap(tester, find.text(AppStrings.sendRegistration));
      final team = fakes.tournaments.teams.single;
      expect(team.name, 'Changzamtog FC');
      expect(team.registeredBy, me);
      expect(team.status, TeamStatus.pending);
      expect(team.feeDueNu, 1500);
      expect(team.captainName, 'Test'); // their own name, filled in
      expect(team.captainPhone, '+97517123456');
      expect(team.players.map((p) => p.name), ['Sonam', 'Pema']);

      // On to the team's page, waiting.
      expect(find.text(AppStrings.teamStatusLabel(TeamStatus.pending)), findsOneWidget);
      expect(find.text(AppStrings.entryWaitingHint), findsOneWidget);
    });

    testWidgets('one entry per player: the page shows their team instead', (tester) async {
      await pumpApp(
        tester,
        role: UserRole.player,
        loggedIn: true,
        hasPassword: true,
        venues: [venue()],
        grounds: [ground()],
        tournaments: [cup()],
        tournamentTeams: [cupTeam('Karma FC', registeredBy: me, status: TeamStatus.pending, paid: false)],
      );
      await scrollAndTap(tester, find.text(AppStrings.tournaments));
      await tapAndSettle(tester, 'Thimphu Futsal Cup');
      expect(find.text(AppStrings.yourTeam('Karma FC')), findsOneWidget);
      expect(find.text(AppStrings.registerTeam), findsNothing);
    });

    testWidgets('a notification about the entry opens the team', (tester) async {
      await pumpApp(
        tester,
        role: UserRole.player,
        loggedIn: true,
        hasPassword: true,
        venues: [venue()],
        grounds: [ground()],
        tournaments: [cup()],
        tournamentTeams: [cupTeam('Karma FC', registeredBy: me)],
        notifications: [
          notice(NotificationTypes.tournamentTeamStatus, data: {
            'tournament_id': 'cup',
            'tournament_name': 'Thimphu Futsal Cup',
            'team_id': 'team-karma-fc',
            'team_name': 'Karma FC',
            'status': TeamStatus.approved,
          }),
        ],
      );
      await tester.tap(find.byTooltip(AppStrings.notifications));
      await tester.pumpAndSettle();
      expect(find.text('Karma FC is in Thimphu Futsal Cup!'), findsOneWidget);
      await tapAndSettle(tester, 'Karma FC is in Thimphu Futsal Cup!');
      expect(find.text(AppStrings.teamStatusLabel(TeamStatus.approved)), findsOneWidget);
      expect(find.text('Karma FC Striker'), findsOneWidget); // the squad
    });
  });

  group('managers', () {
    testWidgets('a manager sets up a tournament on their ground and publishes it', (tester) async {
      final fakes = await openAsManager(tester);
      await scrollAndTap(tester, find.text(AppStrings.tournaments));
      expect(find.text(AppStrings.noVenueTournaments), findsOneWidget);
      await tester.tap(find.text(AppStrings.newTournament).first);
      await tester.pumpAndSettle();

      await enterField(tester, required(AppStrings.tournamentName), 'Changli Cup');
      await scrollToAndTap(tester, find.text(AppStrings.createTournament));
      final draft = fakes.tournaments.savedDrafts.single;
      expect(draft.name, 'Changli Cup');
      expect(draft.venueId, 'venue-1');
      expect(draft.pitchIds, ['ground-1']); // its own ground, chosen to start with
      expect(draft.format, TournamentFormat.groupsKnockout);

      // On to running it: a draft, then published.
      expect(find.text(AppStrings.tournamentStatusHint(fakes.tournaments.tournaments.single)), findsOneWidget);
      await tapAndSettle(tester, AppStrings.publish);
      expect(find.text(AppStrings.publishTitle), findsOneWidget);
      await tapFilled(tester, AppStrings.publish);
      expect(fakes.tournaments.statusChanges.single.status, TournamentStatus.published);
      expect(find.textContaining(AppStrings.registrationOpenUntil(fakes.tournaments.tournaments.single.registrationCloses)), findsOneWidget);
    });

    testWidgets('a missing name is caught on the form, even scrolled out of sight', (tester) async {
      final fakes = await openAsManager(tester);
      await scrollAndTap(tester, find.text(AppStrings.tournaments));
      await tester.tap(find.text(AppStrings.newTournament).first);
      await tester.pumpAndSettle();
      expect(find.textContaining(AppStrings.requiredNote), findsOneWidget);
      expect(find.text(required(AppStrings.tournamentName)), findsOneWidget);
      expect(find.text(AppStrings.tournamentAbout), findsOneWidget); // optional: no star

      // The name is left empty, and its field is far above the button.
      await scrollToAndTap(tester, find.text(AppStrings.createTournament));
      expect(fakes.tournaments.savedDrafts, isEmpty);
      expect(find.text(AppStrings.fixFieldsMarked), findsOneWidget);
      // The page goes back up to it, with what's wrong.
      expect(find.text(AppStrings.enterTournamentName).hitTestable(), findsOneWidget);
    });

    testWidgets('an extra fee needs what it is for and its amount', (tester) async {
      final fakes = await openAsManager(tester);
      await scrollAndTap(tester, find.text(AppStrings.tournaments));
      await tester.tap(find.text(AppStrings.newTournament).first);
      await tester.pumpAndSettle();
      await enterField(tester, required(AppStrings.tournamentName), 'Changli Cup');
      await scrollToAndTap(tester, find.text(AppStrings.addFee));
      await scrollToAndTap(tester, find.text(AppStrings.createTournament));
      expect(fakes.tournaments.savedDrafts, isEmpty);
      expect(find.text(AppStrings.feeNameNeeded), findsOneWidget);
      expect(find.text(AppStrings.feeAmountNeeded), findsOneWidget);
    });

    testWidgets('approving an entry, then confirming it once it has paid', (tester) async {
      final fakes = await openAsManager(
        tester,
        tournaments: [cup(feeRequired: true)],
        teams: [cupTeam('Karma FC', registeredBy: 'karma', status: TeamStatus.pending, paid: false)],
      );
      await runCup(tester);
      expect(find.text(AppStrings.entriesWaiting(1)), findsOneWidget);
      await tapAndSettle(tester, AppStrings.teamsAndEntries);
      await tapAndSettle(tester, 'Karma FC');
      expect(find.byIcon(Icons.photo_camera_rounded), findsOneWidget); // the manager can change its logo

      await scrollAndTap(tester, find.text(AppStrings.answerEntry));
      await tapAndSettle(tester, AppStrings.teamStatusAction(TeamStatus.approved));
      await tester.enterText(find.byType(TextField), 'Welcome!');
      await tapFilled(tester, AppStrings.teamStatusAction(TeamStatus.approved));
      expect(fakes.tournaments.answers.single, (teamId: 'team-karma-fc', status: TeamStatus.approved, note: 'Welcome!'));
      expect(find.text(AppStrings.teamStatusSaved(TeamStatus.approved)), findsOneWidget);
      TournamentTeam team() => fakes.tournaments.teams.single;
      expect(team().awaitsPayment(cup(feeRequired: true)), isTrue);

      // Its fee comes first: confirmed once it's paid.
      await scrollAndTap(tester, find.text(AppStrings.recordPayment));
      expect(find.widgetWithText(TextFormField, '1000'), findsOneWidget); // what's owed, filled in
      await tester.tap(find.widgetWithText(FilledButton, AppStrings.recordPayment).last);
      await tester.pumpAndSettle();
      expect(fakes.tournaments.payments.single.amountNu, 1000);
      expect(find.textContaining(AppStrings.paidOf(1000, 1000)), findsOneWidget);
      expect(team().isConfirmed(cup(feeRequired: true)), isTrue);
    });

    testWidgets('a payment is at most what the team owes, unless it pays for an extra too', (tester) async {
      final fakes = await openAsManager(
        tester,
        tournaments: [cup()],
        teams: [cupTeam('Karma FC', registeredBy: 'karma', paid: false)],
      );
      await runCup(tester);
      await tapAndSettle(tester, AppStrings.teamsAndEntries);
      await tapAndSettle(tester, 'Karma FC');
      await scrollAndTap(tester, find.text(AppStrings.recordPayment));
      expect(find.text(AppStrings.paymentUpTo(1000)), findsOneWidget);
      Future<void> record() async {
        final button = find.widgetWithText(FilledButton, AppStrings.recordPayment).last;
        await tester.ensureVisible(button);
        await tester.tap(button);
        await tester.pumpAndSettle();
      }

      // More than the entry fee: refused.
      await tester.enterText(find.widgetWithText(TextFormField, '1000'), '1500');
      await record();
      expect(find.text(AppStrings.paymentTooMuch(1000)), findsOneWidget);
      expect(fakes.tournaments.payments, isEmpty);

      // Unless the team buys jerseys too: added to what it owes as it pays.
      await tapAndSettle(tester, AppStrings.extraFeeChip('Jerseys', 500));
      expect(find.text(AppStrings.paymentTooMuch(1000)), findsNothing);
      expect(find.text(AppStrings.paymentUpTo(1500)), findsOneWidget);
      await record();
      expect(fakes.tournaments.payments.single.amountNu, 1500);
      final team = fakes.tournaments.teams.single;
      expect((team.feeDueNu, team.paidNu), (1500, 1500));
      expect(team.feeIds, {'fee-jerseys'});
      // All paid, with no extra left to take: nothing more to record.
      expect(find.text(AppStrings.recordPayment), findsNothing);
    });

    testWidgets('the tournament full: a team goes on the waiting list instead', (tester) async {
      final fakes = await openAsManager(
        tester,
        tournaments: [cup(maxTeams: 2)],
        teams: [
          cupTeam('Druk Stars'),
          cupTeam('Paro United'),
          cupTeam('Karma FC', registeredBy: 'karma', status: TeamStatus.pending),
        ],
      );
      await runCup(tester);
      await tapAndSettle(tester, AppStrings.teamsAndEntries);
      await tapAndSettle(tester, 'Karma FC');
      await scrollAndTap(tester, find.text(AppStrings.answerEntry));
      await tapAndSettle(tester, AppStrings.teamStatusAction(TeamStatus.approved));
      await tapFilled(tester, AppStrings.teamStatusAction(TeamStatus.approved));
      expect(find.text(AppStrings.tournamentFull(2)), findsOneWidget);
      expect(fakes.tournaments.teams.last.status, TeamStatus.pending);
    });

    testWidgets('drawing the groups, then planning and publishing the fixtures', (tester) async {
      final fakes = await openAsManager(
        tester,
        tournaments: [cup(groupCount: 2)],
        teams: [cupTeam('Druk Stars'), cupTeam('Karma FC'), cupTeam('Paro United'), cupTeam('Haa Lions')],
      );
      await runCup(tester);
      await tapAndSettle(tester, AppStrings.groupsAndDraw);
      await tapAndSettle(tester, AppStrings.drawGroups);
      expect(find.text(AppStrings.groupName('A')), findsOneWidget);
      expect(find.text(AppStrings.groupName('B')), findsOneWidget);
      await scrollAndTap(tester, find.text(AppStrings.saveGroups));
      final groups = fakes.tournaments.groups['cup']!;
      expect(groups.map((g) => g.teamIds.length), [2, 2]);

      await tester.pageBack();
      await tester.pumpAndSettle();
      await tapAndSettle(tester, AppStrings.fixturesAndResults);
      await tapAndSettle(tester, AppStrings.planFixtures);
      // Two group matches, two semi-finals and the final, over the two days.
      expect(find.text(AppStrings.planSummary(5, 1)).evaluate().isNotEmpty || find.text(AppStrings.planSummary(5, 2)).evaluate().isNotEmpty,
          isTrue);
      await tapAndSettle(tester, AppStrings.publishFixtures);
      await tapFilled(tester, AppStrings.publishFixtures);
      final saved = fakes.tournaments.savedFixtures.single;
      expect(saved.length, 5);
      expect(saved.every((m) => m.startsAt != null && m.groundId == 'ground-1'), isTrue);
      expect(saved.where((m) => m.isKnockout).length, 3);
      expect(find.text(AppStrings.fixturesSavedHint), findsOneWidget);
      await scrollTo(tester, find.text(AppStrings.matchOutcomeLabel(3, winner: true))); // the final's places
    });

    testWidgets('before publishing, a planned match can be left without a time for now', (tester) async {
      final fakes = await openAsManager(
        tester,
        tournaments: [cup(groupCount: 1)],
        teams: [cupTeam('Druk Stars', groupId: 'A'), cupTeam('Karma FC', groupId: 'A')],
        groups: {
          'cup': [const TournamentGroup(id: 'A', name: 'A')],
        },
      );
      await runCup(tester);
      await tapAndSettle(tester, AppStrings.fixturesAndResults);
      await tapAndSettle(tester, AppStrings.planFixtures);
      expect(find.text(AppStrings.planEditHint), findsOneWidget);

      // The group match: no time yet.
      await tester.tap(find.byTooltip(AppStrings.changeTime).first);
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.moveMatchTitle(1)), findsOneWidget);
      await scrollToAndTap(tester, find.text(AppStrings.postponeNoTime));
      expect(find.text(AppStrings.moveMatchTitle(1)), findsNothing);

      await tapAndSettle(tester, AppStrings.publishFixtures);
      expect(find.text(AppStrings.publishUntimed(1)), findsOneWidget);
      await tapFilled(tester, AppStrings.publishFixtures);
      final saved = fakes.tournaments.savedFixtures.single;
      expect([for (final m in saved) (m.stage, m.startsAt == null)],
          [(MatchStage.knockout, false), (MatchStage.group, true)]);
    });

    testWidgets('after publishing, a match moves to another day, unless a booking has the ground', (tester) async {
      final day1 = BhutanTime.today().add(const Duration(days: 14));
      final day2 = day1.add(const Duration(days: 1));
      TournamentMatch match(int number, String home, String away, int hour) => TournamentMatch(
            id: 'm$number',
            tournamentId: 'cup',
            number: number,
            stage: MatchStage.group,
            groupId: 'A',
            homeTeamId: home,
            awayTeamId: away,
            groundId: 'ground-1',
            startsAt: BhutanTime.at(day1, hour),
            endsAt: BhutanTime.at(day1, hour).add(const Duration(minutes: 45)),
          );
      final booking = (groundId: 'ground-1', start: BhutanTime.at(day2, 10), end: BhutanTime.at(day2, 11));
      final fakes = await openAsManager(
        tester,
        tournaments: [cup(groupCount: 1)],
        teams: [
          for (final name in ['Druk Stars', 'Karma FC', 'Paro United', 'Haa Lions']) cupTeam(name, groupId: 'A'),
        ],
        groups: {
          'cup': [const TournamentGroup(id: 'A', name: 'A')],
        },
        matches: [
          match(1, 'team-druk-stars', 'team-karma-fc', 9),
          match(2, 'team-paro-united', 'team-haa-lions', 10),
        ],
        busy: [booking],
      );
      await runCup(tester);
      await tapAndSettle(tester, AppStrings.fixturesAndResults);
      final day2Chip = find.widgetWithText(ChoiceChip, AppStrings.dayLabel(day2));
      final save = find.widgetWithText(FilledButton, AppStrings.moveMatchSave);

      // Match 2 at 10:00 on the second day: the ground is booked then.
      await tester.tap(find.byTooltip(AppStrings.changeTime).at(1));
      await tester.pumpAndSettle();
      await tester.tap(day2Chip);
      await tester.pumpAndSettle();
      await scrollTo(tester, find.text(AppStrings.bookingClash(booking.start, booking.end)));
      await scrollTo(tester, save);
      expect(tester.widget<FilledButton>(save).onPressed, isNull);
      Navigator.of(tester.element(save)).pop();
      await tester.pumpAndSettle();

      // Match 1 at 9:00 that day is clear of it.
      await tester.tap(find.byTooltip(AppStrings.changeTime).first);
      await tester.pumpAndSettle();
      await tester.tap(day2Chip);
      await tester.pumpAndSettle();
      await scrollToAndTap(tester, save);
      expect(find.text(AppStrings.matchMoved), findsOneWidget);
      final moved = fakes.tournaments.matches.firstWhere((m) => m.id == 'm1');
      expect((moved.groundId, moved.startsAt), ('ground-1', BhutanTime.at(day2, 9)));
      expect(fakes.tournaments.matches.firstWhere((m) => m.id == 'm2').startsAt, BhutanTime.at(day1, 10));
    });

    testWidgets('a result fills the next round', (tester) async {
      final day = BhutanTime.today().add(const Duration(days: 14));
      final kickedOff = DateTime.now().subtract(const Duration(hours: 1));
      final fakes = await openAsManager(
        tester,
        tournaments: [cup(groupCount: 1)],
        teams: [cupTeam('Druk Stars', groupId: 'A'), cupTeam('Karma FC', groupId: 'A')],
        groups: {
          'cup': [const TournamentGroup(id: 'A', name: 'A')],
        },
        matches: [
          TournamentMatch(
            id: 'm1',
            tournamentId: 'cup',
            number: 1,
            stage: MatchStage.group,
            groupId: 'A',
            homeTeamId: 'team-druk-stars',
            awayTeamId: 'team-karma-fc',
            groundId: 'ground-1',
            startsAt: kickedOff, // results only once a match has kicked off
            endsAt: kickedOff.add(const Duration(minutes: 45)),
          ),
          TournamentMatch(
            id: 'm2',
            tournamentId: 'cup',
            number: 2,
            stage: MatchStage.knockout,
            homeSource: 'group:A:1',
            awaySource: 'group:A:2',
            groundId: 'ground-1',
            startsAt: BhutanTime.at(day, 15),
            endsAt: BhutanTime.at(day, 16),
          ),
        ],
      );
      await runCup(tester);
      await tapAndSettle(tester, AppStrings.fixturesAndResults);
      await tester.tap(find.text('Druk Stars').first);
      await tester.pumpAndSettle();
      await scrollAndTap(tester, find.text(AppStrings.enterResult));

      await tester.tap(find.byTooltip(AppStrings.oneMore).last); // Karma FC 1
      await tester.pumpAndSettle();
      await scrollAndTap(tester, find.text(AppStrings.saveResult));

      final saved = fakes.tournaments.results.single;
      expect((saved.result.homeScore, saved.result.awayScore), (0, 1));
      final fill = saved.fills.single;
      expect((fill.matchId, fill.homeTeamId, fill.awayTeamId), ('m2', 'team-karma-fc', 'team-druk-stars'));
      final finalMatch = fakes.tournaments.matches.singleWhere((m) => m.id == 'm2');
      expect((finalMatch.homeTeamId, finalMatch.awayTeamId), ('team-karma-fc', 'team-druk-stars'));
    });

    testWidgets('a result waits for the match to kick off', (tester) async {
      final day = BhutanTime.today().add(const Duration(days: 14));
      final fakes = await openAsManager(
        tester,
        tournaments: [cup(groupCount: 1)],
        teams: [cupTeam('Druk Stars', groupId: 'A'), cupTeam('Karma FC', groupId: 'A')],
        groups: {
          'cup': [const TournamentGroup(id: 'A', name: 'A')],
        },
        matches: [
          TournamentMatch(
            id: 'm1',
            tournamentId: 'cup',
            number: 1,
            stage: MatchStage.group,
            groupId: 'A',
            homeTeamId: 'team-druk-stars',
            awayTeamId: 'team-karma-fc',
            groundId: 'ground-1',
            startsAt: BhutanTime.at(day, 9),
            endsAt: BhutanTime.at(day, 9).add(const Duration(minutes: 45)),
          ),
          const TournamentMatch(
            id: 'm2',
            tournamentId: 'cup',
            number: 2,
            stage: MatchStage.group,
            groupId: 'A',
            homeTeamId: 'team-karma-fc',
            awayTeamId: 'team-druk-stars',
            status: MatchStatus.postponed,
          ),
        ],
      );
      await runCup(tester);
      await tapAndSettle(tester, AppStrings.fixturesAndResults);
      await tester.tap(find.text('Druk Stars').first);
      await tester.pumpAndSettle();

      // Two weeks away: the button waits, and says until when.
      await scrollTo(tester, find.text(AppStrings.resultAfterKickOff(BhutanTime.at(day, 9))));
      final button = find.ancestor(of: find.text(AppStrings.enterResult), matching: find.bySubtype<ButtonStyleButton>());
      expect(tester.widget<ButtonStyleButton>(button).enabled, isFalse);

      // Nor does the result page take one, if it's reached some other way.
      final router = GoRouter.of(tester.element(button));
      router.push(Routes.matchResultFor('cup', 'm1'));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.resultAfterKickOff(BhutanTime.at(day, 9))), findsOneWidget);
      expect(find.text(AppStrings.saveResult), findsNothing);

      // No time at all: it needs one first.
      router.push(Routes.tournamentMatchFor('cup', 'm2'));
      await tester.pumpAndSettle();
      await scrollTo(tester, find.text(AppStrings.resultNeedsTime));
      expect(fakes.tournaments.results, isEmpty);
    });

    testWidgets('the score follows the goals listed, and is never less than them', (tester) async {
      final kickedOff = DateTime.now().subtract(const Duration(hours: 1));
      final fakes = await openAsManager(
        tester,
        tournaments: [cup(groupCount: 1)],
        teams: [cupTeam('Druk Stars', groupId: 'A'), cupTeam('Karma FC', groupId: 'A')],
        groups: {
          'cup': [const TournamentGroup(id: 'A', name: 'A')],
        },
        matches: [
          TournamentMatch(
            id: 'm1',
            tournamentId: 'cup',
            number: 1,
            stage: MatchStage.group,
            groupId: 'A',
            homeTeamId: 'team-druk-stars',
            awayTeamId: 'team-karma-fc',
            groundId: 'ground-1',
            startsAt: kickedOff, // results only once a match has kicked off
            endsAt: kickedOff.add(const Duration(minutes: 45)),
            // Saved as 2-0 before the score followed its goals, which make 3-1.
            status: MatchStatus.completed,
            homeScore: 2,
            awayScore: 0,
            events: const [
              MatchEvent(teamId: 'team-karma-fc', playerName: 'Haaland', kind: MatchEventKind.ownGoal, minute: 1),
              MatchEvent(teamId: 'team-karma-fc', playerName: 'Rames', kind: MatchEventKind.goal, minute: 10),
              MatchEvent(teamId: 'team-druk-stars', playerName: 'Pema', kind: MatchEventKind.goal, minute: 20),
              MatchEvent(teamId: 'team-druk-stars', playerName: 'Kiran', kind: MatchEventKind.penaltyGoal, minute: 22),
            ],
          ),
        ],
      );
      await runCup(tester);
      await tapAndSettle(tester, AppStrings.fixturesAndResults);
      await tester.tap(find.text('Druk Stars').first);
      await tester.pumpAndSettle();
      await scrollAndTap(tester, find.text(AppStrings.editResult));

      // Opens at its goals' score; Druk Stars can't go below its three.
      expect(find.text('3'), findsOneWidget);
      expect(find.text('1'), findsOneWidget);
      expect(find.text(AppStrings.goalsListed(3)), findsOneWidget);
      expect(find.text(AppStrings.goalsListed(1)), findsOneWidget);
      IconButton minus(int side) => tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.remove_rounded).at(side));
      expect(minus(0).onPressed, isNull);
      expect(minus(1).onPressed, isNull);

      // Another Druk Stars goal puts its score up.
      await scrollToAndTap(tester, find.widgetWithText(ActionChip, AppStrings.eventKindLabel(MatchEventKind.goal)));
      await tester.enterText(find.widgetWithText(TextField, required(AppStrings.playerName)), 'Dorji');
      await tester.tap(find.widgetWithText(FilledButton, AppStrings.add));
      await tester.pumpAndSettle();
      await scrollTo(tester, find.text(AppStrings.goalsListed(4))); // back up to the score
      expect(find.text('4'), findsOneWidget);

      // Rames' goal off the list: Karma FC's score goes down with it.
      final rames = find.descendant(of: find.widgetWithText(ListTile, 'Rames'), matching: find.byTooltip(AppStrings.remove));
      await scrollToAndTap(tester, rames);
      await scrollTo(tester, find.text(AppStrings.goalsListed(4)));
      expect(find.text('0'), findsOneWidget);
      expect(find.text(AppStrings.goalsListed(1)), findsNothing);

      await scrollAndTap(tester, find.text(AppStrings.saveResult));
      final saved = fakes.tournaments.results.single.result;
      expect((saved.homeScore, saved.awayScore), (4, 0));
      expect([for (final e in saved.events) e.playerName], ['Haaland', 'Pema', 'Kiran', 'Dorji']);
    });

    group('winners and awards', () {
      final kickedOff = DateTime.now().subtract(const Duration(days: 1));
      final teams = [cupTeam('Druk Stars', groupId: 'A'), cupTeam('Karma FC', groupId: 'A')];
      final groups = {
        'cup': [const TournamentGroup(id: 'A', name: 'A')],
      };
      // Druk Stars beat Karma FC 2-1 in the group, Pema scoring both.
      final groupMatch = TournamentMatch(
        id: 'm1',
        tournamentId: 'cup',
        number: 1,
        stage: MatchStage.group,
        groupId: 'A',
        homeTeamId: 'team-druk-stars',
        awayTeamId: 'team-karma-fc',
        groundId: 'ground-1',
        startsAt: kickedOff,
        endsAt: kickedOff.add(const Duration(minutes: 45)),
        status: MatchStatus.completed,
        homeScore: 2,
        awayScore: 1,
        events: const [
          MatchEvent(teamId: 'team-druk-stars', playerName: 'Pema', kind: MatchEventKind.goal),
          MatchEvent(teamId: 'team-druk-stars', playerName: 'Pema', kind: MatchEventKind.goal),
          MatchEvent(teamId: 'team-karma-fc', playerName: 'Sonam', kind: MatchEventKind.goal),
        ],
      );
      // The final: Karma FC won it on penalties.
      final finalMatch = TournamentMatch(
        id: 'm2',
        tournamentId: 'cup',
        number: 2,
        stage: MatchStage.knockout,
        homeTeamId: 'team-druk-stars',
        awayTeamId: 'team-karma-fc',
        groundId: 'ground-1',
        startsAt: kickedOff.add(const Duration(hours: 2)),
        endsAt: kickedOff.add(const Duration(hours: 3)),
        status: MatchStatus.completed,
        homeScore: 1,
        awayScore: 1,
        extraTime: true,
        homePenalties: 3,
        awayPenalties: 4,
      );
      final finishButton = find.ancestor(of: find.text(AppStrings.finish), matching: find.bySubtype<ButtonStyleButton>());

      testWidgets('wait until every match has its result, and so does finishing', (tester) async {
        final day = BhutanTime.today().add(const Duration(days: 14));
        await openAsManager(
          tester,
          tournaments: [cup(groupCount: 1)],
          teams: teams,
          groups: groups,
          matches: [
            groupMatch,
            TournamentMatch(
              id: 'm2',
              tournamentId: 'cup',
              number: 2,
              stage: MatchStage.knockout,
              homeTeamId: 'team-druk-stars',
              awayTeamId: 'team-karma-fc',
              groundId: 'ground-1',
              startsAt: BhutanTime.at(day, 15),
              endsAt: BhutanTime.at(day, 16),
            ),
          ],
        );
        await runCup(tester);
        expect(find.text(AppStrings.awardsAfterLastMatch), findsOneWidget);
        await scrollTo(tester, find.text(AppStrings.finishAfterResults(1, 2)));
        expect(tester.widget<ButtonStyleButton>(finishButton).enabled, isFalse);

        // The played match shows who won and who lost.
        await scrollToAndTap(tester, find.text(AppStrings.fixturesAndResults));
        expect(find.text(AppStrings.sideResult(SideResult.won).toUpperCase()), findsOneWidget);
        expect(find.text(AppStrings.sideResult(SideResult.lost).toUpperCase()), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();

        await scrollToAndTap(tester, find.text(AppStrings.winnersAndAwards));
        expect(find.text(AppStrings.awardsLockedTitle), findsOneWidget);
        expect(find.text(AppStrings.playedOf(1, 2)), findsOneWidget);
        expect(find.text(AppStrings.saveAwards), findsNothing);
      });

      testWidgets('open filled in from the results; the manager changes any, then finishes', (tester) async {
        final fakes = await openAsManager(
          tester,
          tournaments: [cup(groupCount: 1)],
          teams: teams,
          groups: groups,
          matches: [groupMatch, finalMatch],
        );
        await runCup(tester);
        await scrollAndTap(tester, find.text(AppStrings.winnersAndAwards));

        // The final decides the champions and runners-up; the goals the top
        // scorer and the best player (the champions' top scorer); the goals
        // conceded the best goalkeeper (Druk Stars: 2 in 2 matches).
        await scrollTo(tester, find.text(AppStrings.fromResults(AppStrings.wonFinal('1–1, 4–3 on penalties'))));
        await scrollTo(tester, find.text(AppStrings.fromResults(AppStrings.lostFinal('1–1, 3–4 on penalties'))));
        await scrollTo(tester, find.text(AppStrings.fromResults(AppStrings.topScorerReason(2))));
        await scrollTo(tester, find.text(AppStrings.fromResults(AppStrings.bestPlayerReason(AwardKind.champion, 1))));
        await scrollTo(tester, find.text(AppStrings.fromResults(AppStrings.goalkeeperReason(2, 2, 0))));

        // Karma FC as runners-up too: one place per team.
        final runnersUp = find.widgetWithText(DropdownButtonFormField<String?>, AppStrings.awardLabel(AwardKind.runnerUp));
        await scrollToAndTap(tester, runnersUp);
        await tester.tap(find.text('Karma FC').last);
        await tester.pumpAndSettle();
        expect(find.text(AppStrings.alreadyChosenAs(AwardKind.champion)), findsOneWidget);
        await scrollAndTap(tester, find.text(AppStrings.saveAwards));
        expect(find.text(AppStrings.onePlacePerTeam), findsOneWidget);
        expect(fakes.tournaments.awards['cup'], isNull);

        // One tap takes it back to what the results say.
        await scrollToAndTap(tester, find.widgetWithText(TextButton, AppStrings.use));
        expect(find.text(AppStrings.alreadyChosenAs(AwardKind.champion)), findsNothing);
        await scrollAndTap(tester, find.text(AppStrings.saveAwards));
        final saved = {for (final a in fakes.tournaments.awards['cup']!) a.kind: a};
        expect(saved[AwardKind.champion]?.teamId, 'team-karma-fc');
        expect(saved[AwardKind.runnerUp]?.teamId, 'team-druk-stars');
        expect((saved[AwardKind.topScorer]?.playerName, saved[AwardKind.topScorer]?.note), ('Pema', '2 goals'));
        expect(saved[AwardKind.bestPlayer]?.playerName, 'Sonam');
        expect(saved[AwardKind.bestGoalkeeper]?.playerName, 'Druk Stars Keeper');

        // Every match played: the tournament can be finished.
        await tester.pageBack();
        await tester.pumpAndSettle();
        await scrollTo(tester, finishButton);
        expect(tester.widget<ButtonStyleButton>(finishButton).enabled, isTrue);
        await tester.tap(finishButton);
        await tester.pumpAndSettle();
        await tester.tap(find.text(AppStrings.finish).last); // in the dialog
        await tester.pumpAndSettle();
        expect(fakes.tournaments.statusChanges.single.status, TournamentStatus.completed);
      });

      testWidgets('choices declared before stay; the awards not declared yet fill in', (tester) async {
        final fakes = await openAsManager(
          tester,
          tournaments: [cup(groupCount: 1)],
          teams: teams,
          groups: groups,
          matches: [groupMatch, finalMatch],
        );
        // Declared before: Druk Stars as champions, whatever the final said.
        fakes.tournaments.awards['cup'] = [const TournamentAward(kind: AwardKind.champion, teamId: 'team-druk-stars')];
        await runCup(tester);
        await scrollAndTap(tester, find.text(AppStrings.winnersAndAwards));

        // The results' champions are a tap away; Druk Stars can't be runners-up too.
        await scrollTo(
          tester,
          find.text(AppStrings.suggestedChoice('Karma FC', AppStrings.wonFinal('1–1, 4–3 on penalties'))),
        );
        expect(find.text(AppStrings.alreadyChosenAs(AwardKind.champion)), findsNothing);
        await scrollAndTap(tester, find.text(AppStrings.saveAwards));
        final saved = {for (final a in fakes.tournaments.awards['cup']!) a.kind: a};
        expect(saved[AwardKind.champion]?.teamId, 'team-druk-stars');
        expect(saved[AwardKind.runnerUp], isNull);
        expect(saved[AwardKind.topScorer]?.playerName, 'Pema');
        expect(saved[AwardKind.bestGoalkeeper]?.playerName, 'Druk Stars Keeper');
      });

      testWidgets('without a third-place match, third goes to the better losing semi-finalist', (tester) async {
        TournamentMatch knockout(int number, int round, String home, String away, int homeGoals, int awayGoals) =>
            TournamentMatch(
              id: 'k$number',
              tournamentId: 'cup',
              number: number,
              stage: MatchStage.knockout,
              round: round,
              homeTeamId: 'team-${home.toLowerCase().replaceAll(' ', '-')}',
              awayTeamId: 'team-${away.toLowerCase().replaceAll(' ', '-')}',
              groundId: 'ground-1',
              startsAt: kickedOff.add(Duration(hours: number)),
              endsAt: kickedOff.add(Duration(hours: number, minutes: 45)),
              status: MatchStatus.completed,
              homeScore: homeGoals,
              awayScore: awayGoals,
            );
        final fakes = await openAsManager(
          tester,
          tournaments: [cup(format: TournamentFormat.knockout, maxTeams: 4)],
          teams: [for (final name in ['Alpha FC', 'Bravo FC', 'Charlie FC', 'Delta FC']) cupTeam(name)],
          matches: [
            knockout(1, 1, 'Alpha FC', 'Bravo FC', 2, 0), // Bravo FC out, 0-2
            knockout(2, 1, 'Charlie FC', 'Delta FC', 1, 0), // Delta FC out, 0-1: the better
            knockout(3, 2, 'Alpha FC', 'Charlie FC', 1, 0), // the final
          ],
        );
        await runCup(tester);
        await scrollAndTap(tester, find.text(AppStrings.winnersAndAwards));

        await scrollTo(tester, find.text(AppStrings.fromResults(AppStrings.thirdByRecord(0, -1, semiFinals: true))));
        await scrollAndTap(tester, find.text(AppStrings.saveAwards));
        final saved = {for (final a in fakes.tournaments.awards['cup']!) a.kind: a.teamId};
        expect(
          (saved[AwardKind.champion], saved[AwardKind.runnerUp], saved[AwardKind.thirdPlace]),
          ('team-alpha-fc', 'team-charlie-fc', 'team-delta-fc'),
        );
      });
    });

    testWidgets('exports: everything as an Excel workbook, and the report as a PDF', (tester) async {
      final fakes = await openAsManager(
        tester,
        tournaments: [cup()],
        teams: [cupTeam('Druk Stars'), cupTeam('Karma FC')],
      );
      await runCup(tester);
      await scrollAndTap(tester, find.text(AppStrings.export));
      await tester.runAsync(() async {
        await tester.tap(find.text(AppStrings.excelWorkbook));
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await tester.pumpAndSettle();
      final file = fakes.files.shared.single;
      expect(file.fileName, endsWith('.xlsx'));
      final zip = ZipDecoder().decodeBytes(file.bytes);
      expect(zip.files.map((f) => f.name), containsAll(['xl/workbook.xml', 'xl/worksheets/sheet1.xml']));
      final workbook = String.fromCharCodes(zip.findFile('xl/workbook.xml')!.content as List<int>);
      expect(workbook, contains('name="${AppStrings.fixtures}"'));
      expect(workbook, contains('name="${AppStrings.teams}"'));

      // The report, as a PDF, from the same sheet (it stays open for more).
      await tester.runAsync(() async {
        await tester.tap(find.text(AppStrings.tournamentReport));
        await Future<void>.delayed(const Duration(milliseconds: 500));
      });
      await tester.pumpAndSettle();
      final pdf = fakes.files.shared.last;
      expect(pdf.mimeType, 'application/pdf');
      expect(String.fromCharCodes(pdf.bytes.take(5)), '%PDF-');
    });
  });
}
