import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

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
import '../../../shared/widgets/icon_tile.dart';
import '../../../shared/widgets/info_note.dart';
import '../../../shared/widgets/section_header.dart';
import '../../grounds/widgets/fact_row.dart';
import '../data/tournament_repository.dart';
import '../logic/knockout_filler.dart';
import '../providers/tournament_page.dart';
import '../providers/tournament_providers.dart';
import '../widgets/match_sheets.dart';
import '../widgets/tournament_widgets.dart';

/// A match's page
/// Purpose: When and where a match is, who plays, its score, goals, cards
/// and officials, and who is suspended for it. Its manager enters the
/// result, moves or postpones it, swaps it with another, chooses a knockout
/// team nothing decides, and assigns its officials.
/// Backend: Reads the tournament's matches; update_match, swap_matches,
/// clear_match_result.
/// Done when: Teams see the right time, and the result once it's played.
class TournamentMatchScreen extends ConsumerWidget {
  final String tournamentId;
  final String matchId;

  const TournamentMatchScreen({super.key, required this.tournamentId, required this.matchId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final page = ref.watch(tournamentPageProvider(tournamentId));
    final match = page.valueOrNull?.match(matchId);
    return Scaffold(
      appBar: AppBar(title: Text(match == null ? '' : AppStrings.matchNumber(match.number))),
      body: SafeArea(
        child: AsyncView(
          value: page,
          onRetry: () => ref.invalidate(tournamentPageProvider(tournamentId)),
          data: (page) {
            final match = page?.match(matchId);
            if (page == null || match == null) {
              return const EmptyState(icon: Icons.sports_soccer_outlined, message: AppStrings.matchNotFound);
            }
            return RefreshIndicator(
              onRefresh: () => ref.refresh(tournamentPageProvider(tournamentId).future),
              child: _MatchView(page: page, match: match),
            );
          },
        ),
      ),
    );
  }
}

class _MatchView extends ConsumerStatefulWidget {
  final TournamentPage page;
  final TournamentMatch match;

  const _MatchView({required this.page, required this.match});

  @override
  ConsumerState<_MatchView> createState() => _MatchViewState();
}

class _MatchViewState extends ConsumerState<_MatchView> {
  bool _saving = false;

  Future<void> _run(Future<void> Function() action, {String? done}) async {
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await action();
      ref.invalidate(tournamentPageProvider(widget.page.tournament.id));
      if (done != null) messenger.showSnackBar(SnackBar(content: Text(done)));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(ErrorMessages.from(e))));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _clearResult() async {
    final ok = await confirm(
      context,
      title: AppStrings.clearResultTitle,
      message: AppStrings.clearResultMessage,
      confirmLabel: AppStrings.clearResult,
      destructive: true,
    );
    if (!ok) return;
    final page = widget.page;
    final cleared = widget.match.copyWith(status: MatchStatus.scheduled, clearResult: true);
    await _run(
      () => ref.read(tournamentRepositoryProvider).clearResult(widget.match.id, fills: page.fillsWith(cleared)),
      done: AppStrings.resultCleared,
    );
  }

  /// A knockout place the manager chooses: no source, or one nothing decides.
  bool _choosable(String? source) {
    final answer = KnockoutFiller.answer(MatchSource.parse(source), widget.page.matches, widget.page.groupTeams);
    return answer == null || answer is Undecided;
  }

