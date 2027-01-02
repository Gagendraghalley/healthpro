part of 'purchase_screens.dart';

/// Adds a supplier ([supplier] null) or changes their details. Closes with
/// their id.
class SupplierFormDialog extends ConsumerStatefulWidget {
  final OfficeScope scope;
  final Supplier? supplier;

  const SupplierFormDialog({super.key, required this.scope, this.supplier});

  @override
  ConsumerState<SupplierFormDialog> createState() => _SupplierFormDialogState();
}

class _SupplierFormDialogState extends OfficeFormState<SupplierFormDialog> {
  late final Supplier? _old = widget.supplier;
  late final _name = TextEditingController(text: _old?.name);
  late final _contact = TextEditingController(text: _old?.contact);
  late final _phone = TextEditingController(text: _old?.phone);
  late final _address = TextEditingController(text: _old?.address);
  late final _tpn = TextEditingController(text: _old?.tpn);

  @override
  void dispose() {
    for (final c in [_name, _contact, _phone, _address, _tpn]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!form.currentState!.validate()) return;
    setState(() => saving = true);
    String? id;
    final ok = await runAction(context, () async {
      id = await ref.read(officeRepositoryProvider).saveSupplier(
            widget.scope.venueId,
            {
              'name': _name.text.trim(),
              'contact': _contact.text.trim(),
              'phone': Validators.normalizePhone(_phone.text) ?? '',
              'address': _address.text.trim(),
              'tpn': _tpn.text.trim(),
            },
            supplierId: _old?.id,
          );
    }, success: _old == null ? 'Supplier added' : 'Saved');
    if (!mounted) return;
    setState(() => saving = false);
    if (ok) Navigator.pop(context, id);
  }

  @override
  Widget build(BuildContext context) => dialog(
        icon: Icons.storefront_outlined,
        title: _old?.name ?? 'New supplier',
        subtitle: 'Who you buy from. Only your organisation sees them.',
        save: _old == null ? 'Add' : 'Save',
        onSave: _save,
        children: [
          text(_name, 'Name', max: 100, required: true, hint: 'Druk Sports'),
          formGap,
          text(_contact, 'Who to ask for', max: 100),
          formGap,
          TextFormField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(labelText: 'Phone', hintText: '17123456', helperText: 'For sending orders on WhatsApp'),
            validator: (v) => (v ?? '').trim().isEmpty || Validators.normalizePhone(v!) != null ? null : 'Enter a valid phone number, e.g. 17123456',
          ),
          formGap,
          text(_address, 'Address', max: 200),
          formGap,
          text(_tpn, 'TPN (taxpayer number)', max: 20),
        ],
      );
}

/// An item being typed into a purchase order.
class _Item {
  final TextEditingController name;
  final TextEditingController quantity;
  final MoneyController price;
  final TextEditingController rate;
  AssetCategory category;
  final MoneyController sellPrice;
  bool toStock;
  bool toSell;

  _Item([PurchaseLine? l])
      : name = TextEditingController(text: l?.name),
        quantity = TextEditingController(text: '${l?.quantity ?? 1}'),
        price = MoneyController(text: l == null ? '' : '${l.unitPrice}'),
        rate = TextEditingController(text: l?.depreciationRate == null ? '' : percentNumber(l!.depreciationRate!)),
        category = l?.assetCategory ?? AssetCategory.equipment,
        sellPrice = MoneyController(text: l?.sellPrice == null ? '' : '${l!.sellPrice}'),
        toStock = l?.toStock ?? true,
        toSell = l?.toSell ?? false;

  int get amount => amountOf(quantity) * amountOf(price);

  void dispose() {
    for (final c in [name, quantity, price, rate, sellPrice]) {
      c.dispose();
    }
  }
}

