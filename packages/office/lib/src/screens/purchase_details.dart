part of 'purchase_screens.dart';

/// The orders behind a key figure: by supplier, and each one, which opens.
class _OrdersDetails extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Purchases all;
  final List<PurchaseOrder> orders;
  final int Function(PurchaseOrder) amount;
  final String Function(PurchaseOrder) note;
  final bool money;
  final void Function(PurchaseOrder) onOpen;

  const _OrdersDetails({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.all,
    required this.orders,
    required this.amount,
    required this.note,
    required this.money,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    String show(int n) => money ? formatNu(n) : detailCount(n, 'item');
    final total = orders.fold(0, (n, o) => n + amount(o));
    return DetailsDialog(
      icon: icon,
      color: brand.accent,
      title: title,
      subtitle: subtitle,
      children: [
        DetailFacts([(money ? formatNu(total) : '$total', money ? 'In all' : 'Items'), ('${orders.length}', orders.length == 1 ? 'Order' : 'Orders')]),
        if (orders.isEmpty)
          const DetailEmpty('Nothing here now.')
        else ...[
          const DetailHeading('By supplier'),
          for (final (supplier, sum, lines) in detailTotals(orders, all.supplierName, amount))
            DetailShare(
              icon: Icons.storefront_outlined,
              label: supplier,
              note: detailCount(lines, 'order'),
              value: show(sum),
              share: DetailShare.of(sum, total),
              color: brand.accent,
            ),
          const DetailHeading('Every order'),
          DetailRows([
            for (final o in orders)
              DetailRow(
                title: all.supplierName(o),
                subtitle: '${o.code} · ${o.lines.map((l) => l.name).join(', ')}',
                value: show(amount(o)),
                valueNote: note(o),
                onTap: () {
                  Navigator.pop(context);
                  onOpen(o);
                },
              ),
          ]),
        ],
      ],
    );
  }
}

/// An open purchase's own keys; the rest are [OfficeKeys].
final _invoiceKey = ShortcutKeys.character('I');
final _backKey = ShortcutKeys.character('B');
final _salesReturnKey = ShortcutKeys.character('T');

/// One purchase from its order to the end: each paper with what it says,
/// what comes next, and printing the organisation's own vouchers. Beside the
/// list on a wide window ([SidePanelLayout]), else a window over it.
class PurchaseDialog extends ConsumerWidget {
  final OfficeScope scope;
  final String orderId;

