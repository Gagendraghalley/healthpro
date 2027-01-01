import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:health_pro_core/health_pro_core.dart';

import '../data/gym_repository.dart';
import '../data/joining.dart';
import '../data/trainers.dart';
import '../gym_permissions.dart';
import '../gym_routes.dart';
import '../widgets/gym_widgets.dart';
import '../widgets/trainer_details.dart';
import '../widgets/trainer_widgets.dart';
import 'trainer_screens.dart' show pickTrainerSlots;

/// The gym's trainers, for its staff who check them: adding one themselves
/// (Add trainer: all their details, verified straight away), requests waiting
/// (their profile and certificates, to verify them or not), and the
/// verified ones with their week here (their times at other gyms only as
/// Not available), their attendance here (the desk scans their QR code when
/// they arrive) and their members here.
class GymTrainersScreen extends ConsumerStatefulWidget {
  final String venueId;

  /// The trainer to open, by their user id (a link's `?open=`).
  final String? openId;

  const GymTrainersScreen({super.key, required this.venueId, this.openId});

  @override
  ConsumerState<GymTrainersScreen> createState() => _GymTrainersScreenState();
}

class _GymTrainersScreenState extends ConsumerState<GymTrainersScreen> {
  /// The status shown; null for all of them.
  TrainerStatus? _filter;

  /// The table's order: those asking first, then ours, inactive, not verified.
  static const _order = [TrainerStatus.pending, TrainerStatus.verified, TrainerStatus.inactive, TrainerStatus.rejected];

