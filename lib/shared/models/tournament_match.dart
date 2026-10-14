import '../../core/constants/app_constants.dart';

/// Where a knockout place's team comes from until it's known
/// (tournament_matches.home_source / away_source): a place in a group's
/// table, or the winner or loser of an earlier match.
sealed class MatchSource {
  const MatchSource();

  /// `group:{group id}:{place}`, `winner:{match number}` or `loser:{match number}`; null for anything else.
  static MatchSource? parse(String? text) {
    final parts = text?.split(':') ?? const [];
    return switch (parts) {
      ['group', final group, final place] when int.tryParse(place) != null => GroupPlace(group, int.parse(place)),
      ['winner', final n] when int.tryParse(n) != null => MatchOutcome(int.parse(n), winner: true),
      ['loser', final n] when int.tryParse(n) != null => MatchOutcome(int.parse(n), winner: false),
      _ => null,
    };
  }

  String encode();
}

/// The team that finishes [place] (1 = top) in a group.
class GroupPlace extends MatchSource {
  final String groupId;
  final int place;

  const GroupPlace(this.groupId, this.place);

  @override
  String encode() => 'group:$groupId:$place';

  @override
  bool operator ==(Object other) => other is GroupPlace && other.groupId == groupId && other.place == place;

  @override
  int get hashCode => Object.hash(groupId, place);
}

/// The winner (or loser) of match number [matchNumber].
class MatchOutcome extends MatchSource {
  final int matchNumber;
  final bool winner;

  const MatchOutcome(this.matchNumber, {required this.winner});

  @override
  String encode() => '${winner ? 'winner' : 'loser'}:$matchNumber';

  @override
  bool operator ==(Object other) =>
      other is MatchOutcome && other.matchNumber == matchNumber && other.winner == winner;

  @override
  int get hashCode => Object.hash(matchNumber, winner);
}

/// A goal or a card (tournament_match_events). [teamId] is the player's
/// own team, also for an own goal, which counts for the other team.
class MatchEvent {
  final String teamId;
  final String? playerId; // null: a player not in the squad list
  final String playerName;
  final String kind; // a MatchEventKind value
  final int? minute;

  const MatchEvent({
    required this.teamId,
    this.playerId,
    this.playerName = '',
    required this.kind,
    this.minute,
  });

  factory MatchEvent.fromJson(Map<String, dynamic> json) => MatchEvent(
        teamId: json['team_id'] as String,
        playerId: json['player_id'] as String?,
        playerName: json['player_name'] as String? ?? '',
        kind: json['kind'] as String? ?? MatchEventKind.goal,
        minute: json['minute'] as int?,
      );

  Map<String, dynamic> toJson() =>
      {'team_id': teamId, 'player_id': playerId, 'player_name': playerName, 'kind': kind, 'minute': minute};

  bool get isGoal => MatchEventKind.isGoal(kind);
  bool get isCard => MatchEventKind.isCard(kind);

  /// The player was sent off: a red card, or a second yellow.
  bool get isSendingOff => kind == MatchEventKind.red || kind == MatchEventKind.secondYellow;

  /// The same player: by their squad entry, or by name when they have none.
  String get playerKey => playerId ?? '$teamId:${playerName.trim().toLowerCase()}';
}

/// A match (tournament_matches), with its goals and cards and the officials
/// on it. Group and league matches have their teams from the start; a
/// knockout place is empty until its [homeSource] / [awaySource] is known.
class TournamentMatch {
  final String id; // '' for one planned but not saved yet
  final String tournamentId;
  final int number;
  final String stage; // a MatchStage value
  final int round; // group and league: the matchday; knockouts: 1 = the first round
  final String? groupId;
  final String? homeTeamId;
  final String? awayTeamId;
  final String? homeSource;
  final String? awaySource;
  final String? groundId;
  final DateTime? startsAt; // null: not scheduled (postponed)
  final DateTime? endsAt;
  final String status; // a MatchStatus value
  final int? homeScore; // with extra time
  final int? awayScore;
  final bool extraTime;
  final int? homePenalties;
  final int? awayPenalties;
  final String? notes;
  final List<MatchEvent> events;
  final List<String> officialIds;