  const PurchaseDialog({super.key, required this.scope, required this.orderId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = ref.watch(purchasesProvider(scope.venueId)).valueOrNull;
    final o = all?.orders.where((x) => x.id == orderId).firstOrNull;
    if (all == null || o == null) {
      return AppDialog(
        scrollable: true,
        icon: Icons.local_shipping_outlined,
        title: const Text('Purchase'),
        content: const Text('This purchase isn\'t there any more.'),
        actions: [if (SidePanel.maybeOf(context) == null) TextButton(onPressed: () => Navigator.pop(context), child: const ShortcutLabel('Close', WindowKeys.close))],
      );
    }
    final brand = context.brand;
    final supplier = all.supplier(o.supplierId);
    final name = all.supplierName(o);
    OfficeRepository repo() => ref.read(officeRepositoryProvider);
    final open = !o.cancelled;
    final confirmed = o.confirmedOn != null;
    final invoiced = o.invoicedOn != null;
    final mayPay = scope.can(VenuePermission.income);

    Future<void> form(Widget dialog) async {
      final saved = await showAppDialog<bool>(context: context, builder: (_) => dialog);
      if (saved == true) _refreshPurchases(ref, scope);
    }

    Future<void> ask(String title, String message, String confirm, Future<void> Function() action, String done) async {
      final sure = await confirmAction(context, title: title, message: message, confirmLabel: confirm, destructive: true);
      if (!sure || !context.mounted) return;
      if (await runAction(context, action, success: done)) _refreshPurchases(ref, scope);
    }

    // The order until the supplier confirms it, then their sales order until the invoice.
    final change = !open || invoiced
        ? null
        : () => form(confirmed ? SalesOrderDialog(scope: scope, order: o) : PurchaseOrderDialog(scope: scope, order: o));

    // The next paper to record, by the key on its button.
    final confirm = open && !confirmed ? () => form(SalesOrderDialog(scope: scope, order: o)) : null;
    final invoice = open && confirmed && !invoiced ? () => form(PurchaseInvoiceDialog(scope: scope, order: o)) : null;
    final pay = o.toPay != null && mayPay
        ? () => form(PayPurchaseDialog(scope: scope, branchId: o.venueId, supplier: name, payment: o.toPay!))
        : null;
    final receive = open && confirmed && o.toCome > 0 ? () => form(PurchaseGoodsDialog(order: o)) : null;
    final sendBack = invoiced && o.canReturn > 0 ? () => form(PurchaseGoodsDialog(order: o, returning: true)) : null;
    // The first one still waiting; once it is recorded, the next has the key.
    final waiting = o.returns.where((r) => r.waiting).firstOrNull;
    void salesReturn(PurchaseVoucher v) => form(SalesReturnDialog(order: o, voucher: v));
    final receiveLabel = o.receipts.isEmpty ? 'Record received' : 'Record more';

    void print(String Function() html) => printOfficePage(context, html);
    void sendOrder() => openWhatsApp(context, supplier!.phone!, message: purchaseOrderMessage(scope, o));
    void printOrder() => print(() => purchaseOrderHtml(scope, o, supplier));
    // The vouchers, numbered down the window: 1 to 9 print one, with Shift remove it.
    Widget printVoucher(int at, PurchaseVoucher v, String Function() html) {
      final keys = TabKeys.keysAt(at);
      final button = TextButton.icon(
          onPressed: () => print(html),
          icon: const Icon(Icons.print_outlined, size: 18),
          label: keys == null ? const Text('Print') : ShortcutLabel('Print', keys.label));
      return keys == null ? button : WithShortcut(keys: keys, label: 'Print ${v.code}', onPressed: () => print(html), child: button);
    }

    Widget removeVoucher(int at, VoidCallback onPressed) {
      final keys = TabKeys.keysAt(at, second: true);
      return keys == null
          ? TextButton.icon(
              onPressed: onPressed,
              style: TextButton.styleFrom(foregroundColor: brand.danger),
              icon: const Icon(Icons.undo_rounded, size: 19),
              label: const Text('Remove'))
          : RemoveButton(icon: Icons.undo_rounded, keys: keys, onPressed: onPressed);
    }

    final window = AppDialog(
      scrollable: true,
      icon: Icons.local_shipping_outlined,
      title: Text('${o.code} · $name'),
      subtitle: [o.category.label, if (scope.manyBranches) scope.branchName(o.venueId)].join(' · '),
      width: 680,
      footerStart: o.canCancel
          ? RemoveButton(
              label: 'Cancel order',
              icon: Icons.block_rounded,
              onPressed: () => ask('Cancel ${o.code}?', 'Nothing was received or invoiced yet. The order stays in the list as cancelled.',
                  'Cancel order', () => repo().cancelPurchase(o.id), 'Order cancelled'),
            )
          : null,
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Align(alignment: Alignment.centerLeft, child: StatusChip(label: o.status.label, color: _statusColor(context, o.status))),
        const SizedBox(height: 12),
        if (open) ...[_Track(order: o), const SizedBox(height: 16)],
        DetailFacts([
          (formatNu(o.total), invoiced ? 'Invoice' : 'Order'),
          (formatNu(o.owed), 'Owed'),
          if (o.credited > 0) (formatNu(o.credited), 'Credited') else ('${o.received} of ${o.received + o.toCome}', 'Received'),
        ]),
        const DetailHeading('Items'),
        DetailRows([
          for (final l in o.lines)
            DetailRow(
              title: l.name,
              subtitle: [
                '${l.count} × ${formatNu(l.price)}',
                if (l.toStock) l.toSell ? 'to sell' : 'to use',
                if (l.agreedQuantity != null && l.agreedQuantity != l.quantity) '${l.quantity} ordered',
                if (l.agreedPrice != null && l.agreedPrice != l.unitPrice) 'ordered at ${formatNu(l.unitPrice)}',
              ].join(' · '),
              value: formatNu(l.amount),
              valueNote: [if (confirmed) '${l.received} received', if (l.returned > 0) '${l.returned} sent back'].join(', '),
            ),
        ]),
        _Paper(
          number: 1,
          title: 'Purchase order',
          done: true,
          lines: [
            '${o.code}, ${formatDate(o.orderedOn)}${o.orderedBy == null ? '' : ', by ${o.orderedBy}'}',
            if (o.expectedOn != null) 'Expected by ${formatDate(o.expectedOn!)}',
            if (o.note != null) o.note!,
          ],
          actions: [
            TextButton.icon(onPressed: printOrder, icon: const Icon(Icons.print_outlined, size: 18), label: ShortcutLabel('Print', OfficeKeys.print.label)),
            if (open && !confirmed && supplier?.phone != null)
              WithShortcut(
                keys: WindowKeys.whatsApp,
                label: 'WhatsApp',
                onPressed: sendOrder,
                child: TextButton.icon(
                  onPressed: sendOrder,
                  icon: const Icon(Icons.send_outlined, size: 18),
                  label: ShortcutLabel('WhatsApp', WindowKeys.whatsApp.label),
                ),
              ),
            if (open && !confirmed)
              TextButton.icon(
                onPressed: change,
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: ShortcutLabel('Change', OfficeKeys.change.label),
              ),
          ],
        ),
        if (open || confirmed)
          _Paper(
            number: 2,
            title: 'Supplier\'s sales order',
            done: confirmed,
            lines: [
              if (confirmed)
                '${o.salesOrderNo ?? 'No number'}, ${formatDate(o.confirmedOn!)}'
              else
                'What the supplier agrees to supply, and at what price.',
            ],
            actions: [
              if (confirm != null)
                FilledButton(onPressed: confirm, child: ShortcutLabel('Record sales order', OfficeKeys.suppliers.label))
              else if (open && !invoiced)
                TextButton.icon(
                  onPressed: change,
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: ShortcutLabel('Change', OfficeKeys.change.label),
                ),
            ],
          ),
        if (open || invoiced)
          _Paper(
            number: 3,
            title: 'Purchase invoice',
            done: invoiced,
            lines: [
              if (!invoiced)
                'The supplier\'s bill, on credit or paid now. It goes into Expenses, and Payables while owed.'
              else ...[
                'No. ${o.invoiceNo}, ${formatDate(o.invoicedOn!)}: ${formatNu(o.invoiceTotal!)}',
                if (o.extra > 0 || o.discount > 0)
                  [if (o.extra > 0) '${formatNu(o.extra)} transport, tax and other', if (o.discount > 0) '${formatNu(o.discount)} discount'].join(' · '),
                for (final p in o.payments)
                  p.isOwed
                      ? '${formatNu(p.amount)} on credit, ${creditDueText(p.dueOn)}'
                      : '${formatNu(p.amount)} paid by ${(p.paidMethod ?? p.method).label.toLowerCase()}'
                          '${p.paidAt == null ? '' : ' on ${formatDate(BhutanTime.toBhutan(p.paidAt!))}'}'
                          '${p.paidReference == null ? '' : ' (${p.paidReference})'}',
              ],
            ],
            actions: [
              if (invoice != null) FilledButton(onPressed: invoice, child: ShortcutLabel('Record invoice', _invoiceKey.label)),
              if (pay != null) FilledButton.tonal(onPressed: pay, child: ShortcutLabel('Pay supplier', OfficeKeys.pay.label)),
              if (invoiced && o.returns.isEmpty && !o.payments.any((p) => p.paidAt != null))
                RemoveButton(
                    icon: Icons.undo_rounded,
                    onPressed: () => ask('Remove invoice ${o.invoiceNo}?', 'For one typed wrong: it leaves Expenses, Payables and the bank book.', 'Remove',
                        () => repo().removePurchaseInvoice(o.id), 'Invoice removed')),
            ],
          ),
        if (open || o.receipts.isNotEmpty)
          _Paper(
            number: 4,
            title: 'Received vouchers',
            done: confirmed && o.toCome == 0,
            lines: [
              if (o.receipts.isEmpty)
                o.category == PurchaseCategory.assets
                    ? 'The supplier\'s delivery voucher, and ours for who received it. Assets go into the register.'
                    : o.lines.any((l) => l.toStock)
                        ? 'The supplier\'s delivery voucher, and ours for who received it. Items kept in stock go into the branch\'s.'
                        : 'The supplier\'s delivery voucher, and ours for who received it.',
              if (o.receipts.isNotEmpty && o.toCome > 0) '${o.toCome} still to come',
            ],
            vouchers: [
              for (final (i, v) in o.receipts.indexed)
                _VoucherRow(
                  voucher: v,
                  text: [formatDate(v.day), 'received by ${v.person}', if (v.supplierRef != null) 'supplier\'s voucher ${v.supplierRef}', if (v.note != null) v.note!]
                      .join(' · '),
                  actions: [
                    printVoucher(i, v, () => receivedVoucherHtml(scope, o, supplier, v)),
                    if (o.returns.isEmpty)
                      removeVoucher(i, () => ask('Remove ${v.code}?',
                          'For one typed wrong: ${o.category == PurchaseCategory.assets ? 'its assets leave the register, and it' : o.lines.any((l) => l.toStock) ? 'its items leave the stock, and it' : 'it'} can be recorded again.',
                          'Remove', () => repo().removePurchaseReceipt(v.id), 'Voucher removed')),
                  ],
                ),
            ],
            actions: [
              if (receive != null) FilledButton(onPressed: receive, child: ShortcutLabel(receiveLabel, OfficeKeys.reports.label)),
            ],
          ),
        if (o.received > 0)
          _Paper(
            number: 5,
            title: 'Purchase returns',
            done: o.returns.isNotEmpty && !o.returns.any((r) => r.waiting),
            lines: [
              if (o.returns.isEmpty)
                invoiced
                    ? 'Anything faulty or wrong, sent back. The supplier\'s sales return takes it off what you owe.'
                    : 'To send something back, record the supplier\'s invoice first: it comes off it.',
            ],
            vouchers: [
              for (final (i, v) in o.returns.indexed)
                _VoucherRow(
                  voucher: v,
                  text: [
                    formatDate(v.day),
                    'sent back by ${v.person}',
                    if (v.note != null) v.note!,
                    if (v.waiting)
                      'waiting for the supplier\'s sales return'
                    else ...[
                      'supplier\'s sales return ${v.supplierRef ?? ''} ${formatDate(v.creditedOn!)}: ${formatNu(v.credited)} credited'.replaceAll('  ', ' '),
                      if (v.refunded > 0)
                        '${formatNu(v.refunded)} of it refunded by ${v.refundMethod!.label.toLowerCase()}'
                            '${v.refundReference == null ? '' : ' (${v.refundReference})'}',
                    ],
                  ].join(' · '),
                  actions: [
                    printVoucher(o.receipts.length + i, v, () => purchaseReturnHtml(scope, o, supplier, v)),
                    if (v.waiting)
                      FilledButton.tonal(
                          onPressed: () => salesReturn(v),
                          child: v == waiting ? ShortcutLabel('Record sales return', _salesReturnKey.label) : const Text('Record sales return')),
                  ],
                ),
            ],
            actions: [
              if (sendBack != null) OutlinedButton(onPressed: sendBack, child: ShortcutLabel('Send something back', _backKey.label)),
            ],
          ),
      ]),
      actions: [if (SidePanel.maybeOf(context) == null) TextButton(onPressed: () => Navigator.pop(context), child: const ShortcutLabel('Close', WindowKeys.close))],
    );
    return PageShortcuts(shortcuts: [
      PageShortcut(OfficeKeys.change, 'Change', change),
      PageShortcut(OfficeKeys.print, 'Print the order', printOrder),
      PageShortcut(OfficeKeys.suppliers, 'Record sales order', confirm),
      PageShortcut(_invoiceKey, 'Record invoice', invoice),
      PageShortcut(OfficeKeys.pay, 'Pay supplier', pay),
      PageShortcut(OfficeKeys.reports, receiveLabel, receive),
      PageShortcut(_backKey, 'Send something back', sendBack),
      PageShortcut(_salesReturnKey, 'Record sales return', waiting == null ? null : () => salesReturn(waiting)),
    ], child: window);
  }
}

