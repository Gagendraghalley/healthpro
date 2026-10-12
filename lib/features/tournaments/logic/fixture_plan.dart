import '../../../core/constants/app_constants.dart';
import '../../../shared/models/tournament.dart';
import '../../../shared/models/tournament_extras.dart';
import '../../../shared/models/tournament_match.dart';

/// The matches a tournament needs, before they have times
/// ([FixtureScheduler] gives them those):
///   groups and knockouts: everyone in a group plays everyone else in it,
///                         then the best [Tournament.advancePerGroup] of each
///                         group play knockouts
///   league:               everyone plays everyone, once or home and away
///   knockouts:            from the first round, in the order of the draw
/// Matches are numbered in the order they're made; knockout places say
/// where their teams come from (group places, or earlier matches' winners).
class FixturePlan {
  /// [groups] with their teams (seeded first) for groups and knockouts;
  /// [teams] for a league (any order) or knockouts (in the order of the
  /// draw: seed 1 first).
  static List<TournamentMatch> build(
    Tournament t, {
    List<TournamentGroup> groups = const [],
    List<String> teams = const [],
  }) {
    final matches = <TournamentMatch>[];
    switch (t.format) {
      case TournamentFormat.groupsKnockout:
        final schedules = [for (final g in groups) roundRobin(g.teamIds)];
        final rounds = schedules.fold(0, (most, s) => s.length > most ? s.length : most);
        // Round by round, each group in turn, so every group plays early on.
        for (var r = 0; r < rounds; r++) {
          for (final (i, g) in groups.indexed) {
            if (r >= schedules[i].length) continue;
            for (final (home, away) in schedules[i][r]) {
              matches.add(TournamentMatch(
                  number: matches.length + 1,
                  stage: MatchStage.group,
                  round: r + 1,
                  groupId: g.id,
                  homeTeamId: home,
                  awayTeamId: away));
            }
          }
        }
        final qualifiers = <BracketSide>[
          for (var place = 1; place <= t.advancePerGroup; place++)
            for (final g in groups)
              if (place <= g.teamIds.length) BracketSide.source(GroupPlace(g.id!, place)),
        ];
        if (qualifiers.length >= 2) _bracket(qualifiers, matches, thirdPlace: t.thirdPlaceMatch);
      case TournamentFormat.league:
        final first = roundRobin(teams);
        final legs = [
          first,
          if (t.leagueRounds == 2) [for (final round in first) [for (final (home, away) in round) (away, home)]],
        ];
        var round = 0;
        for (final leg in legs) {
          for (final pairs in leg) {
            round++;
            for (final (home, away) in pairs) {
              matches.add(TournamentMatch(
                  number: matches.length + 1, stage: MatchStage.league, round: round, homeTeamId: home, awayTeamId: away));
            }
          }
        }
      case TournamentFormat.knockout:
        if (teams.length >= 2) {
          _bracket([for (final id in teams) BracketSide.team(id)], matches, thirdPlace: t.thirdPlaceMatch);
        }
    }
    return matches;
  }

  /// Everyone plays everyone once (the circle method): one list of pairs a
  /// round, home team first. With an odd number, one team rests each round.
  static List<List<(String, String)>> roundRobin(List<String> teams) {
    if (teams.length < 2) return const [];
    final list = <String?>[...teams, if (teams.length.isOdd) null];
    final n = list.length;
    final rounds = <List<(String, String)>>[];
    for (var r = 0; r < n - 1; r++) {
      final pairs = <(String, String)>[];
      for (var i = 0; i < n ~/ 2; i++) {
        final a = list[i], b = list[n - 1 - i];
        if (a == null || b == null) continue;
        // The fixed team alternates home and away; the rest by round.
        final swap = i == 0 ? r.isOdd : (r + i).isOdd;
        pairs.add(swap ? (b, a) : (a, b));
      }
      rounds.add(pairs);
      list.insert(1, list.removeLast()); // turn the circle, keeping the first team in place
    }
    return rounds;
  }

  /// Bracket positions of seeds 1 to [size] (a power of two), so the top
  /// seeds meet as late as possible: 1 v 8, 4 v 5, 2 v 7, 3 v 6 for 8.
  static List<int> seedOrder(int size) {
    var order = [1];
    while (order.length < size) {
      final next = order.length * 2;
      order = [for (final s in order) ...[s, next + 1 - s]];
    }
    return order;
  }

