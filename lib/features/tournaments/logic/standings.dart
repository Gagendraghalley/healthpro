import '../../../shared/models/tournament_match.dart';

/// One team's line in a table.
class StandingRow {
  final String teamId;
  final int played;
  final int won;
  final int drawn;
  final int lost;
  final int goalsFor;
  final int goalsAgainst;

  /// Nothing separates it from the team above or below (not even their
  /// matches against each other): the manager decides, e.g. by drawing lots.
  final bool tied;

  const StandingRow({
    required this.teamId,
    this.played = 0,
    this.won = 0,
    this.drawn = 0,
    this.lost = 0,
    this.goalsFor = 0,
    this.goalsAgainst = 0,
    this.tied = false,
  });

  int get points => won * Standings.pointsForWin + drawn * Standings.pointsForDraw;
  int get goalDifference => goalsFor - goalsAgainst;

  StandingRow _with({bool? tied}) => StandingRow(
        teamId: teamId,
        played: played,
        won: won,
        drawn: drawn,
        lost: lost,
        goalsFor: goalsFor,
        goalsAgainst: goalsAgainst,
        tied: tied ?? this.tied,
      );
}

/// Group and league tables. Teams are ranked by points (3 a win, 1 a
/// draw), then goal difference, then goals scored; teams still level are
/// ranked by their matches against each other (points, goal difference,
/// goals scored). Only played matches count; a knockout's penalty shootout
/// never does.
class Standings {
  static const pointsForWin = 3;
  static const pointsForDraw = 1;

  /// The table of [teamIds] from [matches] (only those between two of
  /// them count), best first. Teams nothing separates keep the order of
  /// [teamIds] and are marked [StandingRow.tied].
  static List<StandingRow> table(List<String> teamIds, Iterable<TournamentMatch> matches) {
    final played = [
      for (final m in matches)
        if (m.isCompleted && teamIds.contains(m.homeTeamId) && teamIds.contains(m.awayTeamId)) m,
    ];
    final rows = _rows(teamIds, played);
    final order = {for (final (i, id) in teamIds.indexed) id: i};
    int overall(StandingRow a, StandingRow b) => _compare(a, b) ?? order[a.teamId]!.compareTo(order[b.teamId]!);
    final sorted = rows.values.toList()..sort(overall);

    final result = <StandingRow>[];
    for (var i = 0; i < sorted.length;) {
      var j = i;
      while (j + 1 < sorted.length && _compare(sorted[i], sorted[j + 1]) == null) {
        j++;
      }
      final level = sorted.sublist(i, j + 1);
      if (level.length == 1) {
        result.add(level.single);
      } else {
        // Head to head: a table of only their matches against each other.
        final ids = {for (final r in level) r.teamId};
        final mini = _rows(ids.toList(), played.where((m) => ids.contains(m.homeTeamId) && ids.contains(m.awayTeamId)));
        int headToHead(StandingRow a, StandingRow b) =>
            _compare(mini[a.teamId]!, mini[b.teamId]!) ?? order[a.teamId]!.compareTo(order[b.teamId]!);
        level.sort(headToHead);
        for (var k = 0; k < level.length; k++) {
          bool same(int other) =>
              other >= 0 &&
              other < level.length &&
              _compare(mini[level[k].teamId]!, mini[level[other].teamId]!) == null;
          result.add(level[k]._with(tied: same(k - 1) || same(k + 1)));
        }
      }
      i = j + 1;
    }
    return result;
  }

  /// Better first; null when points, goal difference and goals scored are all equal.
  static int? _compare(StandingRow a, StandingRow b) {
    if (a.points != b.points) return b.points.compareTo(a.points);
    if (a.goalDifference != b.goalDifference) return b.goalDifference.compareTo(a.goalDifference);
    if (a.goalsFor != b.goalsFor) return b.goalsFor.compareTo(a.goalsFor);
    return null;
  }

  static Map<String, StandingRow> _rows(List<String> teamIds, Iterable<TournamentMatch> played) {
    final rows = {for (final id in teamIds) id: StandingRow(teamId: id)};
    void add(String team, int scored, int conceded) {
      final r = rows[team]!;
      rows[team] = StandingRow(
        teamId: team,
        played: r.played + 1,
        won: r.won + (scored > conceded ? 1 : 0),
        drawn: r.drawn + (scored == conceded ? 1 : 0),
        lost: r.lost + (scored < conceded ? 1 : 0),
        goalsFor: r.goalsFor + scored,
        goalsAgainst: r.goalsAgainst + conceded,
      );
    }

    for (final m in played) {
      final home = m.homeTeamId!, away = m.awayTeamId!;
      add(home, m.homeScore ?? 0, m.awayScore ?? 0);
      add(away, m.awayScore ?? 0, m.homeScore ?? 0);
    }
    return rows;
  }
}