/// One paper of the purchase: its number (a tick once done), what it says,
/// its vouchers and what can be done.
class _Paper extends StatelessWidget {
  final int number;
  final String title;
  final bool done;
  final List<String> lines;
  final List<Widget> vouchers;
  final List<Widget> actions;

  const _Paper({required this.number, required this.title, required this.done, this.lines = const [], this.vouchers = const [], this.actions = const []});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final tone = done ? brand.success : brand.muted;
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        CircleAvatar(
          radius: 14,
          backgroundColor: tone.withValues(alpha: 0.14),
          child: done
              ? Icon(Icons.check_rounded, size: 17, color: brand.readable(tone), semanticLabel: 'Done')
              : Text('$number', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: brand.ink)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: ConsoleInk.of(context).heading)),
            for (final l in lines) Padding(padding: const EdgeInsets.only(top: 3), child: Text(l, style: TextStyle(color: brand.muted))),
            ...vouchers,
            if (actions.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: actions),
              ),
          ]),
        ),
      ]),
    );
  }
}

/// How far a purchase is: its steps on a line, those done filled in, the next
/// one glowing. They fill in turn as it opens, and as each is recorded.
class _Track extends StatelessWidget {
  final PurchaseOrder order;

  const _Track({required this.order});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final confirmed = order.confirmedOn != null;
    final invoiced = order.invoicedOn != null;
    // In the order of the papers below; goods may come before the invoice.
    final steps = [
      ('Ordered', true),
      ('Confirmed', confirmed),
      ('Invoiced', invoiced),
      ('Received', confirmed && order.toCome == 0),
      ('Paid', invoiced && order.owed == 0),
    ];
    final next = steps.indexWhere((s) => !s.$2);
    final done = steps.where((s) => s.$2).length;