  @override
  Widget build(BuildContext context) {
    final venueId = widget.venueId;
    return GymStaffPage(
      venueId: venueId,
      title: 'Trainers',
      permission: GymPermission.trainers,
      builder: (context, access) => OpenFromLink<GymTrainer>(
        id: widget.openId,
        items: ref.watch(gymTrainersProvider(venueId)).valueOrNull,
        idOf: (t) => t.profile.userId,
        open: (t) => _openTrainer(context, t, venueId),
        child: AppPage(
        title: 'Trainers',
        body: AsyncValueView<List<GymTrainer>>(
          value: ref.watch(gymTrainersProvider(venueId)),
          onRetry: () => ref.invalidate(gymTrainersProvider(venueId)),
          data: (all) {
            final list = [for (final s in _order) ...all.where((t) => t.status == s)];
            final rows = _filter == null ? list : list.where((t) => t.status == _filter).toList();
            return RefreshIndicator(
              onRefresh: () => ref.refresh(gymTrainersProvider(venueId).future),
              child: ListView(
                padding: pagePadding(context),
                children: [
                  PageActions(
                    text: 'Trainers who work here: verify them, their times and attendance.',
                    children: [
                      ButtonShortcut(
                        'N',
                        label: 'Add trainer',
                        child: FilledButton.icon(
                          onPressed: () => context.go(GymRoutes.addTrainerFor(venueId)),
                          style: FilledButton.styleFrom(minimumSize: PageActions.buttonSize),
                          icon: const Icon(Icons.person_add_alt_1_rounded, size: 20),
                          label: ShortcutLabel('Add trainer', 'N'),
                        ),
                      ),
                    ],
                  ),
                  _Notice(
                    icon: Icons.qr_code_scanner_rounded,
                    color: context.brand.accent,
                    text: 'Attendance: scan a trainer\'s Health Pro QR code at Check-in when they arrive, as for members. '
                        'Each service keeps its own record.',
                  ),
                  if (list.isEmpty)
                    EmptyState(
                      icon: Icons.sports_rounded,
                      title: 'No trainers yet',
message: 'Add your trainers here with their details and certificates. Trainers can also apply from '
                        'your service\'s page on Health Pro; you check their certificates and verify them here.',
                      actionLabel: 'Add trainer',
                      onAction: () => context.go(GymRoutes.addTrainerFor(venueId)),
                    ),
                  if (list.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    TabKeys(
                      tabs: [
                        for (final s in <TrainerStatus?>[null, ..._order])
                          PosCategoryTab(
                            label: s == null ? 'All' : s == TrainerStatus.pending ? 'Asking to train here' : s.label,
                            count: s == null ? list.length : list.where((t) => t.status == s).length,
                            selected: _filter == s,
                            onTap: () => setState(() => _filter = s),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (rows.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(16),
                        child: EmptyNote(icon: Icons.sports_rounded, art: Art3D.liftingWeights, message: 'No trainers here.'),
                      )
                    else
                      _TrainersTable(trainers: rows, venueId: venueId),
                  ],
                  const SizedBox(height: 24),
                ],
              ),
            );
          },
        ),
      ),
      ),
    );
  }
}

/// Shows a trainer's details and what can be done.
void _openTrainer(BuildContext context, GymTrainer t, String venueId) => showRowDetails(
      context,
      title: 'Trainer',
      // Watched, so a decision here shows straight away.
      builder: (context) => Consumer(builder: (context, ref, _) {
        final now = ref.watch(gymTrainersProvider(venueId)).valueOrNull?.where((x) => x.profile.userId == t.profile.userId);
        return _TrainerDetails(trainer: now?.firstOrNull ?? t, venueId: venueId);
      }),
    );

/// The trainers as a table; Open shows one's details and what can be done.
class _TrainersTable extends StatelessWidget {
  final List<GymTrainer> trainers;
  final String venueId;

  const _TrainersTable({required this.trainers, required this.venueId});

  void _open(BuildContext context, GymTrainer t) => _openTrainer(context, t, venueId);

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final today = BhutanTime.today();
    bool arrived(GymTrainer t) => uniqueTrainerAttendanceEntries(t.attendance).any((at) {
          final local = BhutanTime.toBhutan(at);
          return local.year == today.year && local.month == today.month && local.day == today.day;
        });
    Widget status(GymTrainer t) => StatusChip(
          label: t.status.label,
          color: t.status == TrainerStatus.verified
              ? brand.success
              : t.status == TrainerStatus.pending
                  ? brand.warning
                  : brand.muted,
          icon: t.status == TrainerStatus.verified
              ? Icons.verified_rounded
              : t.status == TrainerStatus.inactive
                  ? Icons.visibility_off_outlined
                  : Icons.schedule_rounded,
        );
    Widget muted(String text) => Text(text, style: TextStyle(color: brand.muted));
    return DataGrid<GymTrainer>(
      rows: trainers,
      noun: 'trainers',
      rowLabel: (t) => 'Open ${t.profile.name}',
      dimmed: (t) => t.status == TrainerStatus.inactive || t.status == TrainerStatus.rejected,
      onRowTap: (t) => _open(context, t),
      columns: [
        GridColumn(
          key: 'trainer',
          label: 'Trainer',
          flex: 4,
          sortBy: (t) => t.profile.name.toLowerCase(),
          cell: (context, t) {
            final p = t.profile;
            final headline = (p.headline ?? '').trim();
            final carry = [
              if (headline.isNotEmpty) headline,
              if (!DataGrid.shows(context, 'phone') && t.phone != null) t.phone!,
            ];
            return Row(
              children: [
                TrainerAvatar(name: p.name, photoUrl: t.photoUrl, size: 40),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(p.name,
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w700, color: brand.ink)),
                      if (carry.isNotEmpty)
                        Text(carry.join(' · '),
                            maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: brand.muted, fontSize: 13)),
                      if (!DataGrid.shows(context, 'status')) Padding(padding: const EdgeInsets.only(top: 4), child: status(t)),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
        GridColumn(
          key: 'phone',
          label: 'Phone',
          flex: 2,
          showFrom: 900,
          sortBy: (t) => t.phone ?? '',
          cell: (context, t) => t.phone == null
              ? muted('—')
              : Text(t.phone!, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: brand.body)),
        ),
        GridColumn(
          key: 'members',
          label: 'Members',
          flex: 2,
          showFrom: 760,
          sortBy: (t) => t.members,
          cell: (context, t) => t.status != TrainerStatus.verified
              ? muted('—')
              : Text('${t.members}', style: TextStyle(fontWeight: FontWeight.w700, color: brand.ink)),
        ),
        GridColumn(
          key: 'days',
          label: 'Days attended',
          flex: 2,
          showFrom: 1040,
          sortBy: (t) => trainerAttendanceDaysLast30(t.attendance, today),
          cell: (context, t) => t.status != TrainerStatus.verified
              ? muted('—')
              : Text('${trainerAttendanceDaysLast30(t.attendance, today)} / 30', style: TextStyle(color: brand.body)),
        ),
        GridColumn(
          key: 'today',
          label: 'Today',
          flex: 2,
          showFrom: 1160,
          sortBy: (t) => arrived(t) ? 0 : 1,
          cell: (context, t) => t.status != TrainerStatus.verified
              ? muted('—')
              : arrived(t)
                  ? Text('Arrived', style: TextStyle(fontWeight: FontWeight.w700, color: brand.readable(brand.success)))
                  : muted('Not yet'),
        ),
        GridColumn(
          key: 'status',
          label: 'Status',
          width: 190,
          showFrom: 560,
          sortBy: (t) => t.status.index,
          cell: (context, t) => status(t),
        ),
        GridColumn.actions(cell: (context, t) => GridOpenButton(onPressed: () => _open(context, t))),
      ],
    );
  }
}

/// A trainer's details, in the dialog Open shows: their certificates or
/// their week here, attendance, and the buttons to verify, mark them arrived,
/// change their times, or make them inactive.
class _TrainerDetails extends ConsumerWidget {
  final GymTrainer trainer;
  final String venueId;

  const _TrainerDetails({required this.trainer, required this.venueId});

  Future<void> _decide(BuildContext context, WidgetRef ref, {required bool approve}) async {
    final p = trainer.profile;
    String? note;
    if (approve) {
      final sure = await confirmAction(
        context,
        title: 'Verify ${p.name}?',
        message: 'You\'ve checked their certificates. They\'ll train here, members can choose them, and the desk takes '
            'their attendance.',
        confirmLabel: 'Verify',
      );
      if (!sure) return;
    } else {
      note = await askText(context, title: 'Not verify ${p.name}?', hint: 'Why, for them: e.g. we need a CPR certificate',
          confirmLabel: 'Tell them');
      if (note == null) return;
    }
    if (!context.mounted) return;
    final ok = await runAction(
      context,
      () => ref.read(gymRepositoryProvider).decideTrainer(venueId, p.userId, approve: approve, note: note),
      success: approve ? '${p.name} is verified here' : '${p.name} is told',
    );
    if (ok) refreshGym(ref, venueId);
  }

  Future<void> _changeTimes(BuildContext context, WidgetRef ref) async {
    final p = trainer.profile;
    final saved = await pickTrainerSlots(
      context,
      title: '${p.name}\'s times here',
      initial: trainer.slots.where((s) => s.here).toList(),
      note: 'Add one row for each day and time. If they\'re already scheduled elsewhere, that time is unavailable. They\'re told when their schedule changes.',
    );
    if (saved == null || !context.mounted) return;
    final ok = await runAction(context, () => ref.read(gymRepositoryProvider).saveTrainerSlots(venueId, p.userId, saved),
        success: 'Times saved');
    if (ok) refreshGym(ref, venueId);
  }

  Future<void> _arrived(BuildContext context, WidgetRef ref) async {
    final p = trainer.profile;
    var alreadyMarked = false;
    final ok = await runAction(context, () async {
      alreadyMarked = await ref.read(gymRepositoryProvider).markTrainerArrived(venueId, p.userId);
    });
    if (ok && context.mounted) {
      showFeedback(context, alreadyMarked
          ? '${p.name} is already marked for today. No new attendance was added.'
          : '${p.name} arrived',
          problem: alreadyMarked);
      refreshGym(ref, venueId);
    }
  }

  Future<void> _deactivate(BuildContext context, WidgetRef ref) async {
    final p = trainer.profile;
    final sure = await confirmAction(
      context,
      title: 'Make ${p.name} inactive at this service?',
      message: 'They will be removed from this service\'s public trainer list. Their weekly times will be cleared, members assigned to them will be unassigned, and the trainer and affected members will be notified.',
      confirmLabel: 'Make inactive',
      destructive: true,
    );
    if (!sure || !context.mounted) return;
    final ok = await runAction(
      context,
      () => ref.read(gymRepositoryProvider).deactivateTrainer(venueId, p.userId),
      success: '${p.name} is inactive at this service; affected members and the trainer were notified',
    );
    if (ok && context.mounted) refreshGym(ref, venueId);
  }

  Future<void> _reactivate(BuildContext context, WidgetRef ref) async {
    final p = trainer.profile;
    final sure = await confirmAction(
      context,
      title: 'Reactivate ${p.name} at this service?',
      message: 'They will appear in this service\'s trainer list again. Their old schedule and member assignments stay cleared; set new times and assign members again as needed.',
      confirmLabel: 'Reactivate',
    );
    if (!sure || !context.mounted) return;
    final ok = await runAction(
      context,
      () => ref.read(gymRepositoryProvider).reactivateTrainer(venueId, p.userId),
      success: '${p.name} is active at this service again',
    );
    if (ok && context.mounted) refreshGym(ref, venueId);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final brand = context.brand;
    final p = trainer.profile;
    final status = trainer.status;
    final pending = status == TrainerStatus.pending;
    final verified = status == TrainerStatus.verified;
    final inactive = status == TrainerStatus.inactive;
    final rejected = status == TrainerStatus.rejected;
    final today = BhutanTime.today();
    final recentAttendance = uniqueTrainerAttendanceEntries(trainer.attendance);
    final arrivedToday = recentAttendance.any((at) {
      final local = BhutanTime.toBhutan(at);
      return local.year == today.year && local.month == today.month && local.day == today.day;
    });
    final statusChip = StatusChip(
      label: status.label,
      color: verified ? brand.success : pending ? brand.warning : brand.muted,
      icon: verified
          ? Icons.verified_rounded
          : inactive
              ? Icons.visibility_off_outlined
              : Icons.schedule_rounded,
    );
    final line = Divider(height: 1, thickness: 1, color: brand.glassBorder);
    return LayoutBuilder(builder: (context, constraints) {
          // The status sits top right when there's room, under the name on a phone.
          final wide = constraints.maxWidth >= 480;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 18, 10, 16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TrainerAvatar(name: p.name, photoUrl: trainer.photoUrl, size: 56),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(p.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: brand.ink, fontSize: 17, height: 1.25, fontWeight: FontWeight.w800)),
                          if ((p.headline ?? '').trim().isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(p.headline!,
                                maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: brand.muted, fontSize: 13.5)),
                          ],
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 16,
                            runSpacing: 8,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              if (!wide) statusChip,
                              if (p.ratingCount > 0)
                                _Meta(
                                  icon: Icons.star_rounded,
                                  iconColor: BrandColors.amber,
                                  text: '${p.ratingAverage!.toStringAsFixed(1)} (${p.ratingCount} '
                                      '${p.ratingCount == 1 ? 'review' : 'reviews'})',
                                ),
                              if (p.experienceYears != null)
                                _Meta(icon: Icons.workspace_premium_outlined, text: '${p.experienceYears} years experience'),
                              if (trainer.addedByGym) const _Meta(icon: Icons.badge_outlined, text: 'Added by the service'),
                              if (trainer.phone != null) _Meta(icon: Icons.call_outlined, text: trainer.phone!),
                              if (trainer.email != null) _Meta(icon: Icons.mail_outline_rounded, text: trainer.email!),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (wide) Padding(padding: const EdgeInsets.only(top: 2), child: statusChip),
                    if (verified)
                      PopupMenuButton<String>(
                        tooltip: 'More',
                        icon: Icon(Icons.more_vert_rounded, color: brand.muted),
                        onSelected: (_) => _deactivate(context, ref),
                        itemBuilder: (context) => [
                          PopupMenuItem(
                            value: 'inactive',
                            child: Row(
                              children: [
                                Icon(Icons.person_off_outlined, size: 20, color: brand.danger),
                                const SizedBox(width: 12),
                                Text('Make inactive', style: TextStyle(color: brand.danger, fontWeight: FontWeight.w600)),
                              ],
                            ),
                          ),
                        ],
                      )
                    else
                      const SizedBox(width: 8),
                  ],
                ),
              ),
              line,
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (trainer.message != null) ...[
                      Container(
                        padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
                        decoration: BoxDecoration(
                          color: brand.surfaceAlt,
                          borderRadius: BorderRadius.circular(10),
                          border: Border(left: BorderSide(color: brand.accent, width: 3)),
                        ),
                        child: Text('"${trainer.message}"', style: TextStyle(color: brand.body, fontStyle: FontStyle.italic)),
                      ),
                      const SizedBox(height: 16),
                    ],
                    if (inactive) ...[
                      _Notice(
                        icon: Icons.info_outline_rounded,
                        color: brand.muted,
                        text: 'Inactive at this service. Their schedule and member assignments have been cleared.',
                      ),
                      const SizedBox(height: 16),
                    ],
                    if (pending || rejected) ...[
                      const _Label(icon: Icons.workspace_premium_outlined, text: 'Certificates'),
                      const SizedBox(height: 8),
                      if (trainer.certificates.isEmpty)
                        Text('None added yet.', style: TextStyle(color: brand.danger))
                      else
                        for (final c in trainer.certificates)
                          _CertificateRow(
                            text: [c.title, if (c.issuer != null) c.issuer!, if (c.issuedOn != null) '${c.issuedOn!.year}']
                                .join(' · '),
                            onOpen: c.fileUrl == null ? null : () => openExternal(context, Uri.parse(c.fileUrl!)),
                          ),
                      if (trainer.decisionNote != null && rejected) ...[
                        const SizedBox(height: 6),
                        Text('You said: "${trainer.decisionNote}"', style: TextStyle(color: brand.muted)),
                      ],
                      const SizedBox(height: 16),
                    ],
                    if (verified) ...[
                      Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: brand.fieldBorder),
                        ),
                        child: IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            // Each number is a summary; a tap shows all that's behind it.
                            children: [
                              Expanded(
                                child: _Stat(
                                    value: '${trainerAttendanceDaysLast30(trainer.attendance, today)}',
                                    suffix: ' / 30',
                                    label: 'Days attended',
                                    onTap: () => _details(context, TrainerDaysDetails(
                                        subtitle: '${p.name} · the last 30 days here',
                                        work: [(place: null, attendance: trainer.attendance, slots: trainer.slots)]))),
                              ),
                              VerticalDivider(width: 1, thickness: 1, color: brand.fieldBorder),
                              Expanded(
                                  child: _Stat(
                                      value: '${trainer.members}',
                                      label: trainer.members == 1 ? 'Member' : 'Members',
                                      onTap: () => _details(context, _TrainerMembers(trainer: trainer, venueId: venueId)))),
                              VerticalDivider(width: 1, thickness: 1, color: brand.fieldBorder),
                              Expanded(
                                child: _Stat(
                                  value: arrivedToday ? 'Arrived' : 'Not yet',
                                  label: 'Today',
                                  color: arrivedToday ? brand.readable(brand.success) : brand.muted,
                                  onTap: () => _details(context, _TrainerTodayDetails(trainer: trainer)),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      const _Label(icon: Icons.history_rounded, text: 'Recent arrivals'),
                      const SizedBox(height: 8),
                      if (recentAttendance.isEmpty)
                        const EmptyNote(icon: Icons.history_rounded, art: Art3D.calendar, message: 'No attendance here yet.')
                      else
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final at in recentAttendance.take(3))
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                decoration: BoxDecoration(color: brand.surfaceAlt, borderRadius: BorderRadius.circular(8)),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.login_rounded, size: 14, color: brand.muted),
                                    const SizedBox(width: 6),
                                    Text('${formatShortDate(BhutanTime.toBhutan(at))} · ${formatTime(at)}',
                                        style: TextStyle(color: brand.body, fontSize: 12.5, fontWeight: FontWeight.w600)),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      const SizedBox(height: 16),
                    ],
                    Row(
                      children: [
                        Expanded(
                          child: _Label(
                            icon: Icons.calendar_month_outlined,
                            text: inactive
                                ? 'Schedule at this service'
                                : pending
                                    ? 'Requested weekly times'
                                    : 'Weekly availability',
                          ),
                        ),
                        if (pending || verified)
                          ButtonShortcut(
                            'T',
                            label: 'Change times',
                            child: TextButton.icon(
                              onPressed: () => _changeTimes(context, ref),
                              icon: const Icon(Icons.edit_calendar_outlined, size: 16),
                              label: ShortcutLabel('Change times', 'T'),
                              style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                textStyle: const TextStyle(fontFamily: brandFont, fontSize: 13.5, fontWeight: FontWeight.w700),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    if (inactive)
                      const EmptyNote(icon: Icons.event_busy_rounded, art: Art3D.calendar, message: 'No active times at this service.')
                    else
                      WeekSlotsView(slots: trainer.slots),
                  ],
                ),
              ),
              line,
              Container(
                color: brand.subtle,
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
                child: _CompactButtons(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (pending || rejected)
                        ButtonShortcut(
                          'V',
                          label: 'Verify',
                          child: FilledButton.icon(
                            onPressed: () => _decide(context, ref, approve: true),
                            icon: const Icon(Icons.verified_rounded, size: 18),
                            label: ShortcutLabel('Verify', 'V'),
                          ),
                        ),
                      if (pending)
                        ButtonShortcut(
                          'D',
                          label: 'Don\'t verify',
                          child: OutlinedButton(
                            onPressed: () => _decide(context, ref, approve: false),
                            child: ShortcutLabel('Don\'t verify', 'D'),
                          ),
                        ),
                      if (verified)
                        FilledButton.icon(
                          onPressed: arrivedToday ? null : () => _arrived(context, ref),
                          icon: Icon(arrivedToday ? Icons.event_available_rounded : Icons.login_rounded, size: 18),
                          label: Text(arrivedToday ? 'Already arrived today' : 'Mark arrived'),
                        ),
                      if (inactive)
                        ButtonShortcut(
                          'R',
                          label: 'Reactivate',
                          child: FilledButton.icon(
                            onPressed: () => _reactivate(context, ref),
                            icon: const Icon(Icons.restart_alt_rounded, size: 18),
                            label: ShortcutLabel('Reactivate', 'R'),
                          ),
                        ),
                      OutlinedButton.icon(
                        onPressed: () {
                          // Out of the details dialog first, so the profile isn't under it.
                          final router = GoRouter.of(context);
                          Navigator.of(context).pop();
                          router.push(GymRoutes.trainerFor(p.userId, venueId: venueId));
                        },
                        icon: const Icon(Icons.person_outline_rounded, size: 18),
                        label: const Text('View profile'),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        });
  }
}

/// The app's filled and outlined buttons a size smaller, for a card's footer:
/// two sit side by side even on a phone.
class _CompactButtons extends StatelessWidget {
  final Widget child;

