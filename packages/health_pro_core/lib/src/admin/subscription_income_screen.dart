import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../access/access.dart';
import '../access/permission_gate.dart';
import '../org_plans/organisation_billing.dart';
import '../org_plans/organisation_plans.dart';
import '../org_plans/subscription_income.dart';
import '../payments/payment.dart';
import '../theme/brand.dart';
import '../utils/bhutan_time.dart';
import '../utils/formatters.dart';
import '../utils/money_input.dart';
import '../widgets/app_dialog.dart';
import '../widgets/app_page.dart';
import '../widgets/art3d.dart';
import '../widgets/common.dart';
import '../widgets/dashboard_kit.dart';
import '../widgets/data_grid.dart';
import '../widgets/details_dialog.dart';
import '../widgets/export_button.dart';
import '../widgets/feedback.dart';
import '../widgets/motion.dart';
import '../widgets/pos_list.dart';
import '../widgets/page_actions.dart';
import '../widgets/searchable_dropdown.dart';
import '../widgets/shortcuts.dart';

part 'subscription_income_details.dart';

/// Admin -> Subscription income ('revenue.view'): what organisations paid
/// Health Pro for their plans, and how it is split, 80% Innovates and 20%
/// the developer, so both sides see the same figures. Totals for the period
/// chosen, income by month, the split, then by organisation (where each
/// stands today), by month, and every payment, voided ones too. Tapping an
/// organisation shows only its payments. 'revenue.record' records a payment
/// or voids a wrong one; nothing is ever changed or deleted.
class AdminSubscriptionIncomeScreen extends ConsumerStatefulWidget {
  const AdminSubscriptionIncomeScreen({super.key});

  @override
  ConsumerState<AdminSubscriptionIncomeScreen> createState() => _AdminSubscriptionIncomeScreenState();
}

/// Innovates' colour and the developer's, everywhere on the page.
const _innovatesColor = BrandColors.blue;
const _developerColor = BrandColors.orange;

void _refresh(WidgetRef ref) {
  ref.invalidate(subscriptionPaymentsProvider);
  ref.invalidate(subscriptionOrganisationsProvider);
}

class _AdminSubscriptionIncomeScreenState extends ConsumerState<AdminSubscriptionIncomeScreen> {
  IncomeRange _range = IncomeRange.year;

  /// The organisation shown alone ([SubscriptionPayment.organisationKey]);
  /// empty for all.
  String _org = '';

  @override
  Widget build(BuildContext context) {
    return PermissionGate(
      title: 'Subscription income',
      permission: PlatformPermission.revenue,
      builder: (context, access) => AppPage(
        title: 'Subscription income',
        body: RefreshIndicator(
          onRefresh: () async {
            _refresh(ref);
            await ref.read(subscriptionPaymentsProvider.future);
          },
          child: AsyncValueView<List<SubscriptionPayment>>(
            value: ref.watch(subscriptionPaymentsProvider),
            onRetry: () => _refresh(ref),
            data: (all) => LayoutBuilder(builder: (context, c) => _content(context, access, all, c.maxWidth)),
          ),
        ),
      ),
    );
  }

  Future<void> _record(List<SubscriptionPayment> all) async {
    final saved = await showAppDialog<bool>(
      context: context,
      builder: (_) => RecordSubscriptionPaymentDialog(payments: all, organisationId: _org.startsWith('gone:') ? null : _org),
    );
    if (saved == true) _refresh(ref);
  }

