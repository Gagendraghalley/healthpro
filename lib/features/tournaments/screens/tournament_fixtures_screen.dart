import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../core/constants/app_constants.dart';
import '../../../core/router/route_names.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/bhutan_time.dart';
import '../../../core/utils/error_messages.dart';
import '../../../shared/models/tournament_match.dart';
import '../../../shared/widgets/async_view.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/form_error.dart';
import '../../../shared/widgets/info_note.dart';
import '../../../web/web_widgets.dart';
import '../data/tournament_repository.dart';
import '../logic/draw.dart';
import '../logic/fixture_plan.dart';
import '../widgets/match_sheets.dart';
import '../providers/tournament_page.dart';
import '../providers/tournament_providers.dart';
import '../widgets/tournament_widgets.dart';

/// Fixtures and results (the manager)
/// Purpose: Plans every match at once, with its ground and kick-off, over
/// the tournament's days and grounds, around what's booked there already,
/// with breaks between matches and rest for each team; knockouts wait for
/// the groups and matches they come from. The manager looks the plan over,
/// then publishes it: the teams are told and the time is blocked on the
/// grounds. After that, each match is moved, swapped or given its result
/// from its own page.
/// Backend: tournament_busy_times, then save_fixtures.
/// Done when: Every match has a time and a ground, and teams can see them.
class TournamentFixturesScreen extends ConsumerWidget {
  final String tournamentId;

  const TournamentFixturesScreen({super.key, required this.tournamentId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.fixturesAndResults)),
      body: SafeArea(
        child: AsyncView(
          value: ref.watch(tournamentPageProvider(tournamentId)),
          onRetry: () => ref.invalidate(tournamentPageProvider(tournamentId)),
          data: (page) => page == null || !page.canManage
              ? const EmptyState(icon: tournamentIcon, message: AppStrings.tournamentNotFound)
              : _Fixtures(page: page),
        ),
      ),
    );
  }
}

class _Fixtures extends ConsumerStatefulWidget {
  final TournamentPage page;

  const _Fixtures({required this.page});

  @override
  ConsumerState<_Fixtures> createState() => _FixturesState();
}

class _FixturesState extends ConsumerState<_Fixtures> {
  ScheduleResult? _plan; // planned, not saved yet
  bool _working = false;
  String? _error;

  /// Why fixtures can't be planned yet, or null.
  String? get _notReady {
    final page = widget.page;
    final t = page.tournament;
    if (!t.isPublished) return AppStrings.publishBeforeFixtures;
    if (t.pitches.isEmpty) return AppStrings.chooseAGround;
    if (t.hasGroups) {
      if (page.groups.isEmpty) return AppStrings.drawGroupsFirst;
      if (page.groups.any((g) => g.teamIds.length < 2)) return AppStrings.groupNeedsTwo;
    } else if (page.confirmedTeams.length < 2) {
      return AppStrings.needTwoTeams;
    }
    return null;
  }

  /// Group matches whose teams aren't in that group any more: the groups
  /// changed after the fixtures were made.
  bool get _stale {
    final page = widget.page;
    return page.matches.any((m) =>
        m.stage == MatchStage.group &&
        [m.homeTeamId, m.awayTeamId].any((id) => id != null && !(page.group(m.groupId)?.teamIds.contains(id) ?? false)));
  }

