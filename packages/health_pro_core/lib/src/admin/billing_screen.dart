import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../access/access.dart';
import '../access/permission_gate.dart';
import '../org_plans/billing_widgets.dart';
import '../org_plans/invoice_print.dart';
import '../org_plans/invoice_view.dart';
import '../org_plans/organisation_billing.dart';
import '../org_plans/organisation_plans.dart';
import '../org_plans/subscription_income.dart';
import '../theme/brand.dart';
import '../utils/bhutan_time.dart';
import '../utils/formatters.dart';
import '../utils/launch.dart';
import '../utils/validators.dart';
import '../widgets/app_dialog.dart';
import '../widgets/app_page.dart';
import '../widgets/common.dart';
import '../widgets/dashboard_kit.dart';
import '../widgets/data_grid.dart';
import '../widgets/details_dialog.dart';
import '../widgets/feedback.dart';
import '../widgets/motion.dart';
import '../widgets/pos_list.dart';
import '../widgets/page_actions.dart';
import '../widgets/searchable_dropdown.dart';
import '../widgets/serial_row.dart';
import '../widgets/shortcuts.dart';
import 'subscription_income_screen.dart' show RecordSubscriptionPaymentDialog;

part 'billing_details.dart';

/// Admin -> Plans & invoices ('revenue.view'): the plan each organisation is
/// on and where it stands (paid up, ending within 14 days, lapsed, not paid
/// yet, free), and the invoices Health Pro sends. 'revenue.record' sets an
/// organisation's plan, makes an invoice (and sends it to the owners: bell,
/// push and email), records its payment, voids a wrong one, and keeps the
/// invoice details (who Health Pro is on them, how to pay). Anyone here
/// downloads an invoice as a PDF to send it themselves.
class AdminBillingScreen extends ConsumerStatefulWidget {
  const AdminBillingScreen({super.key});

  @override
  ConsumerState<AdminBillingScreen> createState() => _AdminBillingScreenState();
}

void _refresh(WidgetRef ref) {
  ref.invalidate(organisationBillingProvider);
  ref.invalidate(subscriptionInvoicesProvider);
  ref.invalidate(subscriptionPaymentsProvider);
}

/// Which organisations show.
enum _Show {
  attention('Needs attention'),
  all('All'),
  onPlan('On a plan'),
  noPlan('No plan');

  final String label;

  const _Show(this.label);

  bool test(OrganisationBilling o) => switch (this) {
        _Show.attention => o.standing.needsAttention || o.openInvoices > 0,
        _Show.all => true,
        _Show.onPlan => o.hasPlan,
        _Show.noPlan => !o.hasPlan,
      };
}

class _AdminBillingScreenState extends ConsumerState<AdminBillingScreen> {
  _Show _show = _Show.attention;
  final _find = TextEditingController();
  String get _search => _find.text.trim();