    Widget line(double filled, {required bool shown}) => Expanded(
          child: Container(
            height: 3,
            color: shown ? Color.lerp(brand.glassBorder, brand.success, filled) : null,
          ),
        );

    Widget step(int i) {
      final (label, isDone) = steps[i];
      final isNext = i == next;
      return Expanded(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: isDone ? 1 : 0),
          duration: Motion.of(context, Motion.card + Motion.stagger * (3 * i)),
          curve: Interval(i * 0.12, 1, curve: Motion.ease),
          builder: (context, t, _) => Column(mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              line(i > 0 && steps[i - 1].$2 ? t : 0, shown: i > 0),
              Container(
                width: 26,
                height: 26,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Color.lerp(brand.accent.withValues(alpha: isNext ? 0.12 : 0), brand.success, t),
                  border: Border.all(color: Color.lerp(isNext ? brand.accent : brand.glassBorder, brand.success, t)!, width: 2),
                  boxShadow: [if (isNext) BoxShadow(color: brand.accent.withValues(alpha: 0.35), blurRadius: 12, spreadRadius: 1)],
                ),
                child: isDone
                    ? Transform.scale(scale: t, child: const Icon(Icons.check_rounded, size: 16, color: Colors.white))
                    : isNext
                        ? Container(width: 8, height: 8, decoration: BoxDecoration(shape: BoxShape.circle, color: brand.accent))
                        : null,
              ),
              line(t, shown: i < steps.length - 1),
            ]),
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(label,
                    maxLines: 1,
                    style: TextStyle(fontSize: 12, fontWeight: isNext ? FontWeight.w700 : FontWeight.w600, color: isDone || isNext ? brand.ink : brand.muted)),
              ),
            ),
          ]),
        ),
      );
    }

    return Semantics(
      label: '$done of ${steps.length} steps done${next < 0 ? '' : ', next: ${steps[next].$1}'}',
      excludeSemantics: true,
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [for (var i = 0; i < steps.length; i++) step(i)]),
    );
  }
}

