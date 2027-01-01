import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:health_pro_core/health_pro_core.dart';

import '../data/gst_report.dart';
import '../data/sales_models.dart' show bhutanGstRate;
import '../data/sales_repository.dart';
import '../sales_permissions.dart';
import '../sales_routes.dart';
import '../shell/sales_navigation.dart';
import 'pos_kit.dart';
import 'sales_widgets.dart';

part 'gst_purchase_form.dart';

/// GST report: what a GST return needs for a tax period. GST charged at the
/// counter and in membership fees, less the GST on purchases that is claimed back, is what to pay;
/// with the receipts and tax invoices behind it, and what was paid over.
class GstReportScreen extends StatelessWidget {
  final String venueId;

  const GstReportScreen({super.key, required this.venueId});

  @override
  Widget build(BuildContext context) => SalesStaffPage(
        venueId: venueId,
        title: 'GST report',
        permission: SalesPermission.manage,
        builder: (context, access) => _GstReportPage(access: access),
      );
}

enum _Tab { summary, receipts, purchases, paid }

enum _Show {
  all('All'),
  taxed('With GST'),
  untaxed('Without GST'),
  voided('Voided');

  const _Show(this.label);
  final String label;

  bool has(GstReceipt r) => switch (this) {
        _Show.all => true,
        _Show.taxed => !r.voided && r.gst > 0,
        _Show.untaxed => !r.voided && r.untaxed > 0,
        _Show.voided => r.voided,
      };
}

final _findKey = ShortcutKeys.character('/');
final _addKey = ShortcutKeys.character('N');

/// Below 0 too: more claimed than charged.
String _nu(int amount) => amount < 0 ? '- ${formatNu(-amount)}' : formatNu(amount);

class _GstReportPage extends ConsumerStatefulWidget {
  final VenueAccess access;

  const _GstReportPage({required this.access});

  @override
  ConsumerState<_GstReportPage> createState() => _GstReportPageState();
}

class _GstReportPageState extends ConsumerState<_GstReportPage> {
  String get _id => widget.access.venue.id;
  GstPeriod _period = GstPeriod.of(GstSpan.month, BhutanTime.today());
  _Tab _tab = _Tab.summary;
  _Show _show = _Show.all;
  final _search = TextEditingController();
  final _searchFocus = FocusNode();

  GstQuery get _query => (venueId: _id, period: _period);

