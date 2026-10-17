import 'package:sports_services/core/constants/app_constants.dart';
import 'package:sports_services/core/strings/app_strings.dart';
import 'package:sports_services/core/utils/bhutan_time.dart';
import 'package:sports_services/shared/models/ground_booking.dart';
import 'package:sports_services/shared/models/opponent_post.dart';
import 'package:sports_services/shared/models/regular_booking.dart';
import 'package:sports_services/shared/widgets/primary_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fakes.dart';

// Opponents (supabase/updates.sql, section 19): a team has the ground but no
// one to play. A team that booked in the app posts its game itself, other
// teams ask to play under Find a match, and it chooses one: the two teams
// then get each other's number. The manager posts the others' games, and
// can choose too. On a phone-sized screen, as the Android and iPhone apps
// show it.

/// Scrolls the screen (or open sheet) until [finder] shows, then taps it,
/// with the keyboard down as someone done typing would have it.
Future<void> tapShown(WidgetTester tester, Finder finder) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// The text field labelled [label], which must be filled in (a * after it).
Finder requiredField(String label) => find.widgetWithText(TextFormField, '$label *');

/// The text field labelled [label], which may be left empty.
Finder optionalField(String label) => find.widgetWithText(TextFormField, label);

/// [text] in the dialog on top, rather than on the page under it.
Finder inDialog(String text) => find.descendant(of: find.byType(AlertDialog), matching: find.text(text));