  const _CompactButtons({required this.child});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const compact = ButtonStyle(
      minimumSize: WidgetStatePropertyAll(Size(0, 42)),
      padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 16)),
      textStyle: WidgetStatePropertyAll(TextStyle(fontFamily: brandFont, fontSize: 14.5, fontWeight: FontWeight.w700)),
    );
    return Theme(
      data: theme.copyWith(
        filledButtonTheme: FilledButtonThemeData(style: compact.merge(theme.filledButtonTheme.style)),
        outlinedButtonTheme: OutlinedButtonThemeData(style: compact.merge(theme.outlinedButtonTheme.style)),
      ),
      child: child,
    );
  }
}

/// An icon and a short fact, in a trainer's header: rating, experience, phone.
class _Meta extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color? iconColor;

  const _Meta({required this.icon, required this.text, this.iconColor});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: iconColor == null ? brand.muted : themeTone(context, iconColor!)),
        const SizedBox(width: 5),
        Flexible(
          child: Text(text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: brand.body, fontSize: 13, fontWeight: FontWeight.w600)),
        ),
      ],
    );
  }
}

/// A part of the card's heading: a small icon and the name of what follows.
class _Label extends StatelessWidget {
  final IconData icon;
  final String text;

  const _Label({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    return Row(
      children: [
        Icon(icon, size: 16, color: brand.muted),
        const SizedBox(width: 7),
        Flexible(child: Text(text, style: TextStyle(color: brand.ink, fontSize: 13.5, fontWeight: FontWeight.w800))),
      ],
    );
  }
}

void _details(BuildContext context, Widget dialog) => showAppDialog<void>(context: context, builder: (_) => dialog);

/// A trainer's members here, read as the details open; each opens the
/// member's page for who sees members.
class _TrainerMembers extends ConsumerWidget {
  final GymTrainer trainer;
  final String venueId;