/// A part of a longer form: its icon and name over a line, what is in it at
/// the right ([note]), then its fields.
class _FormPart extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? note;
  final bool first;
  final List<Widget> children;

  const _FormPart({required this.icon, required this.title, this.note, this.first = false, required this.children});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    return Padding(
      padding: EdgeInsets.only(top: first ? 0 : 26),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(color: brand.accent.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(9)),
            child: Icon(icon, size: 16, color: brand.accent),
          ),
          const SizedBox(width: 10),
          Semantics(
            header: true,
            child: Text(title, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: ConsoleInk.of(context).heading)),
          ),
          const SizedBox(width: 12),
          Expanded(child: Container(height: 1, color: brand.glassBorder)),
          if (note != null) ...[const SizedBox(width: 12), Text(note!, style: TextStyle(fontSize: 12.5, color: brand.muted))],
        ]),
        const SizedBox(height: 14),
        ...children,
      ]),
    );
  }
}

/// What the order comes to so far, at the foot of the form beside its
/// buttons: it stays in sight however many items there are.
class _LiveTotal extends StatelessWidget {
  final int total;

  const _LiveTotal(this.total);

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    return Padding(
      padding: const EdgeInsets.only(left: 8),
      // A large sum shrinks on a phone, so the buttons keep to one line.
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width < 600 ? 96 : 240),
        child: MergeSemantics(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text('Total', style: TextStyle(fontSize: 12, color: brand.muted)),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: AnimatedCount(
                value: total,
                format: (v) => formatNu(v.round()),
                duration: Motion.card,
                style: TextStyle(
                    fontFamily: displayFont,
                    fontSize: 19,
                    height: 1.2,
                    fontWeight: FontWeight.w700,
                    color: ConsoleInk.of(context).heading,
                    fontFeatures: const [FontFeature.tabularFigures()]),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// A new purchase order ([order] null), or changes to one the supplier has
/// not confirmed yet.
class PurchaseOrderDialog extends ConsumerStatefulWidget {
  final OfficeScope scope;
  final PurchaseOrder? order;

  const PurchaseOrderDialog({super.key, required this.scope, this.order});

  @override
  ConsumerState<PurchaseOrderDialog> createState() => _PurchaseOrderDialogState();
}

class _PurchaseOrderDialogState extends OfficeFormState<PurchaseOrderDialog> {
  late final PurchaseOrder? _old = widget.order;
  late String? _supplier = _old?.supplierId;
  late String _branch = _old?.venueId ?? widget.scope.venueId;
  late PurchaseCategory _category = _old?.category ?? PurchaseCategory.assets;
  late DateTime? _ordered = _old?.orderedOn ?? BhutanTime.today();
  late DateTime? _expected = _old?.expectedOn;
  late final _note = TextEditingController(text: _old?.note);
  late final List<_Item> _items = _old == null ? [_Item()] : [for (final l in _old.lines) _Item(l)];

  bool get _assets => _category == PurchaseCategory.assets;
  bool get _supplies => _category == PurchaseCategory.supplies;

  @override
  void dispose() {
    _note.dispose();
    for (final i in _items) {
      i.dispose();
    }
    super.dispose();
  }

  Future<void> _newSupplier() async {
    final id = await showAppDialog<String>(context: context, builder: (_) => SupplierFormDialog(scope: widget.scope));
    if (id == null || !mounted) return;
    ref.invalidate(purchasesProvider(widget.scope.venueId));
    await ref.read(purchasesProvider(widget.scope.venueId).future);
    if (mounted) setState(() => _supplier = id);
  }

  void _save() => submit(
        () => ref.read(officeRepositoryProvider).savePurchaseOrder(
              widget.scope.venueId,
              {
                'branch_id': _branch,
                'supplier_id': _supplier,
                'category': _category.value,
                'ordered_on': isoDay(_ordered!),
                'expected_on': _expected == null ? null : isoDay(_expected!),
                'note': _note.text.trim(),
                'lines': [
                  for (final i in _items)
                    {
                      'name': i.name.text.trim(),
                      'quantity': amountOf(i.quantity),
                      'unit_price': amountOf(i.price),
                      if (_assets) 'asset_category': i.category.value,
                      if (_supplies) 'to_stock': i.toStock,
                      if (_supplies) 'to_sell': i.toStock && i.toSell,
                      if (_supplies && i.toStock && i.toSell && amountOf(i.sellPrice) > 0) 'sell_price': amountOf(i.sellPrice),
                      if (_assets) 'depreciation_rate': rateOf(i.rate) == null ? '' : percentNumber(rateOf(i.rate)!),
                    },
                ],
              },
              orderId: _old?.id,
            ),
        _old == null ? 'Purchase order made' : 'Saved',
      );

  /// To use, to sell, or not counted; and where it goes.
  List<Widget> _useOrSell(int n, _Item i, Stock stock) {
    final name = i.name.text.trim().toLowerCase();
    final kept = stock.items.where((s) => s.venueId == _branch && s.name.toLowerCase() == name).firstOrNull;
    final sold = kept?.isGoods ?? false;
    final price = kept?.price ?? stock.priceList.where((p) => p.venueId == _branch && p.name.toLowerCase() == name).firstOrNull?.price;
    final sell = i.toStock && (i.toSell || sold);
    final canPrice = widget.scope.can('sales.manage');
    return [
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final (label, on, toStock, toSell) in [
          ('To use', i.toStock && !sell, true, false),
          ('To sell', sell, true, true),
          ('Don\'t count', !i.toStock, false, false),
        ])
          ChoiceChip(
            key: ValueKey('item-$n-$label'),
            label: Text(label),
            selected: on,
            // What is sold already stays with the goods.
            onSelected: sold && label == 'To use'
                ? null
                : (_) => setState(() {
                      i.toStock = toStock;
                      i.toSell = toSell;
                    }),
          ),
      ]),
      const SizedBox(height: 6),
      FormHint(!i.toStock
          ? 'An expense at once, not counted in stock.'
          : !sell
              ? 'Goes into Office → Supplies stock when received.'
              : [
                  'Goes into Sales & counter → Items & stock when received${price == null ? '' : ', and sells for ${formatNu(price)}'}.',
                  if (kept != null && !sold) 'What is in Supplies stock now moves there too.',
                  if (price == null && !canPrice) 'It isn\'t in Items & stock: ask someone with Sales management to add it first.',
                ].join(' ')),
      if (sell && price == null && canPrice) ...[
        const SizedBox(height: 10),
        AmountField(key: ValueKey('item-$n-sells'), controller: i.sellPrice, label: 'Selling price', min: 1, max: 10000000),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final suppliers = ref.watch(purchasesProvider(widget.scope.venueId)).valueOrNull?.suppliers ?? const <Supplier>[];
    final branches = widget.scope.branches;
    final stock = (_supplies ? ref.watch(stockProvider(widget.scope.venueId)).valueOrNull : null) ?? const Stock();
    final inStock = [for (final s in stock.items) if (s.venueId == _branch && s.isActive) s.name];
    void changed() => setState(() {});
    return dialog(
      icon: Icons.local_shipping_outlined,
      title: _old == null ? 'New purchase order' : 'Change ${_old.code}',
      subtitle: 'What you ask the supplier for. Nothing is owed until their invoice.',
      save: _old == null ? 'Make order' : 'Save',
      onSave: _save,
      width: 640,
      footerStart: _LiveTotal(_items.fold(0, (n, i) => n + i.amount)),
      children: [
        _FormPart(icon: Icons.storefront_outlined, title: 'Supplier', first: true, children: [
          SearchableDropdown<String>(
            key: ValueKey('supplier-$_supplier-${suppliers.length}'),
            options: [for (final s in suppliers) DropdownOption(s.id, s.name)],
            value: suppliers.any((s) => s.id == _supplier) ? _supplier : null,
            onChanged: (v) => setState(() => _supplier = v),
            decoration: const InputDecoration(labelText: 'Supplier *'),
            hint: suppliers.isEmpty ? 'Add your first supplier below' : 'Choose',
            searchHint: 'Find a supplier',
            validator: (v) => v == null ? 'Choose the supplier' : null,
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(onPressed: _newSupplier, icon: const Icon(Icons.add_rounded, size: 18), label: const Text('New supplier')),
          ),
          const FieldLabel('What for *'),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final c in PurchaseCategory.values)
              ChoiceChip(label: Text(c.label), selected: _category == c, onSelected: (_) => setState(() => _category = c)),
          ]),
          const SizedBox(height: 6),
          FormHint(_category.hint),
          if (branches.length > 1) ...[
            formGap,
            DropdownButtonFormField<String>(
              initialValue: _branch,
              decoration: const InputDecoration(labelText: 'For the branch'),
              items: [for (final b in branches) DropdownMenuItem(value: b.id, child: Text(b.name))],
              onChanged: (v) => setState(() => _branch = v ?? _branch),
            ),
          ],
        ]),
        _FormPart(icon: Icons.inventory_2_outlined, title: 'Items', note: detailCount(_items.length, 'item'), children: [
          for (final (n, i) in _items.indexed)
            Padding(
              key: ObjectKey(i),
              padding: const EdgeInsets.only(bottom: 12),
              child: DetailBox([
                const SizedBox(height: 6),
                Row(children: [
                  Expanded(
                    child: TextFormField(
                      key: ValueKey('item-$n-name'),
                      controller: i.name,
                      maxLength: 100,
                      onChanged: _supplies ? (_) => changed() : null,
                      decoration: InputDecoration(
                        labelText: 'Item ${n + 1} *',
                        counterText: '',
                        suffixIcon: inStock.isEmpty
                            ? null
                            : PopupMenuButton<String>(
                                tooltip: 'Choose from the stock',
                                icon: const Icon(Icons.inventory_2_outlined),
                                onSelected: (name) => setState(() => i.name.text = name),
                                itemBuilder: (_) => [for (final name in inStock) PopupMenuItem(value: name, child: Text(name))],
                              ),
                      ),
                      validator: (v) => (v ?? '').trim().length < 2 ? 'Name it' : null,
                    ),
                  ),
                  if (_items.length > 1)
                    IconButton(
                      tooltip: 'Take item ${n + 1} out',
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () {
                        setState(() => _items.remove(i));
                        WidgetsBinding.instance.addPostFrameCallback((_) => i.dispose());
                      },
                    ),
                ]),
                const SizedBox(height: 10),
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                      flex: 2, child: CountField(key: ValueKey('item-$n-quantity'), controller: i.quantity, label: 'Qty *', min: 1, onChanged: changed)),
                  const SizedBox(width: 10),
                  Expanded(
                      flex: 3,
                      child: AmountField(
                          key: ValueKey('item-$n-price'), controller: i.price, label: 'Price of one', max: 10000000, onChanged: (_) => changed())),
                ]),
                if (_assets) ...[
                  const SizedBox(height: 10),
                  LayoutBuilder(builder: (context, box) {
                    final kind = DropdownButtonFormField<AssetCategory>(
                      initialValue: i.category,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Kind of asset'),
                      items: [for (final c in AssetCategory.values) DropdownMenuItem(value: c, child: Text(c.label, overflow: TextOverflow.ellipsis))],
                      onChanged: (v) => setState(() => i.category = v ?? i.category),
                    );
                    // Side by side, their names don't fit on a phone.
                    if (box.maxWidth < 400) return Column(children: [kind, const SizedBox(height: 10), RateField(controller: i.rate)]);
                    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Expanded(child: kind),
                      const SizedBox(width: 10),
                      Expanded(child: RateField(controller: i.rate)),
                    ]);
                  }),
                ],
                if (_supplies) ...[
                  const SizedBox(height: 10),
                  Align(alignment: Alignment.centerLeft, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: _useOrSell(n, i, stock))),
                ],
                const SizedBox(height: 6),
              ]),
            ),
          if (_items.length < 50)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                  onPressed: () => setState(() => _items.add(_Item())), icon: const Icon(Icons.add_rounded, size: 18), label: const Text('Another item')),
            ),
        ]),
        _FormPart(icon: Icons.event_outlined, title: 'Delivery', children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: day('Ordered on', _ordered, (d) => _ordered = d)),
            const SizedBox(width: 12),
            Expanded(
                child: day('Wanted by', _expected, (d) => _expected = d,
                    required: false, first: _ordered ?? BhutanTime.today(), last: DateTime(BhutanTime.today().year + 3))),
          ]),
          formGap,
          text(_note, 'Note to the supplier', max: 500, maxLines: 3),
        ]),
      ],
    );
  }
}