  @override
  Widget build(BuildContext context) {
    final page = widget.page;
    final m = widget.match;
    final t = page.tournament;
    final p = context.palette;
    final officials = [for (final o in page.officials) if (m.officialIds.contains(o.id)) o];
    final banned = page.suspendedFor(m);
    final notes = m.notes?.trim() ?? '';

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
      children: [
        _MatchHero(page: page, match: m),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
            child: Column(
              children: [
                FactRow(
                  icon: Icons.event_outlined,
                  label: AppStrings.whenLabel,
                  value: m.startsAt == null ? AppStrings.timeToBeConfirmed : AppStrings.matchDayTime(m.startsAt!),
                ),
                if (t.pitch(m.groundId) case final pitch?)
                  FactRow(icon: Icons.place_outlined, label: AppStrings.whereLabel, value: pitch.groundName),
                if (officials.isNotEmpty)
                  FactRow(
                    icon: Icons.sports_outlined,
                    label: AppStrings.officials,
                    value: [for (final o in officials) '${o.name} (${AppStrings.officialRoleLabel(o.role)})'].join(', '),
                  ),
              ],
            ),
          ),
        ),
        if (notes.isNotEmpty) ...[
          const SizedBox(height: 4),
          MessageBox(title: AppStrings.notesLabel, message: notes),
        ],
        if (banned.isNotEmpty && !m.isCompleted) ...[
          const SizedBox(height: 12),
          InfoNote(
            icon: Icons.block_rounded,
            iconColor: p.danger,
            text: [
              AppStrings.suspendedForThisMatch,
              for (final s in banned) '${s.playerName} (${page.teamName(s.teamId)})',
            ].join('\n'),
          ),
        ],
        if (m.events.isNotEmpty) ...[
          const SizedBox(height: Space.section),
          const SectionHeader(AppStrings.goalsAndCards),
          const SizedBox(height: 10),
          Card(
            child: Column(
              children: [
                for (final e in m.events)
                  ListTile(
                    dense: true,
                    leading: IconTile(
                      icon: eventIcon(e.kind),
                      size: 32,
                      color: e.isCard
                          ? (e.kind == MatchEventKind.yellow ? p.gold : p.danger)
                          : p.success,
                    ),
                    title: Text(e.playerName.isEmpty ? AppStrings.unknownPlayer : e.playerName,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text([AppStrings.eventKindLabel(e.kind), page.teamName(e.teamId)].join(' · ')),
                    trailing: e.minute == null ? null : Text("${e.minute}'", style: const TextStyle(fontWeight: FontWeight.w700)),
                  ),
              ],
            ),
          ),
        ],
        if (page.canManage && !t.isCancelled) ...[
          const SizedBox(height: Space.section),
          const SectionHeader(AppStrings.runMatch),
          const SizedBox(height: 10),
          if (_saving)
            const Center(child: CircularProgressIndicator())
          else ...[
            if (!m.hasTeams)
              const InfoNote(icon: Icons.hourglass_empty_rounded, text: AppStrings.teamsNotKnownYet)
            else ...[
              // A result only once the match has kicked off.
              FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                icon: Icon(m.isCompleted ? Icons.edit_outlined : Icons.scoreboard_outlined),
                label: Text(m.isCompleted ? AppStrings.editResult : AppStrings.enterResult),
                onPressed: m.hasStarted() ? () => context.push(Routes.matchResultFor(t.id, m.id)) : null,
              ),
              if (!m.hasStarted()) ...[
                const SizedBox(height: 8),
                InfoNote(icon: Icons.schedule_rounded, text: resultWaitsFor(m)),
              ],
            ],
            const SizedBox(height: 10),
            _ToolGrid(
              tools: [
                if (!m.isCompleted) ...[
                  (
                    icon: Icons.edit_calendar_rounded,
                    label: AppStrings.moveMatch,
                    onTap: () async {
                      final done = await showMoveMatchSheet(context, page: page, match: m);
                      if (done == true) ref.invalidate(tournamentPageProvider(t.id));
                    },
                  ),
                  (
                    icon: Icons.swap_horiz_rounded,
                    label: AppStrings.swapMatch,
                    onTap: () async {
                      final other = await showSwapMatchSheet(context, page: page, match: m);
                      if (other != null) {
                        await _run(() => ref.read(tournamentRepositoryProvider).swapMatches(m.id, other.id),
                            done: AppStrings.matchesSwapped);
                      }
                    },
                  ),
                  if (m.isKnockout && (_choosable(m.homeSource) || _choosable(m.awaySource)))
                    (
                      icon: Icons.how_to_reg_rounded,
                      label: AppStrings.chooseTeams,
                      onTap: () async {
                        final done = await showMatchTeamsSheet(context, page: page, match: m);
                        if (done == true) ref.invalidate(tournamentPageProvider(t.id));
                      },
                    ),
                ],
                (
                  icon: Icons.sports_rounded,
                  label: AppStrings.assignOfficials,
                  onTap: () async {
                    final done = await showMatchOfficialsSheet(context, page: page, match: m);
                    if (done == true) ref.invalidate(tournamentPageProvider(t.id));
                  },
                ),
              ],
            ),
            if (m.isCompleted) ...[
              const SizedBox(height: 4),
              TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: p.danger),
                icon: const Icon(Icons.undo_rounded),
                label: const Text(AppStrings.clearResult),
                onPressed: _clearResult,
              ),
            ],
          ],
        ],
      ],
    );
  }
}

