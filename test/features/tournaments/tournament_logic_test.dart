import 'dart:math';

import 'package:sports_services/core/constants/app_constants.dart';
import 'package:sports_services/core/utils/bhutan_time.dart';
import 'package:sports_services/features/tournaments/logic/discipline.dart';
import 'package:sports_services/features/tournaments/logic/draw.dart';
import 'package:sports_services/features/tournaments/logic/fixture_plan.dart';
import 'package:sports_services/features/tournaments/logic/knockout_filler.dart';
import 'package:sports_services/features/tournaments/logic/match_move_check.dart';
import 'package:sports_services/features/tournaments/logic/standings.dart';
import 'package:sports_services/features/tournaments/logic/tournament_stats.dart';
import 'package:sports_services/shared/models/tournament.dart';
import 'package:sports_services/shared/models/tournament_extras.dart';
import 'package:sports_services/shared/models/tournament_match.dart';
import 'package:flutter_test/flutter_test.dart';

// The tournament logic that runs on the manager's phone: tables, fixtures,
// knockouts, the draw, suspensions and stats, and the checks on a match
// moved by hand.

final day1 = DateTime.utc(2026, 11, 7); // a Saturday (Bhutan days)
final day2 = DateTime.utc(2026, 11, 8);

/// [hour]:[minute] Bhutan time on [day].
DateTime at(DateTime day, int hour, [int minute = 0]) =>
    BhutanTime.at(day, hour).add(Duration(minutes: minute));

Tournament cup({
  String format = TournamentFormat.groupsKnockout,
  int days = 2,
  List<String> pitches = const ['pitch-1', 'pitch-2'],
  int dayStart = 9 * 60,
  int dayEnd = 18 * 60,
  int halves = 20,
  int halfTime = 5,
  int breaks = 10,
  int rest = 60,
  int extraTime = 5,
  int advance = 2,
  bool thirdPlace = false,
  int leagueRounds = 1,
  int yellowLimit = 2,
  int redBan = 1,
}) =>
    Tournament(
      id: 'cup',
      venueId: 'venue-1',
      name: 'Thimphu Cup',
      format: format,
      startsOn: day1,
      endsOn: day1.add(Duration(days: days - 1)),
      dayStartMinute: dayStart,
      dayEndMinute: dayEnd,
      halfMinutes: halves,
      halfTimeMinutes: halfTime,
      breakMinutes: breaks,
      restMinutes: rest,
      extraTimeMinutes: extraTime,
      advancePerGroup: advance,
      thirdPlaceMatch: thirdPlace,
      leagueRounds: leagueRounds,
      yellowCardLimit: yellowLimit,
      redCardBan: redBan,
      pitches: [for (final p in pitches) TournamentPitch(groundId: p, groundName: p)],
    );

TournamentMatch played(String home, String away, int homeGoals, int awayGoals,
        {int number = 1, String? group, String stage = MatchStage.group, int? homePens, int? awayPens,
        DateTime? start, List<MatchEvent> events = const []}) =>
    TournamentMatch(
      id: 'm$number',
      number: number,
      stage: stage,
      groupId: group,
      homeTeamId: home,
      awayTeamId: away,
      status: MatchStatus.completed,
      homeScore: homeGoals,
      awayScore: awayGoals,
      homePenalties: homePens,
      awayPenalties: awayPens,
      startsAt: start,
      endsAt: start?.add(const Duration(minutes: 45)),
      events: events,
    );

final before = at(day1, 0).subtract(const Duration(days: 3)); // 'now' when planning