  Widget _content(BuildContext context, PlatformAccess access, List<SubscriptionPayment> all, double width) {
    final brand = context.brand;
    final pad = width >= 900 ? 32.0 : 16.0;
    final inner = width - pad * 2;
    final today = BhutanTime.today();
    final organisations = ref.watch(subscriptionOrganisationsProvider).valueOrNull ?? const <SubscriptionOrganisation>[];
    final canRecord = access.can(PlatformPermission.revenueRecord);

    final byOrganisation = incomeByOrganisation(
      inRange: _range.of(all, today),
      all: all,
      organisations: organisations,
      today: today,
    );
    final chosen = byOrganisation.where((o) => o.key == _org).firstOrNull;
    final scoped = chosen == null ? all : all.where((p) => p.organisationKey == chosen.key).toList();
    final inRange = _range.of(scoped, today).toList();
    final totals = IncomeTotals.of(inRange);
    final paidUp = byOrganisation
        .where((o) => o.standing == SubscriptionStanding.paidUp || o.standing == SubscriptionStanding.endsSoon)
        .length;

    String money(int chetrum) => formatChetrum(chetrum);
    // Counts up in whole Ngultrum, then lands on the exact figure.
    String Function(num) countTo(int chetrum) => (v) => (v * 100).round() == chetrum ? money(chetrum) : formatNu(v.round());
    final ofThem = totals.amount == 0 ? null : (int share) => ' · ${(100 * share / totals.amount).toStringAsFixed(0)}%';

    // Each number is a summary of the range; a tap shows all that's behind it.
    void details(Widget dialog) => showAppDialog<void>(context: context, builder: (_) => dialog);
    void openPayment(SubscriptionPayment p) => showSubscriptionPayment(context, p, canVoid: canRecord);
    final range = chosen == null ? _range.title : '${chosen.name} · ${_range.title}';
    final kpis = [
      PosStat(
        icon: Icons.payments_rounded,
        value: money(totals.amount),
        count: totals.amount / 100,
        format: countTo(totals.amount),
        label: 'Received',
        note: '${totals.count} ${totals.count == 1 ? 'payment' : 'payments'} ${_range.description}'
            '${totals.voided == 0 ? '' : ' (${totals.voided} voided)'}',
        onTap: () => details(_ReceivedDetails(inRange: inRange, scoped: scoped, range: range, today: today, onOpen: openPayment)),
      ),
      PosStat(
        icon: Icons.business_rounded,
        value: money(totals.innovates),
        count: totals.innovates / 100,
        format: countTo(totals.innovates),
        label: '${SubscriptionSplit.innovates} · ${SubscriptionSplit.innovatesPercent}%',
        note: "Innovates' share${ofThem?.call(totals.innovates) ?? ''}",
        onTap: () => details(
            _ShareDetails(innovates: true, inRange: inRange, scoped: scoped, range: range, today: today, onOpen: openPayment)),
      ),
      PosStat(
        icon: Icons.code_rounded,
        value: money(totals.developer),
        count: totals.developer / 100,
        format: countTo(totals.developer),
        label: '${SubscriptionSplit.developer} · ${SubscriptionSplit.developerPercent}%',
        note: "The developer's share${ofThem?.call(totals.developer) ?? ''}",
        onTap: () => details(
            _ShareDetails(innovates: false, inRange: inRange, scoped: scoped, range: range, today: today, onOpen: openPayment)),
      ),
      if (chosen == null)
        PosStat(
          icon: Icons.apartment_rounded,
          value: '${totals.organisations}',
          count: totals.organisations,
          label: 'Organisations paid',
          note: '$paidUp paid up today',
          onTap: () => details(_OrganisationsPaidDetails(
              organisations: byOrganisation, range: range, onShow: (o) => setState(() => _org = o.key))),
        )
      else
        PosStat(
          icon: Icons.event_available_rounded,
          value: chosen.paidUntil == null ? '—' : formatDate(chosen.paidUntil!),
          label: 'Paid until',
          note: chosen.standing.label,
          onTap: () => details(_PaidUntilDetails(organisation: chosen, payments: scoped, onOpen: openPayment)),
        ),
    ];

    final months = monthlyIncome(scoped, today, 12);
    final chart = ConsoleCard(
      icon: Icons.bar_chart_rounded,
      title: 'Income by month',
      trailing: Text('Last 12 months', style: TextStyle(fontSize: 12.5, color: brand.muted)),
      child: ConsoleBarChart(
        name: 'Subscription income by month',
        height: 220,
        color: BrandColors.green,
        highlight: months.length - 1,
        points: [for (final m in months) (label: _shortMonth.format(m.month), value: m.amount / 100)],
        format: (v) => formatNu(v.round()),
      ),
    );

    final split = ConsoleCard(
      icon: Icons.pie_chart_rounded,
      title: 'The split',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: ConsoleRing(
              size: 150,
              stroke: 18,
              parts: [(totals.innovates ~/ 100, _innovatesColor), (totals.developer ~/ 100, _developerColor)],
              center: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(money(totals.amount), style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: brand.ink)),
                Text('received', style: TextStyle(fontSize: 12, color: brand.muted)),
              ]),
            ),
          ),
          const SizedBox(height: 14),
          ConsoleShareRow(
            color: _innovatesColor,
            label: '${SubscriptionSplit.innovates} (${SubscriptionSplit.innovatesPercent}%)',
            value: money(totals.innovates),
            share: totals.amount == 0 ? 0 : totals.innovates / totals.amount,
          ),
          ConsoleShareRow(
            color: _developerColor,
            label: '${SubscriptionSplit.developer} (${SubscriptionSplit.developerPercent}%)',
            value: money(totals.developer),
            share: totals.amount == 0 ? 0 : totals.developer / totals.amount,
          ),
          const SizedBox(height: 8),
          Text(
            'Split on each payment when it is recorded, to the chetrum, and kept with it. Payments are never changed or '
            'deleted: a wrong one is voided with a reason and stays in the list. Both sides are told of each one.',
            style: TextStyle(fontSize: 12.5, color: brand.muted, height: 1.4),
          ),
        ],
      ),
    );

    Widget pair(Widget a, Widget b, {int fa = 1, int fb = 1}) => inner >= 900
        ? IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(flex: fa, child: a),
              const SizedBox(width: 20),
              Expanded(flex: fb, child: b),
            ]),
          )
        : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [a, const SizedBox(height: 16), b]);

    final filterOptions = [
      const DropdownOption('', 'All organisations'),
      for (final o in byOrganisation) DropdownOption(o.key, o.name, detail: o.standing.label),
    ];

    return ListView(
      padding: pagePadding(context, horizontal: pad, top: 16, bottom: 40),
      children: [
        PageActions(
          text: 'What organisations paid Health Pro for their plans, split '
              '${SubscriptionSplit.innovatesPercent}% Innovates and ${SubscriptionSplit.developerPercent}% the developer.',
          stretch: false,
          bottom: 12,
          children: [
            ExportButton(
              fileName: 'Health Pro subscription income${chosen == null ? '' : ' ${chosen.name}'} '
                  '${_range.title} ${BhutanTime.formatIsoDate(today)}',
              load: () async => incomeSheet(inRange),
            ),
            if (canRecord)
              ButtonShortcut(
                'N',
                label: 'Record a payment',
                child: FilledButton.icon(
                  onPressed: () => _record(all),
                  style: FilledButton.styleFrom(minimumSize: PageActions.buttonSize),
                  icon: const Icon(Icons.add_rounded, size: 20),
                  label: ShortcutLabel('Record a payment', 'N'),
                ),
              ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Wrap(
            spacing: 12,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              // Smaller rather than cut off on a narrow phone or with large text.
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: ConsoleRangePicker<IncomeRange>(
                  values: IncomeRange.values,
                  value: _range,
                  label: (r) => r.label,
                  onChanged: (r) => setState(() => _range = r),
                ),
              ),
              SizedBox(
                width: 260,
                child: SearchableDropdown<String>(
                  options: filterOptions,
                  value: chosen?.key ?? '',
                  searchHint: 'Search organisations',
                  decoration: const InputDecoration(isDense: true, prefixIcon: Icon(Icons.apartment_rounded, size: 18)),
                  onChanged: (v) => setState(() => _org = v ?? ''),
                ),
              ),
            ],
          ),
        ),
        ConsoleCells(columns: inner >= 900 ? 4 : 2, spacing: 14, children: staggered(kpis)),
        const SizedBox(height: 20),
        FadeSlideIn(delay: const Duration(milliseconds: 100), child: pair(chart, split, fa: 3, fb: 2)),
        const SizedBox(height: 20),
        FadeSlideIn(
          delay: const Duration(milliseconds: 160),
          child: ConsoleCard(
            icon: Icons.apartment_rounded,
            title: chosen == null ? 'By organisation' : chosen.name,
            trailing: chosen == null
                ? (inner >= 600 ? Text('Tap one for its payments', style: TextStyle(fontSize: 12.5, color: brand.muted)) : null)
                : ConsoleLink(label: 'All organisations', onPressed: () => setState(() => _org = '')),
            child: _OrganisationsTable(
              rows: chosen == null ? byOrganisation : [chosen],
              onTap: (o) => setState(() => _org = o.key),
            ),
          ),
        ),
        const SizedBox(height: 20),
        FadeSlideIn(
          delay: const Duration(milliseconds: 200),
          child: ConsoleCard(
            icon: Icons.calendar_month_rounded,
            title: 'By month',
            trailing: Text(_range.title, style: TextStyle(fontSize: 12.5, color: brand.muted)),
            child: _MonthsTable(rows: incomeByMonth(inRange)),
          ),
        ),
        const SizedBox(height: 20),
        FadeSlideIn(
          delay: const Duration(milliseconds: 240),
          child: ConsoleCard(
            icon: Icons.receipt_long_rounded,
            title: 'Every payment',
            trailing: Text(_range.title, style: TextStyle(fontSize: 12.5, color: brand.muted)),
            child: inRange.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 18),
                    child: Text(
                      all.isEmpty
                          ? 'No payments yet. Each payment an organisation makes for its plan shows here once recorded.'
                          : 'No payments ${_range.description}.',
                      style: TextStyle(color: brand.muted),
                    ),
                  )
                : _PaymentsTable(rows: inRange, onTap: (p) => showSubscriptionPayment(context, p, canVoid: canRecord)),
          ),
        ),
      ],
    );
  }
}