  @override
  void dispose() {
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _details(Widget dialog) => showAppDialog<void>(context: context, builder: (_) => dialog);

  Future<void> _edit([GstPurchase? purchase]) async {
    final saved = await showAppDialog<bool>(
        context: context,
        builder: (_) => _GstPurchaseForm(venueId: purchase?.branchId ?? _id, branch: purchase?.branch ?? widget.access.venue.name, purchase: purchase));
    if (saved == true && mounted) ref.invalidate(gstReportProvider);
  }

  Future<void> _openReceipt(GstReceipt r) async {
    // The gym's own page has its receipts.
    if (r.membership) return context.push<void>('/gyms/${r.branchId}/manage/income');
    try {
      final sale = await ref.read(salesRepositoryProvider).sale(r.id);
      if (!mounted) return;
      final voided = await showSale(context, ref, sale, canVoid: true);
      if (voided && mounted) {
        ref
          ..invalidate(gstReportProvider)
          ..invalidate(gstReceiptsProvider);
      }
    } catch (e) {
      if (mounted) showFeedback(context, friendlyError(e), problem: true);
    }
  }

  @override
  Widget build(BuildContext context) => AppPage(
        title: 'GST report',
        body: AsyncValueView<GstReport>(
          value: ref.watch(gstReportProvider(_query)),
          onRetry: () => ref.invalidate(gstReportProvider(_query)),
          data: (report) => _page(context, report),
        ),
      );

  Widget _page(BuildContext context, GstReport r) {
    final width = MediaQuery.sizeOf(context).width;
    final wide = width >= 700;
    void print() => printReport(context, () => gstReportHtml(r, _period));
    final account = r.account;
    // Not registered, and never charged any: nothing to report.
    final none = !r.registered && r.charged == 0 && r.claimed == 0 && (account == null || (account.closing == 0 && account.lines.isEmpty));
    final tab = _tab == _Tab.paid && account == null ? _Tab.summary : _tab;
    final page = ListView(
      padding: pagePadding(context, top: 16, bottom: 40),
      children: [
        PageActions(
          text: 'What to fill in your GST return: GST on sales less GST on purchases.${r.tpn == null ? '' : ' TPN ${r.tpn}.'}',
          children: [
            if (wide)
              OutlinedButton.icon(
                onPressed: print,
                style: OutlinedButton.styleFrom(minimumSize: PageActions.buttonSize),
                icon: const Icon(Icons.print_outlined, size: 18),
                label: ShortcutLabel('Print', WindowKeys.print.label),
              )
            else
              IconButton(tooltip: 'Print', onPressed: print, icon: const Icon(Icons.print_outlined)),
            ExportButton(
                compact: width < 1200, fileName: '${r.organisation} GST ${_fileWord(tab)} ${_period.label}', load: () => _sheet(tab, r)),
            FilledButton.icon(
              onPressed: _edit,
              style: FilledButton.styleFrom(minimumSize: PageActions.buttonSize),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: ShortcutLabel(wide ? 'Add purchase' : 'Add', _addKey.label),
            ),
          ],
        ),
        Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          ConsoleRangePicker<GstSpan>(
            values: GstSpan.values,
            value: _period.span,
            label: (s) => s.label,
            onChanged: (s) => setState(() {
              final today = BhutanTime.today();
              // The one with the day looked at, or today when it is in it.
              final now = GstPeriod.of(s, today);
              final at = GstPeriod.of(s, _period.from);
              _period = !today.isBefore(_period.from) && !today.isAfter(_period.to) ? now : at;
            }),
          ),
          _PeriodArrows(period: _period, onChanged: (p) => setState(() => _period = p)),
        ]),
        const SizedBox(height: 14),
        if (none)
          EmptyState(
            icon: Icons.percent_rounded,
            art: Art3D.classicalBuilding,
            title: 'No GST charged in ${_period.label}',
            message: 'Registered for GST? Turn it on with your TPN, and the counter adds it to every sale and it is reported here.',
            actionLabel: 'GST settings',
            onAction: () => context.go(SalesRoutes.settingsFor(_id)),
          )
        else ...[
          _figures(context, r),
          const SizedBox(height: 20),
          ViewTabs<_Tab>(
            selected: tab,
            onChanged: (t) => setState(() => _tab = t),
            tabs: [
              ViewTab(value: _Tab.summary, label: wide ? 'GST return' : 'Return', icon: Icons.summarize_outlined),
              const ViewTab(value: _Tab.receipts, label: 'Sales', icon: Icons.receipt_long_outlined),
              const ViewTab(value: _Tab.purchases, label: 'Purchases', icon: Icons.local_shipping_outlined),
              if (account != null) ViewTab(value: _Tab.paid, label: wide ? 'Paid over' : 'Paid', icon: Icons.account_balance_outlined),
            ],
          ),
          const SizedBox(height: 14),
          ...switch (tab) {
            _Tab.summary => _summary(context, r),
            _Tab.receipts => [_receipts(context, r)],
            _Tab.purchases => _purchases(context, r),
            _Tab.paid => _paid(context, account!),
          },
        ],
      ],
    );
    return PageShortcuts(
      title: 'GST report',
      shortcuts: [
        PageShortcut(_addKey, 'Add a purchase', _edit),
        PageShortcut(WindowKeys.print, 'Print', print),
        if (!none)
          PageShortcut(_findKey, 'Find a receipt', () {
            setState(() => _tab = _Tab.receipts);
            WidgetsBinding.instance.addPostFrameCallback((_) => _searchFocus.requestFocus());
          }),
      ],
      child: page,
    );
  }

  Widget _figures(BuildContext context, GstReport r) {
    final brand = context.brand;
    final account = r.account;
    final by = _period.fileBy;
    return ConsoleCells(columns: MediaQuery.sizeOf(context).width >= 1000 ? 4 : 2, spacing: 12, children: [
      PosStat(
        icon: Icons.point_of_sale_rounded,
        value: formatNu(r.charged),
        label: 'GST on sales',
        note: 'On ${formatNu(r.taxable)} sold',
        onTap: () => _details(DetailsDialog(icon: Icons.point_of_sale_rounded, color: brand.accent, title: 'GST on sales', subtitle: _period.label, children: [
          DetailFacts([(formatNu(r.charged), 'GST'), (formatNu(r.taxable), 'Sales with GST'), ('${r.count}', r.count == 1 ? 'Receipt' : 'Receipts')]),
          if (r.byRate.isEmpty) const DetailEmpty('No GST was charged in this period.') else const DetailHeading('By rate'),
          for (final x in r.byRate)
            DetailShare(
                icon: Icons.percent_rounded,
                label: '${x.rate}%',
                note: 'On ${formatNu(x.taxable)} before GST',
                value: formatNu(x.gst),
                share: DetailShare.of(x.gst, r.charged),
                color: brand.accent),
          if (r.feesGst > 0) ...[
            const DetailHeading('Where it came from'),
            DetailBox([
              DetailLine('Counter sales', formatNu(r.charged - r.feesGst)),
              DetailLine('Membership fees', formatNu(r.feesGst)),
            ]),
          ],
        ])),
      ),
      PosStat(
        icon: Icons.local_shipping_outlined,
        value: formatNu(r.claimed),
        label: 'GST on purchases',
        note: r.purchases.isEmpty ? 'None added yet' : 'Claimed on ${detailCount(r.purchases.length, 'invoice')}',
        onTap: () => _details(
            DetailsDialog(icon: Icons.local_shipping_outlined, color: brand.accent, title: 'GST on purchases', subtitle: _period.label, children: [
          DetailFacts([(formatNu(r.claimed), 'Claimed'), (formatNu(r.purchases.fold(0, (n, p) => n + p.gst)), 'On the invoices')]),
          if (r.purchases.isEmpty) const DetailEmpty('No tax invoices from suppliers in this period. Add them with Add purchase.') else const DetailHeading('Tax invoices'),
          if (r.purchases.isNotEmpty)
            DetailRows([
              for (final p in r.purchases)
                DetailRow(title: p.supplier, subtitle: 'Invoice ${p.invoiceNo} · ${formatDate(p.onDay)}', value: formatNu(p.claim), onTap: () => _edit(p)),
            ]),
        ])),
      ),
      PosStat(
        icon: r.net < 0 ? Icons.redo_rounded : Icons.request_quote_outlined,
        value: formatNu(r.net.abs()),
        label: r.net < 0 ? 'To carry forward' : 'This period',
        note: by == null ? 'Sales less purchases' : 'File by ${formatDate(by)}',
        onTap: () => _details(DetailsDialog(
            icon: Icons.request_quote_outlined, color: brand.accent, title: r.net < 0 ? 'To carry forward' : 'GST for the period', subtitle: _period.label, children: [
          DetailBox([
            DetailLine('GST on sales', formatNu(r.charged)),
            DetailLine('GST claimed on purchases', _nu(-r.claimed)),
            DetailLine(r.net < 0 ? 'To carry forward' : 'To pay', formatNu(r.net.abs()), bold: true, total: true),
          ]),
          if (by != null) DetailNote(icon: Icons.event_outlined, text: 'The return for ${_period.label} is filed and paid by ${formatDate(by)}, 30 days after it ends.'),
          if (r.net < 0)
            const DetailNote(icon: Icons.info_outline_rounded, text: 'More was paid on purchases than charged on sales. It is carried to the next period, or asked back from the tax office.'),
        ])),
      ),
      if (account != null)
        PosStat(
          icon: Icons.account_balance_outlined,
          value: _nu(account.closing),
          label: 'Still to pay',
          note: account.paid == 0 ? 'Every period so far' : '${_nu(account.paid)} paid over',
          onTap: () => _details(DetailsDialog(
              icon: Icons.account_balance_outlined, color: brand.accent, title: 'GST still to pay', subtitle: 'At the end of ${_period.label}', children: [
            DetailBox([
              DetailLine('From before', _nu(account.opening)),
              DetailLine('GST on sales', _nu(account.charged)),
              DetailLine('GST claimed on purchases', _nu(-account.claimed)),
              DetailLine('Paid to the tax office', _nu(-account.paid)),
              DetailLine('Still to pay', _nu(account.closing), bold: true, total: true),
            ]),
            const DetailNote(icon: Icons.balance_outlined, text: 'The whole organisation\'s, the same as GST to pay in Office → Accounts.'),
          ])),
        )
      else
        PosStat(
          icon: Icons.money_off_rounded,
          value: formatNu(r.untaxed),
          label: 'Without GST',
          note: 'Sold with no GST on it',
          onTap: () => _details(DetailsDialog(icon: Icons.money_off_rounded, color: brand.accent, title: 'Sales without GST', subtitle: _period.label, children: [
            DetailFacts([(formatNu(r.untaxed), 'Without GST'), (formatNu(r.taxable), 'With GST')]),
          ])),
        ),
    ]);
  }

  List<Widget> _summary(BuildContext context, GstReport r) {
    final months = r.months;
    final all = r.taxable + r.untaxed;
    final left = PosSection(
      title: 'Sales',
      note: 'Before GST',
      child: Column(children: [
        if (r.byRate.length > 1)
          for (final x in r.byRate) DetailLine('With GST at ${x.rate}%', formatNu(x.taxable))
        else
          DetailLine('With GST${r.byRate.isEmpty ? '' : ' at ${r.byRate.single.rate}%'}', formatNu(r.taxable)),
        DetailLine('Without GST', formatNu(r.untaxed), note: r.untaxed == 0 ? null : 'Marked No GST, or GST was off'),
        DetailLine('All sales', formatNu(all), bold: true, total: true),
        if (r.fees > 0) ...[
          DetailLine('At the counter', formatNu(all - r.fees)),
          DetailLine('Membership fees', formatNu(r.fees)),
        ],
      ]),
    );
    final right = PosSection(
      title: 'GST',
      note: _period.label,
      child: Column(children: [
        DetailLine('GST on sales', formatNu(r.charged), note: 'Output tax'),
        DetailLine('GST on purchases', _nu(-r.claimed), note: 'Input tax credit'),
        DetailLine(r.net < 0 ? 'To carry forward' : 'To pay', formatNu(r.net.abs()), bold: true, total: true),
      ]),
    );
    return [
      LayoutBuilder(
        builder: (context, c) => c.maxWidth < 800
            ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [left, const SizedBox(height: 12), right])
            : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: left), const SizedBox(width: 14), Expanded(child: right)]),
      ),
      if (months.length > 1) ...[const SizedBox(height: 14), _monthsTable(r, months)],
      const SizedBox(height: 14),
      if (r.feesUntaxed > 0 && r.registered && !r.memberships)
        DetailNote(
            icon: Icons.warning_amber_rounded,
            color: context.brand.warning,
            text: '${formatNu(r.feesUntaxed)} of membership fees has no GST in it. If yours should, the owner turns it on in GST settings.'),
      if (r.feesHidden)
        DetailNote(
            icon: Icons.visibility_off_outlined,
            color: context.brand.muted,
            text: 'Membership fees are left out where your role doesn\'t include payments and income. The return needs them too.'),
      if (r.untaxed > 0 && r.taxable > 0)
        DetailNote(
            icon: Icons.pie_chart_outline_rounded,
            color: context.brand.muted,
            text: '${(r.taxable * 100 / all).round()}% of these sales had GST. What you bought for both kinds of sale can usually be claimed for that part only.'),
      if (r.branches < r.allBranches)
        DetailNote(
            icon: Icons.store_outlined,
            color: context.brand.muted,
            text: 'This covers ${r.branches} of the organisation\'s ${r.allBranches} branches: those where you manage sales. The return is for all of them.'),
    ];
  }

  Widget _monthsTable(GstReport r, List<GstMonthLine> months) {
    final many = r.manyBranches;
    return PosTable<GstMonthLine>(
      key: ValueKey(_period),
      noun: many ? 'branch' : 'month',
      rows: months,
      columns: [
        PosColumn('Month', sortBy: (m) => m.month),
        if (many) PosColumn('Branch', width: 190, sortBy: (m) => m.branch.toLowerCase()),
        PosColumn('With GST', width: _money, right: true, sortBy: (m) => m.taxable),
        PosColumn('Without', width: _money, right: true, fullOnly: true, sortBy: (m) => m.untaxed),
        PosColumn('GST on sales', width: _money, right: true, sortBy: (m) => m.gst),
        PosColumn('Claimed', width: _money, right: true, fullOnly: true, sortBy: (m) => m.claimed),
        PosColumn('To pay', width: _money, right: true, sortBy: (m) => m.gst - m.claimed),
      ],
      row: (m, wide, full) => _Row(
        wide: wide,
        title: formatMonth(m.month),
        note: wide ? null : [if (many) m.branch, 'On ${formatNu(m.taxable)}', if (m.claimed > 0) '${formatNu(m.claimed)} claimed'].join(' · '),
        cells: [
          if (many) _Cell(m.branch, 190, left: true),
          _Cell(formatNu(m.taxable), _money),
          if (full) _Cell(formatNu(m.untaxed), _money),
          _Cell(formatNu(m.gst), _money),
          if (full) _Cell(formatNu(m.claimed), _money),
          _Cell(_nu(m.gst - m.claimed), _money, strong: true),
        ],
        phoneValue: _nu(m.gst - m.claimed),
      ),
    );
  }

  Widget _receipts(BuildContext context, GstReport r) => AsyncValueView<List<GstReceipt>>(
        value: ref.watch(gstReceiptsProvider(_query)),
        onRetry: () => ref.invalidate(gstReceiptsProvider(_query)),
        data: (all) {
          final q = _search.text.trim().toLowerCase();
          final found = [
            for (final x in all)
              if (q.isEmpty || '${x.receiptNo ?? ''}' == q.replaceAll('#', '') || (x.customer ?? '').toLowerCase().contains(q)) x,
          ];
          final shown = found.where(_show.has).toList();
          final many = {for (final x in all) x.branch}.length > 1;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            PosFinder(
              search: _search,
              focus: _searchFocus,
              shortcut: _findKey.label,
              hint: 'Receipt no. or customer',
              onSearch: () => setState(() {}),
              // The page's own tabs have the plain digits.
              secondTabs: true,
              tabs: [
                for (final s in _Show.values)
                  PosCategoryTab(label: s.label, count: found.where(s.has).length, selected: _show == s, onTap: () => setState(() => _show = s)),
              ],
            ),
            const SizedBox(height: 14),
            if (shown.isEmpty)
              EmptyNote(icon: Icons.receipt_long_outlined, message: q.isEmpty ? 'No sales to show in ${_period.label}.' : 'No receipt matches "${_search.text.trim()}".')
            else
              PosTable<GstReceipt>(
                key: ValueKey('$_show $q ${_period.label}'),
                noun: 'receipt',
                rows: shown,
                columns: [
                  PosColumn('Receipt', sortBy: (x) => x.receiptNo ?? 0),
                  PosColumn('Date', width: 110, sortBy: (x) => x.onDay),
                  PosColumn('With GST', width: _money, right: true, sortBy: (x) => x.taxable),
                  PosColumn('Without', width: _money, right: true, fullOnly: true, sortBy: (x) => x.untaxed),
                  PosColumn('GST', width: 90, right: true, sortBy: (x) => x.gst),
                  PosColumn('Total', width: _money, right: true, sortBy: (x) => x.total),
                ],
                row: (x, wide, full) => _Row(
                  wide: wide,
                  title: x.receiptNo == null ? 'Receipt' : 'No. ${x.receiptNo}',
                  note: [
                    if (x.voided) x.membership ? 'Refunded' : 'Voided',
                    if (x.membership) 'Membership',
                    if (!wide) formatShortDate(x.onDay),
                    if ((x.customer ?? '').isNotEmpty) x.customer!,
                    if (many) x.branch,
                    if (!wide && x.gst > 0) 'GST ${formatNu(x.gst)}',
                  ].join(' · '),
                  faded: x.voided,
                  cells: [
                    _Cell(formatShortDate(x.onDay), 110, left: true),
                    _Cell(formatNu(x.taxable), _money),
                    if (full) _Cell(formatNu(x.untaxed), _money),
                    _Cell(formatNu(x.gst), 90),
                    _Cell(formatNu(x.total), _money, strong: true),
                  ],
                  phoneValue: formatNu(x.total),
                  onTap: () => _openReceipt(x),
                ),
              ),
          ]);
        },
      );

  List<Widget> _purchases(BuildContext context, GstReport r) => [
        if (r.purchases.isEmpty)
          EmptyState(
            icon: Icons.local_shipping_outlined,
            art: Art3D.truck,
            title: 'No tax invoices in ${_period.label}',
            message: 'Add the tax invoices you were given when buying for the business. The GST on them comes off what you pay.',
            actionLabel: 'Add purchase',
            onAction: _edit,
          )
        else
          PosTable<GstPurchase>(
            key: ValueKey(_period),
            noun: 'invoice',
            rows: r.purchases,
            columns: [
              PosColumn('Supplier', sortBy: (p) => p.supplier.toLowerCase()),
              PosColumn('Invoice', width: 130, fullOnly: true, sortBy: (p) => p.invoiceNo.toLowerCase()),
              PosColumn('Date', width: 110, sortBy: (p) => p.onDay),
              PosColumn('Before GST', width: _money, right: true, sortBy: (p) => p.amount),
              PosColumn('GST', width: 90, right: true, sortBy: (p) => p.gst),
              PosColumn('Claimed', width: _money, right: true, sortBy: (p) => p.claim),
            ],
            row: (p, wide, full) => _Row(
              wide: wide,
              title: p.supplier,
              note: [
                'TPN ${p.supplierTpn}',
                if (!full) 'Invoice ${p.invoiceNo}',
                if (!wide) formatShortDate(p.onDay),
                if (r.manyBranches) p.branch,
              ].join(' · '),
              cells: [
                if (full) _Cell(p.invoiceNo, 130, left: true),
                _Cell(formatShortDate(p.onDay), 110, left: true),
                _Cell(formatNu(p.amount), _money),
                _Cell(formatNu(p.gst), 90),
                _Cell(formatNu(p.claim), _money, strong: true),
              ],
              phoneValue: formatNu(p.claim),
              onTap: () => _edit(p),
            ),
          ),
        const SizedBox(height: 14),
        DetailNote(
            icon: Icons.info_outline_rounded,
            color: context.brand.muted,
            text: 'Only GST on a tax invoice (or a customs declaration) for the business can be claimed. Keep the paper. The purchase itself is recorded in '
                'Expenses or Purchases as usual, with the GST in its price.'),
      ];

  List<Widget> _paid(BuildContext context, GstAccount a) => [
        if (a.lines.isEmpty)
          EmptyNote(icon: Icons.account_balance_outlined, message: 'No GST paid over in ${_period.label}.')
        else
          PosTable<GstPaid>(
            key: ValueKey(_period),
            noun: 'payment',
            rows: a.lines,
            columns: [
              const PosColumn('Payment'),
              PosColumn('Date', width: 120, sortBy: (l) => l.onDay),
              PosColumn('Paid', width: _money, right: true, sortBy: (l) => l.paid),
            ],
            row: (l, wide, full) => _Row(
              wide: wide,
              title: l.details,
              note: wide ? null : formatDate(l.onDay),
              cells: [_Cell(formatShortDate(l.onDay), 120, left: true), _Cell(_nu(l.paid), _money, strong: true)],
              phoneValue: _nu(l.paid),
            ),
          ),
        const SizedBox(height: 14),
        DetailNote(
            icon: Icons.info_outline_rounded,
            color: context.brand.muted,
            text: 'When you pay the tax office, record it in Office: in the Bank book as Other money out for GST, or in the Cash book as GST paid. It shows here by itself.'),
      ];

  static String _fileWord(_Tab tab) =>
      switch (tab) { _Tab.summary => 'return', _Tab.receipts => 'sales', _Tab.purchases => 'purchases', _Tab.paid => 'paid' };

  /// What the open tab shows.
  Future<Spreadsheet> _sheet(_Tab tab, GstReport r) async => switch (tab) {
        _Tab.summary => gstReturnSheet(r, _period),
        _Tab.receipts => Spreadsheet(
            sheetName: 'GST on sales',
            headings: const ['Receipt', 'Date', 'Type', 'Branch', 'Customer', 'With GST (before it)', 'Without GST', 'Rate %', 'GST', 'Total', 'Voided'],
            rows: [
              for (final x in await ref.read(gstReceiptsProvider(_query).future))
                [x.receiptNo, x.onDay, x.membership ? 'Membership' : 'Counter sale', x.branch, x.customer, x.taxable, x.untaxed, x.rate, x.gst, x.total, x.voided ? 'Yes' : 'No'],
            ]),
        _Tab.purchases => Spreadsheet(
            sheetName: 'GST on purchases',
            headings: const ['Date', 'Supplier', 'Supplier TPN', 'Invoice no.', 'Branch', 'Before GST', 'GST', 'Claimed', 'Note'],
            textColumns: const {2, 3},
            rows: [for (final p in r.purchases) [p.onDay, p.supplier, p.supplierTpn, p.invoiceNo, p.branch, p.amount, p.gst, p.claim, p.note]]),
        _Tab.paid => Spreadsheet(
            sheetName: 'GST paid', headings: const ['Date', 'Payment', 'Paid'], rows: [for (final l in r.account?.lines ?? const <GstPaid>[]) [l.onDay, l.details, l.paid]]),
      };
}

