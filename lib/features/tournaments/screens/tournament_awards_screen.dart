import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/error_messages.dart';
import '../../../core/utils/text_utils.dart';
import '../../../shared/models/tournament_extras.dart';
import '../../../shared/models/tournament_team.dart';
import '../../../shared/widgets/async_view.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/form_error.dart';
import '../../../shared/widgets/info_note.dart';
import '../../../shared/widgets/primary_button.dart';
import '../../../shared/widgets/section_header.dart';
import '../data/tournament_repository.dart';
import '../logic/tournament_stats.dart';
import '../providers/tournament_page.dart';
import '../providers/tournament_providers.dart';
import '../widgets/tournament_widgets.dart';

/// Winners and awards (the manager)
/// Purpose: The champion, runner-up and third place, and the individual
/// awards: top scorer (worked out from the goals), best player, best
/// goalkeeper and the fair-play team (fewest card points), plus any others
/// the manager gives. 'Fill in from the results' suggests them all.
/// Backend: save_awards; finishing the tournament tells the teams who won.
/// Done when: The winners show on the tournament's page and in its seasons.
class TournamentAwardsScreen extends ConsumerWidget {
  final String tournamentId;

  const TournamentAwardsScreen({super.key, required this.tournamentId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.winnersAndAwards)),
      body: SafeArea(
        child: AsyncView(
          value: ref.watch(tournamentPageProvider(tournamentId)),
          onRetry: () => ref.invalidate(tournamentPageProvider(tournamentId)),
          data: (page) => page == null || !page.canManage
              ? const EmptyState(icon: tournamentIcon, message: AppStrings.tournamentNotFound)
              : _AwardsForm(page: page),
        ),
      ),
    );
  }
}

/// A player who can be given an award: from a squad, or a scorer typed in
/// by name.
typedef _PlayerChoice = ({String key, String? playerId, String name, String teamId});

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
  late final Map<String, String?> _teams = {
    for (final kind in [...AwardKind.winners, AwardKind.fairPlay]) kind: widget.page.award(kind)?.teamId,
  };
  late final Map<String, String?> _players = {
    for (final kind in [AwardKind.topScorer, AwardKind.bestPlayer, AwardKind.bestGoalkeeper])
      kind: switch (widget.page.award(kind)) {
        final a? => _keyOf(a.playerId, a.teamId, a.playerName),
        null => null,
      },
  };
  late final _topScorerNote = TextEditingController(text: widget.page.award(AwardKind.topScorer)?.note);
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

  /// Suggests every award from the results.
  void _fillIn() {
    final page = widget.page;
    final t = page.tournament;
    setState(() {
      if (t.format == TournamentFormat.league) {
        final table = page.leagueTable;
        for (final (i, kind) in AwardKind.winners.indexed) {
          if (i < table.length) _teams[kind] = table[i].teamId;
        }
      } else {
        final knockouts = [for (final m in page.matches) if (m.stage == MatchStage.knockout) m];
        if (knockouts.isNotEmpty) {
          final last = knockouts.fold(knockouts.first, (a, b) => b.round > a.round ? b : a);
          if (last.isCompleted) {
            _teams[AwardKind.champion] = last.winnerTeamId;
            _teams[AwardKind.runnerUp] = last.loserTeamId;
          }
        }
        final third = page.matches.where((m) => m.stage == MatchStage.thirdPlace && m.isCompleted).firstOrNull;
        if (third != null) _teams[AwardKind.thirdPlace] = third.winnerTeamId;
      }
      final leaders = TournamentStats.leadingScorers(page.matches);
      if (leaders.isNotEmpty) {
        final top = leaders.first;
        _players[AwardKind.topScorer] = _keyOf(top.playerId, top.teamId, top.playerName);
        _topScorerNote.text = AppStrings.goalsCount(top.goals);
      }
      final fair = TournamentStats.fairPlay(page.matches, [for (final x in page.confirmedTeams) x.id]);
      if (fair.isNotEmpty && page.hasResults) _teams[AwardKind.fairPlay] = fair.first.teamId;
    });
  }

  Future<void> _save() async {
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
      if (mounted) setState(() => _error = ErrorMessages.from(e));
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

    Widget teamPicker(String kind, {String? label}) => Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: DropdownButtonFormField<String?>(
            initialValue: teams.any((x) => x.id == _teams[kind]) ? _teams[kind] : null,
            isExpanded: true,
            decoration: InputDecoration(labelText: label ?? AppStrings.awardLabel(kind)),
            items: [
              const DropdownMenuItem<String?>(value: null, child: Text(AppStrings.notDeclared)),
              for (final x in teams) DropdownMenuItem<String?>(value: x.id, child: Text(x.name)),
            ],
            onChanged: (id) => setState(() => _teams[kind] = id),
          ),
        );

    Widget playerPicker(String kind) => Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: DropdownButtonFormField<String?>(
            initialValue: _choices.any((c) => c.key == _players[kind]) ? _players[kind] : null,
            isExpanded: true,
            decoration: InputDecoration(labelText: AppStrings.awardLabel(kind)),
            items: [
              const DropdownMenuItem<String?>(value: null, child: Text(AppStrings.notDeclared)),
              for (final c in _choices)
                DropdownMenuItem<String?>(
                  value: c.key,
                  child: Text('${c.name} (${page.teamName(c.teamId)})', overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (key) => setState(() => _players[kind] = key),
          ),
        );

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      children: [
        const InfoNote(icon: Icons.emoji_events_outlined, text: AppStrings.awardsHint),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          icon: const Icon(Icons.auto_awesome_rounded),
          label: const Text(AppStrings.fillInFromResults),
          onPressed: page.hasResults ? _fillIn : null,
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
        if (_error != null) ...[
          const SizedBox(height: 12),
          FormError(_error!),
        ],
        const SizedBox(height: 16),
        PrimaryButton(label: AppStrings.saveAwards, isLoading: _saving, onPressed: _save),
      ],
    );
  }
}