  @override
  void dispose() {
    _find.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PermissionGate(
      title: 'Plans & invoices',
      permission: PlatformPermission.revenue,
      builder: (context, access) => AppPage(
        title: 'Plans & invoices',
        body: RefreshIndicator(
          onRefresh: () async {
            _refresh(ref);
            await ref.read(organisationBillingProvider.future);
          },
          child: AsyncValueView<List<OrganisationBilling>>(
            value: ref.watch(organisationBillingProvider),
            onRetry: () => _refresh(ref),
            data: (orgs) => AsyncValueView<List<SubscriptionInvoice>>(
              value: ref.watch(subscriptionInvoicesProvider),
              onRetry: () => _refresh(ref),
              data: (invoices) => LayoutBuilder(
                builder: (context, c) => _content(context, access.can(PlatformPermission.revenueRecord), orgs, invoices, c.maxWidth),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _content(BuildContext context, bool canEdit, List<OrganisationBilling> orgs, List<SubscriptionInvoice> invoices, double width) {
    final brand = context.brand;
    final pad = width >= 900 ? 32.0 : 16.0;
    final inner = width - pad * 2;
    final today = BhutanTime.today();

    final onPlan = orgs.where((o) => o.hasPlan).toList();
    final endsSoon = orgs.where((o) => o.standing == PlanStanding.endsSoon).length;
    final lapsed = orgs.where((o) => o.standing == PlanStanding.lapsed).length;
    final notPaid = orgs.where((o) => o.standing == PlanStanding.notPaid).length;
    final open = invoices.where((i) => i.isOpen).toList();
    final overdue = open.where((i) => i.statusOn(today) == InvoiceStatus.overdue).length;
    final owed = open.fold<int>(0, (sum, i) => sum + i.amount);

    final words = _search.toLowerCase();
    final shown = [
      for (final o in orgs)
        if (_show.test(o) && (words.isEmpty || '${o.organisationName} ${o.owners ?? ''} ${o.planName ?? ''}'.toLowerCase().contains(words))) o,
    ];
    final shownInvoices = words.isEmpty
        ? invoices
        : [for (final i in invoices) if ('${i.number} ${i.organisationName}'.toLowerCase().contains(words)) i];

    // Each number is a summary; a tap shows all that's behind it. The filter
    // a card used to set is its details' footer button.
    void details(Widget dialog) => showAppDialog<void>(context: context, builder: (_) => dialog);
    void openOrg(OrganisationBilling o) => _openOrganisation(context, o, canEdit);
    void attention() => setState(() => _show = _Show.attention);
    final kpis = [
      PosStat(
        icon: Icons.workspace_premium_rounded,
        value: '${onPlan.length}',
        count: onPlan.length,
        label: 'On a plan',
        note: '${orgs.length - onPlan.length} without one',
        onTap: () => details(_OnPlanDetails(orgs: orgs, onOpen: openOrg, onShow: () => setState(() => _show = _Show.onPlan))),
      ),
      PosStat(
        icon: Icons.hourglass_bottom_rounded,
        value: '$endsSoon',
        count: endsSoon,
        label: 'Ending soon',
        note: 'Within 14 days',
        onTap: () => details(_EndingSoonDetails(orgs: orgs, onOpen: openOrg, onShow: attention)),
      ),
      PosStat(
        icon: Icons.error_outline_rounded,
        value: '${lapsed + notPaid}',
        count: lapsed + notPaid,
        label: 'Lapsed or not paid',
        note: '$lapsed lapsed, $notPaid not paid yet',
        onTap: () => details(_LapsedDetails(orgs: orgs, onOpen: openOrg, onShow: attention)),
      ),
      PosStat(
        icon: Icons.receipt_long_rounded,
        value: formatChetrum(owed),
        label: 'Open invoices',
        note: '${open.length} open${overdue == 0 ? '' : ', $overdue overdue'}',
        onTap: () => details(_OpenInvoicesDetails(invoices: invoices, onOpen: (i) => showInvoice(context, i, canEdit: canEdit))),
      ),
    ];

    return ListView(
      padding: pagePadding(context, horizontal: pad, top: 16, bottom: 40),
      children: [
        PageActions(
          text: 'The plan each organisation is on, when it runs out, and the invoices Health Pro sends. Owners and the team '
              'are told before a plan runs out.',
          stretch: false,
          bottom: 12,
          children: [
            if (canEdit)
              ButtonShortcut(
                'D',
                label: 'Invoice details',
                child: OutlinedButton.icon(
                  onPressed: () => showAppDialog<bool>(context: context, builder: (_) => const _BillingSettingsDialog()),
                  style: OutlinedButton.styleFrom(minimumSize: PageActions.buttonSize),
                  icon: const Icon(Icons.tune_rounded, size: 20),
                  label: ShortcutLabel('Invoice details', 'D'),
                ),
              ),
            if (canEdit)
              ButtonShortcut(
                'N',
                label: 'New invoice',
                child: FilledButton.icon(
                  onPressed: () => newInvoice(context, ref, orgs, null),
                  style: FilledButton.styleFrom(minimumSize: PageActions.buttonSize),
                  icon: const Icon(Icons.add_rounded, size: 20),
                  label: ShortcutLabel('New invoice', 'N'),
                ),
              ),
          ],
        ),
        ConsoleCells(columns: inner >= 900 ? 4 : 2, spacing: 14, children: staggered(kpis)),
        const SizedBox(height: 20),
        PosFinder(
          search: _find,
          hint: 'Organisation or invoice',
          onSearch: () => setState(() {}),
          tabs: [
            for (final s in _Show.values)
              PosCategoryTab(label: s.label, count: orgs.where(s.test).length, selected: _show == s, onTap: () => setState(() => _show = s)),
          ],
        ),
        const SizedBox(height: 16),
        FadeSlideIn(
          delay: const Duration(milliseconds: 100),
          child: ConsoleCard(
            icon: Icons.apartment_rounded,
            title: 'Organisations',
            trailing: inner >= 600 ? Text('Tap one for its plan and invoices', style: TextStyle(fontSize: 12.5, color: brand.muted)) : null,
            child: shown.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 18),
                    child: Text(
                      _show == _Show.attention && words.isEmpty
                          ? 'Nothing needs attention: every plan is paid up, free or not chosen yet.'
                          : 'No organisations here.',
                      style: TextStyle(color: brand.muted),
                    ),
                  )
                : _OrganisationsTable(rows: shown, onTap: (o) => _openOrganisation(context, o, canEdit)),
          ),
        ),
        const SizedBox(height: 20),
        FadeSlideIn(
          delay: const Duration(milliseconds: 160),
          child: ConsoleCard(
            icon: Icons.receipt_long_rounded,
            title: 'Invoices',
            trailing: Text('Newest first', style: TextStyle(fontSize: 12.5, color: brand.muted)),
            child: shownInvoices.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 18),
                    child: Text(
                      invoices.isEmpty ? 'No invoices yet. Make one with New invoice, or from an organisation.' : 'None match.',
                      style: TextStyle(color: brand.muted),
                    ),
                  )
                : _InvoicesTable(rows: shownInvoices, onTap: (i) => showInvoice(context, i, canEdit: canEdit)),
          ),
        ),
      ],
    );
  }

  Future<void> _openOrganisation(BuildContext context, OrganisationBilling org, bool canEdit) => showRowDetails(
        context,
        title: org.organisationName,
        builder: (context) => _OrganisationDetails(organisationId: org.organisationId, canEdit: canEdit),
      );
}

/// Makes an invoice for [org] (or one to choose from [orgs]).
Future<void> newInvoice(BuildContext context, WidgetRef ref, List<OrganisationBilling> orgs, OrganisationBilling? org) async {
  final made = await showAppDialog<bool>(context: context, builder: (_) => _InvoiceDialog(organisations: orgs, organisation: org));
  if (made == true) _refresh(ref);
}

class _OrganisationsTable extends StatelessWidget {
  final List<OrganisationBilling> rows;
  final ValueChanged<OrganisationBilling> onTap;

  const _OrganisationsTable({required this.rows, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final today = BhutanTime.today();
    return DataGrid<OrganisationBilling>(
      rows: rows,
      noun: 'organisations',
      rowLabel: (o) => 'Open ${o.organisationName}',
      onRowTap: onTap,
      columns: [
        GridColumn(
          key: 'organisation',
          label: 'Organisation',
          flex: 3,
          sortBy: (o) => o.organisationName.toLowerCase(),
          cell: (context, o) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(o.organisationName,
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w600, color: brand.ink)),
              Text(
                [if (!DataGrid.shows(context, 'plan')) o.planTitle, o.owners ?? 'No owner yet'].join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: brand.muted, fontSize: 12.5),
              ),
            ],
          ),
        ),
        GridColumn(
          key: 'plan',
          label: 'Plan',
          flex: 2,
          showFrom: 720,
          sortBy: (o) => o.planTitle.toLowerCase(),
          cell: (context, o) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(o.planTitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: brand.ink, fontWeight: FontWeight.w600)),
              if (o.hasPlan)
                Text(o.priceLabel, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: brand.muted, fontSize: 12.5)),
            ],
          ),
        ),
        GridColumn(
          key: 'until',
          label: 'Runs out',
          width: 130,
          showFrom: 900,
          sortBy: (o) => o.paidUntil?.toIso8601String() ?? '~',
          cell: (context, o) => Text(o.paidUntil == null ? '—' : formatDate(o.paidUntil!),
              style: TextStyle(color: o.standing == PlanStanding.lapsed ? brand.danger : brand.body)),
        ),
        GridColumn(
          key: 'open',
          label: 'Owed',
          width: 120,
          showFrom: 1040,
          alignEnd: true,
          sortBy: (o) => -o.openAmount,
          cell: (context, o) => Text(o.openInvoices == 0 ? '—' : formatChetrum(o.openAmount),
              maxLines: 1, style: TextStyle(color: brand.ink, fontWeight: FontWeight.w600)),
        ),
        GridColumn(
          key: 'standing',
          label: 'Where it stands',
          width: 140,
          alignEnd: true,
          sortBy: (o) => o.standing.index,
          cell: (context, o) => Tooltip(message: planStandingLine(o, today), child: PlanStandingChip(standing: o.standing)),
        ),
      ],
    );
  }
}