/// The lines of the return: on the sheet, and on paper.
List<(String, int)> _returnLines(GstReport r) => [
      for (final x in r.byRate) ('Sales with GST at ${x.rate}% (before GST)', x.taxable),
      ('Sales without GST', r.untaxed),
      ('All sales (before GST)', r.taxable + r.untaxed),
      if (r.fees > 0) ('Membership fees in them (before GST)', r.fees),
      ('GST on sales (output tax)', r.charged),
      ('GST claimed on purchases (input tax credit)', -r.claimed),
      (r.net < 0 ? 'To carry forward' : 'GST to pay for the period', r.net.abs()),
    ];

Spreadsheet gstReturnSheet(GstReport r, GstPeriod period) =>
    Spreadsheet(sheetName: 'GST return', headings: ['${period.label}${r.tpn == null ? '' : ', TPN ${r.tpn}'}', 'Nu.'], rows: [
      for (final (name, amount) in _returnLines(r)) [name, amount],
    ]);

/// The report on paper: the return, by month and branch, the purchases, and
/// GST to pay.
String gstReportHtml(GstReport r, GstPeriod period) {
  final months = r.months;
  final account = r.account;
  final by = period.fileBy;
  return reportHtml(
    organisation: r.organisation,
    title: 'GST report',
    subtitle: period.label,
    details: [
      ('TPN', r.tpn ?? '-'),
      ('Period', '${formatDate(period.from)} to ${formatDate(period.to)}'),
      if (by != null) ('File by', formatDate(by)),
      ('Branches', r.branches < r.allBranches ? '${r.branches} of ${r.allBranches}' : 'All (${r.allBranches})'),
    ],
    tables: [
      (
        heading: 'GST return',
        columns: const ['', 'Amount'],
        numeric: const {1},
        footer: true,
        rows: [for (final (name, amount) in _returnLines(r)) [name, _nu(amount)]],
      ),
      if (months.length > 1)
        (
          heading: 'By month${r.manyBranches ? ' and branch' : ''}',
          columns: const ['Month', 'Branch', 'With GST', 'Without', 'GST on sales', 'Claimed', 'To pay'],
          numeric: const {2, 3, 4, 5, 6},
          footer: true,
          rows: [
            for (final m in months)
              [formatMonth(m.month), m.branch, _nu(m.taxable), _nu(m.untaxed), _nu(m.gst), _nu(m.claimed), _nu(m.gst - m.claimed)],
            ['Total', '', _nu(r.taxable), _nu(r.untaxed), _nu(r.charged), _nu(r.claimed), _nu(r.net)],
          ],
        ),
      if (r.purchases.isNotEmpty)
        (
          heading: 'GST on purchases',
          columns: const ['Date', 'Supplier', 'TPN', 'Invoice', 'Before GST', 'GST', 'Claimed'],
          numeric: const {4, 5, 6},
          footer: true,
          rows: [
            for (final p in r.purchases) [formatDate(p.onDay), p.supplier, p.supplierTpn, p.invoiceNo, _nu(p.amount), _nu(p.gst), _nu(p.claim)],
            ['Total', '', '', '', _nu(r.purchases.fold(0, (n, p) => n + p.amount)), _nu(r.purchases.fold(0, (n, p) => n + p.gst)), _nu(r.claimed)],
          ],
        ),
      if (account != null)
        (
          heading: 'GST to pay, every branch',
          columns: const ['', 'Amount'],
          numeric: const {1},
          footer: true,
          rows: [
            ['From before', _nu(account.opening)],
            ['GST on sales', _nu(account.charged)],
            ['GST claimed on purchases', _nu(-account.claimed)],
            ['Paid to the tax office', _nu(-account.paid)],
            ['Still to pay', _nu(account.closing)],
          ],
        ),
    ],
    note: r.feesHidden ? 'Membership fees are left out at branches where the person who printed this can\'t see payments and income.' : null,
    signatures: const ['Prepared by', 'Approved by'],
  );
}

