import '../../../core/constants/app_constants.dart';
import '../../../shared/models/tournament.dart';
import '../../../shared/models/tournament_match.dart';

/// A player who misses a match: sent off, or too many yellow cards.
class Suspension {
  final String playerKey; // MatchEvent.playerKey
  final String playerName;
  final String teamId;
  final String matchId; // the match they miss
  final int matchNumber;
  final bool forRed; // false: yellow cards

  const Suspension({
    required this.playerKey,
    required this.playerName,
    required this.teamId,
    required this.matchId,
    required this.matchNumber,
    required this.forRed,
  });
}

/// Suspensions from cards, worked out from the results:
///   sent off with a red card: misses the team's next [Tournament.redCardBan] matches
///   sent off with a second yellow: misses the next match (that match's
///     yellows don't count towards the total)
///   every [Tournament.yellowCardLimit] yellow cards: misses the next match
/// A ban is served in the team's next matches, in order of kick-off, as
/// their teams become known.
class Discipline {
  static List<Suspension> suspensions(Tournament t, List<TournamentMatch> matches) {
    final ordered = [...matches]..sort(TournamentMatch.byTime);
    final owed = <String, ({String name, String teamId, int matches, bool forRed})>{};
    final yellows = <String, int>{};
    final result = <Suspension>[];

    for (final m in ordered) {
      for (final team in [m.homeTeamId, m.awayTeamId]) {
        if (team == null) continue;
        for (final entry in owed.entries.toList()) {
          final ban = entry.value;
          if (ban.teamId != team || ban.matches <= 0) continue;
          result.add(Suspension(
            playerKey: entry.key,
            playerName: ban.name,
            teamId: team,
            matchId: m.id,
            matchNumber: m.number,
            forRed: ban.forRed,
          ));
          owed[entry.key] = (name: ban.name, teamId: ban.teamId, matches: ban.matches - 1, forRed: ban.forRed);
        }
      }
      if (!m.isCompleted) continue;

      final byPlayer = <String, List<MatchEvent>>{};
      for (final e in m.events.where((e) => e.isCard)) {
        byPlayer.putIfAbsent(e.playerKey, () => []).add(e);
      }
      for (final MapEntry(key: player, value: cards) in byPlayer.entries) {
        final first = cards.first;
        final red = cards.any((c) => c.kind == MatchEventKind.red);
        final secondYellow = cards.any((c) => c.kind == MatchEventKind.secondYellow);
        var ban = 0;
        var forRed = false;
        if (red) {
          ban = t.redCardBan;
          forRed = true;
        } else if (secondYellow) {
          ban = 1;
          forRed = true;
        } else {
          final before = yellows[player] ?? 0;
          final now = before + cards.where((c) => c.kind == MatchEventKind.yellow).length;
          yellows[player] = now;
          final limit = t.yellowCardLimit;
          if (limit > 0 && now ~/ limit > before ~/ limit) ban = now ~/ limit - before ~/ limit;
        }
        if (ban <= 0) continue;
        final already = owed[player]?.matches ?? 0;
        owed[player] = (name: first.playerName, teamId: first.teamId, matches: already + ban, forRed: forRed);
      }
    }
    return result;
  }
}