  const _TrainerMembers({required this.trainer, required this.venueId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = trainer.profile;
    final open = ref.watch(venueAccessProvider(venueId)).valueOrNull?.can(GymPermission.members) ?? false;
    final members = ref.watch(gymTrainerMembersProvider((venueId: venueId, trainerId: p.userId))).valueOrNull;
    return TrainerMembersDetails(
      subtitle: '${p.name} · members here now',
      members: members == null
          ? null
          : [
              for (final m in members)
                (
                  name: m.name,
                  code: m.code,
                  place: null,
                  since: m.since,
                  onTap: open
                      ? () {
                          final router = GoRouter.of(context);
                          // The details, then the trainer's sheet under them.
                          Navigator.pop(context);
                          Navigator.pop(context);
                          router.go(GymRoutes.memberFor(venueId, m.gymMemberId));
                        }
                      : null,
                ),
            ],
    );
  }
}

/// A trainer's day here: arrived or not, their times today, and their week so
/// far, day by day.
class _TrainerTodayDetails extends StatelessWidget {
  final GymTrainer trainer;

  const _TrainerTodayDetails({required this.trainer});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final today = BhutanTime.today();
    final arrivals = uniqueTrainerAttendanceEntries(trainer.attendance);
    DateTime? on(DateTime d) =>
        arrivals.where((at) => DateUtils.isSameDay(BhutanTime.toBhutan(at), d)).firstOrNull;
    List<TrainerSlot> slotsOn(int weekday) => [...trainer.slots.where((s) => s.here && s.weekday == weekday)]..sort((a, b) => a.starts.compareTo(b.starts));
    final week = [for (var d = DateTime(today.year, today.month, today.day - today.weekday + 1); !d.isAfter(today); d = DateTime(d.year, d.month, d.day + 1)) d];
    final arrived = on(today);
    final todays = slotsOn(today.weekday);
    final success = brand.readable(brand.success);
    return DetailsDialog(
      icon: arrived == null ? Icons.schedule_rounded : Icons.login_rounded,
      color: arrived == null ? BrandColors.amber : BrandColors.green,
      title: 'Today',
      subtitle: '${trainer.profile.name} · ${formatDate(today)}',
      children: [
        DetailFacts([
          (arrived == null ? 'Not yet' : formatTime(arrived), arrived == null ? 'Not arrived' : 'Arrived'),
          (todays.isEmpty ? 'None' : todays.map((s) => s.time).join(', '), 'Their times today'),
          ('${week.where((d) => on(d) != null).length} of ${week.length}', 'Days this week'),
        ]),
        if (arrived == null)
          DetailNote(
            icon: Icons.qr_code_scanner_rounded,
            text: 'Scan their QR code at Check-in when they arrive, or use Mark arrived.',
            color: brand.muted,
          ),
        const DetailHeading('This week', trailing: 'Monday to today'),
        DetailRows([
          for (final d in week.reversed)
            () {
              final at = on(d);
              final times = slotsOn(d.weekday);
              return DetailRow(
                title: d == today ? 'Today' : '${weekdayName(d.weekday)} ${formatShortDate(d)}',
                subtitle: times.isEmpty ? 'No times set' : times.map((s) => s.time).join(', '),
                value: at == null ? (times.isEmpty ? '–' : 'Not in') : formatTime(at),
                valueColor: at != null ? success : (times.isEmpty ? null : brand.muted),
              );
            }(),
        ]),
      ],
    );
  }
}

/// One cell of the stats strip: the figure, and what it counts; a tap opens
/// what's behind it.
class _Stat extends StatelessWidget {
  final String value;
  final String label;
  final Color? color;
  final VoidCallback onTap;