/// The supplier's sales order: how many of each they agree to, and at what
/// price.
class SalesOrderDialog extends ConsumerStatefulWidget {
  final OfficeScope scope;
  final PurchaseOrder order;

  const SalesOrderDialog({super.key, required this.scope, required this.order});

  @override
  ConsumerState<SalesOrderDialog> createState() => _SalesOrderDialogState();
}

class _SalesOrderDialogState extends OfficeFormState<SalesOrderDialog> {
  late final PurchaseOrder _order = widget.order;
  late DateTime? _on = _order.confirmedOn ?? BhutanTime.today();
  late DateTime? _expected = _order.expectedOn;
  late final _number = TextEditingController(text: _order.salesOrderNo);
  late final _counts = [for (final l in _order.lines) TextEditingController(text: '${l.count}')];
  late final _prices = [for (final l in _order.lines) MoneyController(text: '${l.price}')];

  @override
  void dispose() {
    for (final c in [_number, ..._counts, ..._prices]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    void changed() => setState(() {});
    var total = 0;
    for (final (i, c) in _counts.indexed) {
      total += amountOf(c) * amountOf(_prices[i]);
    }
    return dialog(
      icon: Icons.handshake_outlined,
      title: 'Supplier\'s sales order',
      subtitle: '${_order.code}: change what the supplier can\'t supply, or a price they changed.',
      save: 'Save',
      onSave: () => submit(
          () => ref.read(officeRepositoryProvider).recordPurchase(PurchaseStep.salesOrder, _order.id, {
                'confirmed_on': isoDay(_on!),
                'sales_order_no': _number.text.trim(),
                'expected_on': _expected == null ? null : isoDay(_expected!),
                'lines': [
                  for (final (i, l) in _order.lines.indexed)
                    {'line_id': l.id, 'quantity': amountOf(_counts[i]), 'unit_price': amountOf(_prices[i])},
                ],
              }),
          'Sales order recorded'),
      children: [
        text(_number, 'Sales order number', hint: 'As on the supplier\'s paper'),
        formGap,
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: day('Confirmed on', _on, (d) => _on = d, first: _order.orderedOn)),
          const SizedBox(width: 12),
          Expanded(
              child: day('Expected by', _expected, (d) => _expected = d,
                  required: false, first: _order.orderedOn, last: DateTime(BhutanTime.today().year + 3))),
        ]),
        for (final (i, l) in _order.lines.indexed) ...[
          FieldLabel('${l.name} (${l.quantity} ordered at ${formatNu(l.unitPrice)})'),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
                flex: 2, child: CountField(key: ValueKey('agreed-$i'), controller: _counts[i], label: 'Qty *', min: l.received, onChanged: changed)),
            const SizedBox(width: 10),
            Expanded(flex: 3, child: AmountField(controller: _prices[i], label: 'Price of one', max: 10000000, onChanged: (_) => changed())),
          ]),
        ],
        formGap,
        Text('Total ${formatNu(total)}', textAlign: TextAlign.end, style: TextStyle(fontWeight: FontWeight.w800, color: brand.ink)),
      ],
    );
  }
}