  /// Knockouts for [seeds] (best first), added to [matches]. Top seeds get
  /// byes when the number isn't a power of two; first-round pairs from the
  /// same group are split where they can be.
  static void _bracket(List<BracketSide> seeds, List<TournamentMatch> matches, {required bool thirdPlace}) {
    var size = 2;
    while (size < seeds.length) {
      size *= 2;
    }
    final slots = <BracketSide?>[
      for (final s in seedOrder(size)) s <= seeds.length ? seeds[s - 1] : null,
    ];
    _splitSameGroupPairs(slots);

    var current = slots;
    var round = 1;
    var semiFinals = <int>[];
    while (current.length > 1) {
      final next = <BracketSide?>[];
      final made = <int>[];
      for (var i = 0; i < current.length; i += 2) {
        final a = current[i], b = current[i + 1];
        if (a == null || b == null) {
          next.add(a ?? b); // a bye: on to the next round without playing
          continue;
        }
        final number = matches.length + 1;
        matches.add(TournamentMatch(
          number: number,
          stage: MatchStage.knockout,
          round: round,
          homeTeamId: a.teamId,
          awayTeamId: b.teamId,
          homeSource: a.source?.encode(),
          awaySource: b.source?.encode(),
        ));
        made.add(number);
        next.add(BracketSide.source(MatchOutcome(number, winner: true)));
      }
      if (next.length == 2 && made.length == 2) semiFinals = made;
      current = next;
      if (made.isNotEmpty) round++;
    }
    if (thirdPlace && semiFinals.length == 2) {
      // Played in the final's round, before it.
      final finalRound = matches.last.round;
      matches.insert(
        matches.length - 1,
        TournamentMatch(
          number: 0, // numbered below
          stage: MatchStage.thirdPlace,
          round: finalRound,
          homeSource: MatchOutcome(semiFinals[0], winner: false).encode(),
          awaySource: MatchOutcome(semiFinals[1], winner: false).encode(),
        ),
      );
      final last = matches.length;
      matches[last - 2] = matches[last - 2].copyWith(number: last - 1);
      final finalMatch = matches[last - 1];
      matches[last - 1] = finalMatch.copyWith(number: last);
      // The final's places point at the semi-finals, which kept their numbers.
    }
  }

  /// Two places from the same group shouldn't meet in the first round:
  /// swaps the lower place with another pair's where that fixes it.
  static void _splitSameGroupPairs(List<BracketSide?> slots) {
    String? groupOf(BracketSide? side) => switch (side?.source) { GroupPlace(:final groupId) => groupId, _ => null };
    bool clash(int pair) {
      final a = groupOf(slots[pair * 2]), b = groupOf(slots[pair * 2 + 1]);
      return a != null && a == b;
    }

    final pairs = slots.length ~/ 2;
    for (var p = 0; p < pairs; p++) {
      if (!clash(p)) continue;
      for (var q = 0; q < pairs; q++) {
        if (q == p || slots[q * 2 + 1] == null) continue;
        final mine = slots[p * 2 + 1], theirs = slots[q * 2 + 1];
        slots[p * 2 + 1] = theirs;
        slots[q * 2 + 1] = mine;
        if (!clash(p) && !clash(q)) break;
        slots[p * 2 + 1] = mine; // no better: put them back
        slots[q * 2 + 1] = theirs;
      }
    }
  }
}

/// One side of a bracket: a team, or where its team will come from.
class BracketSide {
  final String? teamId;
  final MatchSource? source;

  const BracketSide.team(String this.teamId) : source = null;
  const BracketSide.source(MatchSource this.source) : teamId = null;
}

/// Fixtures with times: those that fitted, and how many didn't.
class ScheduleResult {
  final List<TournamentMatch> matches; // numbered by kick-off
  final int unscheduled;

  const ScheduleResult(this.matches, this.unscheduled);

  bool get complete => unscheduled == 0;
}

/// Gives planned matches their ground and kick-off: each at the earliest
/// time it can be played, on the tournament's days between its daily start
/// and end, with [Tournament.breakMinutes] between matches on a ground and
/// [Tournament.restMinutes] between a team's matches. A knockout match
/// waits until the matches its teams come from are over (a group place:
/// the whole group), plus the rest. Grounds' bookings and blocked time
/// ([busy]) are kept clear, in whole hours, as tournament_busy_times gives
/// them and save_fixtures blocks the time. Then matches are numbered by
/// kick-off, and knockout places point at the new numbers.
class FixtureScheduler {
  static const _step = Duration(minutes: 5); // kick-offs are on the 5 minutes

