import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:health_pro_core/health_pro_core.dart';

import '../data/gym_repository.dart' show gymModuleRuns;
import '../data/problem_reports.dart';
import '../gym_permissions.dart';
import '../gym_routes.dart';
import '../widgets/gym_widgets.dart';
import '../widgets/qr_poster.dart';

Color _statusColor(BuildContext context, ProblemStatus s) => switch (s) {
      ProblemStatus.fresh => context.brand.danger,
      ProblemStatus.inProgress => context.brand.warning,
      ProblemStatus.resolved => context.brand.success,
    };

// ─── For anyone: the form the QR code opens ────────────────────────────────

/// Report a problem at a branch: the page its QR code on the wall opens. No
/// account needed, and who sent it isn't kept; a name and phone are theirs
/// to leave or not.
class ReportProblemScreen extends ConsumerStatefulWidget {
  final String venueId;

  const ReportProblemScreen({super.key, required this.venueId});

  @override
  ConsumerState<ReportProblemScreen> createState() => _ReportProblemScreenState();
}

class _ReportProblemScreenState extends ConsumerState<ReportProblemScreen> {
  final _form = GlobalKey<FormState>();
  final _details = TextEditingController();
  final _spot = TextEditingController();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  ProblemCategory? _category;
  bool _askCategory = false;
  bool _sending = false;
  bool _sent = false;