class _InvoicesTable extends StatelessWidget {
  final List<SubscriptionInvoice> rows;
  final ValueChanged<SubscriptionInvoice> onTap;

  const _InvoicesTable({required this.rows, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    return DataGrid<SubscriptionInvoice>(
      rows: rows,
      noun: 'invoices',
      rowLabel: (i) => 'Open ${i.number}',
      onRowTap: onTap,
      dimmed: (i) => i.isVoided,
      columns: [
        GridColumn(
          key: 'number',
          label: 'No.',
          width: 96,
          sortBy: (i) => -i.invoiceNo,
          cell: (context, i) => Text(i.number, style: TextStyle(fontWeight: FontWeight.w700, color: brand.ink)),
        ),
        GridColumn(
          key: 'organisation',
          label: 'Organisation',
          flex: 3,
          sortBy: (i) => i.organisationName.toLowerCase(),
          cell: (context, i) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(i.organisationName,
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w600, color: brand.ink)),
              Text(
                [if (!DataGrid.shows(context, 'covers')) i.coversLabel, if (!DataGrid.shows(context, 'due')) 'due ${formatDate(i.dueOn)}']
                    .join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: brand.muted, fontSize: 12.5),
              ),
            ],
          ),
        ),
        GridColumn(
          key: 'covers',
          label: 'Covers',
          flex: 2,
          showFrom: 1040,
          sortBy: (i) => i.periodStart.toIso8601String(),
          cell: (context, i) => Text(i.coversLabel, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: brand.body)),
        ),
        GridColumn(
          key: 'due',
          label: 'Due',
          width: 120,
          showFrom: 760,
          sortBy: (i) => i.dueOn.toIso8601String(),
          cell: (context, i) => Text(formatDate(i.dueOn), style: TextStyle(color: brand.body)),
        ),
        GridColumn(
          key: 'amount',
          label: 'Amount',
          width: 120,
          alignEnd: true,
          sortBy: (i) => -i.amount,
          cell: (context, i) => Text(
            formatChetrum(i.amount),
            maxLines: 1,
            style: TextStyle(
              color: i.isVoided ? brand.muted : brand.ink,
              fontWeight: FontWeight.w700,
              decoration: i.isVoided ? TextDecoration.lineThrough : null,
            ),
          ),
        ),
        GridColumn(
          key: 'status',
          label: 'Status',
          width: 110,
          showFrom: 520,
          alignEnd: true,
          sortBy: (i) => i.statusOn(BhutanTime.today()).index,
          cell: (context, i) => InvoiceStatusChip(invoice: i),
        ),
      ],
    );
  }
}

/// An organisation's plan and invoices, with Set plan and New invoice.
class _OrganisationDetails extends ConsumerWidget {
  final String organisationId;
  final bool canEdit;

