import '../../../core/constants/app_constants.dart';
import '../../../core/strings/app_strings.dart';
import '../../../shared/models/tournament.dart';
import '../../../shared/models/tournament_extras.dart';
import '../../../shared/models/tournament_match.dart';
import '../../../shared/models/tournament_team.dart';
import '../logic/discipline.dart';
import '../logic/knockout_filler.dart';
import '../logic/standings.dart';

/// Everything about one tournament its screens show: its page for everyone,
/// and the screens it's run from ([canManage], its organizer: then [teams]
/// has every entry, with contacts and fees; otherwise the confirmed teams).
/// A player's tournament: [isGroundManager] for its ground's manager, who
/// answers its request, and [groundRequest] for the two of them.
class TournamentPage {
  final Tournament tournament;
  final bool canManage;
  final bool isGroundManager;
  final GroundRequest? groundRequest;
  final List<TournamentTeam> teams;
  final List<TournamentGroup> groups; // with their teams
  final List<TournamentMatch> matches; // in order of kick-off
  final List<TournamentAward> awards;
  final List<TournamentAnnouncement> announcements;
  final List<TournamentDocument> documents;
  final List<TournamentOfficial> officials;

  TournamentPage({
    required this.tournament,
    this.canManage = false,
    this.isGroundManager = false,
    this.groundRequest,
    this.teams = const [],
    List<TournamentGroup> groups = const [],
    this.matches = const [],
    this.awards = const [],
    this.announcements = const [],
    this.documents = const [],
    this.officials = const [],
  }) : groups = [
          for (final g in groups)
            g.withTeams([
              // Seeded teams first, then by name.
              for (final t in [...teams.where((t) => t.groupId == g.id)]
                ..sort((a, b) => (a.seed ?? 99) != (b.seed ?? 99)
                    ? (a.seed ?? 99).compareTo(b.seed ?? 99)
                    : a.name.toLowerCase().compareTo(b.name.toLowerCase())))
                t.id,
            ]),
        ];

  late final Map<String, TournamentTeam> _teamsById = {for (final t in teams) t.id: t};

  TournamentTeam? team(String? id) => _teamsById[id];

  String teamName(String? id) => team(id)?.name ?? AppStrings.unknownTeam;

  /// Confirmed teams (what everyone sees), by name.
  late final List<TournamentTeam> confirmedTeams = [
    for (final t in teams)
      if (t.isConfirmed(tournament)) t,
  ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

  TournamentGroup? group(String? id) => groups.where((g) => g.id == id).firstOrNull;

  /// Who plays on one side of [m]: its team, or where the team will come from.
  String sideLabel(TournamentMatch m, {required bool home}) {
    final teamId = home ? m.homeTeamId : m.awayTeamId;
    if (teamId != null) return teamName(teamId);
    return switch (MatchSource.parse(home ? m.homeSource : m.awaySource)) {
      GroupPlace(:final groupId, :final place) => AppStrings.groupPlaceLabel(place, group(groupId)?.name ?? '?'),
      MatchOutcome(:final matchNumber, :final winner) => AppStrings.matchOutcomeLabel(matchNumber, winner: winner),
      null => AppStrings.toBeDecided,
    };
  }

  /// 'Karma FC v Druk Stars'.
  String matchTitle(TournamentMatch m) => '${sideLabel(m, home: true)} v ${sideLabel(m, home: false)}';

  /// The round's name: 'Group A', 'Matchday 2', 'Semi-final', 'Final'...
  String stageLabel(TournamentMatch m) {
    if (m.stage == MatchStage.group) return AppStrings.groupName(group(m.groupId)?.name ?? '');
    if (m.stage == MatchStage.league) return AppStrings.matchday(m.round);
    if (m.stage == MatchStage.thirdPlace) return AppStrings.thirdPlaceMatch;
    final lastRound = matches.where((x) => x.stage == MatchStage.knockout).fold(0, (r, x) => x.round > r ? x.round : r);
    return AppStrings.knockoutRound(lastRound - m.round);
  }

  /// Each group's teams, for working out its places.
  Map<String, List<String>> get groupTeams => {for (final g in groups) g.id!: g.teamIds};

  List<StandingRow> groupTable(TournamentGroup g) =>
      Standings.table(g.teamIds, matches.where((m) => m.groupId == g.id && m.stage == MatchStage.group));

  /// The league table: every team that has a league match.
  List<StandingRow> get leagueTable {
    final league = matches.where((m) => m.stage == MatchStage.league).toList();
    final ids = <String>{
      for (final m in league) ...[if (m.homeTeamId case final home?) home, if (m.awayTeamId case final away?) away],
    }.toList()
      ..sort((a, b) => teamName(a).toLowerCase().compareTo(teamName(b).toLowerCase()));
    return Standings.table(ids, league);
  }

  late final List<Suspension> suspensions = Discipline.suspensions(tournament, matches);

  /// Players who miss [m].
  List<Suspension> suspendedFor(TournamentMatch m) => [for (final s in suspensions) if (s.matchId == m.id) s];

  /// The knockout places that change once [m] is [updated] (a result saved
  /// or taken back).
  List<MatchFill> fillsWith(TournamentMatch updated) => KnockoutFiller.fills(
        [for (final m in matches) m.id == updated.id ? updated : m],
        groupTeams,
      );

  /// [teamId]'s matches, in order of kick-off.
  List<TournamentMatch> matchesOf(String teamId) => [for (final m in matches) if (m.involves(teamId)) m];

  TournamentMatch? match(String id) => matches.where((m) => m.id == id).firstOrNull;

  bool get hasResults => matches.any((m) => m.isCompleted);

  /// How many matches have their result.
  int get playedCount => matches.where((m) => m.isCompleted).length;

  /// Every match has its result: only then are the winners declared and the
  /// tournament finished (save_awards and set_tournament_status, KH426).
  bool get allPlayed => matches.isNotEmpty && matches.every((m) => m.isCompleted);

  /// The champion, once declared.
  TournamentAward? award(String kind) => awards.where((a) => a.kind == kind).firstOrNull;
}