  const TournamentMatch({
    this.id = '',
    this.tournamentId = '',
    required this.number,
    required this.stage,
    this.round = 1,
    this.groupId,
    this.homeTeamId,
    this.awayTeamId,
    this.homeSource,
    this.awaySource,
    this.groundId,
    this.startsAt,
    this.endsAt,
    this.status = MatchStatus.scheduled,
    this.homeScore,
    this.awayScore,
    this.extraTime = false,
    this.homePenalties,
    this.awayPenalties,
    this.notes,
    this.events = const [],
    this.officialIds = const [],
  });

  /// tournament_matches columns with the goals, cards and officials.
  static const columns = '*, tournament_match_events(*), tournament_match_officials(official_id)';

  factory TournamentMatch.fromJson(Map<String, dynamic> json) {
    DateTime? instant(String key) => switch (json[key]) { final String s => DateTime.parse(s), _ => null };
    // By minute (those without one last), then in the order they were entered.
    final events = [
      for (final e in (json['tournament_match_events'] as List? ?? const []).cast<Map<String, dynamic>>())
        (created: e['created_at'] as String? ?? '', event: MatchEvent.fromJson(e)),
    ]..sort((a, b) {
        final byMinute = (a.event.minute ?? 999).compareTo(b.event.minute ?? 999);
        return byMinute != 0 ? byMinute : a.created.compareTo(b.created);
      });
    return TournamentMatch(
      id: json['id'] as String,
      tournamentId: json['tournament_id'] as String,
      number: json['number'] as int,
      stage: json['stage'] as String? ?? MatchStage.group,
      round: json['round'] as int? ?? 1,
      groupId: json['group_id'] as String?,
      homeTeamId: json['home_team_id'] as String?,
      awayTeamId: json['away_team_id'] as String?,
      homeSource: json['home_source'] as String?,
      awaySource: json['away_source'] as String?,
      groundId: json['ground_id'] as String?,
      startsAt: instant('starts_at'),
      endsAt: instant('ends_at'),
      status: json['status'] as String? ?? MatchStatus.scheduled,
      homeScore: json['home_score'] as int?,
      awayScore: json['away_score'] as int?,
      extraTime: json['extra_time'] as bool? ?? false,
      homePenalties: json['home_penalties'] as int?,
      awayPenalties: json['away_penalties'] as int?,
      notes: json['notes'] as String?,
      events: [for (final e in events) e.event],
      officialIds: [
        for (final o in (json['tournament_match_officials'] as List? ?? const []).cast<Map<String, dynamic>>())
          o['official_id'] as String,
      ],
    );
  }

  /// What save_fixtures takes for one match.
  Map<String, dynamic> toFixtureJson() => {
        'number': number,
        'stage': stage,
        'round': round,
        'group_id': groupId,
        'home_team_id': homeTeamId,
        'away_team_id': awayTeamId,
        'home_source': homeSource,
        'away_source': awaySource,
        'ground_id': groundId,
        'starts_at': startsAt?.toUtc().toIso8601String(),
        'ends_at': endsAt?.toUtc().toIso8601String(),
      };

  bool get isCompleted => status == MatchStatus.completed;
  bool get isPostponed => status == MatchStatus.postponed || startsAt == null;
  bool get isKnockout => MatchStage.isKnockout(stage);
  bool get hasTeams => homeTeamId != null && awayTeamId != null;

  /// It has kicked off by [now] (default: now), so its result can be entered.
  bool hasStarted([DateTime? now]) {
    final start = startsAt;
    return start != null && !isPostponed && !start.isAfter(now ?? DateTime.now());
  }

  bool involves(String teamId) => homeTeamId == teamId || awayTeamId == teamId;

  String? opponentOf(String teamId) => homeTeamId == teamId ? awayTeamId : homeTeamId;

  /// Level after extra time, decided (in a knockout) by penalties.
  bool get isDraw => isCompleted && homeScore == awayScore;

  bool get wentToPenalties => isCompleted && homePenalties != null && awayPenalties != null;

  /// The winner of a played match; null for a draw in a group or league.
  String? get winnerTeamId {
    if (!isCompleted) return null;
    final home = homeScore ?? 0, away = awayScore ?? 0;
    if (home != away) return home > away ? homeTeamId : awayTeamId;
    final homePens = homePenalties, awayPens = awayPenalties;
    if (homePens == null || awayPens == null || homePens == awayPens) return null;
    return homePens > awayPens ? homeTeamId : awayTeamId;
  }