const _money = 118.0;

/// The period, with the one before and after it: from when GST began to now.
class _PeriodArrows extends StatelessWidget {
  final GstPeriod period;
  final ValueChanged<GstPeriod> onChanged;

  const _PeriodArrows({required this.period, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    return Container(
      decoration: BoxDecoration(
          color: ConsoleInk.of(context).card, borderRadius: BorderRadius.circular(14), border: Border.all(color: brand.glassBorder)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        IconButton(
            tooltip: '${period.span.label} before',
            onPressed: period.from.isAfter(gstBegan) ? () => onChanged(period.before) : null,
            icon: const Icon(Icons.chevron_left_rounded)),
        // As wide for May as for September, so the arrows stay put.
        SizedBox(
          width: 132,
          child: Text(period.label,
              textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w700, color: brand.ink)),
        ),
        IconButton(
            tooltip: '${period.span.label} after',
            onPressed: period.after.from.isAfter(BhutanTime.today()) ? null : () => onChanged(period.after),
            icon: const Icon(Icons.chevron_right_rounded)),
      ]),
    );
  }
}

class _Cell {
  final String text;
  final double width;
  final bool left;
  final bool strong;

  const _Cell(this.text, this.width, {this.left = false, this.strong = false});
}

/// A line of the page's tables: a name with a note under it, then its cells;
/// on a phone, the name, the note and one amount.
class _Row extends StatelessWidget {
  final bool wide;
  final String title;
  final String? note;
  final List<_Cell> cells;
  final String phoneValue;
  final bool faded;
  final VoidCallback? onTap;