class _VoucherRow extends StatelessWidget {
  final PurchaseVoucher voucher;
  final String text;
  final List<Widget> actions;

  const _VoucherRow({required this.voucher, required this.text, required this.actions});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: DetailBox([
        Align(
          alignment: Alignment.centerLeft,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${voucher.code} · ${voucher.lines.map((l) => '${l.quantity} × ${l.name}').join(', ')}',
                style: TextStyle(fontWeight: FontWeight.w600, color: brand.ink)),
            const SizedBox(height: 2),
            Text(text, style: TextStyle(fontSize: 13, color: brand.muted)),
            Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: actions),
          ]),
        ),
      ]),
    );
  }
}

/// The organisation's suppliers: add one, or change their details.
class SuppliersDialog extends ConsumerWidget {
  final OfficeScope scope;

  const SuppliersDialog({super.key, required this.scope});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = ref.watch(purchasesProvider(scope.venueId)).valueOrNull ?? const Purchases();
    Future<void> edit([Supplier? s]) async {
      final id = await showAppDialog<String>(context: context, builder: (_) => SupplierFormDialog(scope: scope, supplier: s));
      if (id != null) ref.invalidate(purchasesProvider(scope.venueId));
    }

    final window = DetailsDialog(
      icon: Icons.storefront_outlined,
      color: context.brand.accent,
      title: 'Suppliers',
      subtitle: 'Who ${scope.organisationName} buys from',
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const ShortcutLabel('Close', WindowKeys.close)),
        FilledButton.icon(onPressed: edit, icon: const Icon(Icons.add_rounded, size: 18), label: ShortcutLabel('Add supplier', OfficeKeys.add.label)),
      ],
      children: [
        if (all.suppliers.isEmpty)
          const DetailEmpty('No suppliers yet.')
        else
          DetailRows([
            for (final s in all.suppliers)
              () {
                final orders = [for (final o in all.orders) if (o.supplierId == s.id && !o.cancelled) o];
                final owed = orders.fold(0, (n, o) => n + o.owed);
                return DetailRow(
                  title: s.name,
                  subtitle: [s.contact, s.phone, s.address, if (s.tpn != null) 'TPN ${s.tpn}'].nonNulls.join(' · '),
                  value: formatNu(orders.fold(0, (n, o) => n + o.cost)),
                  valueNote: owed > 0 ? '${formatNu(owed)} owed' : detailCount(orders.length, 'order'),
                  onTap: () => edit(s),
                );
              }(),
          ]),
      ],
    );
    return PageShortcuts(shortcuts: [PageShortcut(OfficeKeys.add, 'Add supplier', edit)], child: window);
  }
}

