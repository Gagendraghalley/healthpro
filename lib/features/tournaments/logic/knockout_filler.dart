import '../../../core/constants/app_constants.dart';
import '../../../shared/models/tournament_match.dart';
import 'standings.dart';

/// What a knockout place's source says now.
sealed class PlaceAnswer {
  const PlaceAnswer();
}

/// The team is known.
class KnownTeam extends PlaceAnswer {
  final String teamId;
  const KnownTeam(this.teamId);
}

/// Not yet: the group or match it comes from isn't over.
class NotYet extends PlaceAnswer {
  const NotYet();
}

/// The group is over, but nothing separates the teams for this place: the
/// manager picks the team (e.g. after drawing lots).
class Undecided extends PlaceAnswer {
  const Undecided();
}

/// Fills knockout places as groups and matches finish: a group's places once
/// all its matches are played (by its table), a match's winner or loser
/// once it has its result. Places whose source isn't over any more (a
/// result taken back) are emptied again; places nothing decides are left
/// for the manager.
class KnockoutFiller {
  /// The knockout places of matches not yet played that should change.
  /// [groupTeams]: each group's team IDs, in the order to keep when nothing
  /// separates two teams.
  static List<MatchFill> fills(List<TournamentMatch> matches, Map<String, List<String>> groupTeams) {
    final fills = <MatchFill>[];
    for (final m in matches) {
      if (m.isCompleted || !m.isKnockout) continue;
      final home = _change(answer(MatchSource.parse(m.homeSource), matches, groupTeams), m.homeTeamId);
      final away = _change(answer(MatchSource.parse(m.awaySource), matches, groupTeams), m.awayTeamId);
      if (home == null && away == null) continue;
      fills.add(MatchFill(
        matchId: m.id,
        setHome: home != null,
        homeTeamId: home?.teamId,
        setAway: away != null,
        awayTeamId: away?.teamId,
      ));
    }
    return fills;
  }

  /// The new team for a place that has [current], or null to leave it.
  static ({String? teamId})? _change(PlaceAnswer? answer, String? current) => switch (answer) {
        KnownTeam(:final teamId) when teamId != current => (teamId: teamId),
        NotYet() when current != null => (teamId: null),
        _ => null,
      };

  /// What [source] says from [matches]; null when the place has no source
  /// (its team was there from the start).
  static PlaceAnswer? answer(
    MatchSource? source,
    List<TournamentMatch> matches,
    Map<String, List<String>> groupTeams,
  ) {
    switch (source) {
      case null:
        return null;
      case MatchOutcome(:final matchNumber, :final winner):
        final m = matches.where((x) => x.number == matchNumber).firstOrNull;
        final team = winner ? m?.winnerTeamId : m?.loserTeamId;
        return team == null ? const NotYet() : KnownTeam(team);
      case GroupPlace(:final groupId, :final place):
        final played = [for (final m in matches) if (m.groupId == groupId && m.stage == MatchStage.group) m];
        if (played.isEmpty || played.any((m) => !m.isCompleted)) return const NotYet();
        final table = Standings.table(groupTeams[groupId] ?? const [], played);
        if (place > table.length) return const Undecided();
        final row = table[place - 1];
        return row.tied ? const Undecided() : KnownTeam(row.teamId);
    }
  }
}
