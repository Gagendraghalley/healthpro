import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../core/constants/app_constants.dart';
import '../../../core/router/route_names.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/error_messages.dart';
import '../../../core/utils/text_utils.dart';
import '../../../shared/models/tournament_extras.dart';
import '../../../shared/models/tournament_match.dart';
import '../../../shared/models/tournament_team.dart';
import '../../../shared/widgets/async_view.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/form_error.dart';
import '../../../shared/widgets/icon_tile.dart';
import '../../../shared/widgets/primary_button.dart';
import '../../../shared/widgets/section_header.dart';
import '../data/tournament_repository.dart';
import '../logic/standings.dart';
import '../logic/tournament_stats.dart';
import '../providers/tournament_page.dart';
import '../providers/tournament_providers.dart';
import '../widgets/tournament_widgets.dart';

/// Winners and awards (the manager)
/// Purpose: The champion, runner-up and third place, and the individual
/// awards: top scorer (worked out from the goals), best player, best
/// goalkeeper and the fair-play team (fewest card points), plus any others
/// the manager gives. Only once every match has its result; then the form
/// opens filled in from the results, each field saying why, and the manager
/// changes any (one tap takes a field back to what the results say).
/// Backend: save_awards (KH426 until every match is played); finishing the
/// tournament tells the teams who won.
/// Done when: The winners show on the tournament's page and in its seasons.
class TournamentAwardsScreen extends ConsumerWidget {
  final String tournamentId;

  const TournamentAwardsScreen({super.key, required this.tournamentId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.winnersAndAwards)),
      // The form's save bar reaches under the home indicator itself.
      body: SafeArea(
        bottom: false,
        child: AsyncView(
          value: ref.watch(tournamentPageProvider(tournamentId)),
          onRetry: () => ref.invalidate(tournamentPageProvider(tournamentId)),
          data: (page) => switch (page) {
            null || TournamentPage(canManage: false) =>
              const EmptyState(icon: tournamentIcon, message: AppStrings.tournamentNotFound),
            TournamentPage(allPlayed: false) => _AwardsLocked(page: page),
            _ => _AwardsForm(page: page),
          },
        ),
      ),
    );
  }
}

/// Until every match has its result: how many have one, and the way to them.
class _AwardsLocked extends StatelessWidget {
  final TournamentPage page;