/// 'Jan 26', under a bar of the chart.
final _shortMonth = DateFormat('MMM yy', 'en_US');

/// An amount in a table's cell: at the end, struck through when voided.
Widget _amount(BuildContext context, int chetrum, {bool voided = false, bool strong = false, Color? color}) {
  final brand = context.brand;
  return Text(
    formatChetrum(chetrum),
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: TextStyle(
      color: voided ? brand.muted : (color ?? brand.ink),
      fontWeight: strong ? FontWeight.w700 : FontWeight.w500,
      decoration: voided ? TextDecoration.lineThrough : null,
    ),
  );
}

Color _standingColor(BuildContext context, SubscriptionStanding s) {
  final brand = context.brand;
  return switch (s) {
    SubscriptionStanding.paidUp => brand.success,
    SubscriptionStanding.endsSoon => brand.warning,
    SubscriptionStanding.lapsed => brand.danger,
    SubscriptionStanding.oneTime => BrandColors.blue,
    SubscriptionStanding.never => brand.muted,
  };
}

class _OrganisationsTable extends StatelessWidget {
  final List<OrganisationIncome> rows;
  final ValueChanged<OrganisationIncome> onTap;

  const _OrganisationsTable({required this.rows, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    if (rows.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: EmptyNote(icon: Icons.business_outlined, art: Art3D.officeBuilding, message: 'No organisations yet.'),
      );
    }
    return DataGrid<OrganisationIncome>(
      rows: rows,
      noun: 'organisations',
      rowLabel: (o) => 'Show only ${o.name}',
      onRowTap: onTap,
      dimmed: (o) => o.standing == SubscriptionStanding.never,
      columns: [
        GridColumn(
          key: 'organisation',
          label: 'Organisation',
          flex: 3,
          sortBy: (o) => o.name.toLowerCase(),
          cell: (context, o) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(o.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w600, color: brand.ink)),
              if (o.gone)
                Text('No longer on Health Pro', style: TextStyle(color: brand.muted, fontSize: 12.5))
              else if (!DataGrid.shows(context, 'until') && o.paidUntil != null)
                Text('Paid until ${formatDate(o.paidUntil!)}', style: TextStyle(color: brand.muted, fontSize: 12.5)),
            ],
          ),
        ),
        GridColumn(
          key: 'count',
          label: 'Payments',
          width: 96,
          showFrom: 720,
          alignEnd: true,
          sortBy: (o) => -o.totals.count,
          cell: (context, o) => Text('${o.totals.count}', style: TextStyle(color: brand.body)),
        ),
        GridColumn(
          key: 'amount',
          label: 'Received',
          width: 124,
          alignEnd: true,
          sortBy: (o) => -o.totals.amount,
          cell: (context, o) => _amount(context, o.totals.amount, strong: true),
        ),
        GridColumn(
          key: 'innovates',
          label: '${SubscriptionSplit.innovates} ${SubscriptionSplit.innovatesPercent}%',
          width: 132,
          showFrom: 860,
          alignEnd: true,
          sortBy: (o) => -o.totals.innovates,
          cell: (context, o) => _amount(context, o.totals.innovates),
        ),
        GridColumn(
          key: 'developer',
          label: '${SubscriptionSplit.developer} ${SubscriptionSplit.developerPercent}%',
          width: 132,
          showFrom: 860,
          alignEnd: true,
          sortBy: (o) => -o.totals.developer,
          cell: (context, o) => _amount(context, o.totals.developer),
        ),
        GridColumn(
          key: 'until',
          label: 'Paid until',
          width: 124,
          showFrom: 600,
          sortBy: (o) => o.paidUntil?.toIso8601String() ?? '',
          cell: (context, o) => Text(o.paidUntil == null ? '—' : formatDate(o.paidUntil!), style: TextStyle(color: brand.body)),
        ),
        GridColumn(
          key: 'standing',
          label: 'Now',
          width: 128,
          showFrom: 440,
          alignEnd: true,
          sortBy: (o) => o.standing.index,
          cell: (context, o) => StatusChip(label: o.standing.label, color: _standingColor(context, o.standing)),
        ),
      ],
    );
  }
}