// ---------------------------------------------------------------------------
// Printed papers
// ---------------------------------------------------------------------------

List<(String, String)> _supplierFacts(PurchaseOrder o, Supplier? s) => [
      ('Supplier', s?.name ?? 'Supplier'),
      if (s?.phone != null) ('Phone', s!.phone!),
      if (s?.address != null) ('Address', s!.address!),
      if (s?.tpn != null) ('TPN', s!.tpn!),
    ];

String purchaseOrderHtml(OfficeScope scope, PurchaseOrder o, Supplier? supplier) => officePrintHtml(
      organisation: scope.organisationName,
      subtitle: scope.branchName(o.venueId),
      title: 'Purchase order ${o.code}',
      details: [
        ..._supplierFacts(o, supplier),
        ('Ordered on', formatDate(o.orderedOn)),
        if (o.expectedOn != null) ('Wanted by', formatDate(o.expectedOn!)),
        if (o.salesOrderNo != null) ('Your sales order', o.salesOrderNo!),
      ],
      tables: [
        (
          heading: null,
          columns: const ['Item', 'Quantity', 'Rate', 'Amount'],
          rows: [
            for (final l in o.lines) [l.name, '${l.count}', formatNu(l.price), formatNu(l.amount)],
            ['Total', '', '', formatNu(o.itemsTotal)],
          ],
          footer: true,
          numeric: const {1, 2, 3},
        ),
      ],
      note: o.note,
      signatures: const ['Ordered by', 'Accepted by the supplier'],
    );

