import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../core/constants/app_constants.dart';
import '../../../core/router/route_names.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/error_messages.dart';
import '../../../core/utils/launcher_utils.dart';
import '../../../core/utils/price_utils.dart';
import '../../../shared/models/tournament_team.dart';
import '../../../shared/widgets/async_view.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/info_note.dart';
import '../../../shared/widgets/photo_picker.dart';
import '../../../shared/widgets/section_header.dart';
import '../../../shared/widgets/text_dialog.dart';
import '../../../web/web_widgets.dart';
import '../../auth/data/auth_repository.dart';
import '../../grounds/widgets/fact_row.dart';
import '../data/tournament_repository.dart';
import '../providers/tournament_page.dart';
import '../providers/tournament_providers.dart';
import '../widgets/team_sheets.dart';
import '../widgets/tournament_widgets.dart';

/// A team's page
/// Purpose: Everyone sees a team's squad, its matches and who is suspended.
/// The player who registered it also sees where its entry stands and what
/// it has paid, and changes or withdraws it; the manager answers the entry,
/// records payments and calls the captain.
/// Backend: tournament_team_directory and tournament_players for everyone;
/// tournament_teams and tournament_payments for the team and the manager;
/// set_team_status, set_team_payment_ref, record_team_payment.
/// Done when: An approved, paid team shows as confirmed on the tournament.
class TournamentTeamScreen extends ConsumerWidget {
  final String tournamentId;
  final String teamId;

  const TournamentTeamScreen({super.key, required this.tournamentId, required this.teamId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final loggedIn = ref.watch(authRepositoryProvider).isLoggedIn;
    final page = ref.watch(tournamentPageProvider(tournamentId));
    // With its contacts and fees, for the team itself and the manager.
    final full = loggedIn ? ref.watch(teamProvider(teamId)) : const AsyncData<TournamentTeam?>(null);
    return Scaffold(
      appBar: AppBar(title: Text(full.valueOrNull?.name ?? page.valueOrNull?.team(teamId)?.name ?? '')),
      body: SafeArea(
        child: AsyncView(
          value: page,
          onRetry: () => ref.invalidate(tournamentPageProvider(tournamentId)),
          data: (page) {
            if (full.isLoading && !full.hasValue) return const Center(child: CircularProgressIndicator());
            final team = full.valueOrNull ?? page?.team(teamId);
            if (page == null || team == null) {
              return const EmptyState(icon: Icons.groups_outlined, message: AppStrings.teamNotFound);
            }
            return RefreshIndicator(
              onRefresh: () {
                ref.invalidate(teamProvider(teamId));
                ref.invalidate(teamPlayersProvider(teamId));
                ref.invalidate(teamPaymentsProvider(teamId));
                return ref.refresh(tournamentPageProvider(tournamentId).future);
              },
              child: _TeamView(
                page: page,
                team: team,
                isMine: team.registeredBy != null && team.registeredBy == ref.watch(authRepositoryProvider).userId,
                hasDetails: full.valueOrNull != null,
              ),
            );
          },
        ),
      ),
    );
  }
}

class _TeamView extends ConsumerWidget {
  final TournamentPage page;
  final TournamentTeam team;
  final bool isMine;
  final bool hasDetails; // its contacts, fees and squad came with it