  const _AwardsLocked({required this.page});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final total = page.matches.length;
    final played = page.playedCount;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Align(alignment: Alignment.centerLeft, child: IconTile(icon: Icons.lock_clock_rounded, size: 52)),
                const SizedBox(height: Space.md),
                Text(
                  AppStrings.awardsLockedTitle,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                Text(AppStrings.awardsLockedBody(total), style: TextStyle(color: p.inkSoft, height: 1.4)),
                if (total > 0) ...[
                  const SizedBox(height: Space.md),
                  // Fills to where it stands as the screen opens.
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: played / total),
                    duration: const Duration(milliseconds: 900),
                    curve: Curves.easeOutCubic,
                    builder: (context, value, _) => ClipRRect(
                      borderRadius: BorderRadius.circular(Radii.pill),
                      child: LinearProgressIndicator(
                        value: value,
                        minHeight: 8,
                        color: p.brand,
                        backgroundColor: p.surfaceSunken,
                      ),
                    ),
                  ),
                  const SizedBox(height: Space.xs),
                  Text(
                    AppStrings.playedOf(played, total),
                    style: TextStyle(color: p.muted, fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                ],
                const SizedBox(height: Space.lg),
                FilledButton.icon(
                  icon: const Icon(Icons.event_note_rounded),
                  label: const Text(AppStrings.fixturesAndResults),
                  onPressed: () => context.push(Routes.tournamentFixturesFor(page.tournament.id)),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// A player who can be given an award: from a squad, or a scorer typed in
/// by name.
typedef _PlayerChoice = ({String key, String? playerId, String name, String teamId});

/// What the results say an award should go to (a team's ID, or a player's
/// key), and why.
typedef _Suggestion = ({String value, String reason});

/// Another award while it's being filled in.
class _OtherAward {
  final TextEditingController title;
  final TextEditingController winner;
  String? teamId;

  _OtherAward({String title = '', String winner = '', this.teamId})
      : title = TextEditingController(text: title),
        winner = TextEditingController(text: winner);

  void dispose() {
    title.dispose();
    winner.dispose();
  }
}

class _AwardsForm extends ConsumerStatefulWidget {
  final TournamentPage page;

  const _AwardsForm({required this.page});

  @override
  ConsumerState<_AwardsForm> createState() => _AwardsFormState();
}

class _AwardsFormState extends ConsumerState<_AwardsForm> {
  // Each award opens as declared before, or else as the results suggest.
  late final Map<String, String?> _teams = () {
    final teams = <String, String?>{};
    for (final kind in [...AwardKind.winners, AwardKind.fairPlay]) {
      final saved = widget.page.award(kind)?.teamId;
      final suggested = _suggested[kind]?.value;
      // A team takes one place: a suggestion a place declared before has is left out.
      final taken = AwardKind.winners.contains(kind) && teams.values.contains(suggested);
      teams[kind] = saved ?? (taken ? null : suggested);
    }
    return teams;
  }();
  late final Map<String, String?> _players = {
    for (final kind in [AwardKind.topScorer, AwardKind.bestPlayer, AwardKind.bestGoalkeeper])
      kind: switch (widget.page.award(kind)) {
        final a? => _keyOf(a.playerId, a.teamId, a.playerName),
        null => _suggested[kind]?.value,
      },
  };
  late final _topScorerNote = TextEditingController(
    text: switch (widget.page.award(AwardKind.topScorer)) {
      final a? => a.note,
      null => _topScorerGoals,
    },
  );

  /// What the results say each award should be, and why: the final (or the
  /// league table), the third-place match, the goals and the cards.
  late final Map<String, _Suggestion> _suggested = () {
    final page = widget.page;
    final suggested = <String, _Suggestion>{};

    String score(TournamentMatch m, String teamId) {
      final home = teamId == m.homeTeamId;
      return AppStrings.scoreLine(
        m.goalsFor(teamId),
        m.goalsAgainst(teamId),
        pensFor: m.wentToPenalties ? (home ? m.homePenalties : m.awayPenalties) : null,
        pensAgainst: m.wentToPenalties ? (home ? m.awayPenalties : m.homePenalties) : null,
      );
    }

    if (page.tournament.format == TournamentFormat.league) {
      final table = page.leagueTable;
      for (final (i, kind) in AwardKind.winners.indexed) {
        if (i >= table.length) break;
        final row = table[i];
        suggested[kind] = (value: row.teamId, reason: AppStrings.leaguePlace(i + 1, row.points, tied: row.tied));
      }
    } else {
      // The final is the last knockout round.
      final knockouts = [for (final m in page.matches) if (m.stage == MatchStage.knockout) m];
      final last = knockouts.isEmpty ? null : knockouts.reduce((a, b) => b.round > a.round ? b : a);
      if (last != null && last.winnerTeamId != null && last.loserTeamId != null) {
        final (winner, loser) = (last.winnerTeamId!, last.loserTeamId!);
        suggested[AwardKind.champion] = (value: winner, reason: AppStrings.wonFinal(score(last, winner)));
        suggested[AwardKind.runnerUp] = (value: loser, reason: AppStrings.lostFinal(score(last, loser)));
      }
      final third = page.matches.where((m) => m.stage == MatchStage.thirdPlace).firstOrNull;
      if (third?.winnerTeamId case final winner?) {
        suggested[AwardKind.thirdPlace] = (value: winner, reason: AppStrings.wonThirdPlace(score(third!, winner)));
      } else if (last != null && third == null) {
        // No match for third: the best record of the semi-finals' losers (or,
        // with none, of the teams not in the final), over the whole tournament.
        final semis = [for (final m in knockouts) if (m.round == last.round - 1) m];
        final everyone = {
          for (final m in page.matches)
            for (final id in [m.homeTeamId, m.awayTeamId])
              if (id != null) id,
        };
        final candidates = semis.isNotEmpty
            ? {for (final m in semis) if (m.loserTeamId case final loser?) loser}
            : everyone.difference({last.homeTeamId, last.awayTeamId});
        final ranked = [
          for (final r in Standings.table(everyone.toList(), page.matches))
            if (candidates.contains(r.teamId)) r,
        ];
        if (ranked.isNotEmpty) {
          final best = ranked.first;
          final level = ranked.length > 1 && ranked[1].points == best.points &&
              ranked[1].goalDifference == best.goalDifference && ranked[1].goalsFor == best.goalsFor;
          suggested[AwardKind.thirdPlace] = (
            value: best.teamId,
            reason: AppStrings.thirdByRecord(best.points, best.goalDifference, semiFinals: semis.isNotEmpty, level: level),
          );
        }
      }
    }

    String scorerKey(ScorerLine s) => _keyOf(s.playerId, s.teamId, s.playerName)!;
    final leaders = TournamentStats.leadingScorers(page.matches);
    if (leaders.isNotEmpty) {
      final top = leaders.first;
      suggested[AwardKind.topScorer] = (
        value: scorerKey(top),
        reason: AppStrings.topScorerReason(top.goals, level: leaders.length - 1),
      );
    }

    // Best player: the champions' top scorer (else the runners-up's), never
    // one who was sent off.
    final sentOff = {
      for (final m in page.matches)
        if (m.isCompleted)
          for (final e in m.events)
            if (e.isSendingOff) e.playerKey,
    };
    final scorers = TournamentStats.topScorers(page.matches);
    for (final place in [AwardKind.champion, AwardKind.runnerUp]) {
      final team = suggested[place]?.value;
      final best = scorers.where((s) => s.teamId == team && !sentOff.contains(s.playerKey)).firstOrNull;
      if (best != null) {
        suggested[AwardKind.bestPlayer] = (value: scorerKey(best), reason: AppStrings.bestPlayerReason(place, best.goals));
        break;
      }
    }

    // Best goalkeeper: the keeper (as marked in the squad) of the team that
    // conceded fewest a match, then kept most clean sheets.
    final defences = [
      for (final team in page.confirmedTeams)
        if (team.players.where((p) => p.isGoalkeeper && p.id != null).firstOrNull case final keeper?)
          if (TournamentStats.defence(page.matches, team.id) case final d when d.played > 0) (keeper: keeper, defence: d),
    ]..sort((a, b) {
        final perMatch = (a.defence.conceded / a.defence.played).compareTo(b.defence.conceded / b.defence.played);
        return perMatch != 0 ? perMatch : b.defence.cleanSheets.compareTo(a.defence.cleanSheets);
      });
    if (defences.isNotEmpty) {
      final (:keeper, :defence) = defences.first;
      suggested[AwardKind.bestGoalkeeper] = (
        value: keeper.id!,
        reason: AppStrings.goalkeeperReason(defence.conceded, defence.played, defence.cleanSheets),
      );
    }

    final fair = TournamentStats.fairPlay(page.matches, [for (final x in page.confirmedTeams) x.id]);
    if (fair.isNotEmpty) {
      final best = fair.first;
      final level = fair.where((f) => f.points == best.points && f.reds == best.reds).length - 1;
      suggested[AwardKind.fairPlay] = (value: best.teamId, reason: AppStrings.fairPlayReason(best.points, level: level));
    }
    return suggested;
  }();

  /// The top scorer's goals, for the note beside the award: '7 goals'.
  String? get _topScorerGoals => switch (TournamentStats.leadingScorers(widget.page.matches)) {
        [final top, ...] => AppStrings.goalsCount(top.goals),
        _ => null,
      };
  late final List<_OtherAward> _others = [
    for (final a in widget.page.awards)
      if (a.kind == AwardKind.other) _OtherAward(title: a.title ?? '', winner: a.playerName ?? '', teamId: a.teamId),
  ];
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _topScorerNote.dispose();
    for (final o in _others) {
      o.dispose();
    }
    super.dispose();
  }

  static String? _keyOf(String? playerId, String? teamId, String? name) =>
      playerId ?? (name == null ? null : 'name:$teamId:${name.trim().toLowerCase()}');

  /// Every player in a squad, and scorers typed in by name.
  late final List<_PlayerChoice> _choices = () {
    final page = widget.page;
    final choices = <_PlayerChoice>[
      for (final team in page.confirmedTeams)
        for (final p in team.players)
          if (p.id != null) (key: p.id!, playerId: p.id, name: p.name, teamId: team.id),
    ];
    final keys = {for (final c in choices) c.key};
    for (final s in TournamentStats.topScorers(page.matches)) {
      final key = _keyOf(s.playerId, s.teamId, s.playerName)!;
      if (keys.add(key)) choices.add((key: key, playerId: s.playerId, name: s.playerName, teamId: s.teamId));
    }
    for (final a in page.awards) {
      final key = _keyOf(a.playerId, a.teamId, a.playerName);
      if (key != null && keys.add(key)) {
        choices.add((key: key, playerId: a.playerId, name: a.playerName ?? '', teamId: a.teamId ?? ''));
      }
    }
    return choices..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  }();

  /// Takes [kind] back to what the results suggest.
  void _useSuggestion(String kind) => setState(() {
        final value = _suggested[kind]?.value;
        if (_teams.containsKey(kind)) {
          _teams[kind] = value;
        } else {
          _players[kind] = value;
          if (kind == AwardKind.topScorer) _topScorerNote.text = _topScorerGoals ?? '';
        }
      });

  /// Takes every award the results suggest back to the suggestion.
  void _fillIn() {
    for (final kind in _suggested.keys) {
      _useSuggestion(kind);
    }
  }

  /// The higher place [kind]'s team already has (champions before
  /// runners-up before third), if any: a team takes only one.
  String? _placeTakenBy(String kind) {
    final team = _teams[kind];
    if (team == null || !AwardKind.winners.contains(kind)) return null;
    return AwardKind.winners.takeWhile((k) => k != kind).where((k) => _teams[k] == team).firstOrNull;
  }

  Future<void> _save() async {
    if (AwardKind.winners.any((k) => _placeTakenBy(k) != null)) {
      setState(() => _error = AppStrings.onePlacePerTeam);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final t = widget.page.tournament;
    final awards = <TournamentAward>[
      for (final kind in AwardKind.winners)
        if (_teams[kind] case final team?) TournamentAward(kind: kind, teamId: team),
      for (final kind in [AwardKind.topScorer, AwardKind.bestPlayer, AwardKind.bestGoalkeeper])
        if (_choices.where((c) => c.key == _players[kind]).firstOrNull case final c?)
          TournamentAward(
            kind: kind,
            playerId: c.playerId,
            playerName: c.name,
            teamId: c.teamId.isEmpty ? null : c.teamId,
            note: kind == AwardKind.topScorer ? _topScorerNote.text.orNull : null,
          ),
      if (_teams[AwardKind.fairPlay] case final team?) TournamentAward(kind: AwardKind.fairPlay, teamId: team),
      for (final o in _others)
        if (o.title.text.trim().isNotEmpty && (o.teamId != null || o.winner.text.trim().isNotEmpty))
          TournamentAward(
            kind: AwardKind.other,
            title: o.title.text.trim(),
            teamId: o.teamId,
            playerName: o.winner.text.orNull,
          ),
    ];
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(tournamentRepositoryProvider).saveAwards(t.id, awards);
      ref.invalidate(tournamentPageProvider(t.id));
      messenger.showSnackBar(
          SnackBar(content: Text(t.isPublished ? AppStrings.awardsSavedFinishNext : AppStrings.awardsSaved)));
    } catch (e) {
      if (mounted) {
        setState(() => _error = switch (e) {
              // A result was taken back meanwhile.
              PostgrestException(code: 'KH426') => AppStrings.awardsNeedResults,
              _ => ErrorMessages.from(e),
            });
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final page = widget.page;
    final p = context.palette;
    final teams = <TournamentTeam>[
      ...page.confirmedTeams,
      for (final x in page.teams)
        if (!page.confirmedTeams.contains(x) && page.matchesOf(x.id).isNotEmpty) x,
    ];

    String playerLabel(String key) => switch (_choices.where((c) => c.key == key).firstOrNull) {
          final c? => '${c.name} (${page.teamName(c.teamId)})',
          null => AppStrings.unknownTeam,
        };

    /// An option's text, with a mark on the one the results suggest.
    Widget option(String text, {required bool suggested}) => Row(
          children: [
            Flexible(child: Text(text, overflow: TextOverflow.ellipsis)),
            if (suggested) ...[
              const SizedBox(width: 6),
              Icon(Icons.auto_awesome_rounded, size: 16, color: p.brand, semanticLabel: AppStrings.suggested),
            ],
          ],
        );

    /// Under a field: what the results say and why, on a soft green note when
    /// the choice agrees; when something else is chosen, the suggestion is a
    /// tap away. It eases from one to the other.
    Widget why(String kind, String? chosen, String name) {
      final s = _suggested[kind];
      if (s == null) return const SizedBox(height: 16);
      final agrees = chosen == s.value;
      final tone = p.status(StatusTone.approved);
      return Padding(
        padding: const EdgeInsets.fromLTRB(0, 8, 0, 16),
        child: AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            child: Container(
              key: ValueKey(agrees),
              padding: EdgeInsets.fromLTRB(12, agrees ? 10 : 4, agrees ? 12 : 4, agrees ? 10 : 4),
              decoration: BoxDecoration(
                color: agrees ? tone.background : p.brandTint,
                borderRadius: BorderRadius.circular(Radii.md),
                border: Border.all(color: agrees ? tone.border : p.brand.withValues(alpha: 0.22)),
              ),
              child: Row(
                children: [
                  Icon(
                    agrees ? Icons.check_circle_rounded : Icons.auto_awesome_rounded,
                    size: 17,
                    color: agrees ? tone.foreground : p.brand,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      agrees ? AppStrings.fromResults(s.reason) : AppStrings.suggestedChoice(name, s.reason),
                      style: TextStyle(color: p.inkSoft, fontSize: 13, height: 1.3, fontWeight: FontWeight.w500),
                    ),
                  ),
                  if (!agrees)
                    TextButton(
                      style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                      onPressed: () {
                        HapticFeedback.selectionClick();
                        _useSuggestion(kind);
                      },
                      child: const Text(AppStrings.use),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    /// Inside a field, before its choice: a place's medal, or the award's icon.
    Widget badge(String kind) => Padding(
          padding: const EdgeInsets.only(left: 12, right: 10),
          child: switch (AwardKind.winners.indexOf(kind)) {
            -1 => IconTile(icon: awardIcon(kind), color: kind == AwardKind.bestPlayer ? p.gold : p.brand, size: 32),
            final i => MedalBadge(place: i + 1, size: 32),
          },
        );
    const badgeSize = BoxConstraints(minWidth: 0, minHeight: 0);

    Widget teamPicker(String kind) {
      final taken = _placeTakenBy(kind);
      final suggested = _suggested[kind]?.value;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DropdownButtonFormField<String?>(
            initialValue: teams.any((x) => x.id == _teams[kind]) ? _teams[kind] : null,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: AppStrings.awardLabel(kind),
              errorText: taken == null ? null : AppStrings.alreadyChosenAs(taken),
              prefixIcon: badge(kind),
              prefixIconConstraints: badgeSize,
            ),
            items: [
              const DropdownMenuItem<String?>(value: null, child: Text(AppStrings.notDeclared)),
              for (final x in teams)
                DropdownMenuItem<String?>(value: x.id, child: option(x.name, suggested: x.id == suggested)),
            ],
            onChanged: (id) {
              HapticFeedback.selectionClick();
              setState(() => _teams[kind] = id);
            },
          ),
          why(kind, _teams[kind], page.teamName(suggested)),
        ],
      );
    }

    Widget playerPicker(String kind) {
      final suggested = _suggested[kind]?.value;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DropdownButtonFormField<String?>(
            initialValue: _choices.any((c) => c.key == _players[kind]) ? _players[kind] : null,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: AppStrings.awardLabel(kind),
              prefixIcon: badge(kind),
              prefixIconConstraints: badgeSize,
            ),
            items: [
              const DropdownMenuItem<String?>(value: null, child: Text(AppStrings.notDeclared)),
              for (final c in _choices)
                DropdownMenuItem<String?>(
                  value: c.key,
                  child: option('${c.name} (${page.teamName(c.teamId)})', suggested: c.key == suggested),
                ),
            ],
            onChanged: (key) {
              HapticFeedback.selectionClick();
              setState(() => _players[kind] = key);
            },
          ),
          why(kind, _players[kind], suggested == null ? '' : playerLabel(suggested)),
        ],
      );
    }

    // Something differs from what the results say: all of it back in one tap.
    final differs = _suggested.entries.any((e) => (_teams[e.key] ?? _players[e.key]) != e.value.value);

    final list = ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      children: [
        // What everyone will see, changing as the places are chosen.
        Card(
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Radii.xl),
            side: BorderSide(color: p.gold.withValues(alpha: 0.55)),
          ),
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [p.gold.withValues(alpha: p.isDark ? 0.16 : 0.14), p.surface],
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    IconTile(icon: Icons.emoji_events_rounded, color: p.gold),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(AppStrings.podiumPreview,
                              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, letterSpacing: -0.2)),
                          const SizedBox(height: 2),
                          Text(AppStrings.podiumPreviewHint, style: TextStyle(color: p.muted, fontSize: 12.5)),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                WinnersPodium(
                  page: page,
                  teamIds: {for (final kind in AwardKind.winners) kind: _teams[kind]},
                  showEmpty: true,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        // A quiet tip, so the fields come up sooner.
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Icon(Icons.tips_and_updates_outlined, size: 18, color: p.brand),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(AppStrings.awardsHint, style: TextStyle(color: p.inkSoft, fontSize: 13.5, height: 1.4)),
            ),
          ],
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          child: !differs
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.auto_awesome_rounded),
                    label: const Text(AppStrings.fillInFromResults),
                    onPressed: () {
                      HapticFeedback.lightImpact();
                      _fillIn();
                    },
                  ),
                ),
        ),
        const SizedBox(height: Space.section),
        const SectionHeader(AppStrings.winners),
        const SizedBox(height: 12),
        for (final kind in AwardKind.winners) teamPicker(kind),
        const SizedBox(height: 8),
        const SectionHeader(AppStrings.individualAwards),
        const SizedBox(height: 12),
        playerPicker(AwardKind.topScorer),
        TextField(
          controller: _topScorerNote,
          maxLength: 200,
          decoration: const InputDecoration(labelText: AppStrings.topScorerNote, hintText: AppStrings.topScorerNoteHint),
        ),
        const SizedBox(height: 8),
        playerPicker(AwardKind.bestPlayer),
        playerPicker(AwardKind.bestGoalkeeper),
        teamPicker(AwardKind.fairPlay),
        const SizedBox(height: 8),
        const SectionHeader(AppStrings.otherAwards),
        const SizedBox(height: 4),
        Text(AppStrings.otherAwardsHint, style: TextStyle(color: p.muted)),
        const SizedBox(height: 12),
        for (final (i, o) in _others.indexed)
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 4, 12),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: o.title,
                          maxLength: 60,
                          textCapitalization: TextCapitalization.sentences,
                          decoration: const InputDecoration(labelText: AppStrings.awardTitle, counterText: ''),
                        ),
                      ),
                      IconButton(
                        tooltip: AppStrings.remove,
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => setState(() => _others.removeAt(i).dispose()),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: DropdownButtonFormField<String?>(
                      initialValue: teams.any((x) => x.id == o.teamId) ? o.teamId : null,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: AppStrings.teamLabel),
                      items: [
                        const DropdownMenuItem<String?>(value: null, child: Text(AppStrings.noTeam)),
                        for (final x in teams) DropdownMenuItem<String?>(value: x.id, child: Text(x.name)),
                      ],
                      onChanged: (id) => setState(() => o.teamId = id),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: TextField(
                      controller: o.winner,
                      maxLength: 80,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(labelText: AppStrings.awardPerson, counterText: ''),
                    ),
                  ),
                ],
              ),
            ),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            icon: const Icon(Icons.add_rounded),
            label: const Text(AppStrings.addAward),
            onPressed: () => setState(() => _others.add(_OtherAward())),
          ),
        ),
      ],
    );

    // Saving stays in reach at the foot, however far the form scrolls.
    final error = _error;
    return Column(
      children: [
        Expanded(child: list),
        DecoratedBox(
          decoration: BoxDecoration(
            color: p.surface,
            border: Border(top: BorderSide(color: p.line)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: p.isDark ? 0.35 : 0.06),
                blurRadius: 16,
                offset: const Offset(0, -4),
              ),
            ],
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AnimatedSize(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    child: error == null
                        ? const SizedBox(width: double.infinity)
                        : Padding(padding: const EdgeInsets.only(bottom: 10), child: FormError(error)),
                  ),
                  PrimaryButton(label: AppStrings.saveAwards, isLoading: _saving, onPressed: _save),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