  @override
  void dispose() {
    for (final c in [_details, _spot, _name, _phone]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _send() async {
    final valid = _form.currentState!.validate();
    setState(() => _askCategory = _category == null);
    if (!valid || _category == null) return;
    setState(() => _sending = true);
    final ok = await runAction(
      context,
      () => ref.read(problemReportRepositoryProvider).send(
            widget.venueId,
            category: _category!,
            details: _details.text.trim(),
            spot: _spot.text.trim(),
            name: _name.text.trim(),
            phone: _phone.text.trim(),
          ),
    );
    if (!mounted) return;
    setState(() {
      _sending = false;
      _sent = ok;
    });
    // The owner trying their own code sees it on their page at once.
    if (ok) ref.invalidate(problemReportsProvider(widget.venueId));
  }

  void _another() {
    for (final c in [_details, _spot, _name, _phone]) {
      c.clear();
    }
    setState(() {
      _category = null;
      _sent = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return AppPage(
      title: 'Report a problem',
      maxWidth: 640,
      body: AsyncValueView<Venue?>(
        value: ref.watch(venueProvider(widget.venueId)),
        onRetry: () => ref.invalidate(venueProvider(widget.venueId)),
        data: (gym) {
          if (gym == null || !gymModuleRuns(gym)) {
            return const EmptyState(icon: Icons.search_off_rounded, title: 'This service is not on Health Pro');
          }
          if (_sent) {
            return EmptyState(
              icon: Icons.check_circle_outline_rounded,
              art: Art3D.checkMark,
              title: 'Report sent',
              message: 'Thank you. The owner of ${gym.name} has been told. If someone is in danger, tell the staff now too.',
              actionLabel: 'Report something else',
              onAction: _another,
            );
          }
          return _buildForm(context, gym);
        },
      ),
    );
  }

  Widget _buildForm(BuildContext context, Venue gym) {
    final brand = context.brand;
    final label = TextStyle(fontWeight: FontWeight.w700, color: brand.ink);
    final small = TextStyle(color: brand.muted, fontSize: 13, height: 1.4);
    return ListView(
      padding: pagePadding(context, bottom: 40),
      children: [
        Text(gym.name, style: TextStyle(fontFamily: displayFont, fontSize: 24, height: 1.2, fontWeight: FontWeight.w800, color: brand.ink)),
        if (gym.place.trim().isNotEmpty) Text(gym.place, style: small),
        const SizedBox(height: 14),
        SectionCard(
          child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('What is it about?', style: label),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final c in ProblemCategory.values)
                      ChoiceChip(
                        avatar: Icon(c.icon, size: 18),
                        showCheckmark: false,
                        label: Text(c.label),
                        selected: _category == c,
                        onSelected: (_) => setState(() {
                          _category = c;
                          _askCategory = false;
                        }),
                      ),
                  ],
                ),
                if (_askCategory)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text('Choose what it is about', style: TextStyle(color: brand.danger, fontSize: 12.5)),
                  ),
                const SizedBox(height: 18),
                TextFormField(
                  controller: _details,
                  minLines: 4,
                  maxLines: 8,
                  maxLength: 2000,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(labelText: 'What happened? *', alignLabelWithHint: true),
                  validator: (v) => (v ?? '').trim().length < 5 ? 'Say what happened, in a few words' : null,
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _spot,
                  maxLength: 120,
                  decoration: const InputDecoration(
                      labelText: 'Where in the place?', hintText: 'Changing room, upstairs...', prefixIcon: Icon(Icons.place_outlined)),
                ),
                const SizedBox(height: 10),
                Text('Want an answer?', style: label),
                const SizedBox(height: 2),
                Text('Leave your name or phone. Left empty, the report is anonymous, even if you are signed in.', style: small),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Your name (optional)', prefixIcon: Icon(Icons.person_outline_rounded)),
                  validator: (v) => (v ?? '').trim().length > 100 ? 'Keep it under 100 characters' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  decoration:
                      const InputDecoration(labelText: 'Your phone (optional)', hintText: '17123456', prefixIcon: Icon(Icons.call_outlined)),
                  validator: Validators.phone,
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: _sending ? null : _send,
                  icon: const Icon(Icons.send_rounded, size: 18),
                  label: Text(_sending ? 'Sending...' : 'Send report'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        InfoRow(icon: Icons.lock_outline_rounded, text: 'It goes to the owner of ${gym.name}, or whoever they put in charge of reports.'),
      ],
    );
  }
}

// ─── For the owner: the poster, and what came in ───────────────────────────

/// The QR code to print and put on the wall: scanned, it opens [ReportProblemScreen].
class ProblemQrScreen extends StatelessWidget {
  final String venueId;

  const ProblemQrScreen({super.key, required this.venueId});

  @override
  Widget build(BuildContext context) {
    return GymStaffPage(
      venueId: venueId,
      title: 'Report QR code',
      permission: GymPermission.problems,
      builder: (context, access) => AppPage(
        title: 'Report QR code',
        body: QrPosterView(
          gym: access.venue,
          link: websiteLink(GymRoutes.reportProblemFor(venueId)),
          fileTag: 'Report-QR',
          words: const QrPosterWords(
            tag: 'SCAN TO REPORT A PROBLEM',
            lastStep: 'Tell us\nwhat happened',
            lastStepIcon: Icons.edit_note_rounded,
            footerLead: 'No account needed.',
            footer: 'Your report goes to the owner. You choose whether to leave your name.',
            codeLabel: 'QR code to report a problem',
          ),
          shareText: 'Print it and put it on the wall, or send the link. Anyone who scans it can report a problem to you.',
          unverifiedText: 'Reports start once the Health Pro team has checked ${access.venue.name}.',
          howItWorks: const [
            SettingRow(
              icon: Icons.print_outlined,
              title: 'Put it on the wall',
              subtitle: 'By the entrance, the changing room or the equipment. Any phone camera can scan it.',
            ),
            SettingRow(
              icon: Icons.edit_note_rounded,
              title: 'They say what happened',
              subtitle: 'What it is about, what happened and where. No account, and no name unless they leave one.',
            ),
            SettingRow(
              icon: Icons.notifications_active_outlined,
              title: 'You are told',
              subtitle: 'Each report waits under Problem reports. Only the owner sees them, unless you give a role '
                  'the Problem reports right in Roles & permissions.',
            ),
          ],
        ),
      ),
    );
  }
}

/// The problems people reported at a branch: the new ones first to deal
/// with, each opened to call them back, note what was done and resolve it.
class ProblemReportsScreen extends ConsumerStatefulWidget {
  final String venueId;

  /// The report to open (a notice's `?open=`).
  final String? openId;

  const ProblemReportsScreen({super.key, required this.venueId, this.openId});

  @override
  ConsumerState<ProblemReportsScreen> createState() => _ProblemReportsScreenState();
}

class _ProblemReportsScreenState extends ConsumerState<ProblemReportsScreen> {
  /// Null shows every one.
  ProblemStatus? _status;

  void _open(ProblemReport r) => showAppDialog<void>(context: context, builder: (_) => _ProblemDialog(venueId: widget.venueId, report: r));

  @override
  Widget build(BuildContext context) {
    final id = widget.venueId;
    return GymStaffPage(
      venueId: id,
      title: 'Problem reports',
      permission: GymPermission.problems,
      builder: (context, access) {
        final reports = ref.watch(problemReportsProvider(id));
        void qr() => context.go(GymRoutes.problemQrFor(id));
        return OpenFromLink<ProblemReport>(
          id: widget.openId,
          items: reports.valueOrNull,
          idOf: (r) => r.id,
          open: _open,
          child: AppPage(
            title: 'Problem reports',
            body: AsyncValueView<List<ProblemReport>>(
              value: reports,
              onRetry: () => ref.invalidate(problemReportsProvider(id)),
              data: (all) {
                int count(ProblemStatus? s) => s == null ? all.length : all.where((r) => r.status == s).length;
                final rows = _status == null ? all : all.where((r) => r.status == _status).toList();
                final fresh = count(ProblemStatus.fresh);
                return RefreshIndicator(
                  onRefresh: () async => ref.invalidate(problemReportsProvider(id)),
                  child: ListView(
                    padding: pagePadding(context, bottom: 40),
                    children: [
                      PageActions(
                        text: all.isEmpty
                            ? 'What people report by scanning the code on your wall.'
                            : (fresh == 0 ? 'No new reports' : '$fresh new ${fresh == 1 ? 'report' : 'reports'}'),
                        children: [
                          ButtonShortcut(
                            'Q',
                            label: 'QR code to print',
                            child: FilledButton.icon(
                              onPressed: qr,
                              style: FilledButton.styleFrom(minimumSize: PageActions.buttonSize),
                              icon: const Icon(Icons.qr_code_2_rounded, size: 20),
                              label: ShortcutLabel('QR code to print', 'Q'),
                            ),
                          ),
                        ],
                      ),
                      if (all.isEmpty)
                        EmptyState(
                          icon: Icons.report_outlined,
                          art: Art3D.clipboard,
                          title: 'No reports yet',
                          message: 'Print your QR code and put it on the wall. Anyone who scans it can report a problem, and it shows here.',
                          actionLabel: 'Get the QR code',
                          onAction: qr,
                        )
                      else ...[
                        TabKeys(
                          tabs: [
                            for (final s in <ProblemStatus?>[null, ...ProblemStatus.values])
                              PosCategoryTab(
                                label: s?.label ?? 'All',
                                count: count(s),
                                selected: _status == s,
                                onTap: () => setState(() => _status = s),
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        if (rows.isEmpty)
                          Padding(
                            padding: const EdgeInsets.all(32),
                            child: Center(child: Text('Nothing here.', style: TextStyle(color: context.brand.muted))),
                          )
                        else
                          _ProblemsTable(rows: rows, onOpen: _open),
                      ],
                    ],
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }
}

class _ProblemsTable extends StatelessWidget {
  final List<ProblemReport> rows;
  final ValueChanged<ProblemReport> onOpen;

  const _ProblemsTable({required this.rows, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    Widget status(ProblemReport r) => StatusChip(label: r.status.label, color: _statusColor(context, r.status));
    Widget line(String text) => Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: brand.muted, fontSize: 13));
    return DataGrid<ProblemReport>(
      rows: rows,
      noun: 'reports',
      rowLabel: (r) => 'Open ${r.category.label}',
      onRowTap: onOpen,
      columns: [
        GridColumn(
          key: 'problem',
          label: 'Problem',
          flex: 5,
          sortBy: (r) => r.category.label,
          cell: (context, r) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(r.category.label,
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w700, color: brand.ink)),
              Text(r.details, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: brand.body, fontSize: 13)),
              if (r.spot != null && !DataGrid.shows(context, 'spot')) line(r.spot!),
              if (!DataGrid.shows(context, 'when')) line(timeAgo(r.createdAt)),
              if (!DataGrid.shows(context, 'status')) Padding(padding: const EdgeInsets.only(top: 4), child: status(r)),
            ],
          ),
        ),
        GridColumn(key: 'spot', label: 'Where', flex: 2, showFrom: 860, sortBy: (r) => r.spot ?? '', cell: (context, r) => line(r.spot ?? '—')),
        GridColumn(key: 'from', label: 'From', flex: 3, showFrom: 980, sortBy: (r) => r.from, cell: (context, r) => line(r.from)),
        GridColumn(key: 'when', label: 'Reported', width: 130, showFrom: 680, sortBy: (r) => r.createdAt, cell: (context, r) => line(timeAgo(r.createdAt))),
        GridColumn(key: 'status', label: 'Status', width: 130, showFrom: 520, sortBy: (r) => r.status.index, cell: (context, r) => status(r)),
        GridColumn.actions(cell: (context, r) => GridOpenButton(onPressed: () => onOpen(r))),
      ],
    );
  }
}

/// One report: what they wrote, calling them back if they left a phone, and
/// where it stands with the owner's own note.
class _ProblemDialog extends ConsumerStatefulWidget {
  final String venueId;
  final ProblemReport report;

  const _ProblemDialog({required this.venueId, required this.report});

  @override
  ConsumerState<_ProblemDialog> createState() => _ProblemDialogState();
}

class _ProblemDialogState extends ConsumerState<_ProblemDialog> {
  late final _note = TextEditingController(text: widget.report.note ?? '');
  late ProblemStatus _status = widget.report.status;
  bool _busy = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function(ProblemReportRepository repo) action, String done) async {
    setState(() => _busy = true);
    final ok = await runAction(context, () => action(ref.read(problemReportRepositoryProvider)), success: done);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) return;
    ref.invalidate(problemReportsProvider(widget.venueId));
    Navigator.pop(context);
  }

  Future<void> _delete() async {
    final sure = await confirmAction(
      context,
      title: 'Delete this report?',
      message: 'For a prank or a duplicate. To keep a record of one you dealt with, mark it Resolved instead.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (sure && mounted) await _run((repo) => repo.delete(widget.report.id), 'Report deleted');
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.report;
    final brand = context.brand;
    final phone = r.reporterPhone;
    final at = BhutanTime.toBhutan(r.createdAt);
    return AppDialog(
      icon: r.category.icon,
      title: Text(r.category.label),
      subtitle: 'Reported ${formatDate(at)}, ${formatTime(at)}',
      width: 520,
      scrollable: true,
      busy: _busy,
      footerStart: RemoveButton(label: 'Delete', onPressed: _busy ? null : _delete),
      actions: [
        SubmitButton('Save', onPressed: _busy ? null : () => _run((repo) => repo.answer(r.id, _status, note: _note.text.trim()), 'Saved')),
      ],
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SelectableText(r.details, style: TextStyle(color: brand.ink, fontSize: 15, height: 1.5)),
          const SizedBox(height: 14),
          if (r.spot != null) InfoRow(icon: Icons.place_outlined, text: r.spot!),
          InfoRow(icon: Icons.person_outline_rounded, text: r.from),
          if (phone != null) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ButtonShortcut(
                  'C',
                  label: 'Call',
                  child: OutlinedButton.icon(
                      onPressed: () => callPhone(context, phone), icon: const Icon(Icons.call_outlined, size: 18), label: ShortcutLabel('Call', 'C')),
                ),
                WithShortcut(
                  keys: WindowKeys.whatsApp,
                  label: 'WhatsApp',
                  onPressed: () => openWhatsApp(context, phone),
                  child: OutlinedButton.icon(
                    onPressed: () => openWhatsApp(context, phone),
                    icon: const Icon(Icons.chat_outlined, size: 18),
                    label: ShortcutLabel('WhatsApp', WindowKeys.whatsApp.label),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 18),
          Text('Where it stands', style: TextStyle(fontWeight: FontWeight.w600, color: brand.ink)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final s in ProblemStatus.values)
                ChoiceChip(label: Text(s.label), selected: _status == s, onSelected: (_) => setState(() => _status = s)),
            ],
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _note,
            minLines: 2,
            maxLines: 4,
            maxLength: 1000,
            decoration: const InputDecoration(labelText: 'Your note', hintText: 'What you did about it (the reporter does not see this)'),
          ),
        ],
      ),
    );
  }
}