  const _TeamView({required this.page, required this.team, required this.isMine, required this.hasDetails});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = page.tournament;
    final p = context.palette;
    final players = hasDetails ? team.players : ref.watch(teamPlayersProvider(team.id)).valueOrNull ?? const [];
    final matches = page.matchesOf(team.id);
    final banned = [
      for (final s in page.suspensions)
        if (s.teamId == team.id && !(page.match(s.matchId)?.isCompleted ?? true)) s,
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
      children: [
        _TeamHero(
          page: page,
          team: team,
          showStatus: hasDetails,
          canChangeLogo: page.canManage || (isMine && team.isActive),
        ),
        SizedBox(height: hasDetails ? 16 : Space.section),
        // A wide browser window: the entry beside the squad and fixtures.
        ...webColumns(context, [
          if (hasDetails) _EntryCard(page: page, team: team, isMine: isMine),
          if (banned.isNotEmpty) ...[
            if (hasDetails) const SizedBox(height: Space.section),
            const SectionHeader(AppStrings.suspended),
            const SizedBox(height: 10),
            for (final s in banned)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: InfoNote(
                  icon: Icons.block_rounded,
                  iconColor: p.danger,
                  text: AppStrings.suspensionLine(s.playerName, s.matchNumber, forRed: s.forRed),
                ),
              ),
          ],
        ], [
          SectionHeader(AppStrings.squadCount(players.length)),
          const SizedBox(height: 10),
          Card(
            child: players.isEmpty
                ? const ListTile(title: Text(AppStrings.noSquadYet))
                : Column(
                    children: [
                      for (final player in players)
                        ListTile(
                          dense: true,
                          leading: CircleAvatar(
                            radius: 16,
                            backgroundColor: p.brandTint,
                            child: Text(player.shirtNumber?.toString() ?? '–',
                                style: TextStyle(color: p.onBrandTint, fontWeight: FontWeight.w800)),
                          ),
                          title: Text(player.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                          trailing: player.isGoalkeeper ? Text(AppStrings.goalkeeperShort, style: TextStyle(color: p.muted)) : null,
                        ),
                    ],
                  ),
          ),
          if (matches.isNotEmpty) ...[
            const SizedBox(height: Space.section),
            const SectionHeader(AppStrings.fixtures),
            const SizedBox(height: 10),
            for (final m in matches) ...[
              MatchTile(
                page: page,
                match: m,
                showDay: true,
                onTap: () => context.push(Routes.tournamentMatchFor(t.id, m.id)),
              ),
              const SizedBox(height: 8),
            ],
          ],
        ]),
      ],
    );
  }
}

/// The top of a team's page, on the tournament's colours: its logo, name,
/// tournament and group, where its entry stands, and how it has played.
class _TeamHero extends StatelessWidget {
  final TournamentPage page;
  final TournamentTeam team;
  final bool showStatus;
  final bool canChangeLogo;

  const _TeamHero({required this.page, required this.team, required this.showStatus, required this.canChangeLogo});

