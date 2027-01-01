import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:health_pro_core/health_pro_core.dart';

import '../data/gst_report.dart' show GstPrices;
import '../data/sales_models.dart';
import '../data/sales_repository.dart';
import '../sales_permissions.dart';
import '../sales_routes.dart';
import '../shell/sales_navigation.dart';
import 'pos_kit.dart';

part 'gst_raise_prices.dart';

/// Back office → GST settings: GST on or off for the organisation (every
/// branch), its rate (Bhutan's 5% unless set), its TPN, whether counter
/// prices have it in them, and whether membership fees have it too. Whoever manages
/// sales sees it; only the owner changes it (sales_set_gst).
class GstSettingsScreen extends StatelessWidget {
  final String venueId;

  const GstSettingsScreen({super.key, required this.venueId});

  @override
  Widget build(BuildContext context) => SalesStaffPage(
        venueId: venueId,
        title: 'GST settings',
        permission: SalesPermission.manage,
        builder: (context, access) => AppPage(
          title: 'GST settings',
          body: Consumer(
            builder: (context, ref, _) => AsyncValueView<SalesGst>(
              value: ref.watch(salesGstProvider(venueId)),
              onRetry: () => ref.invalidate(salesGstProvider(venueId)),
              // A fresh form whenever what's saved changes.
              data: (gst) => _GstForm(
                key: ValueKey('${gst.registered}-${gst.percent}-${gst.gstNumber}-${gst.memberships}-${gst.included}'),
                access: access,
                gst: gst,
              ),
            ),
          ),
        ),
      );
}

class _GstForm extends ConsumerStatefulWidget {
  final VenueAccess access;
  final SalesGst gst;

  const _GstForm({super.key, required this.access, required this.gst});

  @override
  ConsumerState<_GstForm> createState() => _GstFormState();
}

class _GstFormState extends ConsumerState<_GstForm> {
  final _form = GlobalKey<FormState>();
  late bool _on = widget.gst.registered;
  late bool _fees = widget.gst.memberships;
  late bool _included = widget.gst.included;
  late final _percent = TextEditingController(text: '${widget.gst.percent}');
  late final _number = TextEditingController(text: widget.gst.gstNumber ?? '');
  bool _saving = false;

  bool get _owner => widget.access.role == VenueRole.owner;
  String get _id => widget.access.venue.id;

  /// The rate as typed, if it's one the owner may set.
  int? get _typedPercent {
    final p = int.tryParse(_percent.text.trim());
    return p == null || p < gstRateMin || p > gstRateMax ? null : p;
  }

  bool get _changed =>
      _on != widget.gst.registered ||
      _fees != widget.gst.memberships ||
      _included != widget.gst.included ||
      _typedPercent != widget.gst.percent ||
      _number.text.replaceAll(RegExp(r'\s+'), '').toUpperCase() != (widget.gst.gstNumber ?? '');

  @override
  void dispose() {
    _percent.dispose();
    _number.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final percent = _typedPercent!;
    setState(() => _saving = true);
    final ok = await runAction(
      context,
      () => ref.read(salesRepositoryProvider).setGst(_id, registered: _on, gstNumber: _number.text, percent: percent, memberships: _fees, included: _included),
      success: !_on ? 'GST is off: none is charged' : _fees ? 'GST is on: $percent% at the counter and in membership fees' : _included ? 'GST is on: $percent%, in the counter\'s prices' : 'GST is on: the counter adds $percent%',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) ref.invalidate(salesGstProvider);
  }

  Future<void> _raisePrices() async {
    final done = await showAppDialog<bool>(context: context, builder: (_) => _RaisePrices(venueId: _id));
    if (done != true || !mounted) return;
    ref
      ..invalidate(salesGstProvider)
      ..invalidate(salesItemsProvider);
  }

  /// Something besides Counter prices include GST isn't saved: raising would lose it.
  bool get _otherChanges => _changed && (_included == widget.gst.included || _on != widget.gst.registered || _fees != widget.gst.memberships ||
      _typedPercent != widget.gst.percent || _number.text.replaceAll(RegExp(r'\s+'), '').toUpperCase() != (widget.gst.gstNumber ?? ''));

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    const figures = [FontFeature.tabularFigures()];
    final percent = _typedPercent ?? widget.gst.percent;
    final edit = _owner && !_saving;
    // An example sale, worked out as the till will.
    const example = 1000;
    final feeGst = gstInside(example, percent);
    final exampleGst = !_on ? 0 : _included ? feeGst : gstOn(subtotal: example, taxable: example, discount: 0, rate: percent);