/// The supplier's invoice for all that was agreed, on credit unless paid.
class PurchaseInvoiceDialog extends ConsumerStatefulWidget {
  final OfficeScope scope;
  final PurchaseOrder order;

  const PurchaseInvoiceDialog({super.key, required this.scope, required this.order});

  @override
  ConsumerState<PurchaseInvoiceDialog> createState() => _PurchaseInvoiceDialogState();
}

class _PurchaseInvoiceDialogState extends OfficeFormState<PurchaseInvoiceDialog> {
  final _number = TextEditingController();
  final _extra = MoneyController();
  final _discount = MoneyController();
  DateTime? _on = BhutanTime.today();
  PaymentMethod _method = PaymentMethod.credit;
  CreditTerms? _terms;
  String? _drawer;

  /// Some of it is paid in cash now.
  bool get _cash => _method == PaymentMethod.cash || (_terms?.paid.any((p) => p.method == PaymentMethod.cash) ?? false);

  int get _total => widget.order.itemsTotal + amountOf(_extra) - amountOf(_discount);

  @override
  void dispose() {
    for (final c in [_number, _extra, _discount]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => dialog(
        icon: Icons.receipt_long_outlined,
        title: 'Purchase invoice',
        subtitle: '${widget.order.code}: ${formatNu(widget.order.itemsTotal)} of items, as the supplier agreed.',
        save: 'Record ${formatNu(_total)}',
        onSave: () {
          if (_total < 1) {
            showFeedback(context, 'The discount is more than the invoice.', problem: true);
            return;
          }
          submit(
              () => ref.read(officeRepositoryProvider).recordPurchase(PurchaseStep.invoice, widget.order.id, {
                    'invoiced_on': isoDay(_on!),
                    'invoice_no': _number.text.trim(),
                    'extra': amountOf(_extra),
                    'discount': amountOf(_discount),
                    'method': CreditTerms.wireMethod(_method, _terms),
                    if (_terms != null) 'credit': _terms!.toJson(),
                    if (_cash && _drawer != null) 'drawer_id': _drawer,
                  }),
              'Invoice recorded, and in Expenses');
        },
        children: [
          TextFormField(
            controller: _number,
            autofocus: true,
            maxLength: 60,
            decoration: const InputDecoration(labelText: 'Invoice number *', counterText: ''),
            validator: (v) => (v ?? '').trim().isEmpty ? 'Give the invoice number' : null,
          ),
          formGap,
          day('Invoice date', _on, (d) => _on = d),
          formGap,
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
                child: AmountField(
                    controller: _extra, label: 'Transport, tax, other', required: false, max: 10000000, onChanged: (_) => setState(() {}))),
            const SizedBox(width: 12),
            Expanded(
                child:
                    AmountField(controller: _discount, label: 'Discount', required: false, max: 10000000, onChanged: (_) => setState(() {}))),
          ]),
          const FieldLabel('How it is paid *'),
          PaidWithFields(
            total: _total,
            method: _method,
            onChanged: (method, terms) => setState(() {
              _method = method;
              _terms = terms;
            }),
          ),
          if (_cash)
            DrawerField(
                venueId: widget.scope.venueId, branchId: widget.order.venueId, value: _drawer, onChanged: (v) => setState(() => _drawer = v)),
        ],
      );
}

