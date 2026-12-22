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
    final exampleGst = gstOn(subtotal: example, taxable: example, discount: 0, rate: percent);

    final display = PosDisplay(
      padding: const EdgeInsets.fromLTRB(22, 20, 22, 20),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            PosEyebrow(_on ? 'GST IS ON' : 'GST IS OFF', color: PosDisplay.soft(context)),
            const SizedBox(height: 6),
            Text(
              _on ? '$percent% on every sale' : 'Not charged',
              style: TextStyle(fontSize: 24, height: 1.15, fontWeight: FontWeight.w800, color: PosDisplay.strong(context)),
            ),
            const SizedBox(height: 6),
            Text(
              _on
                  ? 'A ${formatNu(example)} sale: ${formatNu(exampleGst)} GST, ${formatNu(example + exampleGst)} to pay'
                  : 'Prices are charged as they are on the price list',
              style: TextStyle(fontSize: 13, color: PosDisplay.soft(context), fontFeatures: figures),
            ),
          ]),
        ),
        const SizedBox(width: 12),
        Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(18)),
          child: Icon(_on ? Icons.percent_rounded : Icons.money_off_rounded, size: 28, color: PosDisplay.strong(context)),
        ),
      ]),
    );

    final form = PosPanel(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
      child: Form(
        key: _form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            decoration: BoxDecoration(color: ink.tint, borderRadius: BorderRadius.circular(14), border: Border.all(color: brand.glassBorder)),
            child: SwitchListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              value: _on,
              onChanged: edit ? (v) => setState(() => _on = v) : null,
              secondary: Icon(Icons.account_balance_outlined, color: _on ? brand.accentText : brand.muted),
              title: Text('Charge GST', style: TextStyle(fontWeight: FontWeight.w700, color: ink.heading)),
              subtitle: const Text('Turn it on once the organisation is registered for GST'),
            ),
          ),
          const SizedBox(height: 18),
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
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, fontFeatures: figures),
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
          const SizedBox(height: 16),
          const PosFormLabel('TAXPAYER NUMBER'),
          TextFormField(
            controller: _number,
            enabled: edit,
            maxLength: 20,
            textCapitalization: TextCapitalization.characters,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(labelText: _on ? 'TPN *' : 'TPN', hintText: 'As on your GST registration'),
            validator: (v) {
              final tpn = (v ?? '').replaceAll(RegExp(r'\s+'), '').toUpperCase();
              if (tpn.isEmpty) return _on ? 'Enter the TPN: it goes on every tax invoice' : null;
              return RegExp(r'^[A-Z0-9][A-Z0-9/-]{3,19}$').hasMatch(tpn) ? null : 'Letters and numbers, 4 to 20';
            },
          ),
          const SizedBox(height: 8),
          if (_owner)
            Align(
              alignment: Alignment.centerRight,
              child: PosPrimaryButton(
                label: 'Save',
                icon: Icons.check_rounded,
                expand: false,
                height: 48,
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
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, size: 18, color: brand.muted),
            const SizedBox(width: 10),
            Expanded(child: Text(text, style: TextStyle(fontSize: 13, height: 1.45, color: ink.body))),
          ]),
        );
    final about = PosPanel(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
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
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: FadeSlideIn(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                display,
                const SizedBox(height: 16),
                form,
                const SizedBox(height: 16),
                about,
              ]),
            ),
          ),
        ),
      ],
    );
  }
}