  /// After [value], smaller: what it's out of.
  final String? suffix;

  const _Stat({required this.value, required this.label, required this.onTap, this.color, this.suffix});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    return Material(
      type: MaterialType.transparency,
      child: InkWell(onTap: onTap, borderRadius: BorderRadius.circular(11), child: _body(brand)),
    );
  }

  Widget _body(Brand brand) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text.rich(
            TextSpan(text: value, children: [
              if (suffix != null)
                TextSpan(text: suffix, style: TextStyle(color: brand.muted, fontSize: 13, fontWeight: FontWeight.w600)),
            ]),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: color ?? brand.ink, fontFamily: displayFont, fontSize: 19, height: 1.2, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 2),
          Text(label, style: TextStyle(color: brand.muted, fontSize: 12, height: 1.3)),
        ],
      ),
    );
  }
}

/// A certificate to check: what it is, and opening the file when there is one.
class _CertificateRow extends StatelessWidget {
  final String text;
  final VoidCallback? onOpen;

  const _CertificateRow({required this.text, this.onOpen});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: brand.surfaceAlt,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: onOpen,
          borderRadius: BorderRadius.circular(10),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Icon(Icons.description_outlined, size: 18, color: brand.readable(brand.accent)),
                const SizedBox(width: 10),
                Expanded(child: Text(text, style: TextStyle(color: brand.body, fontWeight: FontWeight.w600))),
                if (onOpen != null) ...[
                  const SizedBox(width: 8),
                  Text('See it', style: TextStyle(color: brand.accentText, fontWeight: FontWeight.w700, fontSize: 13)),
                  Icon(Icons.chevron_right_rounded, size: 18, color: brand.accentText),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A short note in a tinted box.
class _Notice extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String text;

  const _Notice({required this.icon, required this.color, required this.text});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(10)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: brand.readable(color)),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: TextStyle(color: brand.body, height: 1.4))),
        ],
      ),
    );
  }
}