  Future<void> _makePlan() async {
    setState(() {
      _working = true;
      _error = null;
    });
    final page = widget.page;
    final t = page.tournament;
    try {
      final busy = await ref.read(tournamentRepositoryProvider).getBusyTimes(t.id, t.startsOn, t.endsOn);
      final teams = page.confirmedTeams;
      final planned = FixturePlan.build(
        t,
        groups: page.groups,
        teams: t.format == TournamentFormat.knockout
            ? TournamentDraw.knockoutOrder([for (final x in teams) (id: x.id, seed: x.seed)])
            : [for (final x in teams) x.id],
      );
      setState(() => _plan = FixtureScheduler.schedule(t, planned, busy: busy));
    } catch (e) {
      setState(() => _error = ErrorMessages.from(e));
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  /// A planned match moved by hand, before the plan is published.
  void _applyMove(int number, MatchMove move) {
    final plan = _plan;
    if (plan == null) return;
    final matches = [
      for (final m in plan.matches)
        if (m.number != number)
          m
        else if (move.startsAt == null)
          m.copyWith(clearTime: true, groundId: move.groundId)
        else
          m.copyWith(groundId: move.groundId, startsAt: move.startsAt, endsAt: move.endsAt),
    ]..sort(TournamentMatch.byTime);
    setState(() => _plan = ScheduleResult(matches, matches.where((m) => m.startsAt == null).length));
  }

  /// Changes a planned match's day, time or ground (nothing is saved yet).
  Future<void> _editPlanned(TournamentPage preview, TournamentMatch m) =>
      showMoveMatchSheet(context, page: preview, match: m, onMove: (move) async => _applyMove(m.number, move));

  /// Changes a published match's day, time or ground: saved, and its teams told.
  Future<void> _editSaved(TournamentMatch m) async {
    final done = await showMoveMatchSheet(context, page: widget.page, match: m);
    if (done == true) ref.invalidate(tournamentPageProvider(widget.page.tournament.id));
  }

  Future<void> _publish() async {
    final plan = _plan;
    if (plan == null || plan.matches.every((m) => m.startsAt == null)) return;
    final ok = await confirm(
      context,
      title: AppStrings.publishFixturesTitle,
      message: plan.complete ? AppStrings.publishFixturesMessage : AppStrings.publishUntimed(plan.unscheduled),
      confirmLabel: AppStrings.publishFixtures,
    );
    if (!ok || !mounted) return;
    setState(() {
      _working = true;
      _error = null;
    });
    final t = widget.page.tournament;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final count = await ref.read(tournamentRepositoryProvider).saveFixtures(t.id, plan.matches);
      ref.invalidate(tournamentPageProvider(t.id));
      setState(() => _plan = null);
      messenger.showSnackBar(SnackBar(content: Text(AppStrings.fixturesPublished(count))));
    } catch (e) {
      if (mounted) {
        setState(() => _error = switch (e) {
              PostgrestException(code: '23P01' || 'KH409', :final message) => message,
              _ => ErrorMessages.from(e),
            });
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final page = widget.page;
    final t = page.tournament;
    final p = context.palette;
    final plan = _plan;
    final notReady = _notReady;
    final hasResults = page.hasResults;
    final shown = plan?.matches ?? page.matches;
    // The plan uses the saved page for team names and grounds.
    final preview = TournamentPage(
      tournament: t,
      canManage: true,
      teams: page.teams,
      groups: page.groups,
      matches: shown,
      officials: page.officials,
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      children: [
        if (notReady != null && page.matches.isEmpty) ...[
          InfoNote(icon: Icons.info_outline_rounded, text: notReady),
          if (t.hasGroups && page.groups.isEmpty && t.isPublished) ...[
            const SizedBox(height: 12),
            WebNarrow(
              child: OutlinedButton(
                onPressed: () => context.push(Routes.tournamentGroupsFor(t.id)),
                child: const Text(AppStrings.groupsAndDraw),
              ),
            ),
          ],
        ] else if (plan == null) ...[
          InfoNote(
            icon: Icons.event_note_outlined,
            text: page.matches.isEmpty
                ? AppStrings.planFixturesHint(t.matchLength.inMinutes, t.breakMinutes, t.restMinutes)
                : hasResults
                    ? AppStrings.fixturesLockedHint
                    : AppStrings.fixturesSavedHint,
          ),
          if (_stale && !hasResults) ...[
            const SizedBox(height: 10),
            InfoNote(icon: Icons.warning_amber_rounded, iconColor: p.danger, text: AppStrings.fixturesStale),
          ],
          if (!hasResults && notReady == null) ...[
            const SizedBox(height: 12),
            FilledButton.icon(
              icon: _working
                  ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.auto_awesome_rounded),
              label: Text(page.matches.isEmpty ? AppStrings.planFixtures : AppStrings.planAgain),
              onPressed: _working ? null : _makePlan,
            ),
          ],
        ] else ...[
          InfoNote(
            icon: plan.complete ? Icons.check_circle_outline_rounded : Icons.warning_amber_rounded,
            iconColor: plan.complete ? p.success : p.danger,
            text: plan.complete
                ? AppStrings.planSummary(plan.matches.length, {
                    for (final m in plan.matches)
                      if (m.startsAt != null) BhutanTime.dayOf(m.startsAt!),
                  }.length)
                : AppStrings.planDoesntFit(plan.unscheduled),
          ),
          const SizedBox(height: 10),
          const InfoNote(icon: Icons.edit_calendar_outlined, text: AppStrings.planEditHint),
          const SizedBox(height: 12),
          if (plan.matches.any((m) => m.startsAt != null))
            FilledButton.icon(
              icon: _working
                  ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.publish_rounded),
              label: const Text(AppStrings.publishFixtures),
              onPressed: _working ? null : _publish,
            ),
          TextButton(
            onPressed: _working ? null : () => setState(() => _plan = null),
            child: const Text(AppStrings.discardPlan),
          ),
        ],
        if (_error != null) ...[
          const SizedBox(height: 12),
          FormError(_error!),
        ],
        const SizedBox(height: 20),
        ..._byDay(context, preview, shown, planned: plan != null),
      ],
    );
  }

  /// The matches by day, those without a time last. A planned match opens
  /// to be moved; a published one opens its page, and its calendar button
  /// moves it (not once it's played).
  List<Widget> _byDay(BuildContext context, TournamentPage page, List<TournamentMatch> matches, {required bool planned}) {
    final days = <DateTime?, List<TournamentMatch>>{};
    for (final m in matches) {
      days.putIfAbsent(m.startsAt == null ? null : BhutanTime.dayOf(m.startsAt!), () => []).add(m);
    }
    final today = BhutanTime.today();
    return [
      for (final MapEntry(key: day, value: list) in days.entries) ...[
        DayHeader(
          label: day == null ? AppStrings.timeToBeConfirmed : AppStrings.dayLabel(day),
          count: list.length,
          today: day == today,
        ),
        const SizedBox(height: 10),
        for (final m in list) ...[
          MatchTile(
            page: page,
            match: m,
            onTap: planned
                ? () => _editPlanned(page, m)
                : () => context.push(Routes.tournamentMatchFor(page.tournament.id, m.id)),
            onEdit: planned
                ? () => _editPlanned(page, m)
                : m.isCompleted
                    ? null
                    : () => _editSaved(m),
          ),
          const SizedBox(height: 10),
        ],
        const SizedBox(height: 14),
      ],
    ];
  }
}