  const _OrganisationDetails({required this.organisationId, required this.canEdit});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final brand = context.brand;
    final orgs = ref.watch(organisationBillingProvider).valueOrNull ?? const <OrganisationBilling>[];
    final org = orgs.where((o) => o.organisationId == organisationId).firstOrNull;
    if (org == null) return const Padding(padding: EdgeInsets.all(20), child: Text('This organisation no longer exists.'));
    final invoices = [
      for (final i in ref.watch(subscriptionInvoicesProvider).valueOrNull ?? const <SubscriptionInvoice>[])
        if (i.organisationId == organisationId) i,
    ];
    final today = BhutanTime.today();
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Expanded(child: Text(org.planTitle, style: context.text.titleLarge)),
            PlanStandingChip(standing: org.standing),
          ]),
          if (org.hasPlan) Text(org.priceLabel, style: TextStyle(color: brand.body, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Text(planStandingLine(org, today), style: TextStyle(color: planStandingColor(context, org.standing))),
          if (org.startedOn != null)
            Text(
              'Since ${formatDate(org.startedOn!)}${org.freeUntil == null ? '' : ' · free until ${formatDate(org.freeUntil!)}'}',
              style: TextStyle(color: brand.muted, fontSize: 12.5),
            ),
          const SizedBox(height: 6),
          Text(
            org.owners == null ? 'No owner yet: invoices can only be downloaded and sent by hand.' : 'Owners: ${org.owners}',
            style: TextStyle(color: brand.muted, fontSize: 12.5),
          ),
          if (canEdit) ...[
            const SizedBox(height: 14),
            Wrap(spacing: 10, runSpacing: 10, children: [
              ButtonShortcut(
                'L',
                label: org.hasPlan ? 'Change plan' : 'Set plan',
                child: OutlinedButton.icon(
                  onPressed: () async {
                    final saved = await showAppDialog<bool>(context: context, builder: (_) => SetOrganisationPlanDialog(organisation: org));
                    if (saved == true) _refresh(ref);
                  },
                  icon: const Icon(Icons.workspace_premium_outlined, size: 18),
                  label: ShortcutLabel(org.hasPlan ? 'Change plan' : 'Set plan', 'L'),
                ),
              ),
              ButtonShortcut(
                'N',
                label: 'New invoice',
                child: FilledButton.icon(
                  onPressed: () => newInvoice(context, ref, orgs, org),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: ShortcutLabel('New invoice', 'N'),
                ),
              ),
            ]),
          ],
          const Divider(height: 28),
          Text('Invoices', style: context.text.titleMedium),
          const SizedBox(height: 6),
          if (invoices.isEmpty)
            Text('None yet.', style: TextStyle(color: brand.muted))
          else
            for (final (n, i) in invoices.indexed)
              SerialRow(serial: n + 1, child: ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text('${i.number} · ${formatChetrum(i.amount)}', style: TextStyle(color: brand.ink, fontWeight: FontWeight.w600)),
                subtitle: Text('${i.coversLabel} · due ${formatDate(i.dueOn)}'),
                trailing: InvoiceStatusChip(invoice: i),
                onTap: () => showInvoice(context, i, canEdit: canEdit),
              )),
        ],
      ),
    );
  }
}

/// An invoice's details: Download PDF; with [canEdit] and while open, Send,
/// Record its payment and Void.
Future<void> showInvoice(BuildContext context, SubscriptionInvoice invoice, {required bool canEdit}) => showRowDetails(
      context,
      title: '${invoice.number} · ${invoice.organisationName}',
      builder: (context) => _InvoiceDetails(invoiceId: invoice.id, fallback: invoice, canEdit: canEdit),
    );

class _InvoiceDetails extends ConsumerStatefulWidget {
  final String invoiceId;
  final SubscriptionInvoice fallback;
  final bool canEdit;

  const _InvoiceDetails({required this.invoiceId, required this.fallback, required this.canEdit});

  @override
  ConsumerState<_InvoiceDetails> createState() => _InvoiceDetailsState();
}