  const _Row({required this.wide, required this.title, required this.cells, required this.phoneValue, this.note, this.faded = false, this.onTap});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    const figures = [FontFeature.tabularFigures()];
    final strong = TextStyle(
        fontSize: 14.5,
        fontWeight: FontWeight.w700,
        color: faded ? brand.muted : ink.heading,
        decoration: faded ? TextDecoration.lineThrough : null,
        fontFeatures: figures);
    final plain = TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: faded ? brand.muted : ink.body, fontFeatures: figures);
    final name = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Text(title, maxLines: wide ? 1 : 2, overflow: TextOverflow.ellipsis, style: strong),
      if ((note ?? '').isNotEmpty) ...[
        const SizedBox(height: 2),
        Text(note!, maxLines: wide ? 1 : 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: brand.muted)),
      ],
    ]);
    return InkWell(
      onTap: onTap,
      hoverColor: brand.accent.withValues(alpha: brand.isLight ? 0.04 : 0.08),
      child: Padding(
        padding: wide ? PosTable.rowPadding : const EdgeInsets.fromLTRB(14, 11, 8, 11),
        child: Row(children: [
          Expanded(child: Padding(padding: const EdgeInsets.only(right: 12), child: name)),
          if (wide)
            for (final c in cells)
              SizedBox(
                width: c.width,
                child: Text(c.text, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: c.left ? TextAlign.left : TextAlign.right, style: c.strong ? strong : plain),
              )
          else
            Text(phoneValue, style: strong),
          SizedBox(
            width: wide ? PosTable.openWidth : 24,
            height: 24,
            child: onTap == null ? null : Align(alignment: Alignment.centerRight, child: Icon(Icons.chevron_right_rounded, size: 20, color: brand.muted)),
          ),
        ]),
      ),
    );
  }
}
