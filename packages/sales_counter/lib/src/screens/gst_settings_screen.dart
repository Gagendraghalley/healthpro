import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:health_pro_core/health_pro_core.dart';

import '../data/sales_models.dart';
import '../data/sales_repository.dart';
import '../sales_permissions.dart';
import '../sales_routes.dart';
import '../shell/sales_navigation.dart';
import 'pos_kit.dart';
import 'sales_widgets.dart';

/// Back office → GST settings: GST on or off for the organisation (every
/// branch), its rate (Bhutan's 5% unless set) and its TPN. Whoever manages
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
                key: ValueKey('${gst.registered}-${gst.percent}-${gst.gstNumber}'),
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
      () => ref.read(salesRepositoryProvider).setGst(_id, registered: _on, gstNumber: _number.text, percent: percent),
      success: _on ? 'GST is on: the counter adds $percent%' : 'GST is off: the counter adds none',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) ref.invalidate(salesGstProvider);
  }

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    const figures = [FontFeature.tabularFigures()];
    final percent = _typedPercent ?? widget.gst.percent;
    final edit = _owner && !_saving;
    // An example sale, worked out as the till will.
    const example = 1000;
    final exampleGst = _on ? gstOn(subtotal: example, taxable: example, discount: 0, rate: percent) : 0;

    // On a computer the page runs the width: the example as three figures on
    // the band, the form beside what it does, the rate beside the TPN.
    return LayoutBuilder(builder: (context, c) {
      final wide = c.maxWidth >= 960;
      // The rate beside the TPN once the form itself has room.
      final roomy = c.maxWidth >= 1200;

      Widget figure(String label, String value, {bool lead = false}) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.6, color: PosDisplay.soft(context))),
              const SizedBox(height: 6),
              // One height for every figure, so the labels line up.
              SizedBox(
                height: 32,
                child: Align(
                  alignment: Alignment.bottomLeft,
                  widthFactor: 1,
                  child: Text(
                    value,
                    style: TextStyle(
                      fontSize: lead ? 30 : 24,
                      height: 1,
                      fontWeight: FontWeight.w800,
                      color: PosDisplay.strong(context),
                      fontFeatures: figures,
                    ),
                  ),
                ),
              ),
            ],
          );
      Widget sign(String text) => Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Text(text, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600, color: PosDisplay.soft(context))),
          );

      // The worked example as a strip of figures under the headline.
      final strip = Container(
        margin: const EdgeInsets.only(top: 20),
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
        ),
        child: Wrap(crossAxisAlignment: WrapCrossAlignment.end, runSpacing: 12, children: [
          figure('A SALE OF', formatNu(example)),
          sign('+'),
          figure(_on ? 'GST $percent%' : 'GST', _on ? formatNu(exampleGst) : '—'),
          sign('='),
          figure('TO PAY', formatNu(example + exampleGst), lead: true),
        ]),
      );

      final display = PosDisplay(
        padding: wide ? const EdgeInsets.fromLTRB(32, 28, 28, 28) : const EdgeInsets.fromLTRB(22, 20, 22, 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                PosEyebrow(_on ? 'GST IS ON' : 'GST IS OFF', color: PosDisplay.soft(context)),
                SizedBox(height: wide ? 8 : 6),
                Text(
                  _on ? '$percent% on every sale' : 'Not charged',
                  style: TextStyle(
                    fontSize: wide ? 36 : 24,
                    height: 1.15,
                    fontWeight: FontWeight.w800,
                    letterSpacing: wide ? -0.6 : 0,
                    color: PosDisplay.strong(context),
                  ),
                ),
                SizedBox(height: wide ? 8 : 6),
                Text(
                  !_on
                      ? 'Prices are charged as they are on the price list'
                      : wide
                          ? 'The counter adds it to every sale, bill and receipt'
                          : 'A ${formatNu(example)} sale: ${formatNu(exampleGst)} GST, ${formatNu(example + exampleGst)} to pay',
                  style: TextStyle(fontSize: wide ? 15 : 13, color: PosDisplay.soft(context), fontFeatures: figures),
                ),
              ]),
            ),
            const SizedBox(width: 12),
            Container(
              width: wide ? 72 : 56,
              height: wide ? 72 : 56,
              decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(wide ? 22 : 18)),
              child: Icon(_on ? Icons.percent_rounded : Icons.money_off_rounded, size: wide ? 36 : 28, color: PosDisplay.strong(context)),
            ),
          ]),
          if (wide) Align(alignment: Alignment.centerLeft, child: strip),
        ]),
      );

      final charge = Container(
        decoration: BoxDecoration(color: ink.tint, borderRadius: BorderRadius.circular(14), border: Border.all(color: brand.glassBorder)),
        child: SwitchListTile(
          contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: wide ? 6 : 0),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          value: _on,
          onChanged: edit ? (v) => setState(() => _on = v) : null,
          secondary: Icon(Icons.account_balance_outlined, color: _on ? brand.accentText : brand.muted, size: wide ? 28 : 24),
          title: Text('Charge GST', style: TextStyle(fontSize: wide ? 17 : null, fontWeight: FontWeight.w700, color: ink.heading)),
          subtitle: const Text('Turn it on once the organisation is registered for GST'),
        ),
      );

      final rate = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const PosFormLabel('GST RATE'),
        // The chip goes under the field when there's no room beside it (a phone).
        Wrap(spacing: 12, runSpacing: 4, children: [
          SizedBox(
            width: 150,
            child: TextFormField(
              controller: _percent,
              enabled: edit,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(2)],
              style: const TextStyle(fontFamily: displayFont, fontSize: 22, fontWeight: FontWeight.w800, fontFeatures: figures),
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(labelText: 'Percent *', suffixText: '%'),
              validator: (v) => _typedPercent == null ? 'A whole number, $gstRateMin to $gstRateMax' : null,
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: ChoiceChip(
              label: const Text("Bhutan's rate · $bhutanGstRate%"),
              selected: _typedPercent == bhutanGstRate,
              showCheckmark: false,
              onSelected: edit ? (_) => setState(() => _percent.text = '$bhutanGstRate') : null,
            ),
          ),
        ]),
      ]);

      final tpn = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const PosFormLabel('TAXPAYER NUMBER'),
        TextFormField(
          controller: _number,
          enabled: edit,
          maxLength: 20,
          textCapitalization: TextCapitalization.characters,
          style: wide ? const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, letterSpacing: 0.5) : null,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(labelText: _on ? 'TPN *' : 'TPN', hintText: 'As on your GST registration'),
          validator: (v) {
            final tpn = (v ?? '').replaceAll(RegExp(r'\s+'), '').toUpperCase();
            if (tpn.isEmpty) return _on ? 'Enter the TPN: it goes on every tax invoice' : null;
            return RegExp(r'^[A-Z0-9][A-Z0-9/-]{3,19}$').hasMatch(tpn) ? null : 'Letters and numbers, 4 to 20';
          },
        ),
      ]);

      final form = PosPanel(
        padding: wide ? const EdgeInsets.all(24) : const EdgeInsets.fromLTRB(18, 18, 18, 18),
        child: Form(
          key: _form,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            charge,
            SizedBox(height: wide ? 24 : 18),
            if (roomy)
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(width: 340, child: rate),
                const SizedBox(width: 24),
                Expanded(child: tpn),
              ])
            else ...[
              rate,
              const SizedBox(height: 16),
              tpn,
            ],
            const SizedBox(height: 8),
            if (_owner)
              Align(
                alignment: Alignment.centerRight,
                child: PosPrimaryButton(
                  label: 'Save',
                  icon: Icons.check_rounded,
                  expand: false,
                  height: wide ? 52 : 48,
                  busy: _saving,
                  onPressed: _changed ? _save : null,
                ),
              )
            else
              Row(children: [
                Icon(Icons.lock_outline_rounded, size: 16, color: brand.muted),
                const SizedBox(width: 6),
                Expanded(child: Text('Only the owner changes GST.', style: TextStyle(fontSize: 13, color: brand.muted))),
              ]),
          ]),
        ),
      );

      Widget point(IconData icon, String text) => Padding(
            padding: EdgeInsets.symmetric(vertical: wide ? 8 : 5),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(icon, size: wide ? 20 : 18, color: brand.muted),
              const SizedBox(width: 12),
              Expanded(child: Text(text, style: TextStyle(fontSize: wide ? 14 : 13, height: 1.45, color: ink.body))),
            ]),
          );
      final about = PosPanel(
        padding: wide ? const EdgeInsets.fromLTRB(22, 18, 22, 16) : const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (wide) ...[const PosFormLabel('HOW IT WORKS'), const SizedBox(height: 2)],
          point(Icons.sell_outlined, 'Prices on the price list are before GST; the counter adds the rate to each sale.'),
          point(Icons.receipt_long_outlined,
              'Each receipt and bill shows the GST, and becomes a tax invoice with the TPN (printed and on WhatsApp too).'),
          point(Icons.money_off_rounded, 'Mark an exempt item (e.g. medical treatment) No GST on the price list.'),
          point(Icons.history_rounded, 'Sales already made keep the GST they were charged.'),
          point(Icons.store_mall_directory_outlined, 'One setting for every branch of the organisation.'),
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => context.go(SalesRoutes.itemsFor(_id)),
              icon: const Icon(Icons.sell_outlined, size: 18),
              label: const Text('Open the price list'),
            ),
          ),
        ]),
      );

      return ListView(
        padding: pagePadding(context, top: 16, bottom: 40),
        children: [
          PageActions(text: 'GST at ${widget.access.venue.name} and every branch of the organisation.', children: const []),
          FadeSlideIn(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              display,
              SizedBox(height: wide ? 20 : 16),
              if (wide)
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(flex: 3, child: form),
                  const SizedBox(width: 20),
                  Expanded(flex: 2, child: about),
                ])
              else ...[
                form,
                const SizedBox(height: 16),
                about,
              ],
            ]),
          ),
        ],
      );
    });
  }
}