void main() {
  group('tables', () {
    test('points, then goal difference, then goals scored', () {
      final table = Standings.table(['a', 'b', 'c', 'd'], [
        played('a', 'b', 2, 0), // a 3
        played('c', 'd', 1, 1), // c 1, d 1
        played('a', 'c', 0, 1), // c 4
        played('b', 'd', 3, 0), // b 3
      ]);
      expect([for (final r in table) r.teamId], ['c', 'b', 'a', 'd']);
      // b and a: 3 points and +1 each; b scored more.
      expect(table[0].points, 4);
      expect(table[1].goalDifference, 1);
      expect(table[1].goalsFor, 3);
      expect(table.any((r) => r.tied), isFalse);
    });

    test('teams level on everything else are split by their match against each other', () {
      // a and b: 3 points, +0, 2 scored each; b beat a.
      final table = Standings.table(['a', 'b', 'c'], [
        played('a', 'b', 1, 2),
        played('a', 'c', 1, 0),
        played('b', 'c', 0, 1),
      ]);
      // a: W1 L1, 2-2; b: W1 L1, 2-2; c: W1 L1, 1-1.
      expect([for (final r in table) r.teamId], ['b', 'a', 'c']);
      expect(table.any((r) => r.tied), isFalse);
    });

    test('still level after head to head: tied, in the order given', () {
      final table = Standings.table(['a', 'b', 'c'], [
        played('a', 'b', 1, 1),
        played('a', 'c', 2, 0),
        played('b', 'c', 2, 0),
      ]);
      expect([for (final r in table) r.teamId], ['a', 'b', 'c']);
      expect([for (final r in table) r.tied], [true, true, false]);
    });

    test("matches not played yet, and other groups' matches, don't count", () {
      final table = Standings.table(['a', 'b'], [
        played('a', 'b', 1, 0),
        const TournamentMatch(number: 2, stage: MatchStage.group, homeTeamId: 'b', awayTeamId: 'a'),
        played('a', 'x', 5, 0),
      ]);
      expect(table.first.played, 1);
      expect(table.first.goalsFor, 1);
    });
  });

  group('planning', () {
    test('round robin: everyone meets everyone once, nobody twice a round', () {
      for (final n in [2, 3, 4, 5, 6, 7, 8]) {
        final teams = [for (var i = 0; i < n; i++) 't$i'];
        final rounds = FixturePlan.roundRobin(teams);
        expect(rounds.length, n.isEven ? n - 1 : n);
        final pairs = <String>{};
        for (final round in rounds) {
          final inRound = <String>{};
          for (final (home, away) in round) {
            expect(inRound.add(home) && inRound.add(away), isTrue);
            expect(pairs.add(([home, away]..sort()).join()), isTrue);
          }
        }
        expect(pairs.length, n * (n - 1) ~/ 2);
      }
    });

    test('seed order keeps the top seeds apart', () {
      expect(FixturePlan.seedOrder(4), [1, 4, 2, 3]);
      expect(FixturePlan.seedOrder(8), [1, 8, 4, 5, 2, 7, 3, 6]);
    });

    test('groups and knockouts: group places cross over, winners meet in the final', () {
      final t = cup(thirdPlace: true);
      final groups = [
        const TournamentGroup(id: 'A', name: 'A', teamIds: ['a1', 'a2', 'a3', 'a4']),
        const TournamentGroup(id: 'B', name: 'B', teamIds: ['b1', 'b2', 'b3', 'b4']),
      ];
      final plan = FixturePlan.build(t, groups: groups);
      final groupMatches = plan.where((m) => m.stage == MatchStage.group).toList();
      expect(groupMatches.length, 12);
      final knockouts = plan.where((m) => m.isKnockout).toList();
      // Semi-finals A1 v B2 and B1 v A2, the third-place match, the final.
      expect(knockouts.length, 4);
      final semis = knockouts.where((m) => m.stage == MatchStage.knockout && m.round == 1).toList();
      expect({for (final s in semis) '${s.homeSource} v ${s.awaySource}'},
          {'group:A:1 v group:B:2', 'group:B:1 v group:A:2'});
      final third = knockouts.singleWhere((m) => m.stage == MatchStage.thirdPlace);
      final finalMatch = knockouts.last;
      expect(finalMatch.stage, MatchStage.knockout);
      expect(finalMatch.number, plan.length);
      expect(third.number, plan.length - 1);
      expect({third.homeSource, third.awaySource}, {for (final s in semis) 'loser:${s.number}'});
      expect({finalMatch.homeSource, finalMatch.awaySource}, {for (final s in semis) 'winner:${s.number}'});
    });

    test('straight knockouts: top seeds get the byes', () {
      final plan = FixturePlan.build(cup(format: TournamentFormat.knockout), teams: ['s1', 's2', 's3', 's4', 's5', 's6']);
      // 6 teams: seeds 1 and 2 skip the first round; 3 v 6, 4 v 5; then two semis and a final.
      final first = plan.where((m) => m.round == 1).toList();
      expect({for (final m in first) {m.homeTeamId, m.awayTeamId}}, {{'s4', 's5'}, {'s3', 's6'}});
      final semis = plan.where((m) => m.round == 2).toList();
      expect(semis.length, 2);
      expect({for (final m in semis) m.homeTeamId}, {'s1', 's2'});
      expect(plan.where((m) => m.round == 3).length, 1);
    });

    test('league home and away: everyone meets twice, home once each', () {
      final plan =
          FixturePlan.build(cup(format: TournamentFormat.league, leagueRounds: 2), teams: ['a', 'b', 'c', 'd']);
      expect(plan.length, 12);
      expect(plan.every((m) => m.stage == MatchStage.league), isTrue);
      final homes = {for (final m in plan) '${m.homeTeamId}-${m.awayTeamId}'};
      expect(homes.length, 12);
    });
  });

  group('scheduling', () {
    List<TournamentMatch> groupsPlan(Tournament t) => FixturePlan.build(t, groups: [
          const TournamentGroup(id: 'A', name: 'A', teamIds: ['a1', 'a2', 'a3', 'a4']),
          const TournamentGroup(id: 'B', name: 'B', teamIds: ['b1', 'b2', 'b3', 'b4']),
        ]);

    void expectFair(Tournament t, List<TournamentMatch> matches, {List<BusySpan> busy = const []}) {
      final rest = Duration(minutes: t.restMinutes);
      final gap = Duration(minutes: t.breakMinutes);
      for (final a in matches) {
        expect(a.startsAt, isNotNull);
        final local = BhutanTime.of(a.startsAt!);
        expect(local.hour * 60 + local.minute, greaterThanOrEqualTo(t.dayStartMinute));
        final localEnd = BhutanTime.of(a.endsAt!);
        expect(localEnd.hour * 60 + localEnd.minute, lessThanOrEqualTo(t.dayEndMinute));
        expect(a.endsAt!.difference(a.startsAt!), t.lengthOf(a.stage));
        for (final b in matches) {
          if (identical(a, b)) continue;
          if (a.groundId == b.groundId) {
            // A break between matches on a ground.
            expect(a.endsAt!.add(gap).isAfter(b.startsAt!) && b.endsAt!.add(gap).isAfter(a.startsAt!), isFalse,
                reason: 'matches ${a.number} and ${b.number} share ${a.groundId}');
          }
          for (final team in [a.homeTeamId, a.awayTeamId]) {
            if (team == null || !b.involves(team)) continue;
            expect(a.endsAt!.add(rest).isAfter(b.startsAt!) && b.endsAt!.add(rest).isAfter(a.startsAt!), isFalse,
                reason: '$team rests between ${a.number} and ${b.number}');
          }
        }
        for (final s in busy.where((s) => s.groundId == a.groundId)) {
          expect(a.startsAt!.isBefore(s.end) && s.start.isBefore(a.endsAt!), isFalse);
        }
      }
    }

    test('every match gets a ground and a time, with breaks and rest', () {
      final t = cup(thirdPlace: true);
      final result = FixtureScheduler.schedule(t, groupsPlan(t), now: before);
      expect(result.complete, isTrue);
      expect(result.matches.length, 16);
      expectFair(t, result.matches);
      // The first matches start when the day does, on both grounds.
      final first = result.matches.take(2).toList();
      expect(first.map((m) => m.startsAt), everyElement(at(day1, 9)));
      expect({for (final m in first) m.groundId}, {'pitch-1', 'pitch-2'});
      // Numbered by kick-off.
      for (var i = 1; i < result.matches.length; i++) {
        expect(result.matches[i].number, i + 1);
        expect(TournamentMatch.byTime(result.matches[i - 1], result.matches[i]), lessThan(0));
      }
    });

    test('knockouts wait for the groups (and matches) they come from, plus the rest', () {
      final t = cup(thirdPlace: true);
      final matches = FixtureScheduler.schedule(t, groupsPlan(t), now: before).matches;
      DateTime lastOf(String group) => matches
          .where((m) => m.groupId == group)
          .map((m) => m.endsAt!)
          .reduce((a, b) => a.isAfter(b) ? a : b);
      for (final m in matches.where((m) => m.isKnockout)) {
        for (final source in [MatchSource.parse(m.homeSource), MatchSource.parse(m.awaySource)]) {
          final ready = switch (source) {
            GroupPlace(:final groupId) => lastOf(groupId),
            MatchOutcome(:final matchNumber) => matches.singleWhere((x) => x.number == matchNumber).endsAt!,
            null => null,
          };
          expect(m.startsAt!.isBefore(ready!.add(const Duration(minutes: 60))), isFalse,
              reason: 'match ${m.number} waits for ${source!.encode()}');
        }
      }
      // Knockout matches have room for extra time.
      final finalMatch = matches.singleWhere((m) => m.stage == MatchStage.knockout && m.round == 2);
      expect(finalMatch.endsAt!.difference(finalMatch.startsAt!), const Duration(minutes: 55));
      // The final is the last match, with sources renumbered.
      expect(finalMatch.number, matches.length);
      final semis = matches.where((m) => m.stage == MatchStage.knockout && m.round == 1).map((m) => m.number);
      expect({finalMatch.homeSource, finalMatch.awaySource}, {for (final n in semis) 'winner:$n'});
    });

    test("grounds' bookings are kept clear, in whole hours", () {
      final t = cup(days: 3, pitches: ['pitch-1']);
      final busy = [
        (groundId: 'pitch-1', start: at(day1, 10), end: at(day1, 12)),
      ];
      final result = FixtureScheduler.schedule(t, groupsPlan(t), busy: busy, now: before);
      expect(result.complete, isTrue);
      expectFair(t, result.matches, busy: busy);
      // 9:00-9:45 fits before the booking; the next waits until 12, as 9:55 would run into 10 o'clock's hour.
      final firstDay = result.matches.where((m) => BhutanTime.dayOf(m.startsAt!) == day1).toList();
      expect(firstDay[0].startsAt, at(day1, 9));
      expect(firstDay[1].startsAt, at(day1, 12));
    });

    test("what doesn't fit is counted, and left without a time", () {
      final t = cup(days: 1, pitches: ['pitch-1'], dayEnd: 12 * 60);
      final result = FixtureScheduler.schedule(t, groupsPlan(t), now: before);
      expect(result.complete, isFalse);
      expect(result.unscheduled, greaterThan(0));
      expect(result.matches.where((m) => m.startsAt == null).length, result.unscheduled);
      // Unscheduled matches come last.
      expect(result.matches.last.startsAt, isNull);
    });

    test('nothing is put before now', () {
      final t = cup();
      final now = at(day1, 13, 2);
      final result = FixtureScheduler.schedule(t, groupsPlan(t), now: now);
      expect(result.matches.every((m) => m.startsAt == null || !m.startsAt!.isBefore(at(day1, 13, 5))), isTrue);
    });
  });

  group('knockout places', () {
    final groupTeams = {'A': ['a1', 'a2', 'a3'], 'B': ['b1', 'b2', 'b3']};
    List<TournamentMatch> groupResults({bool finished = true}) => [
          played('a1', 'a2', 2, 0, number: 1, group: 'A'),
          played('a1', 'a3', 1, 0, number: 2, group: 'A'),
          finished
              ? played('a2', 'a3', 3, 0, number: 3, group: 'A')
              : const TournamentMatch(
                  id: 'm3', number: 3, stage: MatchStage.group, groupId: 'A', homeTeamId: 'a2', awayTeamId: 'a3'),
          played('b1', 'b2', 1, 1, number: 4, group: 'B'),
          played('b1', 'b3', 0, 0, number: 5, group: 'B'),
          played('b2', 'b3', 0, 0, number: 6, group: 'B'),
        ];
    const semi = TournamentMatch(
        id: 'semi', number: 7, stage: MatchStage.knockout, homeSource: 'group:A:1', awaySource: 'group:B:2');
    const finalMatch = TournamentMatch(
        id: 'final', number: 8, stage: MatchStage.knockout, round: 2, homeSource: 'winner:7', awaySource: 'loser:7');

    test('a finished group fills its places; an unfinished one waits', () {
      final fills = KnockoutFiller.fills([...groupResults(), semi], groupTeams);
      final fill = fills.single;
      expect(fill.matchId, 'semi');
      expect(fill.setHome, isTrue);
      expect(fill.homeTeamId, 'a1');
      // Group B is level all round: the manager decides its second place.
      expect(fill.setAway, isFalse);

      expect(KnockoutFiller.fills([...groupResults(finished: false), semi], groupTeams), isEmpty);
    });

    test("winners go on; a place whose match isn't over any more is emptied", () {
      final decided = played('a1', 'b2', 1, 1, number: 7, stage: MatchStage.knockout, homePens: 3, awayPens: 4);
      final fills = KnockoutFiller.fills([decided, finalMatch], groupTeams);
      expect(fills.single.homeTeamId, 'b2');
      expect(fills.single.awayTeamId, 'a1');

      final filled = finalMatch.copyWith(homeTeamId: 'b2', awayTeamId: 'a1');
      final undone = KnockoutFiller.fills([semi, filled], groupTeams).single;
      expect((undone.setHome, undone.homeTeamId, undone.setAway, undone.awayTeamId), (true, null, true, null));
    });
  });

  group('the draw', () {
    test('seeds lead their groups; groups differ by one team at most', () {
      final teams = [
        for (var i = 1; i <= 10; i++) (id: 't$i', seed: i <= 3 ? i : null),
      ];
      final groups = TournamentDraw.groups(teams, 3, random: Random(7));
      expect(groups.map((g) => g.first), ['t1', 't2', 't3']);
      expect(groups.expand((g) => g).toSet().length, 10);
      final sizes = groups.map((g) => g.length);
      expect(sizes.reduce(max) - sizes.reduce(min), lessThanOrEqualTo(1));
    });

    test('knockout order: seeds first, by seed', () {
      final order = TournamentDraw.knockoutOrder([
        (id: 'x', seed: null),
        (id: 'second', seed: 2),
        (id: 'y', seed: null),
        (id: 'first', seed: 1),
      ], random: Random(1));
      expect(order.take(2), ['first', 'second']);
      expect(order.toSet(), {'x', 'y', 'first', 'second'});
      expect(TournamentDraw.groupName(0), 'A');
      expect(TournamentDraw.groupName(3), 'D');
    });
  });

  group('suspensions and stats', () {
    MatchEvent card(String team, String name, String kind) =>
        MatchEvent(teamId: team, playerId: name, playerName: name, kind: kind);
    MatchEvent goal(String team, String name, {String kind = MatchEventKind.goal}) =>
        MatchEvent(teamId: team, playerId: name, playerName: name, kind: kind);
    TournamentMatch next(int number, String home, String away, int hour) => TournamentMatch(
        id: 'm$number', number: number, stage: MatchStage.group, homeTeamId: home, awayTeamId: away,
        startsAt: at(day2, hour), endsAt: at(day2, hour).add(const Duration(minutes: 45)));

    test('a red card misses the next matches; yellows add up', () {
      final t = cup(yellowLimit: 2, redBan: 2);
      final matches = [
        played('a', 'b', 1, 0, number: 1, start: at(day1, 9), events: [
          card('a', 'Karma', MatchEventKind.red),
          card('b', 'Pema', MatchEventKind.yellow),
          card('b', 'Sonam', MatchEventKind.yellow),
          card('b', 'Sonam', MatchEventKind.secondYellow),
        ]),
        played('b', 'c', 0, 0, number: 2, start: at(day1, 11), events: [card('b', 'Pema', MatchEventKind.yellow)]),
        next(3, 'a', 'c', 9),
        next(4, 'b', 'a', 11),
        next(5, 'a', 'd', 14),
        next(6, 'b', 'd', 16),
      ];
      final bans = Discipline.suspensions(t, matches);
      String who(Suspension s) => '${s.playerName}@${s.matchNumber}';
      expect(bans.map(who).toSet(), {
        'Karma@3', 'Karma@4', // red: two matches
        'Sonam@2', // second yellow: one match, and those yellows don't add up
        'Pema@4', // her second yellow card, over two matches
      });
      expect(bans.where((s) => s.playerName == 'Pema').single.forRed, isFalse);
    });

    test('top scorers leave out own goals; fair play counts reds as three', () {
      final matches = [
        played('a', 'b', 3, 1, number: 1, events: [
          goal('a', 'Karma'),
          goal('a', 'Karma', kind: MatchEventKind.penaltyGoal),
          goal('b', 'Pema', kind: MatchEventKind.ownGoal),
          goal('b', 'Sonam'),
          card('a', 'Karma', MatchEventKind.red),
          card('b', 'Pema', MatchEventKind.yellow),
        ]),
        played('a', 'c', 1, 0, number: 2, events: [goal('a', 'Dorji')]),
      ];
      final scorers = TournamentStats.topScorers(matches);
      expect([for (final s in scorers) (s.playerName, s.goals)], [('Karma', 2), ('Dorji', 1), ('Sonam', 1)]);
      expect(TournamentStats.leadingScorers(matches).single.playerName, 'Karma');
      final fair = TournamentStats.fairPlay(matches, ['a', 'b', 'c']);
      expect([for (final f in fair) (f.teamId, f.points)], [('c', 0), ('b', 1), ('a', 3)]);
      expect(TournamentStats.totalGoals(matches), 5);
    });
  });
  group('moving a match by hand', () {
    // 45 minutes (two halves of 20, five at half-time); breaks 10, rest 60.
    TournamentMatch m(int number, String? home, String? away, String ground, DateTime start,
            {String stage = MatchStage.group, String? group, String? homeSource, String? awaySource}) =>
        TournamentMatch(
          number: number,
          stage: stage,
          groupId: group,
          homeTeamId: home,
          awayTeamId: away,
          homeSource: homeSource,
          awaySource: awaySource,
          groundId: ground,
          startsAt: start,
          endsAt: start.add(const Duration(minutes: 45)),
        );

    final t = cup();
    final groupA = [
      m(1, 'a1', 'a2', 'pitch-1', at(day1, 9), group: 'A'),
      m(2, 'a3', 'a4', 'pitch-2', at(day1, 9), group: 'A'),
    ];
    List<MoveProblem> check(TournamentMatch moved,
            {List<TournamentMatch>? others, List<BusySpan> busy = const [], DateTime? now}) =>
        MatchMoveCheck.check(t, moved, [...(others ?? groupA), moved], busy: busy, now: now ?? before);

    test('a free ground and rested teams: nothing to say; no time at all, nothing either', () {
      final moved = m(3, 'a1', 'a3', 'pitch-1', at(day1, 11), group: 'A');
      expect(check(moved), isEmpty);
      expect(check(moved.copyWith(clearTime: true)), isEmpty);
    });

    test('the ground taken, or a team playing another match then, blocks it', () {
      // 9:30 on pitch-2: match 2 is on it until 9:45, and a1 plays match 1.
      final found = check(m(3, 'a1', 'b1', 'pitch-2', at(day1, 9, 30)));
      expect(found.whereType<GroundTaken>().single.matchNumber, 2);
      expect(found.whereType<TeamBusy>().single,
          isA<TeamBusy>().having((p) => p.teamId, 'team', 'a1').having((p) => p.matchNumber, 'match', 1));
      expect(found.every((p) => p.blocking), isTrue);
    });

    test('too short a break on the ground, or rest for a team, is a warning', () {
      // 9:50 on pitch-1: five minutes after match 1, which a1 played.
      final found = check(m(3, 'a1', 'b1', 'pitch-1', at(day1, 9, 50)));
      expect(found.any((p) => p.blocking), isFalse);
      expect(found.whereType<ShortBreak>().single,
          isA<ShortBreak>().having((p) => p.matchNumber, 'match', 1).having((p) => p.minutes, 'minutes', 5));
      expect(found.whereType<ShortRest>().single,
          isA<ShortRest>().having((p) => p.teamId, 'team', 'a1').having((p) => p.minutes, 'minutes', 5));
    });

    test("a booking blocks the ground's whole hours the match needs", () {
      final busy = [(groundId: 'pitch-1', start: at(day1, 11), end: at(day1, 12))];
      // 10:20 to 11:05 needs 10:00 to 12:00.
      expect(check(m(3, 'b1', 'b2', 'pitch-1', at(day1, 10, 20)), busy: busy).single, isA<BookingClash>());
      // 10:15 to 11:00 needs 10:00 to 11:00; another ground, none of it.
      expect(check(m(3, 'b1', 'b2', 'pitch-1', at(day1, 10, 15)), busy: busy), isEmpty);
      expect(check(m(3, 'b1', 'b2', 'pitch-2', at(day1, 11)), busy: busy), isEmpty);
    });

    test("outside the tournament's hours or days, or already started, is a warning", () {
      expect(check(m(3, 'b1', 'b2', 'pitch-1', at(day1, 17, 30))).single, isA<OutsideHours>()); // ends 18:15
      expect(check(m(3, 'b1', 'b2', 'pitch-1', at(day2.add(const Duration(days: 1)), 10))).single, isA<OutsideDays>());
      expect(check(m(3, 'b1', 'b2', 'pitch-1', at(day1, 11)), now: at(day1, 12)).single, isA<InThePast>());
    });

    test('a knockout before its teams are known, or after the round it feeds, is a warning', () {
      final semi = m(3, null, null, 'pitch-1', at(day1, 14),
          stage: MatchStage.knockout, homeSource: 'group:A:1', awaySource: 'group:A:2');
      final last = m(4, null, null, 'pitch-1', at(day2, 10),
          stage: MatchStage.knockout, homeSource: 'winner:3', awaySource: 'group:A:3');
      final all = [...groupA, semi, last];

      // The semi at 9:30, while group A is still playing.
      expect(check(semi.copyWith(groundId: 'pitch-3', startsAt: at(day1, 9, 30), endsAt: at(day1, 10, 15)), others: all).single,
          isA<BeforeItsTeamsAreKnown>().having((p) => p.groupId, 'group', 'A'));
      // The final during the semi it takes the winner of.
      expect(check(last.copyWith(groundId: 'pitch-2', startsAt: at(day1, 14, 30), endsAt: at(day1, 15, 15)), others: all).single,
          isA<BeforeItsTeamsAreKnown>().having((p) => p.matchNumber, 'match', 3));
      // The semi after the final has started.
      expect(check(semi.copyWith(groundId: 'pitch-2', startsAt: at(day2, 10, 30), endsAt: at(day2, 11, 15)), others: all).single,
          isA<LaterRoundFirst>().having((p) => p.matchNumber, 'match', 4));
    });
  });
}
