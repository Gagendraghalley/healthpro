import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../core/constants/app_constants.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/error_messages.dart';
import '../../../core/utils/text_utils.dart';
import '../../../shared/models/tournament_match.dart';
import '../../../shared/models/tournament_team.dart';
import '../../../shared/widgets/app_sheet.dart';
import '../../../shared/widgets/async_view.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/form_error.dart';
import '../../../shared/widgets/icon_tile.dart';
import '../../../shared/widgets/info_note.dart';
import '../../../shared/widgets/primary_button.dart';
import '../../../shared/widgets/required_label.dart';
import '../../../shared/widgets/section_header.dart';
import '../../../shared/widgets/sheet_title.dart';
import '../data/tournament_repository.dart';
import '../providers/tournament_page.dart';
import '../providers/tournament_providers.dart';
import '../widgets/tournament_widgets.dart';
import 'tournament_match_screen.dart' show resultWaitsFor;

/// A match's result (the manager)
/// Purpose: The score, extra time and penalties (a knockout needs a
/// winner), and who scored and was booked, with the minute if they like.
/// Tables, suspensions and stats follow from it, and the knockout places it
/// decides are filled in.
/// Backend: save_match_result, with the knockout places (KnockoutFiller).
/// Done when: The table and the next round show the result.
class MatchResultScreen extends ConsumerWidget {
  final String tournamentId;
  final String matchId;

  const MatchResultScreen({super.key, required this.tournamentId, required this.matchId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.matchResult)),
      body: SafeArea(
        child: AsyncView(
          value: ref.watch(tournamentPageProvider(tournamentId)),
          onRetry: () => ref.invalidate(tournamentPageProvider(tournamentId)),
          data: (page) {
            final match = page?.match(matchId);
            if (page == null || match == null || !page.canManage || !match.hasTeams) {
              return const EmptyState(icon: Icons.sports_soccer_outlined, message: AppStrings.matchNotFound);
            }
            if (!match.hasStarted()) {
              return EmptyState(icon: Icons.schedule_rounded, message: resultWaitsFor(match));
            }
            return _ResultForm(page: page, match: match);
          },
        ),
      ),
    );
  }
}

class _ResultForm extends ConsumerStatefulWidget {
  final TournamentPage page;
  final TournamentMatch match;

  const _ResultForm({required this.page, required this.match});

  @override
  ConsumerState<_ResultForm> createState() => _ResultFormState();
}