String receivedVoucherHtml(OfficeScope scope, PurchaseOrder o, Supplier? supplier, PurchaseVoucher v) => officePrintHtml(
      organisation: scope.organisationName,
      subtitle: scope.branchName(o.venueId),
      title: 'Received voucher ${v.code}',
      details: [
        ..._supplierFacts(o, supplier),
        ('Purchase order', o.code),
        ('Received on', formatDate(v.day)),
        if (v.supplierRef != null) ('Supplier\'s voucher', v.supplierRef!),
        if (o.invoiceNo != null) ('Invoice', o.invoiceNo!),
      ],
      tables: [
        (
          heading: null,
          columns: const ['Item', 'Received', 'Rate', 'Amount'],
          rows: [
            for (final l in v.lines) [l.name, '${l.quantity}', formatNu(l.unitPrice), formatNu(l.quantity * l.unitPrice)],
            ['Total', '${v.items}', '', formatNu(v.value)],
          ],
          footer: true,
          numeric: const {1, 2, 3},
        ),
      ],
      note: v.note,
      signatures: ['Delivered by (supplier)', 'Received by: ${v.person}'],
    );

String purchaseReturnHtml(OfficeScope scope, PurchaseOrder o, Supplier? supplier, PurchaseVoucher v) => officePrintHtml(
      organisation: scope.organisationName,
      subtitle: scope.branchName(o.venueId),
      title: 'Purchase return ${v.code}',
      details: [
        ..._supplierFacts(o, supplier),
        ('Purchase order', o.code),
        if (o.invoiceNo != null) ('Invoice', o.invoiceNo!),
        ('Sent back on', formatDate(v.day)),
        if (v.supplierRef != null) ('Supplier\'s sales return', v.supplierRef!),
        if (!v.waiting) ('Credited', '${formatNu(v.credited)}, ${formatDate(v.creditedOn!)}'),
      ],
      tables: [
        (
          heading: null,
          columns: const ['Item', 'Sent back', 'Rate', 'Amount'],
          rows: [
            for (final l in v.lines) [l.name, '${l.quantity}', formatNu(l.unitPrice), formatNu(l.quantity * l.unitPrice)],
            ['Total', '${v.items}', '', formatNu(v.value)],
          ],
          footer: true,
          numeric: const {1, 2, 3},
        ),
      ],
      note: v.note == null ? null : 'Why: ${v.note}',
      signatures: ['Sent back by: ${v.person}', 'Taken back by (supplier)'],
    );

/// The order as a WhatsApp message to the supplier.
String purchaseOrderMessage(OfficeScope scope, PurchaseOrder o) => [
      'Purchase order ${o.code} from ${scope.organisationName}',
      for (final l in o.lines) '- ${l.count} × ${l.name} at ${formatNu(l.price)}',
      'Total: ${formatNu(o.itemsTotal)}',
      if (o.expectedOn != null) 'Wanted by ${formatDate(o.expectedOn!)}',
      if (o.note != null) o.note!,
      'Please confirm what you can supply.',
    ].join('\n');