class _MonthsTable extends StatelessWidget {
  final List<MonthIncome> rows;

  const _MonthsTable({required this.rows});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    if (rows.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 18),
        child: Text('Nothing paid in this period.', style: TextStyle(color: brand.muted)),
      );
    }
    return DataGrid<MonthIncome>(
      rows: rows,
      noun: 'months',
      columns: [
        GridColumn(
          key: 'month',
          label: 'Month',
          flex: 2,
          sortBy: (m) => m.month.toIso8601String(),
          cell: (context, m) => Text(formatMonth(m.month), style: TextStyle(fontWeight: FontWeight.w600, color: brand.ink)),
        ),
        GridColumn(
          key: 'count',
          label: 'Payments',
          width: 96,
          showFrom: 600,
          alignEnd: true,
          sortBy: (m) => m.totals.count,
          cell: (context, m) => Text(
              m.totals.voided == 0 ? '${m.totals.count}' : '${m.totals.count} (+${m.totals.voided} voided)',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: brand.body)),
        ),
        GridColumn(
          key: 'amount',
          label: 'Received',
          width: 124,
          alignEnd: true,
          sortBy: (m) => m.totals.amount,
          cell: (context, m) => _amount(context, m.totals.amount, strong: true),
        ),
        GridColumn(
          key: 'innovates',
          label: '${SubscriptionSplit.innovates} ${SubscriptionSplit.innovatesPercent}%',
          width: 132,
          showFrom: 440,
          alignEnd: true,
          sortBy: (m) => m.totals.innovates,
          cell: (context, m) => _amount(context, m.totals.innovates),
        ),
        GridColumn(
          key: 'developer',
          label: '${SubscriptionSplit.developer} ${SubscriptionSplit.developerPercent}%',
          width: 132,
          showFrom: 520,
          alignEnd: true,
          sortBy: (m) => m.totals.developer,
          cell: (context, m) => _amount(context, m.totals.developer),
        ),
      ],
    );
  }
}