/// A member chooses their trainer at one of their gyms: its verified
/// trainers, with their rating and their times there, and switching any
/// time (the old trainer is told).
class ChooseTrainerScreen extends ConsumerWidget {
  final String venueId;

  const ChooseTrainerScreen({super.key, required this.venueId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AppPage(
      title: 'Choose your trainer',
      body: AsyncValueView<MyMemberships>(
        value: ref.watch(myMembershipsProvider),
        onRetry: () => ref.invalidate(myMembershipsProvider),
        data: (mine) {
          final gym = mine.at(venueId);
          if (gym?.gymMemberId == null) {
            return EmptyState(
              icon: Icons.fitness_center_rounded,
              title: "You're not a member of this service yet",
              actionLabel: 'Open the service',
              onAction: () => context.go(GymRoutes.gymFor(venueId)),
            );
          }
          return AsyncValueView<List<TrainerProfile>>(
            value: ref.watch(gymVerifiedTrainersProvider(venueId)),
            onRetry: () => ref.invalidate(gymVerifiedTrainersProvider(venueId)),
            data: (trainers) {
              if (trainers.isEmpty) {
                return EmptyState(
                  icon: Icons.sports_outlined,
                  title: '${gym!.venueName} has no trainers on Health Pro yet',
                  message: 'Ask at the front desk.',
                );
              }
              return ListView(
                padding: pagePadding(context),
                children: [
                  Text(gym!.venueName, style: context.text.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  Text(
                    gym.trainer == null
                        ? 'Read their profiles and reviews, then choose. You can change any time.'
                        : 'Your trainer now: ${gym.trainer!.name}. Choose another any time; they\'re told.',
                    style: TextStyle(color: context.brand.muted),
                  ),
                  const SizedBox(height: 14),
                  ResponsiveGrid(
                    minItemWidth: 340,
                    maxColumns: 3,
                    runSpacing: 2,
                    equalHeight: false,
                    children: [for (final t in trainers) _Choice(trainer: t, gym: gym)],
                  ),
                  if (gym.trainer != null)
                    TextButton(
                      onPressed: () => _choose(context, ref, gym, null, 'You have no trainer now'),
                      child: const Text('I don\'t want a trainer'),
                    ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

Future<void> _choose(BuildContext context, WidgetRef ref, MyGym gym, String? trainerId, String done) async {
  final ok = await runAction(context, () => ref.read(gymRepositoryProvider).setMemberTrainer(gym.gymMemberId!, trainerId),
      success: done);
  if (!ok || !context.mounted) return;
  ref.invalidate(myMembershipsProvider);
  context.go(GymRoutes.my);
}

class _Choice extends ConsumerWidget {
  final TrainerProfile trainer;
  final MyGym gym;

  const _Choice({required this.trainer, required this.gym});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mine = gym.trainer?.id == trainer.userId;
    final times =
        ref.watch(trainerTimingsProvider((trainerId: trainer.userId, venueId: gym.venueId))).valueOrNull ?? const <TrainerSlot>[];
    final here = times.where((s) => s.here).toList();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: SectionCard(
        padding: const EdgeInsets.only(bottom: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TrainerTile(trainer: trainer, venueId: gym.venueId),
            if (here.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text('Here: ${slotsText(here)}', style: TextStyle(color: context.brand.body)),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: mine
                  ? const StatusChip(label: 'Your trainer', color: BrandColors.green, icon: Icons.check_rounded)
                  : FilledButton.tonal(
                      onPressed: () => _choose(context, ref, gym, trainer.userId, '${trainer.name} is your trainer now'),
                      child: Text('Choose ${trainer.name.split(' ').first}'),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