    return LayoutBuilder(builder: (context, c) {
      final wide = c.maxWidth >= 960;

      // What it means for a bill, as typed: a sale, its GST and what's to pay.
      Widget sum(String label, String value) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(children: [
              Expanded(child: Text(label, style: TextStyle(color: PosDisplay.soft(context), fontFeatures: figures))),
              Text(value, style: TextStyle(fontWeight: FontWeight.w700, color: PosDisplay.strong(context), fontFeatures: figures)),
            ]),
          );
      final rule = Container(height: 1, margin: const EdgeInsets.symmetric(vertical: 10), color: PosDisplay.rule(context));
      final display = PosDisplay(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          PosEyebrow(_on ? 'GST IS ON' : 'GST IS OFF', color: PosDisplay.soft(context)),
          const SizedBox(height: 4),
          Text(
            _on ? '$percent% on ${_fees ? 'sales and fees' : 'every sale'}' : 'Not charged',
            style: TextStyle(
                fontFamily: displayFont, fontSize: 22, height: 1.2, fontWeight: FontWeight.w700, letterSpacing: -0.3, color: PosDisplay.strong(context)),
          ),
          rule,
          sum('A sale of', formatNu(example)),
          sum(_on ? 'GST $percent%${_included ? ', included' : ''}' : 'GST', _on ? formatNu(exampleGst) : '–'),
          rule,
          Row(children: [
            Expanded(child: PosEyebrow('TO PAY', color: PosDisplay.soft(context))),
            Text(formatNu(_included ? example : example + exampleGst),
                style: TextStyle(
                    fontFamily: displayFont,
                    fontSize: 26,
                    height: 1.1,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.4,
                    color: PosDisplay.strong(context),
                    fontFeatures: figures)),
          ]),
          if (_on && _fees) ...[
            rule,
            sum('A membership fee of', formatNu(example)),
            sum('GST in it', formatNu(feeGst)),
            sum('You keep', formatNu(example - feeGst)),
          ],
        ]),
      );

      // A setting: what it is and a line on it, its field beside them (under
      // them on a phone).
      Widget setting(String title, String about, Widget field) => LayoutBuilder(builder: (context, s) {
            final words = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: ink.heading)),
              const SizedBox(height: 3),
              Text(about, style: TextStyle(fontSize: 13, height: 1.4, color: brand.muted)),
            ]);
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
              child: s.maxWidth >= 600
                  ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Expanded(child: Padding(padding: const EdgeInsets.only(top: 4), child: words)),
                      const SizedBox(width: 24),
                      SizedBox(width: 310, child: field),
                    ])
                  : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [words, const SizedBox(height: 12), field]),
            );
          });
      final line = Divider(height: 1, thickness: 1, color: brand.glassBorder);

      final charge = Material(
        type: MaterialType.transparency,
        child: SwitchListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
          value: _on,
          onChanged: edit ? (v) => setState(() => _on = v) : null,
          title: Text('Charge GST', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: ink.heading)),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Text('Turn it on once the organisation is registered for GST.', style: TextStyle(fontSize: 13, height: 1.4, color: brand.muted)),
          ),
        ),
      );

      // What is optional while GST is on.
      Widget option(String title, String about, bool value, ValueChanged<bool> onChanged) => Material(
            type: MaterialType.transparency,
            child: SwitchListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
              value: _on && value,
              onChanged: edit && _on ? (v) => setState(() => onChanged(v)) : null,
              title: Text(title, style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: ink.heading)),
              subtitle: Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(_on ? about : 'Optional. Turn on Charge GST first.', style: TextStyle(fontSize: 13, height: 1.4, color: brand.muted)),
              ),
            ),
          );
      final included = option('Counter prices include GST',
          _included && !widget.gst.included
              ? 'Your prices in Items & stock stay as they are. If they are before GST now, use Raise prices below instead, or you earn less on each sale.'
              : 'Optional. Customers pay the price shown; the GST is counted as part of it. Off: it is added on top.',
          _included, (v) => _included = v);
      final fees = option('GST in membership fees', 'Optional. Members pay the same price; the GST is counted as part of it.', _fees, (v) => _fees = v);

      // The chip goes under the field when there's no room beside it.
      final rate = Wrap(spacing: 10, runSpacing: 4, children: [
        SizedBox(
          width: 130,
          child: TextFormField(
            controller: _percent,
            enabled: edit,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(2)],
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, fontFeatures: figures),
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(labelText: 'Percent *', suffixText: '%', errorMaxLines: 2),
            validator: (v) => _typedPercent == null ? 'A whole number, $gstRateMin to $gstRateMax' : null,
          ),
        ),
        ChoiceChip(
          label: const Text("Bhutan's rate · $bhutanGstRate%"),
          selected: _typedPercent == bhutanGstRate,
          showCheckmark: false,
          onSelected: edit ? (_) => setState(() => _percent.text = '$bhutanGstRate') : null,
        ),
      ]);

      final tpn = TextFormField(
        controller: _number,
        enabled: edit,
        maxLength: 20,
        textCapitalization: TextCapitalization.characters,
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, letterSpacing: 0.4),
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(labelText: _on ? 'TPN *' : 'TPN', hintText: 'As on your GST registration', counterText: '', errorMaxLines: 2),
        validator: (v) {
          final tpn = (v ?? '').replaceAll(RegExp(r'\s+'), '').toUpperCase();
          if (tpn.isEmpty) return _on ? 'Enter the TPN: it goes on every tax invoice' : null;
          return RegExp(r'^[A-Z0-9][A-Z0-9/-]{3,19}$').hasMatch(tpn) ? null : 'Letters and numbers, 4 to 20';
        },
      );

      // Along the bottom: whether it's saved, and Save; or who may change it.
      final note = !_owner ? 'Only the owner changes GST.' : (_changed ? 'Changes not saved yet' : 'Everything is saved');
      final bar = Container(
        color: ink.tint,
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
        child: Row(children: [
          Icon(!_owner ? Icons.lock_outline_rounded : (_changed ? Icons.edit_outlined : Icons.check_circle_outline_rounded),
              size: 17, color: _owner && _changed ? brand.accentText : brand.muted),
          const SizedBox(width: 8),
          Expanded(child: Text(note, style: TextStyle(fontSize: 13, color: brand.muted))),
          if (_owner) ...[
            const SizedBox(width: 12),
            PosPrimaryButton(label: 'Save', submits: true, expand: false, height: 44, busy: _saving, onPressed: _changed ? _save : null),
          ],
        ]),
      );

      final form = Form(
        key: _form,
        child: PosSection(
          title: 'GST',
          note: 'For every branch',
          flush: true,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            charge,
            line,
            included,
            line,
            // Gone once prices include it: not raised twice by mistake.
            if (_owner && _on && !widget.gst.included) ...[
              setting(
                  'Raise prices by GST',
                  _otherChanges ? 'Save your other changes first.' : 'Adds $percent% to every price in Items & stock and turns on Counter prices include GST. You see the new prices first.',
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      onPressed: edit && !_otherChanges ? _raisePrices : null,
                      icon: const Icon(Icons.trending_up_rounded, size: 18),
                      label: const Text('Raise prices'),
                    ),
                  )),
              line,
            ],
            fees,
            line,
            setting('GST rate', 'A whole percent of the price before GST.', rate),
            line,
            setting('Taxpayer number', 'Printed on every tax invoice.', tpn),
            line,
            bar,
          ]),
        ),
      );

      Widget point(IconData icon, String title, String text) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(color: ink.tint, borderRadius: BorderRadius.circular(10), border: Border.all(color: brand.glassBorder)),
                child: Icon(icon, size: 16, color: brand.muted),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: ink.heading)),
                  const SizedBox(height: 2),
                  Text(text, style: TextStyle(fontSize: 13, height: 1.4, color: brand.muted)),
                ]),
              ),
            ]),
          );
      final about = PosSection(
        title: 'How it works',
        trailing: ConsoleLink(label: 'Items & stock', onPressed: () => context.go(SalesRoutes.itemsFor(_id))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          point(Icons.sell_outlined, _included ? 'In the price' : 'Added on top',
              _included ? 'Prices in Items & stock have the GST in them: customers pay the price shown.' : 'Prices in Items & stock are before GST; the counter adds the rate to each sale.'),
          point(Icons.card_membership_rounded, 'Membership fees', 'When on, each fee has the GST in it: set package prices with GST included. Payments taken before stay as they were.'),
          point(Icons.receipt_long_outlined, 'Tax invoices',
              'Each receipt and bill shows the GST, and becomes a tax invoice with the TPN (printed and on WhatsApp too).'),
          point(Icons.money_off_rounded, 'Exempt items', 'Mark an exempt item (e.g. medical treatment) No GST in Items & stock.'),
          point(Icons.history_rounded, 'Earlier sales', 'Sales already made keep the GST they were charged.'),
        ]),
      );

      return ListView(
        padding: pagePadding(context, top: 16, bottom: 40),
        children: [
          PageActions(text: 'GST at ${widget.access.venue.name} and every branch of the organisation.', children: const []),
          FadeSlideIn(
            child: wide
                ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(
                      flex: 5,
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [form, const SizedBox(height: 16), about]),
                    ),
                    const SizedBox(width: 16),
                    Expanded(flex: 2, child: display),
                  ])
                : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    form,
                    const SizedBox(height: 16),
                    display,
                    const SizedBox(height: 16),
                    about,
                  ]),
          ),
        ],
      );
    });
  }
}