class _PaymentsTable extends StatelessWidget {
  final List<SubscriptionPayment> rows;
  final ValueChanged<SubscriptionPayment> onTap;

  const _PaymentsTable({required this.rows, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    return DataGrid<SubscriptionPayment>(
      rows: rows,
      noun: 'payments',
      rowLabel: (p) => 'Open ${p.number}',
      onRowTap: onTap,
      dimmed: (p) => p.isVoided,
      columns: [
        GridColumn(
          key: 'number',
          label: 'No.',
          width: 92,
          sortBy: (p) => -p.receiptNo,
          cell: (context, p) => Text(p.number, style: TextStyle(fontWeight: FontWeight.w700, color: brand.ink)),
        ),
        GridColumn(
          key: 'paid',
          label: 'Paid on',
          width: 120,
          showFrom: 640,
          sortBy: (p) => p.paidOn.toIso8601String(),
          cell: (context, p) => Text(formatDate(p.paidOn), style: TextStyle(color: brand.body)),
        ),
        GridColumn(
          key: 'organisation',
          label: 'Organisation',
          flex: 3,
          sortBy: (p) => p.organisationName.toLowerCase(),
          cell: (context, p) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(p.organisationName,
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w600, color: brand.ink)),
              Text(
                [
                  if (p.isVoided && !DataGrid.shows(context, 'how')) 'Voided',
                  if (!DataGrid.shows(context, 'paid')) formatDate(p.paidOn),
                  p.planLabel,
                ].join(' · '),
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
          sortBy: (p) => p.periodStart.toIso8601String(),
          cell: (context, p) =>
              Text(p.coversLabel, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: brand.body)),
        ),
        GridColumn(
          key: 'amount',
          label: 'Amount',
          width: 124,
          alignEnd: true,
          sortBy: (p) => -p.amount,
          cell: (context, p) => _amount(context, p.amount, voided: p.isVoided, strong: true),
        ),
        GridColumn(
          key: 'innovates',
          label: SubscriptionSplit.innovates,
          width: 124,
          showFrom: 860,
          alignEnd: true,
          sortBy: (p) => -p.innovatesShare,
          cell: (context, p) => _amount(context, p.innovatesShare, voided: p.isVoided),
        ),
        GridColumn(
          key: 'developer',
          label: SubscriptionSplit.developer,
          width: 124,
          showFrom: 860,
          alignEnd: true,
          sortBy: (p) => -p.developerShare,
          cell: (context, p) => _amount(context, p.developerShare, voided: p.isVoided),
        ),
        GridColumn(
          key: 'how',
          label: 'How',
          width: 120,
          showFrom: 520,
          alignEnd: true,
          sortBy: (p) => p.isVoided ? '~' : p.method.label,
          cell: (context, p) => p.isVoided
              ? StatusChip(label: 'Voided', color: brand.danger)
              : Text(p.method.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: brand.body)),
        ),
      ],
    );
  }
}