  static ScheduleResult schedule(
    Tournament t,
    List<TournamentMatch> planned, {
    List<BusySpan> busy = const [],
    DateTime? now,
  }) {
    final notBefore = _roundUp(now ?? DateTime.now());
    final pitches = [for (final p in t.pitches) p.groundId];
    final busyOn = {
      for (final g in pitches)
        g: [for (final b in busy) if (b.groundId == g) (b.start, b.end)],
    };
    final ownOn = {for (final g in pitches) g: <(DateTime, DateTime)>[]};
    final teamFree = <String, DateTime>{};
    final rest = Duration(minutes: t.restMinutes);
    final gap = Duration(minutes: t.breakMinutes);

    // Group and league matches first, then each knockout round, the
    // third-place match before the final.
    int rank(TournamentMatch m) => MatchStage.isKnockout(m.stage) ? 1 : 0;
    final order = [...planned]..sort((a, b) {
        if (rank(a) != rank(b)) return rank(a) - rank(b);
        if (a.round != b.round) return a.round - b.round;
        final third = (a.stage == MatchStage.thirdPlace ? 0 : 1) - (b.stage == MatchStage.thirdPlace ? 0 : 1);
        return third != 0 ? third : a.number - b.number;
      });

    final byNumber = <int, TournamentMatch>{};
    final unschedulable = <int>{};
    for (final m in order) {
      final length = t.lengthOf(m.stage);
      // Waits for the matches its teams come from.
      var earliest = notBefore;
      var blocked = false;
      for (final source in [MatchSource.parse(m.homeSource), MatchSource.parse(m.awaySource)]) {
        final before = switch (source) {
          MatchOutcome(:final matchNumber) => [byNumber[matchNumber]],
          GroupPlace(:final groupId) => [
              for (final other in byNumber.values)
                if (other.groupId == groupId && other.stage == MatchStage.group) other,
              if (planned.any((p) => p.groupId == groupId && unschedulable.contains(p.number))) null,
            ],
          null => const <TournamentMatch?>[],
        };
        for (final dependency in before) {
          final end = dependency?.endsAt;
          if (end == null) {
            blocked = true;
          } else if (end.add(rest).isAfter(earliest)) {
            earliest = end.add(rest);
          }
        }
      }
      for (final team in [m.homeTeamId, m.awayTeamId]) {
        final free = teamFree[team];
        if (free != null && free.isAfter(earliest)) earliest = free;
      }
      final slot = blocked ? null : _earliestSlot(t, pitches, earliest, length, gap, ownOn, busyOn);
      if (slot == null) {
        unschedulable.add(m.number);
        byNumber[m.number] = m.copyWith(clearTime: true);
        continue;
      }
      final (ground, start) = slot;
      final end = start.add(length);
      ownOn[ground]!.add((start, end));
      for (final team in [m.homeTeamId, m.awayTeamId]) {
        if (team != null) teamFree[team] = end.add(rest);
      }
      byNumber[m.number] = m.copyWith(groundId: ground, startsAt: start, endsAt: end);
    }

    // Numbered by kick-off; knockout places follow their matches' new numbers.
    final timed = byNumber.values.toList()..sort(TournamentMatch.byTime);
    final renumber = {for (final (i, m) in timed.indexed) m.number: i + 1};
    String? moved(String? source) => switch (MatchSource.parse(source)) {
          MatchOutcome(:final matchNumber, :final winner) =>
            MatchOutcome(renumber[matchNumber]!, winner: winner).encode(),
          _ => source,
        };
    final result = [
      for (final m in timed)
        m.copyWith(number: renumber[m.number], homeSource: moved(m.homeSource), awaySource: moved(m.awaySource)),
    ];
    return ScheduleResult(result, unschedulable.length);
  }

  /// The earliest (ground, kick-off) from [earliest] on, or null if none of
  /// the days has room.
  static (String, DateTime)? _earliestSlot(
    Tournament t,
    List<String> pitches,
    DateTime earliest,
    Duration length,
    Duration gap,
    Map<String, List<(DateTime, DateTime)>> ownOn,
    Map<String, List<(DateTime, DateTime)>> busyOn,
  ) {
    for (final day in t.days) {
      final midnight = DateTime.utc(day.year, day.month, day.day).subtract(const Duration(hours: 6));
      final open = midnight.add(Duration(minutes: t.dayStartMinute));
      final close = midnight.add(Duration(minutes: t.dayEndMinute));
      if (!close.isAfter(earliest)) continue;
      (String, DateTime)? best;
      for (final ground in pitches) {
        final own = ownOn[ground]!;
        final taken = busyOn[ground]!;
        // The earliest start is the day's start, [earliest], or just after
        // something already on the ground.
        final candidates = {
          open,
          earliest,
          for (final (_, end) in own) end.add(gap),
          for (final (_, end) in taken) end,
        };
        for (final c in candidates) {
          final start = _roundUp(c.isBefore(open) ? open : c);
          if (start.isBefore(earliest) || start.isBefore(open)) continue;
          final end = start.add(length);
          if (end.isAfter(close)) continue;
          final clashesOwn = own.any((m) => start.isBefore(m.$2.add(gap)) && m.$1.isBefore(end.add(gap)));
          // Blocked in whole hours, so the hours it touches must be free.
          final from = _floorHour(start), to = _ceilHour(end);
          final clashesBusy = taken.any((b) => from.isBefore(b.$2) && b.$1.isBefore(to));
          if (clashesOwn || clashesBusy) continue;
          if (best == null || start.isBefore(best.$2)) best = (ground, start);
        }
      }
      if (best != null) return best;
    }
    return null;
  }

  static DateTime _roundUp(DateTime time) {
    final t = time.toUtc();
    final base = DateTime.utc(t.year, t.month, t.day, t.hour);
    final minutes = t.difference(base).inMicroseconds / Duration.microsecondsPerMinute;
    final steps = (minutes / _step.inMinutes).ceil();
    return base.add(_step * steps);
  }

  // Bhutan is a whole number of hours ahead of UTC, so its hours start
  // when UTC's do.
  static DateTime _floorHour(DateTime time) {
    final t = time.toUtc();
    return DateTime.utc(t.year, t.month, t.day, t.hour);
  }

  static DateTime _ceilHour(DateTime time) {
    final floor = _floorHour(time);
    return floor == time.toUtc() ? floor : floor.add(const Duration(hours: 1));
  }
}