/// The match on the tournament's colours: its number and round, the two
/// teams either side of the score (or the kick-off), and any extra time.
class _MatchHero extends StatelessWidget {
  final TournamentPage page;
  final TournamentMatch match;

  const _MatchHero({required this.page, required this.match});

  @override
  Widget build(BuildContext context) {
    final m = match;
    final t = page.tournament;
    final start = m.startsAt;
    final white70 = Colors.white.withValues(alpha: 0.86);

    Widget side(bool home) {
      final teamId = home ? m.homeTeamId : m.awayTeamId;
      final result = m.resultFor(teamId);
      final won = result == SideResult.won;
      final lost = result == SideResult.lost;
      return Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(Radii.md),
          onTap: teamId == null ? null : () => context.push(Routes.tournamentTeamFor(t.id, teamId)),
          child: Opacity(
            opacity: lost ? 0.72 : 1,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
              child: Column(
                children: [
                  Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2.5),
                      boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 14, offset: Offset(0, 5))],
                    ),
                    child: TeamLogo(team: page.team(teamId), size: 60),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    page.sideLabel(m, home: home),
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: teamId == null ? white70 : Colors.white,
                      fontWeight: won ? FontWeight.w800 : FontWeight.w600,
                      fontSize: 15,
                    ),
                  ),
                  if (result != null) ...[
                    const SizedBox(height: 6),
                    ResultTag(result),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
    }

    final Widget centre;
    if (m.isCompleted) {
      centre = Column(
        children: [
          Text(
            '${m.homeScore} – ${m.awayScore}',
            style: const TextStyle(color: Colors.white, fontSize: 38, fontWeight: FontWeight.w900, letterSpacing: 0.5),
          ),
          const SizedBox(height: 6),
          GlassTag(
            label: m.wentToPenalties
                ? AppStrings.penaltiesShort(m.homePenalties!, m.awayPenalties!)
                : m.extraTime
                    ? AppStrings.afterExtraTimeShort
                    : AppStrings.fullTime,
          ),
        ],
      );
    } else if (start == null || m.isPostponed) {
      centre = Padding(
        padding: const EdgeInsets.only(top: 18),
        child: GlassTag(label: m.isPostponed ? AppStrings.postponed : AppStrings.tbc),
      );
    } else {
      centre = Column(
        children: [
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              AppStrings.clockTime(start),
              style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: -0.3),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            AppStrings.dayLabel(BhutanTime.dayOf(start)),
            textAlign: TextAlign.center,
            style: TextStyle(color: white70, fontWeight: FontWeight.w600, fontSize: 13),
          ),
        ],
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(Radii.xl),
      child: Stack(
        children: [
          Positioned.fill(child: TournamentCover(url: t.bannerUrl, scrim: true, showTrophy: false)),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 16, 12, 18),
            child: Column(
              children: [
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    GlassTag(icon: Icons.sports_soccer_rounded, label: AppStrings.matchNumber(m.number)),
                    GlassTag(label: page.stageLabel(m)),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    side(true),
                    SizedBox(width: 118, child: centre),
                    side(false),
                  ],
                ),
                if (m.isCompleted && (m.extraTime || m.wentToPenalties)) ...[
                  const SizedBox(height: 10),
                  Text(
                    AppStrings.afterExtraTime(extraTime: m.extraTime, homePens: m.homePenalties, awayPens: m.awayPenalties),
                    textAlign: TextAlign.center,
                    style: TextStyle(color: white70),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

typedef _Tool = ({IconData icon, String label, VoidCallback onTap});

/// The manager's tools for a match, two to a row.
class _ToolGrid extends StatelessWidget {
  final List<_Tool> tools;

  const _ToolGrid({required this.tools});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = (constraints.maxWidth - 10) / 2;
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final tool in tools)
              SizedBox(
                width: width,
                child: Material(
                  color: p.surface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(Radii.lg),
                    side: BorderSide(color: p.line),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: tool.onTap,
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          IconTile(icon: tool.icon, size: 36),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              tool.label,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w700, height: 1.2),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Why a match's result can't be entered yet: it has no time, or hasn't kicked off.
String resultWaitsFor(TournamentMatch m) =>
    m.isPostponed ? AppStrings.resultNeedsTime : AppStrings.resultAfterKickOff(m.startsAt!);