void main() {
  final changli = venue(manager: me);
  final tashisChangli = venue(); // run by 'tashi', for players
  final court = ground();

  /// Karma FC's booking tomorrow 6-8 pm, confirmed, made in the app by 'karma'.
  GroundBooking karmasGame({String bookedBy = 'karma', String? team = 'Karma FC'}) => groundBooking(
        id: 'booking-karma',
        venue: bookedBy == me ? tashisChangli : changli,
        ground: court,
        start: tomorrowAt(18),
        hours: 2,
        bookedBy: bookedBy,
        contactName: 'Karma Wangdi',
        contactPhone: '+97517222222',
        status: BookingStatus.confirmed,
        team: team,
      );

  Future<Fakes> openManagerHome(WidgetTester tester, {List<OpponentPost> posts = const [], List<GroundBooking>? bookings}) =>
      pumpApp(
        tester,
        role: UserRole.groundManager,
        loggedIn: true,
        hasPassword: true,
        venues: [changli],
        grounds: [court],
        bookings: bookings ?? [karmasGame()],
        opponentPosts: posts,
      );

  Future<Fakes> openPlayerHome(WidgetTester tester, {List<OpponentPost> posts = const [], List<GroundBooking> bookings = const []}) =>
      pumpApp(
        tester,
        role: UserRole.player,
        loggedIn: true,
        hasPassword: true,
        venues: [tashisChangli],
        grounds: [court],
        bookings: bookings,
        opponentPosts: posts,
      );

  Future<void> openOpponents(WidgetTester tester) => scrollAndTap(tester, find.text(AppStrings.opponents));

  group('ground managers', () {
    testWidgets('a team has the ground but no one to play: the manager posts its game from the booking', (tester) async {
      final fakes = await openManagerHome(tester);
      expect(find.text(AppStrings.opponentsCardHint), findsOneWidget); // on the ground's home

      await scrollAndTap(tester, find.text(AppStrings.bookings));
      await tapAndSettle(tester, AppStrings.upcoming);
      await tapAndSettle(tester, 'Karma Wangdi · Karma FC');
      await tapShown(tester, find.text(AppStrings.findOpponent));

      // The booking's game and team to start with; a note for other teams.
      expect(find.text(AppStrings.findOpponentHint), findsOneWidget);
      expect(find.text('Karma FC'), findsWidgets);
      await tester.enterText(optionalField(AppStrings.noteForTeams), 'Friendly, 5-a-side.');
      await tapShown(tester, find.text(AppStrings.postIt));

      final post = fakes.opponents.posts.single;
      expect((post.status, post.bookingId, post.teamName, post.note),
          (OpponentStatus.open, 'booking-karma', 'Karma FC', 'Friendly, 5-a-side.'));
      expect((post.startsAt, post.endsAt), (tomorrowAt(18), tomorrowAt(20)));
      expect(post.contactPhone, '+97517222222'); // from the booking: who to call
      expect(find.text(AppStrings.opponentPosted), findsOneWidget);
      // The booking says so, and now offers the search instead.
      expect(find.text(AppStrings.seeSearch), findsOneWidget);
    });

    testWidgets('teams ask to play: the manager chooses one, and the other is turned down', (tester) async {
      final game = karmasGame();
      final fakes = await openManagerHome(tester, bookings: [game], posts: [
        opponentPost(booking: game, replies: [
          opponentReply('reply-dragons', 'Dragons', note: 'We have our own bibs.'),
          opponentReply('reply-tigers', 'Tigers'),
        ]),
      ]);
      // Teams are waiting for an answer: on the ground's home.
      expect(find.text(AppStrings.opponentsSummary(asking: 0, answering: 1)), findsOneWidget);
      await openOpponents(tester);

      expect(find.text(AppStrings.lookingForOpponent), findsOneWidget);
      expect(find.text(AppStrings.teamsWantToPlay(2)), findsOneWidget);
      await tapAndSettle(tester, 'Karma FC');
      expect(find.text(AppStrings.teamsWantToPlayTitle(2)), findsOneWidget);
      expect(find.text('We have our own bibs.'), findsOneWidget);
      expect(find.text('Pema · +97577123456'), findsNWidgets(2)); // who to call, for each team

      await tapShown(tester, find.text(AppStrings.choose).first); // Dragons, who asked first
      expect(find.text(AppStrings.chooseOpponentTitle('Dragons')), findsOneWidget);
      await tester.tap(inDialog(AppStrings.choose));
      await tester.pumpAndSettle();

      final post = fakes.opponents.byId('post-1');
      expect((post.status, post.opponentTeam, post.opponentPhone), (OpponentStatus.matched, 'Dragons', '+97577123456'));
      expect([for (final r in post.replies) r.status], [OpponentReplyStatus.accepted, OpponentReplyStatus.declined]);
      expect(find.text(AppStrings.opponentChosen('Dragons')), findsOneWidget);
      expect(find.text(AppStrings.matchedGames), findsNWidgets(2)); // its heading, and the game's status
      expect(find.text(AppStrings.teamVersus('Karma FC', 'Dragons')), findsOneWidget);
    });

    testWidgets('a team asked in the app: the manager posts it with a note', (tester) async {
      final game = karmasGame();
      final fakes = await openManagerHome(tester, bookings: [game], posts: [
        opponentPost(booking: game, status: OpponentStatus.requested, requestedBy: 'karma', note: 'Any level.'),
      ]);
      expect(find.text(AppStrings.opponentsSummary(asking: 1, answering: 0)), findsOneWidget);
      await openOpponents(tester);

      expect(find.text(AppStrings.teamsAsking), findsOneWidget);
      await tapAndSettle(tester, 'Karma FC');
      expect(find.text(AppStrings.askedInApp), findsWidgets); // on the page, and its sheet
      await tapShown(tester, find.text(AppStrings.postIt));

      // The team's own words to start with, changed before posting.
      expect(find.text('Any level.'), findsOneWidget);
      await tester.enterText(optionalField(AppStrings.noteForTeams), 'Any level. 7-a-side.');
      await tapShown(tester, find.widgetWithText(PrimaryButton, AppStrings.postIt));

      final post = fakes.opponents.byId('post-1');
      expect((post.status, post.note), (OpponentStatus.open, 'Any level. 7-a-side.'));
      expect(find.text(AppStrings.opponentPosted), findsOneWidget);
      expect(find.text(AppStrings.lookingForOpponent), findsOneWidget);
    });

    testWidgets('a team that called is put in by hand; when it can\'t play, the search opens again', (tester) async {
      final game = karmasGame();
      final fakes = await openManagerHome(tester, bookings: [game], posts: [opponentPost(booking: game)]);
      await openOpponents(tester);
      await tapAndSettle(tester, 'Karma FC');
      await tapShown(tester, find.text(AppStrings.setOpponentByHand));

      // The team's name is needed; a phone number, if given, must be one.
      await tapShown(tester, find.text(AppStrings.saveOpponent));
      expect(find.text(AppStrings.enterOpponentTeam), findsOneWidget);
      await tester.enterText(requiredField(AppStrings.opponentTeam), 'Thimphu Tigers');
      await tester.enterText(find.widgetWithText(TextFormField, AppStrings.callerPhone), '1234');
      await tapShown(tester, find.text(AppStrings.saveOpponent));
      expect(find.text(AppStrings.invalidMobile), findsOneWidget);
      await tester.enterText(find.widgetWithText(TextFormField, AppStrings.callerPhone), '77112233');
      await tapShown(tester, find.text(AppStrings.saveOpponent));

      var post = fakes.opponents.byId('post-1');
      expect((post.status, post.opponentTeam, post.opponentPhone), (OpponentStatus.matched, 'Thimphu Tigers', '+97577112233'));
      expect(find.text(AppStrings.opponentSaved('Thimphu Tigers')), findsOneWidget);

      await tapAndSettle(tester, AppStrings.teamVersus('Karma FC', 'Thimphu Tigers'));
      await tapShown(tester, find.text(AppStrings.lookAgain));
      expect(find.text(AppStrings.lookAgainMessage('Thimphu Tigers')), findsOneWidget);
      await tester.tap(inDialog(AppStrings.lookAgainConfirm));
      await tester.pumpAndSettle();

      post = fakes.opponents.byId('post-1');
      expect((post.status, post.opponentTeam), (OpponentStatus.open, null));
      expect(find.text(AppStrings.lookingAgain), findsOneWidget);
    });

    testWidgets('a regular booking\'s day, from the Opponents page', (tester) async {
      final tomorrow = BhutanTime.weekdayOf(BhutanTime.today().add(const Duration(days: 1)));
      final fakes = await pumpApp(
        tester,
        role: UserRole.groundManager,
        loggedIn: true,
        hasPassword: true,
        venues: [changli],
        grounds: [court],
        regularBookings: [
          RegularBooking(
              id: 'regular-1', groundId: court.id, weekday: tomorrow, startHour: 18, endHour: 20, name: 'Sonam',
              teamName: 'Wangchuck FC'),
        ],
      );
      await openOpponents(tester);
      expect(find.text(AppStrings.noOpponentPosts(upcoming: true)), findsOneWidget);

      await tapAndSettle(tester, AppStrings.findOpponent);
      // Nothing chosen yet: the game is needed.
      await tapShown(tester, find.text(AppStrings.postIt));
      expect(find.text(AppStrings.chooseAGame), findsOneWidget);

      await tapShown(tester, find.text('Wangchuck FC · ${AppStrings.regularBooking}'));
      await tapShown(tester, find.text(AppStrings.postIt));
      final post = fakes.opponents.posts.single;
      expect((post.bookingId, post.teamName, post.startsAt, post.endsAt),
          (null, 'Wangchuck FC', tomorrowAt(18), tomorrowAt(20)));
      expect(find.text('Wangchuck FC'), findsOneWidget); // under Looking for an opponent
    });

    testWidgets('a team asking to play is a notification that opens the Opponents page', (tester) async {
      final game = karmasGame();
      await pumpApp(
        tester,
        role: UserRole.groundManager,
        loggedIn: true,
        hasPassword: true,
        venues: [changli],
        grounds: [court],
        bookings: [game],
        opponentPosts: [opponentPost(booking: game, replies: [opponentReply('reply-dragons', 'Dragons')])],
        notifications: [
          notice(NotificationTypes.opponentReply, data: {
            'venue_id': 'venue-1',
            'post_id': 'post-1',
            'team_name': 'Karma FC',
            'reply_team': 'Dragons',
            'ground_name': 'Court A',
            'starts_at': tomorrowAt(18).toIso8601String(),
            'hours': 2,
          }),
        ],
      );
      await tester.tap(find.byTooltip(AppStrings.notifications));
      await tester.pumpAndSettle();
      expect(find.textContaining('Tap to choose a team.'), findsOneWidget);

      await tapAndSettle(tester, 'Dragons wants to play Karma FC');
      expect(find.text(AppStrings.opponentsInfo), findsOneWidget);
      expect(find.text(AppStrings.teamsWantToPlay(1)), findsOneWidget);
    });
  });

  group('players', () {
    testWidgets('a player finds a team that needs an opponent and asks to play', (tester) async {
      final fakes = await openPlayerHome(tester, posts: [opponentPost(note: 'Friendly, 5-a-side.')]);
      expect(find.text(AppStrings.findMatchShort(1)), findsOneWidget); // above the grounds, in view
      await scrollAndTap(tester, find.text(AppStrings.findMatch));

      expect(find.text(AppStrings.needsAnOpponent('Karma FC')), findsOneWidget);
      expect(find.text('Friendly, 5-a-side.'), findsOneWidget);
      expect(find.text(AppStrings.teamsAsked(0)), findsOneWidget);
      await tapAndSettle(tester, AppStrings.willPlay);

      // Their team and a number for the manager are needed.
      await tapShown(tester, find.text(AppStrings.askToPlay));
      expect(find.text(AppStrings.enterGameTeam), findsOneWidget);
      expect(find.text(AppStrings.enterMobile), findsOneWidget);
      await tester.enterText(requiredField(AppStrings.ourTeam), 'Dragons');
      await tester.enterText(requiredField(AppStrings.yourMobile), '17123456');
      await tapShown(tester, find.text(AppStrings.askToPlay));

      final reply = fakes.opponents.byId('post-1').replies.single;
      expect((reply.teamName, reply.phone, reply.status), ('Dragons', '+97517123456', OpponentReplyStatus.pending));
      expect(find.text(AppStrings.askedToPlay), findsOneWidget);
      expect(find.text(AppStrings.askedToPlayLabel(OpponentReplyStatus.pending)), findsOneWidget);

      // Their requests: waiting, and taken back.
      await tapAndSettle(tester, AppStrings.yourRequests);
      expect(find.text(AppStrings.teamVersus('Dragons', 'Karma FC')), findsOneWidget);
      expect(
          find.text(AppStrings.myReplyStatusLabel(OpponentReplyStatus.pending, postStatus: OpponentStatus.open, over: false)),
          findsOneWidget);
      await tapAndSettle(tester, AppStrings.takeBack);
      await tester.tap(inDialog(AppStrings.takeBack));
      await tester.pumpAndSettle();
      expect(fakes.opponents.byId('post-1').replies.single.status, OpponentReplyStatus.withdrawn);
      expect(find.text(AppStrings.takenBack), findsOneWidget);
    });

    testWidgets('a match taken meanwhile says so', (tester) async {
      final fakes = await openPlayerHome(tester, posts: [opponentPost()]);
      await scrollAndTap(tester, find.text(AppStrings.findMatch));
      await tapAndSettle(tester, AppStrings.willPlay);

      // Another team is chosen while they fill it in.
      fakes.opponents.posts[0] = fakes.opponents.byId('post-1').copyWith(status: OpponentStatus.matched, opponentTeam: 'Tigers');
      await tester.enterText(requiredField(AppStrings.ourTeam), 'Dragons');
      await tester.enterText(requiredField(AppStrings.yourMobile), '17123456');
      await tapShown(tester, find.text(AppStrings.askToPlay));
      expect(find.text(AppStrings.matchTaken), findsOneWidget);
    });

    testWidgets('a team with no one to play posts its game itself: open at once, then it stops looking',
        (tester) async {
      final game = karmasGame(bookedBy: me, team: null);
      final fakes = await openPlayerHome(tester, bookings: [game]);
      await scrollAndTap(tester, find.text(AppStrings.myBookings));
      await tapAndSettle(tester, 'Changli Futsal');
      await tapShown(tester, find.text(AppStrings.findUsOpponent));

      expect(find.text(AppStrings.findUsOpponentHint), findsOneWidget);
      await tapShown(tester, find.text(AppStrings.postMyGame));
      expect(find.text(AppStrings.enterGameTeam), findsOneWidget); // the booking has no team name
      await tester.enterText(requiredField(AppStrings.ourTeam), 'Changzam FC');
      await tester.enterText(optionalField(AppStrings.noteForTeams), 'We are 7 players.');
      await tapShown(tester, find.text(AppStrings.postMyGame));

      final post = fakes.opponents.posts.single;
      expect((post.status, post.bookingId, post.teamName, post.note, post.requestedBy),
          (OpponentStatus.open, game.id, 'Changzam FC', 'We are 7 players.', me));
      expect(find.text(AppStrings.gamePosted), findsOneWidget);
      // The booking says where it stands, on its card and in its details.
      expect(find.text(AppStrings.needsOpponent), findsOneWidget);
      expect(find.text('${AppStrings.opponentLabel}: ${AppStrings.myOpponentLabel(post)}'), findsOneWidget);
      expect(find.text(AppStrings.teamsWantToPlay(0)), findsOneWidget); // no one has asked yet
      expect(find.text(AppStrings.findUsOpponent), findsNothing);

      await tapShown(tester, find.text(AppStrings.stopLooking));
      await tester.tap(inDialog(AppStrings.stopLooking));
      await tester.pumpAndSettle();
      expect(fakes.opponents.byId(post.id).status, OpponentStatus.closed);
      expect(find.text(AppStrings.searchStoppedByTeam), findsOneWidget);
    });

    testWidgets('teams ask to play their game: they choose one, and both teams get each other\'s number',
        (tester) async {
      final game = karmasGame(bookedBy: me);
      final fakes = await openPlayerHome(tester, bookings: [game], posts: [
        opponentPost(booking: game, requestedBy: me, replies: [
          opponentReply('reply-dragons', 'Dragons', note: 'We have our own bibs.'),
          opponentReply('reply-tigers', 'Tigers'),
        ]),
      ]);
      await scrollAndTap(tester, find.text(AppStrings.myBookings));
      await tapAndSettle(tester, 'Changli Futsal');
      await tapShown(tester, find.text(AppStrings.seeWhoWantsToPlay(2)));

      // Who asked, and what they said; no numbers before choosing.
      expect(find.text(AppStrings.teamsWantToPlayTitle(2)), findsOneWidget);
      expect(find.text('We have our own bibs.'), findsOneWidget);
      expect(find.textContaining('+97577123456'), findsNothing);

      await tapShown(tester, find.text(AppStrings.choose).first); // Dragons, who asked first
      expect(find.text(AppStrings.chooseTheirTeamMessage('Dragons')), findsOneWidget);
      await tester.tap(inDialog(AppStrings.choose));
      await tester.pumpAndSettle();

      final post = fakes.opponents.byId('post-1');
      expect((post.status, post.opponentTeam), (OpponentStatus.matched, 'Dragons'));
      expect([for (final r in post.replies) r.status], [OpponentReplyStatus.accepted, OpponentReplyStatus.declined]);
      expect(find.text(AppStrings.youPlayTeam('Dragons')), findsOneWidget);
      // Now they talk to Dragons directly.
      expect(find.text(AppStrings.talkTo(AppStrings.teamAndContact('Dragons', 'Pema'))), findsOneWidget);
      expect(find.text(AppStrings.whatsapp), findsWidgets);
    });

    testWidgets("their opponent can't play after all: they open their game again", (tester) async {
      final game = karmasGame(bookedBy: me);
      final fakes = await openPlayerHome(tester, bookings: [game], posts: [
        opponentPost(booking: game, requestedBy: me, status: OpponentStatus.matched, opponentTeam: 'Dragons', replies: [
          opponentReply('reply-dragons', 'Dragons').withStatus(OpponentReplyStatus.accepted),
        ]),
      ]);
      await scrollAndTap(tester, find.text(AppStrings.myBookings));
      await tapAndSettle(tester, 'Changli Futsal');
      await tapShown(tester, find.text(AppStrings.lookAgain));
      expect(find.text(AppStrings.lookAgainMessage('Dragons')), findsOneWidget);
      await tester.tap(inDialog(AppStrings.lookAgainConfirm));
      await tester.pumpAndSettle();

      expect(fakes.opponents.byId('post-1').status, OpponentStatus.open);
      expect(find.text(AppStrings.lookingAgain), findsOneWidget);
    });

    testWidgets('a team asking to play their game is a notification that opens My bookings', (tester) async {
      final game = karmasGame(bookedBy: me);
      await pumpApp(
        tester,
        role: UserRole.player,
        loggedIn: true,
        hasPassword: true,
        venues: [tashisChangli],
        grounds: [court],
        bookings: [game],
        opponentPosts: [opponentPost(booking: game, requestedBy: me, replies: [opponentReply('reply-dragons', 'Dragons')])],
        notifications: [
          notice(NotificationTypes.opponentReply, data: {
            'venue_id': 'venue-1',
            'post_id': 'post-1',
            'team_name': 'Karma FC',
            'reply_team': 'Dragons',
            'to_team': true,
            'ground_name': 'Court A',
            'starts_at': tomorrowAt(18).toIso8601String(),
            'hours': 2,
          }),
        ],
      );
      await tester.tap(find.byTooltip(AppStrings.notifications));
      await tester.pumpAndSettle();
      await tapAndSettle(tester, 'Dragons wants to play Karma FC');
      expect(find.text(AppStrings.myBookings), findsWidgets); // its page, with the game on it
      expect(find.text('Changli Futsal'), findsWidgets);
    });

    testWidgets('their own game shows as theirs, with no way to ask to play it', (tester) async {
      final game = karmasGame(bookedBy: me);
      await openPlayerHome(tester, bookings: [game], posts: [opponentPost(booking: game)]);
      await scrollAndTap(tester, find.text(AppStrings.findMatch));
      expect(find.text(AppStrings.yourGame), findsOneWidget);
      expect(find.text(AppStrings.willPlay), findsNothing);
    });

    testWidgets('being chosen is a notification that opens their requests', (tester) async {
      final game = karmasGame();
      final fakes = await pumpApp(
        tester,
        role: UserRole.player,
        loggedIn: true,
        hasPassword: true,
        venues: [tashisChangli],
        grounds: [court],
        bookings: [game],
        opponentPosts: [
          opponentPost(booking: game, status: OpponentStatus.matched, opponentTeam: 'Dragons', replies: [
            opponentReply('reply-mine', 'Dragons').withStatus(OpponentReplyStatus.accepted),
          ]),
        ],
        notifications: [
          notice(NotificationTypes.opponentAnswer, data: {
            'venue_id': 'venue-1',
            'post_id': 'post-1',
            'team_name': 'Karma FC',
            'status': OpponentReplyStatus.accepted,
            'ground_name': 'Court A',
            'starts_at': tomorrowAt(18).toIso8601String(),
            'hours': 2,
          }),
        ],
      );
      fakes.opponents.replyUsers['reply-mine'] = me;
      await tester.tap(find.byTooltip(AppStrings.notifications));
      await tester.pumpAndSettle();
      await tapAndSettle(tester, 'You play Karma FC!');

      expect(find.text(AppStrings.teamVersus('Dragons', 'Karma FC')), findsOneWidget);
      expect(
          find.text(AppStrings.myReplyStatusLabel(OpponentReplyStatus.accepted, postStatus: OpponentStatus.matched, over: false)),
          findsOneWidget);
      // Chosen: they talk to the team that booked.
      expect(find.text(AppStrings.talkTo(AppStrings.teamAndContact('Karma FC', 'Karma Wangdi'))), findsOneWidget);
    });
  });

  group('visitors who have not logged in', () {
    testWidgets('see the teams that need an opponent, and log in to ask to play', (tester) async {
      await pumpApp(tester, venues: [tashisChangli], grounds: [court], opponentPosts: [opponentPost()]);
      await scrollAndTap(tester, find.text(AppStrings.browseGrounds));
      await scrollAndTap(tester, find.text(AppStrings.findMatch));
      expect(find.text(AppStrings.needsAnOpponent('Karma FC')), findsOneWidget);
      expect(find.text(AppStrings.yourRequests), findsNothing); // nothing of theirs yet

      await tapAndSettle(tester, AppStrings.willPlay);
      expect(find.text(AppStrings.logInToPlayNote), findsOneWidget);
      await tapAndSettle(tester, AppStrings.createAccountToPlay);
      expect(find.text(AppStrings.willPlay), findsNothing); // on to signing up
    });
  });

  group('wording', () {
    test('each notification says who and what', () {
      final when = {'starts_at': tomorrowAt(18).toIso8601String(), 'hours': 2, 'ground_name': 'Court A'};
      expect(AppStrings.notificationTitle(NotificationTypes.opponentRequested, {'team_name': 'Karma FC'}),
          'Karma FC asks for an opponent');
      expect(AppStrings.notificationTitle(NotificationTypes.opponentRequested, {'team_name': 'Karma FC', 'posted': true}),
          'Karma FC is looking for an opponent');
      expect(AppStrings.notificationBody(NotificationTypes.opponentRequested, {...when, 'posted': true}),
          'Court A · ${AppStrings.bookingTime(tomorrowAt(18), tomorrowAt(20))}'); // nothing for the manager to do
      expect(AppStrings.notificationTitle(NotificationTypes.opponentStatus, {'status': OpponentStatus.matched, 'opponent_team': 'Dragons'}),
          'You play Dragons!');
      expect(
          AppStrings.notificationTitle(NotificationTypes.opponentStatus,
              {'status': OpponentStatus.closed, 'was': OpponentStatus.requested, 'venue_name': 'Changli Futsal'}),
          "Changli Futsal can't find you an opponent");
      expect(AppStrings.notificationTitle(NotificationTypes.opponentAnswer, {'status': OpponentReplyStatus.declined, 'team_name': 'Karma FC'}),
          'Karma FC has an opponent');
      expect(
          AppStrings.notificationTitle(NotificationTypes.opponentWithdrawn,
              {'by': 'opponent', 'reply_team': 'Dragons', 'team_name': 'Karma FC'}),
          "Dragons can't play Karma FC");
      expect(AppStrings.notificationBody(NotificationTypes.opponentReply, {...when, 'note': 'Own bibs.'}),
          'Court A · ${AppStrings.bookingTime(tomorrowAt(18), tomorrowAt(20))} · Own bibs. · Tap to choose a team.');
    });
  });
}