  @override
  Widget build(BuildContext context) {
    final t = page.tournament;
    final group = page.group(team.groupId);
    final matches = page.matchesOf(team.id);
    final played = [for (final m in matches) if (m.isCompleted) m];
    final won = played.where((m) => m.winnerTeamId == team.id).length;
    final goals = played.fold(0, (sum, m) => sum + ((m.homeTeamId == team.id ? m.homeScore : m.awayScore) ?? 0));
    return ClipRRect(
      borderRadius: BorderRadius.circular(Radii.xl),
      child: Stack(
        children: [
          Positioned.fill(child: TournamentCover(url: t.bannerUrl, scrim: true, showTrophy: false)),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 20, 18, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    _TeamBadge(page: page, team: team, canChange: canChangeLogo),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            team.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.3,
                                ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            [t.name, if (group != null) AppStrings.groupName(group.name)].join(' · '),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: Colors.white.withValues(alpha: 0.86)),
                          ),
                          if (showStatus) ...[
                            const SizedBox(height: 8),
                            TeamStatusPill(team: team, tournament: t),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                if (matches.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: StatTile(
                          onHero: true,
                          icon: Icons.sports_soccer_rounded,
                          label: AppStrings.matchesLabel,
                          value: '${played.length}/${matches.length}',
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: StatTile(
                          onHero: true,
                          icon: Icons.emoji_events_outlined,
                          label: AppStrings.wonLabel,
                          value: '$won',
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: StatTile(
                          onHero: true,
                          icon: Icons.sports_score_rounded,
                          label: AppStrings.goalsFor,
                          value: '$goals',
                        ),
                      ),
                    ],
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

/// The team's logo; its manager (or its own player while the entry stands)
/// taps the camera to change it.
class _TeamBadge extends ConsumerStatefulWidget {
  final TournamentPage page;
  final TournamentTeam team;
  final bool canChange;

  const _TeamBadge({required this.page, required this.team, required this.canChange});

  @override
  ConsumerState<_TeamBadge> createState() => _TeamBadgeState();
}

class _TeamBadgeState extends ConsumerState<_TeamBadge> {
  bool _saving = false;

  Future<void> _change() async {
    final picked = await pickPhoto(context);
    if (picked == null || !mounted) return;
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final repo = ref.read(tournamentRepositoryProvider);
      await repo.setTeamLogo(widget.team.id, await repo.uploadFile(picked));
      ref.invalidate(teamProvider(widget.team.id));
      ref.invalidate(tournamentPageProvider(widget.page.tournament.id));
      ref.invalidate(myTeamProvider(widget.page.tournament.id));
      messenger.showSnackBar(const SnackBar(content: Text(AppStrings.teamLogoSaved)));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(ErrorMessages.from(e))));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final logo = Container(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2.5),
        boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 16, offset: Offset(0, 6))],
      ),
      child: TeamLogo(team: widget.team, size: 72),
    );
    if (!widget.canChange) return logo;
    return Semantics(
      button: true,
      label: AppStrings.changeTeamLogo,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: _saving ? null : _change,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            logo,
            if (_saving)
              const Positioned.fill(child: Center(child: CircularProgressIndicator(strokeWidth: 2.5))),
            Positioned(
              right: -2,
              bottom: -2,
              child: Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: p.brand,
                  shape: BoxShape.circle,
                  border: Border.all(color: p.surface, width: 2.5),
                ),
                child: Icon(Icons.photo_camera_rounded, size: 14, color: p.onBrand),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Where the entry stands: the manager's answer, the captain, the fee and
/// what's been paid, and what the team or the manager can do about it.
class _EntryCard extends ConsumerStatefulWidget {
  final TournamentPage page;
  final TournamentTeam team;
  final bool isMine;

  const _EntryCard({required this.page, required this.team, required this.isMine});

  @override
  ConsumerState<_EntryCard> createState() => _EntryCardState();
}

class _EntryCardState extends ConsumerState<_EntryCard> {
  bool _saving = false;

  void _refresh() {
    ref.invalidate(teamProvider(widget.team.id));
    ref.invalidate(teamPaymentsProvider(widget.team.id));
    ref.invalidate(tournamentPageProvider(widget.page.tournament.id));
    ref.invalidate(myTeamProvider(widget.page.tournament.id));
    ref.invalidate(tournamentsProvider);
  }

  Future<void> _run(Future<void> Function() action, {String? done}) async {
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await action();
      _refresh();
      if (done != null) messenger.showSnackBar(SnackBar(content: Text(done)));
    } catch (e) {
      messenger.showSnackBar(SnackBar(
        content: Text(switch (e) {
          PostgrestException(code: 'KH409') => AppStrings.tournamentFull(widget.page.tournament.maxTeams),
          PostgrestException(code: '23505') => AppStrings.teamNameTaken,
          _ => ErrorMessages.from(e),
        }),
      ));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _answer() async {
    final status = await showTeamStatusSheet(context, current: widget.team.status);
    if (status == null || !mounted) return;
    final note = await showTextDialog(
      context,
      title: AppStrings.noteToTeamTitle,
      hint: AppStrings.noteToTeamHint,
      confirmLabel: AppStrings.teamStatusAction(status),
    );
    if (note == null) return;
    await _run(
      () => ref.read(tournamentRepositoryProvider).setTeamStatus(widget.team.id, status, note: note),
      done: AppStrings.teamStatusSaved(status),
    );
  }

  Future<void> _withdraw() async {
    final ok = await confirm(
      context,
      title: AppStrings.withdrawTitle,
      message: AppStrings.withdrawMessage,
      confirmLabel: AppStrings.withdraw,
      destructive: true,
    );
    if (!ok) return;
    await _run(
      () => ref.read(tournamentRepositoryProvider).setTeamStatus(widget.team.id, TeamStatus.withdrawn),
      done: AppStrings.withdrawn,
    );
  }

  Future<void> _paymentReference() async {
    final reference = await showTextDialog(
      context,
      title: AppStrings.journalNumber,
      hint: AppStrings.journalNumberHint,
      confirmLabel: AppStrings.save,
      initialText: widget.team.paymentReference,
      maxLength: 60,
    );
    if (reference == null) return;
    await _run(
      () => ref.read(tournamentRepositoryProvider).setPaymentReference(widget.team.id, reference.isEmpty ? null : reference),
      done: AppStrings.paymentReferenceSaved,
    );
  }

  @override
  Widget build(BuildContext context) {
    final page = widget.page;
    final t = page.tournament;
    final team = widget.team;
    final p = context.palette;
    final manage = page.canManage;
    final note = team.statusNote?.trim() ?? '';
    final phone = team.captainPhone;
    final payments = ref.watch(teamPaymentsProvider(team.id)).valueOrNull ?? const <TeamPayment>[];
    final canEdit = manage || (widget.isMine && team.isActive && t.registrationOpen());

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(AppStrings.entry, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            const SizedBox(height: 10),
            if (note.isNotEmpty) ...[
              MessageBox(title: AppStrings.organiserSays, message: note),
              const SizedBox(height: 10),
            ],
            if (widget.isMine && team.isPending)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(AppStrings.entryWaitingHint, style: TextStyle(color: p.inkSoft)),
              ),
            FactRow(icon: Icons.person_outline, label: AppStrings.captain, value: team.captainName ?? ''),
            if (phone != null) FactRow(icon: Icons.phone_outlined, label: AppStrings.phone, value: phone),
            if ((team.captainEmail ?? '').isNotEmpty)
              FactRow(icon: Icons.mail_outline_rounded, label: AppStrings.email, value: team.captainEmail!),
            FactRow(
              icon: Icons.how_to_reg_outlined,
              label: AppStrings.registeredLabel,
              value: team.addedByManager ? AppStrings.addedByOrganiser : AppStrings.shortDate(team.createdAt),
            ),
            if (team.feeDueNu > 0) ...[
              FactRow(
                icon: Icons.payments_outlined,
                label: AppStrings.feeLabel,
                value: [
                  AppStrings.paidOf(team.paidNu, team.feeDueNu),
                  AppStrings.paymentStateLabel(team.paymentState),
                ].join(' · '),
              ),
              if ((team.paymentReference ?? '').isNotEmpty)
                FactRow(icon: Icons.receipt_long_outlined, label: AppStrings.journalNumber, value: team.paymentReference!),
              for (final pay in payments)
                Padding(
                  padding: const EdgeInsets.only(left: 46, bottom: 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          [
                            PriceUtils.nu(pay.amountNu),
                            AppStrings.billingMethodLabel(pay.method),
                            AppStrings.shortDate(pay.createdAt),
                            if ((pay.reference ?? '').isNotEmpty) pay.reference!,
                          ].join(' · '),
                          style: TextStyle(color: p.inkSoft),
                        ),
                      ),
                      if (manage)
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: AppStrings.removePayment,
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: _saving
                              ? null
                              : () async {
                                  final ok = await confirm(context,
                                      title: AppStrings.removePaymentTitle,
                                      confirmLabel: AppStrings.removePayment,
                                      destructive: true);
                                  if (ok) {
                                    await _run(() => ref.read(tournamentRepositoryProvider).removePayment(pay.id));
                                  }
                                },
                        ),
                    ],
                  ),
                ),
            ],
            const SizedBox(height: 8),
            if (_saving)
              const Center(child: Padding(padding: EdgeInsets.all(8), child: CircularProgressIndicator()))
            else ...[
              if (manage) ...[
                FilledButton.icon(
                  icon: const Icon(Icons.rule_rounded),
                  label: const Text(AppStrings.answerEntry),
                  onPressed: _answer,
                ),
                if (team.owedNu > 0 || t.fees.any((f) => f.optional && !team.feeIds.contains(f.id))) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.add_card_outlined),
                    label: const Text(AppStrings.recordPayment),
                    onPressed: () async {
                      final done = await showRecordPaymentSheet(context, team: team, tournament: t);
                      if (done == true) _refresh();
                    },
                  ),
                ],
                if (phone != null) ...[
                  const SizedBox(height: 8),
                  if (LauncherUtils.canCall)
                    OutlinedButton.icon(
                      icon: const Icon(Icons.call_outlined),
                      label: const Text(AppStrings.callCaptain),
                      onPressed: () => LauncherUtils.call(phone),
                    )
                  else
                    OutlinedButton.icon(
                      icon: const Icon(Icons.chat_outlined),
                      label: const Text(AppStrings.whatsappCaptain),
                      onPressed: () => LauncherUtils.whatsapp(phone),
                    ),
                ],
              ],
              if (widget.isMine && !manage && team.isActive && team.feeDueNu > team.paidNu) ...[
                OutlinedButton.icon(
                  icon: const Icon(Icons.receipt_long_outlined),
                  label: Text((team.paymentReference ?? '').isEmpty ? AppStrings.addJournalNumber : AppStrings.changeJournalNumber),
                  onPressed: _paymentReference,
                ),
                const SizedBox(height: 8),
              ],
              if (canEdit)
                WebNarrow(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text(AppStrings.editEntry),
                    onPressed: () => context.push(Routes.registerTeamFor(t.id, teamId: team.id)),
                  ),
                ),
              if (widget.isMine && !manage && team.isActive) ...[
                const SizedBox(height: 4),
                TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: p.danger),
                  icon: const Icon(Icons.logout_rounded),
                  label: const Text(AppStrings.withdraw),
                  onPressed: _withdraw,
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}