  String? get loserTeamId {
    final winner = winnerTeamId;
    return winner == null ? null : (winner == homeTeamId ? awayTeamId : homeTeamId);
  }

  /// How it ended for [teamId]: null until it's played, or for a team not in it.
  SideResult? resultFor(String? teamId) {
    if (!isCompleted || teamId == null || !involves(teamId)) return null;
    final winner = winnerTeamId;
    if (winner == null) return SideResult.drawn;
    return winner == teamId ? SideResult.won : SideResult.lost;
  }

  /// Goals [teamId] scored here, own goals by the other team included.
  int goalsFor(String teamId) => teamId == homeTeamId ? homeScore ?? 0 : awayScore ?? 0;

  int goalsAgainst(String teamId) => teamId == homeTeamId ? awayScore ?? 0 : homeScore ?? 0;

  /// Earliest first; matches without a time last, by number.
  static int byTime(TournamentMatch a, TournamentMatch b) {
    final x = a.startsAt, y = b.startsAt;
    if (x != null && y != null && x != y) return x.compareTo(y);
    if ((x == null) != (y == null)) return x == null ? 1 : -1;
    return a.number.compareTo(b.number);
  }

  TournamentMatch copyWith({
    String? homeTeamId,
    String? awayTeamId,
    String? groundId,
    DateTime? startsAt,
    DateTime? endsAt,
    bool clearTime = false,
    int? number,
    String? homeSource,
    String? awaySource,
    String? status,
    int? homeScore,
    int? awayScore,
    bool? extraTime,
    int? homePenalties,
    int? awayPenalties,
    bool clearResult = false,
    List<MatchEvent>? events,
    List<String>? officialIds,
    String? notes,
  }) =>
      TournamentMatch(
        id: id,
        tournamentId: tournamentId,
        number: number ?? this.number,
        stage: stage,
        round: round,
        groupId: groupId,
        homeTeamId: homeTeamId ?? this.homeTeamId,
        awayTeamId: awayTeamId ?? this.awayTeamId,
        homeSource: homeSource ?? this.homeSource,
        awaySource: awaySource ?? this.awaySource,
        groundId: groundId ?? this.groundId,
        startsAt: clearTime ? null : startsAt ?? this.startsAt,
        endsAt: clearTime ? null : endsAt ?? this.endsAt,
        status: status ?? this.status,
        homeScore: clearResult ? null : homeScore ?? this.homeScore,
        awayScore: clearResult ? null : awayScore ?? this.awayScore,
        extraTime: clearResult ? false : extraTime ?? this.extraTime,
        homePenalties: clearResult ? null : homePenalties ?? this.homePenalties,
        awayPenalties: clearResult ? null : awayPenalties ?? this.awayPenalties,
        notes: notes ?? this.notes,
        events: clearResult ? const [] : events ?? this.events,
        officialIds: officialIds ?? this.officialIds,
      );
}

/// How a played match ended for one of its teams.
enum SideResult { won, drawn, lost }

/// A match's result as the manager enters it (save_match_result).
class MatchResult {
  final int homeScore;
  final int awayScore;
  final bool extraTime;
  final int? homePenalties;
  final int? awayPenalties;
  final List<MatchEvent> events;
  final String? notes;

  const MatchResult({
    required this.homeScore,
    required this.awayScore,
    this.extraTime = false,
    this.homePenalties,
    this.awayPenalties,
    this.events = const [],
    this.notes,
  });

  Map<String, dynamic> toJson() => {
        'home_score': homeScore,
        'away_score': awayScore,
        'extra_time': extraTime,
        'home_penalties': homePenalties,
        'away_penalties': awayPenalties,
        'events': [for (final e in events) e.toJson()],
        'notes': notes,
      };
}

/// A knockout place the app worked out (apply_match_fills): only the sides
/// given change; a null team empties the place.
class MatchFill {
  final String matchId;
  final bool setHome;
  final String? homeTeamId;
  final bool setAway;
  final String? awayTeamId;

  const MatchFill({
    required this.matchId,
    this.setHome = false,
    this.homeTeamId,
    this.setAway = false,
    this.awayTeamId,
  });

  Map<String, dynamic> toJson() => {
        'match_id': matchId,
        if (setHome) 'home_team_id': homeTeamId,
        if (setAway) 'away_team_id': awayTeamId,
      };
}