class _ResultFormState extends ConsumerState<_ResultForm> {
  late final List<MatchEvent> _events = [...widget.match.events];
  // The score follows the goals listed: never fewer (a result saved before
  // it did shows its goals' score), more when some scorers aren't known.
  late int _home = max(widget.match.homeScore ?? 0, _scorerGoals.$1);
  late int _away = max(widget.match.awayScore ?? 0, _scorerGoals.$2);
  late bool _extraTime = widget.match.extraTime;
  late final _homePens = TextEditingController(text: widget.match.homePenalties?.toString());
  late final _awayPens = TextEditingController(text: widget.match.awayPenalties?.toString());
  late final _notes = TextEditingController(text: widget.match.notes);
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _homePens.dispose();
    _awayPens.dispose();
    _notes.dispose();
    super.dispose();
  }

  bool get _needsPenalties => widget.match.isKnockout && _home == _away;

  /// Goals the scorers add up to for each side (own goals count for the other team).
  (int, int) get _scorerGoals {
    var home = 0, away = 0;
    for (final e in _events.where((e) => e.isGoal)) {
      final forHome = (e.teamId == widget.match.homeTeamId) != (e.kind == MatchEventKind.ownGoal);
      forHome ? home++ : away++;
    }
    return (home, away);
  }

  Future<void> _save() async {
    final homePens = int.tryParse(_homePens.text.trim());
    final awayPens = int.tryParse(_awayPens.text.trim());
    final (homeGoals, awayGoals) = _scorerGoals;
    if (_home < homeGoals || _away < awayGoals) {
      setState(() => _error = AppStrings.goalsMoreThanScore(homeGoals, awayGoals));
      return;
    }
    if (_needsPenalties && (homePens == null || awayPens == null || homePens == awayPens)) {
      setState(() => _error = AppStrings.penaltiesNeeded);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final page = widget.page;
    final m = widget.match;
    final result = MatchResult(
      homeScore: _home,
      awayScore: _away,
      extraTime: m.isKnockout && _extraTime,
      homePenalties: _needsPenalties ? homePens : null,
      awayPenalties: _needsPenalties ? awayPens : null,
      events: _events,
      notes: _notes.text.orNull,
    );
    final played = m.copyWith(
      status: MatchStatus.completed,
      homeScore: result.homeScore,
      awayScore: result.awayScore,
      homePenalties: result.homePenalties,
      awayPenalties: result.awayPenalties,
      events: result.events,
    );
    final navigator = GoRouter.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(tournamentRepositoryProvider).saveResult(m.id, result, fills: page.fillsWith(played));
      ref.invalidate(tournamentPageProvider(page.tournament.id));
      navigator.pop();
      messenger.showSnackBar(const SnackBar(content: Text(AppStrings.resultSaved)));
    } catch (e) {
      if (mounted) {
        setState(() => _error = switch (e) {
              PostgrestException(code: 'KH422') => AppStrings.goalsMoreThanScore(homeGoals, awayGoals),
              // Its time was changed meanwhile, or this phone's clock is ahead.
              PostgrestException(code: 'KH425') => AppStrings.resultBeforeKickOff,
              _ => ErrorMessages.from(e),
            });
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _addEvent(String kind) async {
    final event = await showAppSheet<MatchEvent>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _EventSheet(page: widget.page, match: widget.match, kind: kind),
    );
    if (event == null) return;
    setState(() {
      _events
        ..add(event)
        ..sort((a, b) => (a.minute ?? 999).compareTo(b.minute ?? 999));
      // A goal beyond the score puts it up.
      final (homeGoals, awayGoals) = _scorerGoals;
      _home = max(_home, homeGoals);
      _away = max(_away, awayGoals);
    });
  }

  void _removeEvent(int index) {
    setState(() {
      final (homeBefore, awayBefore) = _scorerGoals;
      _events.removeAt(index);
      // A score that matched its goals goes down with them; one with scorers
      // not listed stays.
      final (homeGoals, awayGoals) = _scorerGoals;
      if (_home == homeBefore) _home = homeGoals;
      if (_away == awayBefore) _away = awayGoals;
    });
  }

  @override
  Widget build(BuildContext context) {
    final page = widget.page;
    final m = widget.match;
    final p = context.palette;
    final (homeGoals, awayGoals) = _scorerGoals;
    // Fewer goals listed than the score: some scorers aren't known.
    final scorersMissing = _events.any((e) => e.isGoal) && (homeGoals < _home || awayGoals < _away);
    final banned = page.suspendedFor(m);

    Widget score(bool home) => Expanded(
          child: Column(
            children: [
              TeamLogo(team: page.team(home ? m.homeTeamId : m.awayTeamId), size: 44),
              const SizedBox(height: 6),
              Text(page.sideLabel(m, home: home),
                  textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton.outlined(
                    tooltip: AppStrings.oneLess,
                    icon: const Icon(Icons.remove_rounded),
                    // Not below the goals listed for it: take a goal off the list instead.
                    onPressed: (home ? _home <= homeGoals : _away <= awayGoals)
                        ? null
                        : () => setState(() => home ? _home-- : _away--),
                  ),
                  SizedBox(
                    width: 48,
                    child: Text('${home ? _home : _away}',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
                  ),
                  IconButton.outlined(
                    tooltip: AppStrings.oneMore,
                    icon: const Icon(Icons.add_rounded),
                    onPressed: () => setState(() => home ? _home++ : _away++),
                  ),
                ],
              ),
              if ((home ? homeGoals : awayGoals) > 0) ...[
                const SizedBox(height: 4),
                Text(
                  AppStrings.goalsListed(home ? homeGoals : awayGoals),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: p.muted, fontSize: 12.5),
                ),
              ],
            ],
          ),
        );

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
      children: [
        Text('${AppStrings.matchNumber(m.number)} · ${page.stageLabel(m)}',
            textAlign: TextAlign.center, style: TextStyle(color: p.muted, fontWeight: FontWeight.w700)),
        const SizedBox(height: 16),
        Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [score(true), const SizedBox(width: 8), score(false)]),
        if (m.isKnockout) ...[
          const SizedBox(height: 16),
          if (page.tournament.extraTimeMinutes > 0)
            Card(
              child: SwitchListTile(
                title: const Text(AppStrings.wentToExtraTime),
                subtitle: const Text(AppStrings.wentToExtraTimeHint),
                value: _extraTime,
                onChanged: (on) => setState(() => _extraTime = on),
              ),
            ),
          if (_needsPenalties) ...[
            const SizedBox(height: 12),
            const InfoNote(icon: Icons.sports_soccer_outlined, text: AppStrings.penaltiesHint),
            const SizedBox(height: 12),
            Row(
              children: [
                for (final (i, (label, controller)) in [
                  (page.sideLabel(m, home: true), _homePens),
                  (page.sideLabel(m, home: false), _awayPens),
                ].indexed) ...[
                  if (i > 0) const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: controller,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(2)],
                      decoration: InputDecoration(labelText: AppStrings.penaltiesFor(label)),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ],
        if (banned.isNotEmpty) ...[
          const SizedBox(height: 16),
          InfoNote(
            icon: Icons.block_rounded,
            iconColor: p.danger,
            text: [AppStrings.suspendedForThisMatch, for (final s in banned) s.playerName].join('\n'),
          ),
        ],
        const SizedBox(height: Space.section),
        const SectionHeader(AppStrings.goalsAndCards),
        const SizedBox(height: 4),
        Text(AppStrings.goalsAndCardsHint, style: TextStyle(color: p.muted)),
        const SizedBox(height: 10),
        if (_events.isNotEmpty)
          Card(
            child: Column(
              children: [
                for (final (i, e) in _events.indexed)
                  ListTile(
                    dense: true,
                    leading: IconTile(icon: eventIcon(e.kind), size: 32),
                    title: Text(e.playerName.isEmpty ? AppStrings.unknownPlayer : e.playerName,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text([
                      AppStrings.eventKindLabel(e.kind),
                      page.teamName(e.teamId),
                      if (e.minute != null) "${e.minute}'",
                    ].join(' · ')),
                    trailing: IconButton(
                      tooltip: AppStrings.remove,
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => _removeEvent(i),
                    ),
                  ),
              ],
            ),
          ),
        if (scorersMissing) ...[
          const SizedBox(height: 8),
          InfoNote(icon: Icons.info_outline_rounded, text: AppStrings.scorersDontAddUp(homeGoals, awayGoals)),
        ],
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final kind in MatchEventKind.all)
              ActionChip(
                avatar: Icon(eventIcon(kind), size: 18),
                label: Text(AppStrings.eventKindLabel(kind)),
                onPressed: () => _addEvent(kind),
              ),
          ],
        ),
        const SizedBox(height: 20),
        TextField(
          controller: _notes,
          maxLength: 500,
          minLines: 1,
          maxLines: 3,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(labelText: AppStrings.matchNotes, hintText: AppStrings.matchNotesHint),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          FormError(_error!),
        ],
        const SizedBox(height: 16),
        PrimaryButton(label: AppStrings.saveResult, isLoading: _saving, onPressed: _save),
      ],
    );
  }
}