class _InvoiceDetailsState extends ConsumerState<_InvoiceDetails> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final i = (ref.watch(subscriptionInvoicesProvider).valueOrNull ?? const <SubscriptionInvoice>[])
            .where((x) => x.id == widget.invoiceId)
            .firstOrNull ??
        widget.fallback;
    final settings = ref.watch(billingSettingsProvider).valueOrNull ?? const BillingSettings();
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InvoiceLines(invoice: i, from: settings, forTeam: true),
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            alignment: WrapAlignment.end,
            children: [
              ButtonShortcut(
                'D',
                label: 'Download PDF',
                child: OutlinedButton.icon(
                  onPressed: _busy ? null : () => downloadInvoice(context, i, settings),
                  icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                  label: ShortcutLabel('Download PDF', 'D'),
                ),
              ),
              // The invoice as paper, to print; and on WhatsApp, to the owner's phone when it is known.
              ButtonShortcut(
                'P',
                label: 'View & print',
                child: OutlinedButton.icon(
                  onPressed: () => showInvoiceDocument(context, i, settings, whatsAppTo: i.billToPhone),
                  icon: const Icon(Icons.print_outlined, size: 18),
                  label: ShortcutLabel('View & print', 'P'),
                ),
              ),
              ButtonShortcut(
                'W',
                label: 'WhatsApp',
                child: OutlinedButton.icon(
                  onPressed: () => i.billToPhone == null
                      ? shareOnWhatsApp(context, invoiceMessage(i, settings))
                      : openWhatsApp(context, i.billToPhone!, message: invoiceMessage(i, settings)),
                  icon: const Icon(Icons.chat_outlined, size: 18),
                  label: ShortcutLabel('WhatsApp', 'W'),
                ),
              ),
              if (widget.canEdit && i.isOpen) ...[
                OutlinedButton.icon(
                  onPressed: _busy ? null : () => _send(i),
                  icon: const Icon(Icons.send_rounded, size: 18),
                  label: Text(i.sentCount == 0 ? 'Send to owners' : 'Send again'),
                ),
                ButtonShortcut(
                  'Y',
                  label: 'Record payment',
                  child: FilledButton.icon(
                    onPressed: _busy ? null : () => _recordPayment(i),
                    icon: const Icon(Icons.payments_outlined, size: 18),
                    label: ShortcutLabel('Record payment', 'Y'),
                  ),
                ),
                ButtonShortcut.remove(
                  label: 'Void',
                  child: OutlinedButton.icon(
                    onPressed: _busy ? null : () => _void(i),
                    style: OutlinedButton.styleFrom(foregroundColor: brand.danger, side: BorderSide(color: brand.danger.withValues(alpha: 0.5))),
                    icon: const Icon(Icons.block_rounded, size: 18),
                    label: ShortcutLabel('Void', WindowKeys.remove.label),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _send(SubscriptionInvoice i) async {
    setState(() => _busy = true);
    ({int told, int emailed})? sent;
    final ok = await runAction(context, () async => sent = await ref.read(organisationBillingRepositoryProvider).sendInvoice(i.id));
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok || sent == null) return;
    _refresh(ref);
    final s = sent!;
    showFeedback(
      context,
      s.told == 0 && s.emailed == 0
          ? 'No owner to send it to: download the PDF and send it yourself.'
          : 'Sent: ${s.told} ${s.told == 1 ? 'owner' : 'owners'} told in Health Pro'
              '${s.emailed == 0 ? '' : ', ${s.emailed} ${s.emailed == 1 ? 'email' : 'emails'}'}.',
    );
  }

  Future<void> _recordPayment(SubscriptionInvoice i) async {
    final saved = await showAppDialog<bool>(
      context: context,
      builder: (_) => RecordSubscriptionPaymentDialog(payments: const [], organisationId: i.organisationId, invoice: i),
    );
    if (saved == true && mounted) {
      _refresh(ref);
      Navigator.of(context).pop();
    }
  }

  Future<void> _void(SubscriptionInvoice i) async {
    final voided = await showAppDialog<bool>(context: context, builder: (_) => _VoidInvoiceDialog(invoice: i));
    if (voided == true && mounted) {
      _refresh(ref);
      Navigator.of(context).pop();
    }
  }
}

/// Sets an organisation's plan: one of the plans (its price and how often
/// filled in) or a deal of its own, the price (empty: to agree), since when,
/// and free until when. Or takes it off its plan. Its owners are told.
class SetOrganisationPlanDialog extends ConsumerStatefulWidget {
  final OrganisationPlanState organisation;

  const SetOrganisationPlanDialog({super.key, required this.organisation});

  @override
  ConsumerState<SetOrganisationPlanDialog> createState() => _SetOrganisationPlanDialogState();
}

class _SetOrganisationPlanDialogState extends ConsumerState<SetOrganisationPlanDialog> {
  final _form = GlobalKey<FormState>();
  late final OrganisationPlanState _org = widget.organisation;
  late String? _plan = _org.planId;
  late PlanPeriod _period = _org.period ?? PlanPeriod.month;
  late final _price = TextEditingController(text: _org.price == null ? '' : '${_org.price! ~/ 100}');
  late DateTime _started = _org.startedOn ?? BhutanTime.today();
  late DateTime? _freeUntil = _org.freeUntil;
  bool _saving = false;

  @override
  void dispose() {
    _price.dispose();
    super.dispose();
  }

  Future<DateTime?> _pick(DateTime initial, DateTime first, DateTime last) =>
      showDatePicker(context: context, initialDate: initial.isBefore(first) ? first : initial, firstDate: first, lastDate: last);

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final plans = ref.watch(allOrganisationPlansProvider).valueOrNull ?? const <OrganisationPlan>[];
    final today = BhutanTime.today();
    Widget dateField(String label, String value, VoidCallback onTap, {VoidCallback? onClear}) => InkWell(
          onTap: _saving ? null : onTap,
          borderRadius: BorderRadius.circular(12),
          child: InputDecorator(
            decoration: InputDecoration(
              labelText: label,
              suffixIcon: onClear == null
                  ? const Icon(Icons.event_rounded, size: 20)
                  : IconButton(tooltip: 'No free time', onPressed: onClear, icon: const Icon(Icons.close_rounded, size: 20)),
            ),
            child: Text(value),
          ),
        );
    return AppDialog(
      icon: Icons.layers_outlined,
      title: Text('Plan for ${_org.organisationName}'),
      content: SizedBox(
        width: 480,
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField<String?>(
                  initialValue: plans.any((p) => p.id == _plan) ? _plan : null,
                  decoration: const InputDecoration(labelText: 'Plan'),
                  isExpanded: true,
                  items: [
                    const DropdownMenuItem(value: null, child: Text('A deal of its own')),
                    for (final p in plans)
                      DropdownMenuItem(
                        value: p.id,
                        child: Text([p.name, p.priceLabel, if (p.periodLabel != null) p.periodLabel!, if (!p.active) '(hidden)'].join(' ')),
                      ),
                  ],
                  onChanged: _saving
                      ? null
                      : (id) => setState(() {
                            _plan = id;
                            final plan = plans.where((p) => p.id == id).firstOrNull;
                            if (plan != null) {
                              _period = plan.period;
                              _price.text = plan.price == null ? '' : '${plan.price!.round()}';
                            }
                          }),
                ),
                const SizedBox(height: 14),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _price,
                        keyboardType: TextInputType.number,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(8)],
                        decoration: const InputDecoration(labelText: 'Price', prefixText: 'Nu. ', helperText: 'Empty: to agree. 0: free'),
                        validator: (v) => (int.tryParse(v ?? '') ?? 0) > 10000000 ? 'Up to Nu. 10,000,000' : null,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: DropdownButtonFormField<PlanPeriod>(
                        key: ValueKey('period-$_period'),
                        initialValue: _period,
                        decoration: const InputDecoration(labelText: 'Pays'),
                        items: [for (final p in PlanPeriod.values) DropdownMenuItem(value: p, child: Text(p.label))],
                        onChanged: _saving ? null : (p) => setState(() => _period = p ?? _period),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(children: [
                  Expanded(
                    child: dateField('Since', formatDate(_started), () async {
                      final picked = await _pick(_started, DateTime(today.year - 10), today.add(const Duration(days: 366)));
                      if (picked != null && mounted) setState(() => _started = picked);
                    }),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: dateField(
                      'Free until',
                      _freeUntil == null ? 'No free time' : formatDate(_freeUntil!),
                      () async {
                        final first = _started.add(const Duration(days: 1));
                        final picked = await _pick(_freeUntil ?? DateTime(_started.year, _started.month + 1, _started.day), first,
                            _started.add(const Duration(days: 366)));
                        if (picked != null && mounted) setState(() => _freeUntil = picked);
                      },
                      onClear: _freeUntil == null ? null : () => setState(() => _freeUntil = null),
                    ),
                  ),
                ]),
                const SizedBox(height: 12),
                Text(
                  'Its owners are told the plan. Reminders go to them and the team 14 days before it runs out: when what '
                  'it paid for (or its free time) ends.',
                  style: TextStyle(color: brand.muted, fontSize: 12.5, height: 1.4),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        if (_org.hasPlan)
          ButtonShortcut.remove(
            label: 'Take it off its plan',
            child: TextButton(
              onPressed: _saving ? null : _end,
              style: TextButton.styleFrom(foregroundColor: brand.danger),
              child: ShortcutLabel('Take it off its plan', WindowKeys.remove.label),
            ),
          ),
        TextButton(onPressed: _saving ? null : () => Navigator.pop(context, false), child: const ShortcutLabel('Cancel', WindowKeys.close)),
        SubmitButton('Save', onPressed: _saving ? null : _save),
      ],
    );
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    final price = int.tryParse(_price.text);
    final ok = await runAction(
      context,
      () => ref.read(organisationBillingRepositoryProvider).setPlan(
            _org.organisationId,
            OrganisationPlanChoice(planId: _plan, period: _period, price: price, startedOn: _started, freeUntil: _freeUntil),
          ),
      success: 'Plan saved: its owners are told',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.pop(context, true);
  }

  Future<void> _end() async {
    final sure = await confirmAction(
      context,
      title: 'Take ${_org.organisationName} off its plan?',
      message: 'No more reminders. Its invoices and payments stay.',
      confirmLabel: 'Take it off',
      destructive: true,
    );
    if (!sure || !mounted) return;
    setState(() => _saving = true);
    final ok = await runAction(context, () => ref.read(organisationBillingRepositoryProvider).endPlan(_org.organisationId),
        success: 'Off its plan');
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.pop(context, true);
  }
}

/// Makes an invoice: for which organisation, its plan, the amount and how
/// often, what it covers (from where it is paid until), the day it's made
/// and due (the invoice details' days to pay later), who it's for, a note;
/// sent to the owners at once unless unticked.
class _InvoiceDialog extends ConsumerStatefulWidget {
  final List<OrganisationBilling> organisations;
  final OrganisationBilling? organisation;

  const _InvoiceDialog({required this.organisations, this.organisation});

  @override
  ConsumerState<_InvoiceDialog> createState() => _InvoiceDialogState();
}

class _InvoiceDialogState extends ConsumerState<_InvoiceDialog> {
  final _form = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _note = TextEditingController();
  String? _org;
  String? _plan;
  PlanPeriod _period = PlanPeriod.month;
  late final DateTime _today = BhutanTime.today();
  late DateTime _start = _today;
  late DateTime _issued = _today;
  DateTime? _due;
  bool _send = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    if (widget.organisation != null) _choose(widget.organisation!);
  }

  @override
  void dispose() {
    for (final c in [_amount, _name, _email, _phone, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Fills in [o]'s plan, price, next stretch and who it's for.
  void _choose(OrganisationBilling o) {
    _org = o.organisationId;
    _plan = o.planId;
    _period = o.period ?? PlanPeriod.month;
    _amount.text = o.price == null || o.price == 0 ? '' : '${o.price! ~/ 100}';
    _start = invoiceStart(o, _today);
    _name.text = o.ownerName ?? o.organisationName;
    _email.text = o.ownerEmail ?? '';
    _phone.text = o.phone ?? '';
  }

  Future<DateTime?> _pick(DateTime initial, DateTime first, DateTime last) => showDatePicker(
      context: context, initialDate: initial.isBefore(first) ? first : (initial.isAfter(last) ? last : initial), firstDate: first, lastDate: last);

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final plans = ref.watch(allOrganisationPlansProvider).valueOrNull ?? const <OrganisationPlan>[];
    final settings = ref.watch(billingSettingsProvider).valueOrNull ?? const BillingSettings();
    final due = _due ?? _issued.add(Duration(days: settings.daysToPay));
    final end = subscriptionEnd(_start, _period);
    final org = widget.organisations.where((o) => o.organisationId == _org).firstOrNull;
    Widget dateField(String label, DateTime value, VoidCallback onTap) => InkWell(
          onTap: _saving ? null : onTap,
          borderRadius: BorderRadius.circular(12),
          child: InputDecorator(
            decoration: InputDecoration(labelText: label, suffixIcon: const Icon(Icons.event_rounded, size: 20)),
            child: Text(formatDate(value)),
          ),
        );
    return AppDialog(
      icon: Icons.request_quote_outlined,
      title: const Text('New invoice'),
      content: SizedBox(
        width: 540,
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SearchableDropdown<String>(
                  options: [
                    for (final o in widget.organisations) DropdownOption(o.organisationId, o.organisationName, detail: o.planTitle),
                  ],
                  value: _org,
                  searchHint: 'Search organisations',
                  decoration: const InputDecoration(labelText: 'Organisation *'),
                  validator: (v) => v == null ? 'Choose the organisation' : null,
                  onChanged: _saving
                      ? null
                      : (v) => setState(() {
                            final o = widget.organisations.where((x) => x.organisationId == v).firstOrNull;
                            if (o != null) _choose(o);
                          }),
                ),
                if (org != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6, left: 4),
                    child: Text('${org.planTitle}${org.hasPlan ? ' · ${org.priceLabel}' : ''} · ${planStandingLine(org, _today)}',
                        style: TextStyle(color: brand.muted, fontSize: 12.5)),
                  ),
                const SizedBox(height: 14),
                DropdownButtonFormField<String?>(
                  key: ValueKey('plan-$_org'),
                  initialValue: plans.any((p) => p.id == _plan) ? _plan : null,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'For'),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('A deal of its own')),
                    for (final p in plans) DropdownMenuItem(value: p.id, child: Text('${p.name} plan')),
                  ],
                  onChanged: _saving ? null : (id) => setState(() => _plan = id),
                ),
                const SizedBox(height: 14),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _amount,
                        keyboardType: TextInputType.number,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(8)],
                        decoration: const InputDecoration(labelText: 'Amount *', prefixText: 'Nu. '),
                        validator: (v) {
                          final n = int.tryParse(v ?? '');
                          if (n == null || n <= 0) return 'Enter the amount';
                          if (n > 10000000) return 'Up to Nu. 10,000,000';
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: DropdownButtonFormField<PlanPeriod>(
                        key: ValueKey('period-$_period'),
                        initialValue: _period,
                        decoration: const InputDecoration(labelText: 'Covers'),
                        items: [for (final p in PlanPeriod.values) DropdownMenuItem(value: p, child: Text(p.label))],
                        onChanged: _saving ? null : (p) => setState(() => _period = p ?? _period),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                dateField('Starts *', _start, () async {
                  final picked = await _pick(_start, _issued.subtract(const Duration(days: 366)), _issued.add(const Duration(days: 366)));
                  if (picked != null && mounted) setState(() => _start = picked);
                }),
                Padding(
                  padding: const EdgeInsets.only(top: 6, left: 4),
                  child: Text(end == null ? 'One time: no end' : 'Covers ${formatDate(_start)} – ${formatDate(end)}',
                      style: TextStyle(color: brand.muted, fontSize: 12.5)),
                ),
                const SizedBox(height: 14),
                Row(children: [
                  Expanded(
                    child: dateField('Made on', _issued, () async {
                      final picked = await _pick(_issued, _today.subtract(const Duration(days: 31)), _today);
                      if (picked != null && mounted) setState(() => _issued = picked);
                    }),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: dateField('Due by', due, () async {
                      final picked = await _pick(due, _issued, _issued.add(const Duration(days: 90)));
                      if (picked != null && mounted) setState(() => _due = picked);
                    }),
                  ),
                ]),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _name,
                  maxLength: 100,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Billed to', counterText: ''),
                ),
                const SizedBox(height: 14),
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                    child: TextFormField(
                      controller: _email,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(labelText: 'Email'),
                      validator: (v) => (v ?? '').trim().isEmpty ? null : Validators.email(v),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _phone,
                      keyboardType: TextInputType.phone,
                      maxLength: 30,
                      decoration: const InputDecoration(labelText: 'Phone', counterText: ''),
                    ),
                  ),
                ]),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _note,
                  maxLength: 300,
                  maxLines: 2,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(labelText: 'Note on the invoice'),
                ),
                CheckboxListTile(
                  value: _send,
                  onChanged: _saving ? null : (v) => setState(() => _send = v ?? true),
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: const Text('Send it to the owners now'),
                  subtitle: const Text('In Health Pro and by email, to the owners and the email above'),
                ),
                if (settings.howToPay == null)
                  Text(
                    'Tip: add how to pay under Invoice details, so it shows on every invoice.',
                    style: TextStyle(color: context.brand.readable(themeTone(context, BrandColors.amber)), fontSize: 12.5),
                  ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.pop(context, false), child: const ShortcutLabel('Cancel', WindowKeys.close)),
        SubmitButton(_send ? 'Make and send' : 'Make', onPressed: _saving ? null : () => _save(due)),
      ],
    );
  }

  Future<void> _save(DateTime due) async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    final ok = await runAction(
      context,
      () => ref.read(organisationBillingRepositoryProvider).createInvoice(InvoiceDraft(
            organisationId: _org!,
            planId: _plan,
            period: _period,
            periodStart: _start,
            amount: int.parse(_amount.text),
            issuedOn: _issued,
            dueOn: due,
            billToName: _name.text,
            billToEmail: _email.text,
            billToPhone: _phone.text,
            note: _note.text,
            send: _send,
          )),
      success: _send ? 'Invoice made and sent' : 'Invoice made',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.pop(context, true);
  }
}