/// A payment's details, and Void when [canVoid] and it isn't yet.
Future<void> showSubscriptionPayment(BuildContext context, SubscriptionPayment p, {required bool canVoid}) {
  return showRowDetails(
    context,
    title: '${p.number} · ${p.organisationName}',
    builder: (context) => _PaymentDetails(payment: p, canVoid: canVoid),
  );
}

class _PaymentDetails extends ConsumerWidget {
  final SubscriptionPayment payment;
  final bool canVoid;

  const _PaymentDetails({required this.payment, required this.canVoid});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final brand = context.brand;
    final p = payment;
    Widget line(String label, String value, {Color? color, bool strong = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 150, child: Text(label, style: TextStyle(color: brand.muted))),
              Expanded(
                child: Text(value,
                    style: TextStyle(color: color ?? brand.ink, fontWeight: strong ? FontWeight.w700 : FontWeight.w500)),
              ),
            ],
          ),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (p.isVoided)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: brand.danger.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: brand.danger.withValues(alpha: 0.3)),
              ),
              child: Text(
                'Voided${p.voidedByName == null ? '' : ' by ${p.voidedByName}'} on ${formatMoment(p.voidedAt!)}: '
                '${p.voidReason ?? ''}. It is not counted.',
                style: TextStyle(color: brand.danger, fontWeight: FontWeight.w600),
              ),
            ),
          line('Amount', formatChetrum(p.amount), strong: true),
          line('${SubscriptionSplit.innovates} (${p.innovatesPercentLabel})', formatChetrum(p.innovatesShare), color: brand.ink),
          line('${SubscriptionSplit.developer} (${p.developerPercentLabel})', formatChetrum(p.developerShare), color: brand.ink),
          const Divider(height: 22),
          line('Organisation', p.organisationId == null ? '${p.organisationName} (no longer on Health Pro)' : p.organisationName),
          line('Plan', p.planName ?? 'A deal of its own'),
          line('Paid', p.period.label),
          line('Covers', p.coversLabel),
          line('Paid on', formatDate(p.paidOn)),
          line('How', p.method.label),
          if (p.reference != null) line('Reference', p.reference!),
          if (p.note != null) line('Note', p.note!),
          const Divider(height: 22),
          line('Recorded', '${formatMoment(p.recordedAt)}${p.recordedByName == null ? '' : ' by ${p.recordedByName}'}'),
          if (canVoid && !p.isVoided) ...[
            const SizedBox(height: 14),
            Align(
              alignment: Alignment.centerRight,
              child: ButtonShortcut.remove(
                label: 'Void this payment',
                child: OutlinedButton.icon(
                  onPressed: () async {
                    final voided = await showAppDialog<bool>(context: context, builder: (_) => VoidSubscriptionPaymentDialog(payment: p));
                    if (voided == true && context.mounted) {
                      _refresh(ref);
                      Navigator.of(context).pop();
                    }
                  },
                  style: OutlinedButton.styleFrom(foregroundColor: brand.danger, side: BorderSide(color: brand.danger.withValues(alpha: 0.5))),
                  icon: const Icon(Icons.block_rounded, size: 18),
                  label: ShortcutLabel('Void this payment', WindowKeys.remove.label),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Voids a wrong payment, saying why: it stays in the list, not counted, and
/// both sides are told. It can't be undone.
class VoidSubscriptionPaymentDialog extends ConsumerStatefulWidget {
  final SubscriptionPayment payment;

  const VoidSubscriptionPaymentDialog({super.key, required this.payment});

  @override
  ConsumerState<VoidSubscriptionPaymentDialog> createState() => _VoidSubscriptionPaymentDialogState();
}

class _VoidSubscriptionPaymentDialogState extends ConsumerState<VoidSubscriptionPaymentDialog> {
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
    final p = widget.payment;
    final brand = context.brand;
    return AppDialog(
      icon: Icons.block_rounded,
      danger: true,
      title: Text('Void ${p.number}?'),
      content: SizedBox(
        width: 440,
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '${p.organisationName}, ${formatChetrum(p.amount)} on ${formatDate(p.paidOn)}. It stays in the list, marked '
                'voided, and is no longer counted. Everyone who sees the income is told why. This can\'t be undone: '
                'record the right payment again after.',
                style: TextStyle(color: brand.body, height: 1.4),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _reason,
                autofocus: true,
                maxLength: 200,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Why *', hintText: 'e.g. Entered twice; wrong amount'),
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
      () => ref.read(subscriptionIncomeRepositoryProvider).voidPayment(widget.payment.id, _reason.text),
      success: 'Voided',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.pop(context, true);
  }
}

/// Records a payment an organisation made for its plan. Choosing a plan fills
/// in its price and how often; what it pays for starts the day the
/// organisation's paid period runs out (or the day it paid, when that was
/// over a month ago or there is none). Shows the split before it's recorded.
/// With [invoice], it pays that invoice: its organisation, plan, amount and
/// what it covers are filled in.
class RecordSubscriptionPaymentDialog extends ConsumerStatefulWidget {
  /// Every payment so far, to start from where the organisation is paid until.
  final List<SubscriptionPayment> payments;

  /// The organisation to start with.
  final String? organisationId;

  /// The invoice it pays, if any (Admin -> Plans & invoices).
  final SubscriptionInvoice? invoice;

  const RecordSubscriptionPaymentDialog({super.key, required this.payments, this.organisationId, this.invoice});

  @override
  ConsumerState<RecordSubscriptionPaymentDialog> createState() => _RecordSubscriptionPaymentDialogState();
}

class _RecordSubscriptionPaymentDialogState extends ConsumerState<RecordSubscriptionPaymentDialog> {
  final _form = GlobalKey<FormState>();
  final _amount = MoneyController();
  final _reference = TextEditingController();
  final _note = TextEditingController();
  late String? _org = widget.invoice?.organisationId ??
      (widget.organisationId == null || widget.organisationId!.isEmpty ? null : widget.organisationId);
  late String? _plan = widget.invoice?.planId;
  late PlanPeriod _period = widget.invoice?.period ?? PlanPeriod.month;
  PaymentMethod _method = PaymentMethod.bank;
  late DateTime _paidOn = BhutanTime.today();
  late DateTime _start = widget.invoice?.periodStart ?? _startFor(_org, _paidOn);

  /// Whether the start was picked by hand (then it stays); an invoice's is.
  late bool _startPicked = widget.invoice != null;

  @override
  void initState() {
    super.initState();
    if (widget.invoice case final i?) {
      _amount.text = '${(i.amount / 100).ceil()}';
      _reference.text = i.number;
    }
  }
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_amount, _reference, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  /// The day [org]'s latest paid period runs out, unless that was over a
  /// month before [paidOn]; else [paidOn].
  DateTime _startFor(String? org, DateTime paidOn) {
    DateTime? until;
    for (final p in widget.payments) {
      if (p.organisationId != org || p.isVoided || p.periodEnd == null) continue;
      if (until == null || p.periodEnd!.isAfter(until)) until = p.periodEnd;
    }
    if (until == null || paidOn.difference(until).inDays > 31) return paidOn;
    return until;
  }

  int? get _whole => _amount.amount;

  Future<DateTime?> _pick(DateTime initial, DateTime first, DateTime last) =>
      showDatePicker(context: context, initialDate: initial, firstDate: first, lastDate: last);

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final today = BhutanTime.today();
    final organisations = ref.watch(subscriptionOrganisationsProvider).valueOrNull ?? const <SubscriptionOrganisation>[];
    final plans = ref.watch(allOrganisationPlansProvider).valueOrNull ?? const <OrganisationPlan>[];
    final end = subscriptionEnd(_start, _period);
    final whole = _whole;
    final split = whole == null || whole <= 0 ? null : SubscriptionSplit.of(whole * 100);

    Widget dateField(String label, DateTime value, VoidCallback onTap) => InkWell(
          onTap: _saving ? null : onTap,
          borderRadius: BorderRadius.circular(12),
          child: InputDecorator(
            decoration: InputDecoration(labelText: label, suffixIcon: const Icon(Icons.event_rounded, size: 20)),
            child: Text(formatDate(value)),
          ),
        );

    return AppDialog(
      icon: Icons.payments_outlined,
      title: Text(widget.invoice == null ? 'Record a payment' : 'Record payment of ${widget.invoice!.number}'),
      content: SizedBox(
        width: 520,
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SearchableDropdown<String>(
                  options: [for (final o in organisations) DropdownOption(o.id, o.name)],
                  value: _org,
                  searchHint: 'Search organisations',
                  decoration: const InputDecoration(labelText: 'Organisation that paid *'),
                  validator: (v) => v == null ? 'Choose the organisation' : null,
                  onChanged: _saving || widget.invoice != null
                      ? null
                      : (v) => setState(() {
                            _org = v;
                            if (!_startPicked) _start = _startFor(v, _paidOn);
                          }),
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<String?>(
                  initialValue: _plan,
                  decoration: const InputDecoration(labelText: 'Plan'),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('None: a deal of its own')),
                    for (final p in plans)
                      DropdownMenuItem(
                        value: p.id,
                        child: Text([p.name, p.priceLabel, if (p.periodLabel != null) p.periodLabel!].join(' ')),
                      ),
                  ],
                  onChanged: _saving
                      ? null
                      : (id) => setState(() {
                            _plan = id;
                            final plan = plans.where((p) => p.id == id).firstOrNull;
                            if (plan?.price != null && plan!.price! > 0) {
                              _amount.text = '${plan.price!.round()}';
                              _period = plan.period;
                            }
                          }),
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
                        decoration: const InputDecoration(labelText: 'Amount paid *', prefixText: 'Nu. '),
                        onChanged: (_) => setState(() {}),
                        validator: (v) {
                          final n = parseMoney(v);
                          if (n == null || n <= 0) return 'Enter the amount';
                          if (n > 10000000) return 'Up to Nu. 10,000,000';
                          if (widget.invoice != null && n * 100 < widget.invoice!.amount) {
                            return 'At least ${formatChetrum(widget.invoice!.amount)}';
                          }
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: DropdownButtonFormField<PlanPeriod>(
                        key: ValueKey('period-$_period'),
                        initialValue: _period,
                        decoration: const InputDecoration(labelText: 'Pays for'),
                        items: [for (final p in PlanPeriod.values) DropdownMenuItem(value: p, child: Text(p.label))],
                        onChanged: _saving ? null : (p) => setState(() => _period = p ?? _period),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: dateField('Paid on *', _paidOn, () async {
                        final picked = await _pick(_paidOn, DateTime(today.year - 3), today);
                        if (picked == null || !mounted) return;
                        setState(() {
                          _paidOn = picked;
                          if (!_startPicked) _start = _startFor(_org, picked);
                        });
                      }),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: dateField('Starts *', _start, () async {
                        final picked = await _pick(_start, _paidOn.subtract(const Duration(days: 366)),
                            _paidOn.add(const Duration(days: 366)));
                        if (picked == null || !mounted) return;
                        setState(() {
                          _start = picked;
                          _startPicked = true;
                        });
                      }),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 6, left: 4),
                  child: Text(
                    end == null ? 'One time: no end' : 'Covers ${formatDate(_start)} – ${formatDate(end)}',
                    style: TextStyle(color: brand.muted, fontSize: 12.5),
                  ),
                ),
                const SizedBox(height: 14),
                Text('How it was paid', style: TextStyle(color: brand.muted, fontSize: 12.5)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final m in PaymentMethod.received)
                      ChoiceChip(
                        label: Text(m.label),
                        selected: _method == m,
                        onSelected: _saving ? null : (_) => setState(() => _method = m),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _reference,
                  maxLength: 60,
                  decoration: const InputDecoration(labelText: 'Reference', hintText: 'e.g. the bank transaction number'),
                ),
                TextFormField(
                  controller: _note,
                  maxLength: 300,
                  maxLines: 2,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(labelText: 'Note'),
                ),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: themeTone(context, _innovatesColor).withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: brand.glassBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        split == null
                            ? 'Split ${SubscriptionSplit.innovatesPercent}% ${SubscriptionSplit.innovates}, '
                                '${SubscriptionSplit.developerPercent}% the developer.'
                            : '${SubscriptionSplit.innovates} gets ${formatChetrum(split.innovates)} '
                                '(${SubscriptionSplit.innovatesPercent}%), the developer ${formatChetrum(split.developer)} '
                                '(${SubscriptionSplit.developerPercent}%).',
                        style: TextStyle(color: brand.ink, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Once recorded it is never changed or deleted, only voided with a reason. Everyone who sees the '
                        'income is told.',
                        style: TextStyle(color: brand.muted, fontSize: 12.5),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.pop(context, false), child: const ShortcutLabel('Cancel', WindowKeys.close)),
        SubmitButton('Record', onPressed: _saving ? null : _save),
      ],
    );
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    final ok = await runAction(
      context,
      () => ref.read(subscriptionIncomeRepositoryProvider).record(
            SubscriptionPaymentDraft(
              organisationId: _org!,
              planId: _plan,
              period: _period,
              amount: _whole!,
              paidOn: _paidOn,
              periodStart: _start,
              method: _method,
              reference: _reference.text,
              note: _note.text,
              invoiceId: widget.invoice?.id,
            ),
          ),
      success: widget.invoice == null ? 'Recorded' : 'Recorded: ${widget.invoice!.number} is paid',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.pop(context, true);
  }
}