/// What was received (a received voucher), or is sent back ([returning]).
class PurchaseGoodsDialog extends ConsumerStatefulWidget {
  final PurchaseOrder order;
  final bool returning;

  const PurchaseGoodsDialog({super.key, required this.order, this.returning = false});

  @override
  ConsumerState<PurchaseGoodsDialog> createState() => _PurchaseGoodsDialogState();
}

class _PurchaseGoodsDialogState extends OfficeFormState<PurchaseGoodsDialog> {
  late final bool _back = widget.returning;
  late final _lines = [for (final l in widget.order.lines) if (_most(l) > 0) l];
  // All that is to come is received; what goes back is typed.
  late final _counts = [for (final l in _lines) TextEditingController(text: _back ? '0' : '${l.toCome}')];
  final _person = TextEditingController();
  final _ref = TextEditingController();
  final _note = TextEditingController();
  DateTime? _on = BhutanTime.today();

  int _most(PurchaseLine l) => _back ? l.canReturn : l.toCome;

  @override
  void dispose() {
    for (final c in [..._counts, _person, _ref, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  void _save() {
    if (_counts.every((c) => amountOf(c) == 0)) {
      showFeedback(context, _back ? 'Enter how many are sent back.' : 'Enter how many were received.', problem: true);
      return;
    }
    submit(
        () => ref.read(officeRepositoryProvider).recordPurchase(_back ? PurchaseStep.returned : PurchaseStep.received, widget.order.id, {
              'on_day': isoDay(_on!),
              'person': _person.text.trim(),
              if (!_back) 'supplier_ref': _ref.text.trim(),
              'note': _note.text.trim(),
              'lines': [
                for (final (i, l) in _lines.indexed)
                  if (amountOf(_counts[i]) > 0) {'line_id': l.id, 'quantity': amountOf(_counts[i])},
              ],
            }),
        _back
            ? 'Return recorded'
            : widget.order.category == PurchaseCategory.assets
                ? 'Received, and in the asset register'
                : _lines.any((l) => l.toStock)
                    ? 'Received, and in stock'
                    : 'Received');
  }

  @override
  Widget build(BuildContext context) => dialog(
        icon: _back ? Icons.assignment_return_outlined : Icons.inventory_outlined,
        title: _back ? 'Purchase return' : 'Received voucher',
        subtitle: _back
            ? '${widget.order.code}: what goes back to the supplier. It comes off what you owe once they credit it.'
            : '${widget.order.code}: what came. Less than all is fine; record the rest when it comes.',
        save: _back ? 'Record return' : 'Record received',
        onSave: _save,
        children: [
          for (final (i, l) in _lines.indexed) ...[
            CountField(
                key: ValueKey('count-$i'),
                controller: _counts[i],
                label: '${l.name} (${_back ? 'up to ${l.canReturn}' : '${l.toCome} to come'})',
                max: _most(l),
                onChanged: () => setState(() {})),
            formGap,
          ],
          if (_back && widget.order.category == PurchaseCategory.assets) ...[
            const FormHint('They are written off the asset register, the damaged ones first.'),
            formGap,
          ],
          day(_back ? 'Sent back on' : 'Received on', _on, (d) => _on = d, first: widget.order.orderedOn),
          formGap,
          text(_person, _back ? 'Sent back by' : 'Received by', max: 100, required: true),
          formGap,
          if (!_back) ...[text(_ref, 'Supplier\'s voucher number', hint: 'Their delivery voucher'), formGap],
          text(_note, _back ? 'Why' : 'Note', max: 500, required: _back, hint: _back ? 'Faulty, wrong size...' : null, maxLines: 3),
        ],
      );
}

/// The supplier's sales return (credit note) for what was sent back: off
/// what is owed first, the rest paid back.
class SalesReturnDialog extends ConsumerStatefulWidget {
  final PurchaseOrder order;
  final PurchaseVoucher voucher;

  const SalesReturnDialog({super.key, required this.order, required this.voucher});

  @override
  ConsumerState<SalesReturnDialog> createState() => _SalesReturnDialogState();
}

class _SalesReturnDialogState extends OfficeFormState<SalesReturnDialog> {
  late final int _most = widget.order.payments.fold(0, (n, p) => n + p.amount - p.returned);
  late final _amount = MoneyController(text: '${widget.voucher.value < _most ? widget.voucher.value : _most}');
  final _number = TextEditingController();
  final _reference = TextEditingController();
  DateTime? _on = BhutanTime.today();
  PaymentMethod _refund = PaymentMethod.bank;

  @override
  void dispose() {
    for (final c in [_amount, _number, _reference]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final owed = widget.order.owed;
    final amount = amountOf(_amount);
    final back = amount > owed ? amount - owed : 0;
    return dialog(
      icon: Icons.assignment_turned_in_outlined,
      title: 'Supplier\'s sales return',
      subtitle: '${widget.voucher.code}, ${formatNu(widget.voucher.value)} of goods sent back.',
      save: 'Record',
      onSave: () => submit(
          () => ref.read(officeRepositoryProvider).recordPurchase(PurchaseStep.salesReturn, widget.voucher.id, {
                'credited_on': isoDay(_on!),
                'supplier_ref': _number.text.trim(),
                'amount': amount,
                if (back > 0) 'refund_method': _refund.value,
                if (back > 0) 'refund_reference': _reference.text.trim(),
              }),
          'Supplier\'s sales return recorded'),
      children: [
        text(_number, 'Sales return (credit note) number'),
        formGap,
        day('Date on it', _on, (d) => _on = d, first: widget.voucher.day),
        formGap,
        AmountField(controller: _amount, label: 'What they credit', max: _most, onChanged: (_) => setState(() {})),
        const SizedBox(height: 8),
        FormHint([
          if (amount - back > 0) '${formatNu(amount - back)} comes off what you owe.',
          if (back > 0) '${formatNu(back)} was already paid: the supplier pays it back.',
          if (amount == 0) '0 if the supplier refuses it.',
        ].join(' ')),
        if (back > 0) ...[
          const FieldLabel('Paid back by *'),
          MethodChips(value: _refund, onChanged: (m) => setState(() => _refund = m)),
          formGap,
          text(_reference, 'Reference'),
          if (_refund == PaymentMethod.bank) const FormHint('Goes into the bank book, in the account expenses are paid from.'),
        ],
      ],
    );
  }
}

/// Pays what is owed on an invoice, or some of it.
class PayPurchaseDialog extends ConsumerStatefulWidget {
  final OfficeScope scope;

  /// The order's branch: its counter's drawers can pay it.
  final String branchId;
  final String supplier;
  final PurchasePayment payment;

  const PayPurchaseDialog({super.key, required this.scope, required this.branchId, required this.supplier, required this.payment});

  @override
  ConsumerState<PayPurchaseDialog> createState() => _PayPurchaseDialogState();
}

class _PayPurchaseDialogState extends OfficeFormState<PayPurchaseDialog> {
  final _reference = TextEditingController();
  PaymentMethod _method = PaymentMethod.bank;
  late int _amount = widget.payment.amount;
  DateTime? _newDue;
  String? _drawer;

  @override
  void dispose() {
    _reference.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => dialog(
        icon: Icons.payments_outlined,
        title: 'Pay ${widget.supplier}',
        subtitle: '${formatNu(widget.payment.amount)} owed, ${creditDueText(widget.payment.dueOn)}.',
        save: _amount == 0 ? 'Paid' : 'Paid ${formatNu(_amount)}',
        onSave: () => submit(
            () => ref.read(officeRepositoryProvider).payPurchase(widget.payment.id, _method, _reference.text.trim(),
                drawerId: _method == PaymentMethod.cash ? _drawer : null, amount: _amount, dueOn: _newDue),
            'Paid'),
        children: [
          PartAmountField(
              owed: widget.payment.amount,
              dueOn: widget.payment.dueOn,
              onChanged: (v, due) => setState(() {
                    _amount = v;
                    _newDue = due;
                  })),
          formGap,
          const FieldLabel('Paid with *'),
          MethodChips(value: _method, onChanged: (m) => setState(() => _method = m)),
          if (_method == PaymentMethod.cash)
            DrawerField(
                venueId: widget.scope.venueId, branchId: widget.branchId, value: _drawer, onChanged: (v) => setState(() => _drawer = v)),
          formGap,
          text(_reference, 'Reference or supplier\'s receipt number', max: 100),
        ],
      );
}