/// Voids a wrong invoice, saying why. If it was sent, its owners are told
/// it's cancelled. It stays in the list.
class _VoidInvoiceDialog extends ConsumerStatefulWidget {
  final SubscriptionInvoice invoice;

  const _VoidInvoiceDialog({required this.invoice});

  @override
  ConsumerState<_VoidInvoiceDialog> createState() => _VoidInvoiceDialogState();
}

class _VoidInvoiceDialogState extends ConsumerState<_VoidInvoiceDialog> {
  final _form = GlobalKey<FormState>();
  final _reason = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final i = widget.invoice;
    final brand = context.brand;
    return AppDialog(
      icon: Icons.block_rounded,
      danger: true,
      title: Text('Void ${i.number}?'),
      content: SizedBox(
        width: 440,
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '${i.organisationName}, ${formatChetrum(i.amount)}. It stays in the list, marked voided.'
                '${i.sentCount > 0 ? ' Its owners are told it is cancelled.' : ''} This can\'t be undone: make a new one after.',
                style: TextStyle(color: brand.body, height: 1.4),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _reason,
                autofocus: true,
                maxLength: 200,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Why *', hintText: 'e.g. Wrong amount; agreed a discount'),
                validator: (v) => (v ?? '').trim().length < 3 ? 'Say why (3 letters or more)' : null,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.pop(context, false), child: const ShortcutLabel('Cancel', WindowKeys.close)),
        SubmitButton('Void', style: FilledButton.styleFrom(backgroundColor: brand.danger), onPressed: _saving ? null : _void),
      ],
    );
  }

  Future<void> _void() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    final ok = await runAction(
      context,
      () => ref.read(organisationBillingRepositoryProvider).voidInvoice(widget.invoice.id, _reason.text),
      success: 'Voided',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.pop(context, true);
  }
}

