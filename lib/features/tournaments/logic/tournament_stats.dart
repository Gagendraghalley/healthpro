import '../../../core/constants/app_constants.dart';
import '../../../shared/models/tournament_match.dart';

/// A player's goals (own goals don't count).
typedef ScorerLine = ({String playerKey, String? playerId, String playerName, String teamId, int goals});

/// A team's cards, and its fair-play points: 1 a yellow card, 3 a red one
/// or a second yellow. Fewest points is the fairest team. They're shown
/// taken off, as a score below 0 (AppStrings.fairPlayScore).
typedef TeamCards = ({String teamId, int yellows, int reds, int points});

/// A player's cards.
typedef PlayerCards = ({String playerKey, String playerName, String teamId, int yellows, int reds});

/// A team's defence: matches played, goals conceded, and those it conceded none in.
typedef Defence = ({int played, int conceded, int cleanSheets});

/// Numbers from the results, for the Stats tab and the awards.
class TournamentStats {
  /// [teamId]'s defence over its played matches (a shootout's goals don't count).
  static Defence defence(Iterable<TournamentMatch> matches, String teamId) {
    var played = 0, conceded = 0, cleanSheets = 0;
    for (final m in matches.where((m) => m.isCompleted && m.involves(teamId))) {
      final against = m.goalsAgainst(teamId);
      played++;
      conceded += against;
      if (against == 0) cleanSheets++;
    }
    return (played: played, conceded: conceded, cleanSheets: cleanSheets);
  }

  /// Most goals first; level players by name.
  static List<ScorerLine> topScorers(Iterable<TournamentMatch> matches) {
    final lines = <String, ScorerLine>{};
    for (final m in matches.where((m) => m.isCompleted)) {
      for (final e in m.events) {
        if (e.kind != MatchEventKind.goal && e.kind != MatchEventKind.penaltyGoal) continue;
        if (e.playerName.trim().isEmpty) continue;
        final line = lines[e.playerKey];
        lines[e.playerKey] = (
          playerKey: e.playerKey,
          playerId: e.playerId,
          playerName: e.playerName,
          teamId: e.teamId,
          goals: (line?.goals ?? 0) + 1,
        );
      }
    }
    return lines.values.toList()
      ..sort((a, b) => a.goals != b.goals ? b.goals.compareTo(a.goals) : a.playerName.compareTo(b.playerName));
  }

  /// The top scorers: everyone level on the most goals (none without goals).
  static List<ScorerLine> leadingScorers(Iterable<TournamentMatch> matches) {
    final all = topScorers(matches);
    if (all.isEmpty) return const [];
    return [for (final s in all) if (s.goals == all.first.goals) s];
  }

  /// Every team in [teamIds], fairest first (fewest points; then fewest reds).
  static List<TeamCards> fairPlay(Iterable<TournamentMatch> matches, Iterable<String> teamIds) {
    final cards = {for (final id in teamIds) id: (yellows: 0, reds: 0)};
    for (final m in matches.where((m) => m.isCompleted)) {
      for (final e in m.events.where((e) => e.isCard)) {
        final c = cards[e.teamId];
        if (c == null) continue;
        cards[e.teamId] = e.kind == MatchEventKind.yellow
            ? (yellows: c.yellows + 1, reds: c.reds)
            : (yellows: c.yellows, reds: c.reds + 1);
      }
    }
    return [
      for (final MapEntry(key: id, value: c) in cards.entries)
        (teamId: id, yellows: c.yellows, reds: c.reds, points: c.yellows + 3 * c.reds),
    ]..sort((a, b) => a.points != b.points ? a.points.compareTo(b.points) : a.reds.compareTo(b.reds));
  }

  /// Players with cards, most first.
  static List<PlayerCards> playerCards(Iterable<TournamentMatch> matches) {
    final lines = <String, PlayerCards>{};
    for (final m in matches.where((m) => m.isCompleted)) {
      for (final e in m.events.where((e) => e.isCard)) {
        final line = lines[e.playerKey];
        final yellow = e.kind == MatchEventKind.yellow;
        lines[e.playerKey] = (
          playerKey: e.playerKey,
          playerName: e.playerName,
          teamId: e.teamId,
          yellows: (line?.yellows ?? 0) + (yellow ? 1 : 0),
          reds: (line?.reds ?? 0) + (yellow ? 0 : 1),
        );
      }
    }
    return lines.values.toList()
      ..sort((a, b) {
        final byReds = b.reds.compareTo(a.reds);
        if (byReds != 0) return byReds;
        final byYellows = b.yellows.compareTo(a.yellows);
        return byYellows != 0 ? byYellows : a.playerName.compareTo(b.playerName);
      });
  }

  /// Goals scored in all played matches.
  static int totalGoals(Iterable<TournamentMatch> matches) =>
      matches.where((m) => m.isCompleted).fold(0, (sum, m) => sum + (m.homeScore ?? 0) + (m.awayScore ?? 0));
}