/// A goal or card: the team, the player (from the squad, or a name) and the minute.
class _EventSheet extends StatefulWidget {
  final TournamentPage page;
  final TournamentMatch match;
  final String kind;

  const _EventSheet({required this.page, required this.match, required this.kind});

  @override
  State<_EventSheet> createState() => _EventSheetState();
}

class _EventSheetState extends State<_EventSheet> {
  late String _teamId = widget.match.homeTeamId!;
  String? _playerId;
  final _name = TextEditingController();
  final _minute = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _minute.dispose();
    super.dispose();
  }

  List<TournamentPlayer> get _squad => widget.page.team(_teamId)?.players ?? const [];

  void _add() {
    final player = _squad.where((p) => p.id == _playerId).firstOrNull;
    final name = player?.name ?? _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = AppStrings.choosePlayer);
      return;
    }
    final minute = int.tryParse(_minute.text.trim());
    Navigator.pop(
      context,
      MatchEvent(teamId: _teamId, playerId: player?.id, playerName: name, kind: widget.kind, minute: minute),
    );
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.match;
    final squad = _squad;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(24, 0, 24, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetTitle(AppStrings.eventKindLabel(widget.kind)),
          const SizedBox(height: 8),
          SegmentedButton<String>(
            segments: [
              for (final (id, home) in [(m.homeTeamId!, true), (m.awayTeamId!, false)])
                ButtonSegment(
                    value: id, label: Text(widget.page.sideLabel(m, home: home), overflow: TextOverflow.ellipsis)),
            ],
            selected: {_teamId},
            onSelectionChanged: (s) => setState(() {
              _teamId = s.first;
              _playerId = null;
            }),
          ),
          if (widget.kind == MatchEventKind.ownGoal) ...[
            const SizedBox(height: 8),
            Text(AppStrings.ownGoalHint, style: TextStyle(color: context.palette.muted)),
          ],
          const SizedBox(height: 16),
          if (squad.isNotEmpty)
            DropdownButtonFormField<String?>(
              key: ValueKey(_teamId),
              initialValue: _playerId,
              isExpanded: true,
              decoration: const InputDecoration(label: RequiredLabel(AppStrings.player)),
              items: [
                for (final p in squad) DropdownMenuItem<String?>(value: p.id, child: Text(p.label)),
                const DropdownMenuItem<String?>(value: null, child: Text(AppStrings.someoneElse)),
              ],
              onChanged: (id) => setState(() => _playerId = id),
            ),
          if (squad.isEmpty || _playerId == null) ...[
            const SizedBox(height: 16),
            TextField(
              controller: _name,
              maxLength: 80,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                label: const RequiredLabel(AppStrings.playerName),
                errorText: _error,
              ),
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
            ),
          ],
          TextField(
            controller: _minute,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(3)],
            decoration: const InputDecoration(labelText: AppStrings.minuteOptional),
          ),
          const SizedBox(height: 16),
          FilledButton(onPressed: _add, child: const Text(AppStrings.add)),
        ],
      ),
    );
  }
}