/// Who Health Pro is on every invoice, how to pay, a note at the foot, and
/// how many days an invoice gives to pay.
class _BillingSettingsDialog extends ConsumerStatefulWidget {
  const _BillingSettingsDialog();

  @override
  ConsumerState<_BillingSettingsDialog> createState() => _BillingSettingsDialogState();
}

class _BillingSettingsDialogState extends ConsumerState<_BillingSettingsDialog> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _address = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _tax = TextEditingController();
  final _how = TextEditingController();
  final _note = TextEditingController();
  final _days = TextEditingController();
  bool _filled = false;
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_name, _address, _email, _phone, _tax, _how, _note, _days]) {
      c.dispose();
    }
    super.dispose();
  }

  void _fill(BillingSettings s) {
    if (_filled) return;
    _filled = true;
    _name.text = s.issuerName;
    _address.text = s.issuerAddress ?? '';
    _email.text = s.issuerEmail ?? '';
    _phone.text = s.issuerPhone ?? '';
    _tax.text = s.taxNumber ?? '';
    _how.text = s.howToPay ?? '';
    _note.text = s.invoiceNote ?? '';
    _days.text = '${s.daysToPay}';
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(billingSettingsProvider);
    if (settings.valueOrNull case final s?) _fill(s);
    return AppDialog(
      icon: Icons.description_outlined,
      title: const Text('Invoice details'),
      content: SizedBox(
        width: 520,
        child: settings.isLoading && !_filled
            ? const LoadingSkeleton.rows()
            : Form(
                key: _form,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextFormField(
                        controller: _name,
                        maxLength: 100,
                        decoration: const InputDecoration(labelText: 'Name on the invoices *', counterText: ''),
                        validator: (v) => (v ?? '').trim().length < 2 ? 'Enter the name' : null,
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _address,
                        maxLength: 300,
                        maxLines: 2,
                        decoration: const InputDecoration(labelText: 'Address'),
                      ),
                      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Expanded(
                          child: TextFormField(
                            controller: _email,
                            keyboardType: TextInputType.emailAddress,
                            decoration: const InputDecoration(labelText: 'Email'),
                            validator: (v) => (v ?? '').trim().isEmpty ? null : Validators.email(v),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextFormField(
                            controller: _phone,
                            maxLength: 30,
                            keyboardType: TextInputType.phone,
                            decoration: const InputDecoration(labelText: 'Phone', counterText: ''),
                          ),
                        ),
                      ]),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _tax,
                        maxLength: 40,
                        decoration: const InputDecoration(labelText: 'TPN (taxpayer number)', counterText: ''),
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _how,
                        maxLength: 500,
                        maxLines: 3,
                        decoration: const InputDecoration(
                          labelText: 'How to pay',
                          hintText: 'e.g. the bank account, and whose name it is in',
                        ),
                      ),
                      TextFormField(
                        controller: _note,
                        maxLength: 500,
                        maxLines: 2,
                        decoration: const InputDecoration(labelText: 'Note at the foot of every invoice'),
                      ),
                      TextFormField(
                        controller: _days,
                        keyboardType: TextInputType.number,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(2)],
                        decoration: const InputDecoration(labelText: 'Days to pay', suffixText: 'days after it is made'),
                        validator: (v) => (int.tryParse(v ?? '') ?? -1) > 90 || int.tryParse(v ?? '') == null ? '0 to 90' : null,
                      ),
                    ],
                  ),
                ),
              ),
      ),
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.pop(context, false), child: const ShortcutLabel('Cancel', WindowKeys.close)),
        SubmitButton('Save', onPressed: _saving || !_filled ? null : _save),
      ],
    );
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    String? text(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
    final ok = await runAction(
      context,
      () => ref.read(organisationBillingRepositoryProvider).saveSettings(BillingSettings(
            issuerName: _name.text.trim(),
            issuerAddress: text(_address),
            issuerEmail: text(_email),
            issuerPhone: text(_phone),
            taxNumber: text(_tax),
            howToPay: text(_how),
            invoiceNote: text(_note),
            daysToPay: int.parse(_days.text),
          )),
      success: 'Saved',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) {
      ref.invalidate(billingSettingsProvider);
      Navigator.pop(context, true);
    }
  }
}
