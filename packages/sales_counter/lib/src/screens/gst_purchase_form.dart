part of 'gst_report_screen.dart';

/// A supplier's tax invoice, for the GST on it: new, or changes to
/// [purchase]; removing is here too. True once saved or removed.
class _GstPurchaseForm extends ConsumerStatefulWidget {
  final String venueId;
  final String branch;
  final GstPurchase? purchase;

  const _GstPurchaseForm({required this.venueId, required this.branch, this.purchase});

  @override
  ConsumerState<_GstPurchaseForm> createState() => _GstPurchaseFormState();
}

class _GstPurchaseFormState extends ConsumerState<_GstPurchaseForm> {
  final _form = GlobalKey<FormState>();
  late final _supplier = TextEditingController(text: widget.purchase?.supplier);
  late final _tpn = TextEditingController(text: widget.purchase?.supplierTpn);
  late final _invoice = TextEditingController(text: widget.purchase?.invoiceNo);
  late final _amount = TextEditingController(text: '${widget.purchase?.amount ?? ''}');
  late final _gst = TextEditingController(text: '${widget.purchase?.gst ?? ''}');
  late final _claim = TextEditingController(text: '${widget.purchase?.claim ?? ''}');
  late final _note = TextEditingController(text: widget.purchase?.note);
  late DateTime _day = widget.purchase?.onDay ?? BhutanTime.today();

  /// Typed by hand: no longer worked out from the amount.
  late bool _ownGst = widget.purchase != null;
  late bool _ownClaim = widget.purchase != null && widget.purchase!.claim != widget.purchase!.gst;
  bool _saving = false;

  bool get _editing => widget.purchase != null;

  @override
  void dispose() {
    for (final c in [_supplier, _tpn, _invoice, _amount, _gst, _claim, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  /// The GST at Bhutan's rate, to check against the invoice, and all of it claimed.
  void _workOut() => setState(() {
        final amount = int.tryParse(_amount.text.trim());
        if (!_ownGst) _gst.text = amount == null ? '' : '${(amount * bhutanGstRate + 50) ~/ 100}';
        if (!_ownClaim) _claim.text = _gst.text;
      });

  Future<void> _pickDay() async {
    final day = await showDatePicker(context: context, initialDate: _day, firstDate: gstBegan, lastDate: BhutanTime.today());
    if (day != null && mounted) setState(() => _day = BhutanTime.dateOnly(day));
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    setState(() => _saving = true);
    final ok = await runAction(
      context,
      () => ref.read(salesRepositoryProvider).saveGstPurchase(
          widget.venueId,
          {
            'on_day': BhutanTime.formatIsoDate(_day),
            'supplier': _supplier.text.trim(),
            'supplier_tpn': _tpn.text.trim(),
            'invoice_no': _invoice.text.trim(),
            'amount': int.parse(_amount.text.trim()),
            'gst': int.parse(_gst.text.trim()),
            'claim': int.parse(_claim.text.trim()),
            'note': _note.text.trim(),
          },
          purchaseId: widget.purchase?.id),
      success: _editing ? 'Saved' : 'Purchase added',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.pop(context, true);
  }

  Future<void> _remove() async {
    final sure = await confirmAction(context,
        title: 'Remove this tax invoice?', message: 'Its GST is no longer claimed. The purchase in Expenses stays.', confirmLabel: 'Remove', destructive: true);
    if (!sure || !mounted) return;
    final ok = await runAction(context, () => ref.read(salesRepositoryProvider).deleteGstPurchase(widget.purchase!.id), success: 'Removed');
    if (ok && mounted) Navigator.pop(context, true);
  }

  Widget _number(TextEditingController c, String label, {required String? Function(int) check, VoidCallback? onTyped, String? help}) => TextFormField(
        controller: c,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        onChanged: (_) {
          onTyped?.call();
          _workOut();
        },
        decoration: InputDecoration(labelText: label, helperText: help, helperMaxLines: 3),
        validator: (v) {
          final n = int.tryParse((v ?? '').trim());
          return n == null ? 'Enter a whole number' : check(n);
        },
      );

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 14);
    Widget two(Widget a, Widget b) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: a), const SizedBox(width: 12), Expanded(child: b)]);
    return PosDialog(
      icon: Icons.local_shipping_outlined,
      title: _editing ? widget.purchase!.supplier : 'Add a purchase with GST',
      subtitle: 'From the supplier\'s tax invoice, for ${widget.branch}.',
      width: 520,
      busy: _saving,
      footerStart: _editing ? RemoveButton(onPressed: _saving ? null : _remove) : null,
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.pop(context), child: const ShortcutLabel('Cancel', WindowKeys.close)),
        PosPrimaryButton(label: _editing ? 'Save' : 'Add', submits: true, expand: false, height: 48, busy: _saving, onPressed: _save),
      ],
      child: Form(
        key: _form,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextFormField(
            controller: _supplier,
            autofocus: !_editing,
            maxLength: 100,
            decoration: const InputDecoration(labelText: 'Supplier *', counterText: ''),
            validator: (v) => (v ?? '').trim().length < 2 ? 'Enter the supplier\'s name' : null,
          ),
          gap,
          two(
            TextFormField(
              controller: _tpn,
              maxLength: 20,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(labelText: 'Supplier\'s TPN *', counterText: ''),
              validator: (v) => RegExp(r'^[A-Za-z0-9][A-Za-z0-9/-]{3,19}$').hasMatch((v ?? '').replaceAll(RegExp(r'\s+'), '')) ? null : 'As on the tax invoice',
            ),
            TextFormField(
              controller: _invoice,
              maxLength: 60,
              decoration: const InputDecoration(labelText: 'Invoice no. *', counterText: ''),
              validator: (v) => (v ?? '').trim().isEmpty ? 'Enter its number' : null,
            ),
          ),
          gap,
          two(
            InkWell(
              onTap: _pickDay,
              borderRadius: BorderRadius.circular(12),
              child: InputDecorator(
                decoration: const InputDecoration(labelText: 'Invoice date *', suffixIcon: Icon(Icons.calendar_today_outlined, size: 18)),
                child: Text(formatDate(_day), maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
            ),
            _number(_amount, 'Before GST (Nu.) *', check: (n) => n < 1 ? 'More than 0' : n > 100000000 ? 'Too much' : null),
          ),
          gap,
          two(
            _number(_gst, 'GST (Nu.) *',
                onTyped: () => _ownGst = true, check: (n) => n < 1 ? 'More than 0' : n > (int.tryParse(_amount.text.trim()) ?? 0) ? 'More than the amount' : null),
            _number(_claim, 'You claim (Nu.) *', onTyped: () => _ownClaim = true, check: (n) => n > (int.tryParse(_gst.text.trim()) ?? 0) ? 'At most the GST' : null),
          ),
          const SizedBox(height: 6),
          Text('Claim all of it if it was bought for sales with GST, only a part if it was also for sales without GST.',
              style: TextStyle(fontSize: 12.5, height: 1.4, color: context.brand.muted)),
          gap,
          TextFormField(controller: _note, maxLength: 300, decoration: const InputDecoration(labelText: 'Note', hintText: 'What was bought', counterText: '')),
        ]),
      ),
    );
  }
}
