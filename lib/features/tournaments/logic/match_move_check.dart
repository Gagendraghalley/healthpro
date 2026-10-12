import '../../../core/constants/app_constants.dart';
import '../../../core/utils/bhutan_time.dart';
import '../../../shared/models/tournament.dart';
import '../../../shared/models/tournament_extras.dart';
import '../../../shared/models/tournament_match.dart';

/// Something wrong with a match's new time or ground, found while the
/// manager moves it by hand. [blocking] ones can't be saved (the database
/// refuses them too); the rest are warnings the manager may go ahead with.
sealed class MoveProblem {
  const MoveProblem();
  bool get blocking;
}

/// Another match is on that ground at that time.
class GroundTaken extends MoveProblem {
  final int matchNumber;
  const GroundTaken(this.matchNumber);
  @override
  bool get blocking => true;
}

/// One of its teams plays another match at that time.
class TeamBusy extends MoveProblem {
  final String teamId;
  final int matchNumber;
  const TeamBusy(this.teamId, this.matchNumber);
  @override
  bool get blocking => true;
}

/// A booking or blocked time already has some of those hours on the ground.
class BookingClash extends MoveProblem {
  final DateTime start;
  final DateTime end;
  const BookingClash(this.start, this.end);
  @override
  bool get blocking => true;
}

/// Less than the break set between it and another match on the ground.
class ShortBreak extends MoveProblem {
  final int matchNumber;
  final int minutes; // the break it would have
  const ShortBreak(this.matchNumber, this.minutes);
  @override
  bool get blocking => false;
}

/// Less than the rest set between a team's matches.
class ShortRest extends MoveProblem {
  final String teamId;
  final int matchNumber;
  final int minutes; // the rest it would have
  const ShortRest(this.teamId, this.matchNumber, this.minutes);
  @override
  bool get blocking => false;
}

/// Outside the day's playing hours.
class OutsideHours extends MoveProblem {
  const OutsideHours();
  @override
  bool get blocking => false;
}

/// On a day that isn't one of the tournament's.
class OutsideDays extends MoveProblem {
  const OutsideDays();
  @override
  bool get blocking => false;
}

/// Before the match (or the group) one of its teams comes from is over.
class BeforeItsTeamsAreKnown extends MoveProblem {
  final int? matchNumber; // the winner or loser of this match
  final String? groupId; // or a place in this group
  const BeforeItsTeamsAreKnown({this.matchNumber, this.groupId});
  @override
  bool get blocking => false;
}

/// A later round's match would start before this one is over.
class LaterRoundFirst extends MoveProblem {
  final int matchNumber;
  const LaterRoundFirst(this.matchNumber);
  @override
  bool get blocking => false;
}

/// It has already started (a match not played yet).
class InThePast extends MoveProblem {
  const InThePast();
  @override
  bool get blocking => false;
}

/// Checks a match moved by hand ([moved]: its new ground, start and end)
/// against the tournament's other matches and the grounds' bookings
/// ([busy]), the way the planner keeps them apart. Matches are told apart
/// by number, as planned ones have no ID yet. Problems blocking first.
class MatchMoveCheck {
  static List<MoveProblem> check(
    Tournament t,
    TournamentMatch moved,
    Iterable<TournamentMatch> matches, {
    Iterable<BusySpan> busy = const [],
    DateTime? now,
  }) {
    final start = moved.startsAt, end = moved.endsAt;
    if (start == null || end == null) return const [];
    final problems = <MoveProblem>[];
    final teams = {moved.homeTeamId, moved.awayTeamId}..remove(null);

    for (final other in matches) {
      if (other.number == moved.number) continue;
      final s = other.startsAt, e = other.endsAt;
      if (s == null || e == null) continue;
      final overlaps = start.isBefore(e) && s.isBefore(end);
      // Minutes between the two, whichever comes first (0 when they overlap).
      final gap = overlaps ? 0 : (end.isAfter(s) ? start.difference(e) : s.difference(end)).inMinutes;
      if (moved.groundId != null && other.groundId == moved.groundId) {
        if (overlaps) {
          problems.add(GroundTaken(other.number));
        } else if (gap < t.breakMinutes) {
          problems.add(ShortBreak(other.number, gap));
        }
      }
      for (final team in teams) {
        if (!other.involves(team!)) continue;
        if (overlaps) {
          problems.add(TeamBusy(team, other.number));
        } else if (gap < t.restMinutes) {
          problems.add(ShortRest(team, other.number, gap));
        }
      }
      // A later round that takes its team from this match.
      if (_sources(other).any((s) => s is MatchOutcome && s.matchNumber == moved.number) && s.isBefore(end)) {
        problems.add(LaterRoundFirst(other.number));
      }
    }

    // Its time is blocked in whole hours, which bookings mustn't have.
    final from = _floorHour(start), to = _ceilHour(end);
    for (final b in busy) {
      if (b.groundId == moved.groundId && from.isBefore(b.end) && b.start.isBefore(to)) {
        problems.add(BookingClash(b.start, b.end));
      }
    }

    // The matches its teams come from (both teams can come from one group).
    final sourceMatches = <int>{}, sourceGroups = <String>{};
    for (final source in _sources(moved)) {
      switch (source) {
        case MatchOutcome(:final matchNumber):
          sourceMatches.add(matchNumber);
        case GroupPlace(:final groupId):
          sourceGroups.add(groupId);
      }
    }
    for (final number in sourceMatches) {
      final before = matches.where((m) => m.number == number).firstOrNull;
      if (before?.endsAt case final e? when e.isAfter(start)) {
        problems.add(BeforeItsTeamsAreKnown(matchNumber: number));
      }
    }
    for (final groupId in sourceGroups) {
      final unfinished = matches.any((m) =>
          m.groupId == groupId && m.stage == MatchStage.group && (m.endsAt?.isAfter(start) ?? false));
      if (unfinished) problems.add(BeforeItsTeamsAreKnown(groupId: groupId));
    }

    final day = BhutanTime.dayOf(start);
    if (!t.days.contains(day)) problems.add(const OutsideDays());
    final startMinute = start.difference(BhutanTime.at(day, 0)).inMinutes;
    final endMinute = end.difference(BhutanTime.at(day, 0)).inMinutes;
    if (startMinute < t.dayStartMinute || endMinute > t.dayEndMinute) problems.add(const OutsideHours());
    if (!moved.isCompleted && start.isBefore(now ?? DateTime.now())) problems.add(const InThePast());

    return [...problems.where((p) => p.blocking), ...problems.where((p) => !p.blocking)];
  }

  static Iterable<MatchSource> _sources(TournamentMatch m) => [
        if (MatchSource.parse(m.homeSource) case final s?) s,
        if (MatchSource.parse(m.awaySource) case final s?) s,
      ];

  // Bhutan's hours start when UTC's do (a whole number of hours ahead).
  static DateTime _floorHour(DateTime time) {
    final t = time.toUtc();
    return DateTime.utc(t.year, t.month, t.day, t.hour);
  }

  static DateTime _ceilHour(DateTime time) {
    final floor = _floorHour(time);
    return floor == time.toUtc() ? floor : floor.add(const Duration(hours: 1));
  }
}
