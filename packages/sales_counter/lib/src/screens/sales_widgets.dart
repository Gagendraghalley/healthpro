import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:health_pro_core/health_pro_core.dart';

import '../data/sales_models.dart';
import '../data/sales_repository.dart';
import '../sales_permissions.dart';
import 'pos_kit.dart';

/// An amount in whole Ngultrum; [large] with the figures big, as a till's
/// display (counting the cash in a drawer, a price).
class MoneyField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final String? hint;
  final int min;
  final bool autofocus;
  final ValueChanged<String>? onChanged;
  final bool optional;
  final bool large;

  const MoneyField({
    super.key,
    required this.controller,
    required this.label,
    this.hint,
    this.min = 0,
    this.autofocus = false,
    this.onChanged,
    this.optional = false,
    this.large = false,
  });

  @override
  Widget build(BuildContext context) {
    const figures = [FontFeature.tabularFigures()];
    return TextFormField(
      controller: controller,
      autofocus: autofocus,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(8)],
      style: large ? const TextStyle(fontFamily: displayFont, fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: -0.15, fontFeatures: figures) : null,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixText: 'Nu. ',
        prefixStyle: large ? TextStyle(fontFamily: displayFont, fontSize: 24, fontWeight: FontWeight.w700, color: context.brand.muted, fontFeatures: figures) : null,
      ),
      onChanged: onChanged,
      validator: (v) => optional && (v ?? '').trim().isEmpty ? null : Validators.wholeNumber(v, min: min, max: 10000000),
    );
  }
}

/// How a sale was paid, as a small tinted label with its icon.
class MethodBadge extends StatelessWidget {
  final PaymentMethod method;

  /// A sale on credit not paid yet: in red.
  final bool owed;

  /// What it says; the method's name without it ('Credit · due 15 Jan').
  final String? text;

  const MethodBadge(this.method, {super.key, this.owed = false, this.text});

  /// Plain: grey, like the rest of a sales row; red while owed.
  @override
  Widget build(BuildContext context) {
    final color = owed ? context.brand.danger : context.brand.muted;
    return Container(
      padding: const EdgeInsets.fromLTRB(7, 3, 9, 3),
      decoration: BoxDecoration(color: ConsoleInk.of(context).tint, borderRadius: BorderRadius.circular(20)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(methodIcon(method), size: 13, color: color),
        const SizedBox(width: 4),
        Flexible(
          child: Text(text ?? method.label,
              maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: color)),
        ),
      ]),
    );
  }
}

/// A closed shift's cash: matches, short or over.
class CashResultChip extends StatelessWidget {
  final int difference;

  const CashResultChip(this.difference, {super.key});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    if (difference == 0) return StatusChip(label: 'Cash matches', color: brand.success, icon: Icons.check_circle_rounded);
    return difference < 0
        ? StatusChip(label: '${formatNu(-difference)} short', color: brand.danger, icon: Icons.error_outline_rounded)
        : StatusChip(label: '${formatNu(difference)} over', color: brand.warning, icon: Icons.add_circle_outline_rounded);
  }
}

/// Whether GST is left off something sold (an exempt supply): a switch in a
/// tinted well, as the price list's On sale.
class NoGstSwitch extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;

  const NoGstSwitch({super.key, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    return Container(
      decoration: BoxDecoration(color: ink.tint, borderRadius: BorderRadius.circular(14), border: Border.all(color: brand.glassBorder)),
      child: SwitchListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        value: value,
        onChanged: onChanged,
        secondary: Icon(Icons.money_off_rounded, color: value ? brand.accentText : brand.muted),
        title: Text('No GST', style: TextStyle(fontWeight: FontWeight.w700, color: ink.heading)),
        subtitle: const Text('Exempt from GST, e.g. medical treatment'),
      ),
    );
  }
}

/// Asks for the cash in the drawer and opens the person's shift. Whether it opened.
Future<bool> openShift(BuildContext context, WidgetRef ref, String venueId) async {
  final opened = await showAppDialog<bool>(context: context, builder: (_) => _OpenShiftDialog(venueId: venueId));
  return opened ?? false;
}

class _OpenShiftDialog extends ConsumerStatefulWidget {
  final String venueId;

  const _OpenShiftDialog({required this.venueId});

  @override
  ConsumerState<_OpenShiftDialog> createState() => _OpenShiftDialogState();
}

class _OpenShiftDialogState extends ConsumerState<_OpenShiftDialog> {
  final _form = GlobalKey<FormState>();
  final _cash = TextEditingController(text: '0');
  final _pin = TextEditingController();
  bool _saving = false;

  /// Why the drawer didn't open (a wrong PIN and the tries left), under the PIN.
  String? _refused;

  @override
  void dispose() {
    _cash.dispose();
    _pin.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _refused = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(salesRepositoryProvider).openShift(widget.venueId, int.parse(_cash.text.trim()), _pin.text);
    } catch (e) {
      if (!mounted) return;
      _pin.clear();
      // A lock shows in place of the PIN.
      ref.invalidate(myDrawerPinProvider(widget.venueId));
      setState(() {
        _saving = false;
        _refused = friendlyError(e);
      });
      return;
    }
    if (!mounted) return;
    messenger.showSnackBar(feedbackBar('Cash drawer open', color: feedbackDone(context)));
    refreshSales(ref, widget.venueId);
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final ready = _PinStep.ready(ref, widget.venueId);
    return PosDialog(
      icon: Icons.lock_open_rounded,
      title: 'Open your cash drawer',
      subtitle: 'Count the cash in the drawer before your first sale. When you close it, Health Pro works out what should be there.',
      busy: _saving,
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.pop(context, false), child: const Text('Cancel')),
        PosPrimaryButton(label: 'Open cash drawer', expand: false, height: 48, busy: _saving, onPressed: ready ? _open : null),
      ],
      child: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const PosFormLabel('1  COUNT THE CASH'),
            MoneyField(controller: _cash, label: 'Cash in the drawer *', autofocus: true, large: true),
            const SizedBox(height: 18),
            const PosFormLabel('2  YOUR PIN'),
            _PinStep(venueId: widget.venueId, controller: _pin, refused: _refused, onSubmitted: _saving ? null : _open),
          ],
        ),
      ),
    );
  }
}

/// A 4-digit cash drawer PIN, hidden as it's typed.
class PinField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final bool autofocus;
  final String? errorText;
  final ValueChanged<String>? onSubmitted;
  final FormFieldValidator<String>? validator;

  const PinField(
      {super.key, required this.controller, required this.label, this.autofocus = false, this.errorText, this.onSubmitted, this.validator});

  @override
  Widget build(BuildContext context) => TextFormField(
        controller: controller,
        autofocus: autofocus,
        obscureText: true,
        obscuringCharacter: '●',
        enableSuggestions: false,
        autocorrect: false,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(4)],
        style: const TextStyle(fontSize: 22, letterSpacing: 14, fontWeight: FontWeight.w800),
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: const Icon(Icons.lock_outline_rounded),
          errorText: errorText,
          errorMaxLines: 2,
        ),
        onFieldSubmitted: onSubmitted,
        validator: validator ?? (v) => RegExp(r'^[0-9]{4}$').hasMatch(v ?? '') ? null : 'Enter your 4-digit PIN.',
      );
}

/// The PIN step of opening or closing a cash drawer: the person's own PIN or,
/// in its place, why it can't be typed yet (none set, locked) and what to do.
class _PinStep extends ConsumerWidget {
  final String venueId;
  final TextEditingController controller;
  final String? refused;
  final VoidCallback? onSubmitted;

  const _PinStep({required this.venueId, required this.controller, required this.refused, required this.onSubmitted});

  /// Whether a PIN can be typed: it's set and not locked.
  static bool ready(WidgetRef ref, String venueId) {
    final status = ref.watch(myDrawerPinProvider(venueId)).valueOrNull;
    return status != null && status.isSet && !status.isLocked;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pin = ref.watch(myDrawerPinProvider(venueId));
    final status = pin.valueOrNull;
    final owner = ref.watch(venueAccessProvider(venueId)).valueOrNull?.role == VenueRole.owner;
    if (status == null) {
      return pin.hasError
          ? _PinNotice(
              icon: Icons.error_outline_rounded,
              title: "Your PIN couldn't be checked",
              message: 'Check your connection and try again.',
              action: TextButton(onPressed: () => ref.invalidate(myDrawerPinProvider(venueId)), child: const Text('Try again')),
            )
          : const Shimmer(child: SkeletonBox(height: 56, radius: 12));
    }
    if (!status.isSet) {
      final me = ref.watch(currentUserIdProvider);
      return _PinNotice(
        icon: Icons.pin_outlined,
        title: 'You need a cash drawer PIN',
        message: owner
            ? "Set your own 4-digit PIN first. You set everyone else's from the Cash drawer page."
            : 'Each person opens and closes a drawer with their own 4-digit PIN. Ask the owner to set yours.',
        action: owner && me != null
            ? FilledButton.tonal(
                onPressed: () => setDrawerPin(context, ref, venueId: venueId, userId: me, name: 'you', mine: true),
                child: const Text('Set my PIN'),
              )
            : null,
      );
    }
    if (status.isLocked) {
      return _PinNotice(
        icon: Icons.lock_clock_outlined,
        title: 'Locked after too many wrong PINs',
        message: 'Try again after ${formatTime(status.lockedUntil!)}, or ask the owner to set a new PIN.',
      );
    }
    return PinField(controller: controller, label: 'Your PIN *', errorText: refused, onSubmitted: (_) => onSubmitted?.call());
  }
}

/// In place of the PIN: why it can't be typed yet (none set, locked), and
/// what to do.
class _PinNotice extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  const _PinNotice({required this.icon, required this.title, required this.message, this.action});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: ink.tint, borderRadius: BorderRadius.circular(14), border: Border.all(color: brand.glassBorder)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(color: ink.card, borderRadius: BorderRadius.circular(10), border: Border.all(color: brand.glassBorder)),
          child: Icon(icon, size: 19, color: brand.muted),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: TextStyle(fontWeight: FontWeight.w700, color: ink.heading)),
            const SizedBox(height: 2),
            Text(message, style: TextStyle(color: brand.muted, height: 1.35)),
            if (action != null) ...[const SizedBox(height: 10), action!],
          ]),
        ),
      ]),
    );
  }
}

/// The owner sets [userId]'s cash drawer PIN ([mine]: their own). Whether it was set.
Future<bool> setDrawerPin(BuildContext context, WidgetRef ref,
    {required String venueId, required String userId, required String name, bool mine = false}) async {
  final done = await showAppDialog<bool>(
      context: context, builder: (_) => _SetPinDialog(venueId: venueId, userId: userId, name: name, mine: mine));
  return done ?? false;
}

class _SetPinDialog extends ConsumerStatefulWidget {
  final String venueId;
  final String userId;
  final String name;
  final bool mine;

  const _SetPinDialog({required this.venueId, required this.userId, required this.name, required this.mine});

  @override
  ConsumerState<_SetPinDialog> createState() => _SetPinDialogState();
}

class _SetPinDialogState extends ConsumerState<_SetPinDialog> {
  final _form = GlobalKey<FormState>();
  final _pin = TextEditingController();
  final _again = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _pin.dispose();
    _again.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    final ok = await runAction(
      context,
      () => ref.read(salesRepositoryProvider).setPin(widget.venueId, widget.userId, _pin.text),
      success: widget.mine ? 'Your PIN is set' : 'PIN set for ${widget.name}',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (!ok) return;
    ref.invalidate(drawerPinsProvider(widget.venueId));
    ref.invalidate(myDrawerPinProvider(widget.venueId));
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    return PosDialog(
      icon: Icons.pin_rounded,
      title: widget.mine ? 'Set your cash drawer PIN' : 'Cash drawer PIN for ${widget.name}',
      subtitle: '4 digits, typed to open and close a cash drawer.',
      width: 440,
      busy: _saving,
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.pop(context, false), child: const Text('Cancel')),
        PosPrimaryButton(label: 'Save PIN', expand: false, height: 48, busy: _saving, onPressed: _save),
      ],
      child: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: ink.tint, borderRadius: BorderRadius.circular(14), border: Border.all(color: brand.glassBorder)),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.visibility_off_outlined, size: 19, color: brand.muted),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    widget.mine
                        ? "You'll type it each time you open or close a cash drawer. Health Pro keeps it hidden and never shows it again."
                        : 'They type it each time they open or close a cash drawer. Tell them in person: Health Pro keeps it hidden '
                            'and never shows it again. Setting a new PIN also unlocks one locked after wrong tries.',
                    style: TextStyle(color: ink.body, height: 1.4),
                  ),
                ),
              ]),
            ),
            const SizedBox(height: 18),
            PinField(controller: _pin, label: 'New PIN *', autofocus: true, validator: (v) => drawerPinProblem(v ?? '')),
            const SizedBox(height: 12),
            PinField(
              controller: _again,
              label: 'Type it again *',
              validator: (v) => v == _pin.text ? null : "The two PINs don't match.",
              onSubmitted: (_) => _saving ? null : _save(),
            ),
          ],
        ),
      ),
    );
  }
}

/// For the owner: everyone who sells here and their cash drawer PIN, to set,
/// change or remove.
Future<void> showDrawerPins(BuildContext context, String venueId) =>
    showAppDialog<void>(context: context, builder: (_) => _DrawerPinsDialog(venueId: venueId));

class _DrawerPinsDialog extends ConsumerWidget {
  final String venueId;

  const _DrawerPinsDialog({required this.venueId});

  Future<void> _remove(BuildContext context, WidgetRef ref, DrawerPin p) async {
    final sure = await confirmAction(context,
        title: 'Remove ${p.name}\'s PIN?',
        message: "They won't be able to open a cash drawer until you set a new one. A drawer they have open stays open.",
        confirmLabel: 'Remove PIN',
        destructive: true);
    if (!sure || !context.mounted) return;
    final ok = await runAction(context, () => ref.read(salesRepositoryProvider).removePin(venueId, p.userId), success: 'PIN removed');
    if (ok) {
      ref.invalidate(drawerPinsProvider(venueId));
      ref.invalidate(myDrawerPinProvider(venueId));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    final me = ref.watch(currentUserIdProvider);
    final today = BhutanTime.today();
    return PosDialog(
      icon: Icons.pin_rounded,
      title: 'Cash drawer PINs',
      subtitle: 'Everyone who sells here opens and closes a cash drawer with their own 4-digit PIN. Only you set them.',
      width: 580,
      actions: [PosPrimaryButton(label: 'Done', expand: false, height: 48, onPressed: () => Navigator.pop(context))],
      child: AsyncValueView<List<DrawerPin>>(
        value: ref.watch(drawerPinsProvider(venueId)),
        onRetry: () => ref.invalidate(drawerPinsProvider(venueId)),
        loading: const LoadingSkeleton.rows(),
        data: (pins) {
          final set = pins.where((p) => p.isSet && !p.isLocked).length;
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PosFormLabel('$set OF ${pins.length} READY TO OPEN A DRAWER'),
              Container(
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(color: ink.card, borderRadius: BorderRadius.circular(16), border: Border.all(color: brand.glassBorder)),
                child: Column(children: [
                  for (final (i, p) in pins.indexed) ...[
                    if (i > 0) Divider(height: 1, color: brand.glassBorder),
                    _pinRow(context, ref, p, mine: p.userId == me, today: today),
                  ],
                ]),
              ),
            ],
          );
        },
      ),
    );
  }

  /// A person who sells: their PIN's state as a light on their avatar (green
  /// set, red locked, none grey), and setting, changing or removing it.
  Widget _pinRow(BuildContext context, WidgetRef ref, DrawerPin p, {required bool mine, required DateTime today}) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    final name = mine ? '${p.name} (you)' : p.name;
    final (String status, Color color, Color light) = p.isLocked
        ? ('Locked until ${formatTime(p.lockedUntil!)}', brand.danger, brand.danger)
        : p.isSet
            ? ('PIN set ${salesDayName(BhutanTime.dateOnly(BhutanTime.toBhutan(p.setAt!)), today)}', brand.muted, brand.success)
            : ('No PIN yet', brand.muted, brand.fieldBorder);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      child: Row(children: [
        Stack(clipBehavior: Clip.none, children: [
          PersonAvatar(name: p.name, radius: 19),
          Positioned(
            right: -1,
            bottom: -1,
            child: Container(
              width: 13,
              height: 13,
              decoration: BoxDecoration(color: light, shape: BoxShape.circle, border: Border.all(color: ink.card, width: 2.5)),
            ),
          ),
        ]),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w700, color: ink.heading)),
            Text([if (p.roleName.isNotEmpty) p.roleName, status].join(' · '),
                maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: color)),
          ]),
        ),
        const SizedBox(width: 8),
        OutlinedButton(
          onPressed: () => setDrawerPin(context, ref, venueId: venueId, userId: p.userId, name: p.name, mine: mine),
          style: OutlinedButton.styleFrom(minimumSize: const Size(0, 40), padding: const EdgeInsets.symmetric(horizontal: 16)),
          child: Text(p.isSet ? 'Change' : 'Set PIN'),
        ),
        if (p.isSet)
          IconButton(
            tooltip: 'Remove PIN',
            icon: Icon(Icons.delete_outline_rounded, color: brand.muted),
            onPressed: () => _remove(context, ref, p),
          )
        else
          const SizedBox(width: 48),
      ]),
    );
  }
}

/// Counts the cash and closes [shift]; [sales] are its sales so far. Whether it closed.
Future<bool> closeShift(BuildContext context, WidgetRef ref, SalesShift shift, List<Sale> sales) async {
  final closed = await showAppDialog<bool>(context: context, builder: (_) => _CloseShiftDialog(shift: shift, sales: sales));
  return closed ?? false;
}

class _CloseShiftDialog extends ConsumerStatefulWidget {
  final SalesShift shift;
  final List<Sale> sales;

  const _CloseShiftDialog({required this.shift, required this.sales});

  @override
  ConsumerState<_CloseShiftDialog> createState() => _CloseShiftDialogState();
}

class _CloseShiftDialogState extends ConsumerState<_CloseShiftDialog> {
  final _form = GlobalKey<FormState>();
  final _counted = TextEditingController();
  final _note = TextEditingController();
  final _pin = TextEditingController();
  bool _saving = false;

  /// Why it didn't close (a wrong PIN and the tries left), under the PIN.
  String? _refused;

  int get _expected => expectedCash(widget.shift, widget.sales);

  @override
  void dispose() {
    _counted.dispose();
    _note.dispose();
    _pin.dispose();
    super.dispose();
  }

  Future<void> _close() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _refused = null;
    });
    final int d;
    try {
      d = await ref.read(salesRepositoryProvider).closeShift(widget.shift.id, int.parse(_counted.text.trim()), _pin.text,
          note: _note.text.trim().isEmpty ? null : _note.text.trim());
    } catch (e) {
      if (!mounted) return;
      _pin.clear();
      // A lock shows in place of the PIN.
      ref.invalidate(myDrawerPinProvider(widget.shift.venueId));
      setState(() {
        _saving = false;
        _refused = friendlyError(e);
      });
      return;
    }
    if (!mounted) return;
    refreshSales(ref, widget.shift.venueId);
    showFeedback(context, d == 0 ? 'Cash drawer closed: the cash matches' : 'Cash drawer closed: ${formatNu(d.abs())} ${d < 0 ? 'short' : 'over'}');
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    final summary = summarizeSales(widget.sales.where((s) => s.shiftId == widget.shift.id));
    final cashSales = summary.byMethod[PaymentMethod.cash] ?? 0;
    final counted = int.tryParse(_counted.text.trim());
    const figures = [FontFeature.tabularFigures()];
    Widget line(String label, String value, {bool quiet = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(children: [
            Expanded(child: Text(label, style: TextStyle(color: quiet ? brand.muted : ink.body))),
            const SizedBox(width: 12),
            Text(value,
                style: TextStyle(fontWeight: FontWeight.w700, color: quiet ? brand.muted : ink.heading, fontFeatures: figures)),
          ]),
        );
    return PosDialog(
      icon: Icons.lock_rounded,
      title: 'Close the cash drawer',
      subtitle: 'Count the cash in it and see whether it matches.',
      width: 480,
      busy: _saving,
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.pop(context, false), child: const Text('Cancel')),
        PosPrimaryButton(
          label: 'Close cash drawer',
          expand: false,
          height: 48,
          busy: _saving,
          onPressed: _PinStep.ready(ref, widget.shift.venueId) ? _close : null,
        ),
      ],
      child: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // The drawer's sum, as a till prints it at the close.
            Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
              decoration: BoxDecoration(color: ink.tint, borderRadius: BorderRadius.circular(14), border: Border.all(color: brand.glassBorder)),
              child: Column(children: [
                line('Opened ${formatMoment(widget.shift.openedAt)} with', formatNu(widget.shift.openingCash)),
                line('Cash sales', '+ ${formatNu(cashSales)}'),
                if (widget.shift.creditCash > 0) line('Credit paid in cash', '+ ${formatNu(widget.shift.creditCash)}'),
                line('Paid other ways (not in the drawer)', formatNu(summary.total - cashSales), quiet: true),
              ]),
            ),
            const SizedBox(height: 10),
            PosDisplay(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
              child: Row(children: [
                Expanded(child: PosEyebrow('SHOULD BE IN THE DRAWER', color: PosDisplay.soft(context))),
                const SizedBox(width: 12),
                Text(formatNu(_expected),
                    style: TextStyle(
                        fontFamily: displayFont,
                        fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: -0.25, color: PosDisplay.strong(context), fontFeatures: figures)),
              ]),
            ),
            const SizedBox(height: 20),
            const PosFormLabel('1  COUNT THE CASH'),
            MoneyField(
              controller: _counted,
              label: 'Cash you counted *',
              autofocus: true,
              large: true,
              onChanged: (_) => setState(() {}),
            ),
            AnimatedSize(
              duration: Motion.of(context, Motion.dropdown),
              curve: Motion.ease,
              alignment: Alignment.topCenter,
              child: counted == null
                  ? const SizedBox(width: double.infinity)
                  : Padding(padding: const EdgeInsets.only(top: 10), child: _CountResult(counted - _expected)),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _note,
              maxLength: 500,
              minLines: 1,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Note', hintText: 'Why the cash is short or over, a hand-over...'),
            ),
            const SizedBox(height: 10),
            const PosFormLabel('2  YOUR PIN'),
            _PinStep(venueId: widget.shift.venueId, controller: _pin, refused: _refused, onSubmitted: _saving ? null : _close),
          ],
        ),
      ),
    );
  }
}

/// What the cash counted came to against what should be there: matches
/// (green), short (red) or over (amber), as a banner with the amount.
class _CountResult extends StatelessWidget {
  final int difference;

  const _CountResult(this.difference);

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final (Color tone, IconData icon, String title, String note) = difference == 0
        ? (brand.success, Icons.check_circle_rounded, 'The cash matches', 'Just what should be in the drawer')
        : difference < 0
            ? (brand.danger, Icons.error_outline_rounded, '${formatNu(-difference)} short', 'Less than should be in the drawer')
            : (brand.warning, Icons.add_circle_outline_rounded, '${formatNu(difference)} over', 'More than should be in the drawer');
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 10, 14, 10),
      decoration: BoxDecoration(
        color: tone.withValues(alpha: brand.isLight ? 0.08 : 0.12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: tone.withValues(alpha: 0.3)),
      ),
      child: Row(children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(color: tone.withValues(alpha: brand.isLight ? 0.14 : 0.22), borderRadius: BorderRadius.circular(10)),
          child: Icon(icon, size: 20, color: brand.readable(tone)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: TextStyle(fontWeight: FontWeight.w800, color: brand.readable(tone), fontFeatures: const [FontFeature.tabularFigures()])),
            Text(note, style: TextStyle(fontSize: 12.5, color: brand.readable(tone).withValues(alpha: 0.85))),
          ]),
        ),
      ]),
    );
  }
}

/// A sale as its receipt: where, when, its lines, discount, payment and who
/// sold it; printing it on this
/// device's receipt printer and sending it on WhatsApp (to the customer's
/// phone when the sale has one); voiding it with [canVoid]; a sale on credit
/// still owed has Mark as paid. [cashGiven] (just rung up, in cash) adds the
/// cash and change.
/// Whether it was voided.
Future<bool> showSale(BuildContext context, WidgetRef ref, Sale sale,
    {required bool canVoid, String title = 'Sale', int? cashGiven}) async {
  final voided = await showAppDialog<bool>(
    context: context,
    builder: (_) => _SaleDialog(sale: sale, canVoid: canVoid, title: title, cashGiven: cashGiven),
  );
  return voided ?? false;
}

class _SaleDialog extends ConsumerWidget {
  final Sale sale;
  final bool canVoid;
  final String title;
  final int? cashGiven;

  const _SaleDialog({required this.sale, required this.canVoid, required this.title, this.cashGiven});

  Future<void> _void(BuildContext context, WidgetRef ref) async {
    final reason = await askText(context,
        title: 'Void this sale?', hint: 'Why: rang up by mistake, returned...', confirmLabel: 'Void sale', required: true);
    if (reason == null || !context.mounted) return;
    final ok = await runAction(context, () => ref.read(salesRepositoryProvider).voidSale(sale.id, reason), success: 'Sale voided');
    if (!ok || !context.mounted) return;
    refreshSales(ref, sale.venueId);
    Navigator.pop(context, true);
  }

  Future<void> _markPaid(BuildContext context, WidgetRef ref) async {
    final paid = await showSettleCreditDialog(context,
        paymentId: sale.paymentId!, amount: sale.creditAmount, who: sale.customerName, counter: true);
    if (!paid || !context.mounted) return;
    refreshSales(ref, sale.venueId);
    Navigator.pop(context, false);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    final access = ref.watch(venueAccessProvider(sale.venueId)).valueOrNull;
    final venue = access?.venue;
    final canMarkPaid = sale.isOwed &&
        sale.paymentId != null &&
        (access?.can(SalesPermission.counter) == true || access?.can(SalesPermission.manage) == true);
    final place = venue?.name ?? 'Health Pro';
    final contact = [
      if (venue?.address?.trim().isNotEmpty ?? false) venue!.address!.trim(),
      if (venue?.phone?.trim().isNotEmpty ?? false) formatPhone(venue!.phone!),
    ].join(' · ');
    final given = sale.method == PaymentMethod.cash && !sale.isSplit && !sale.isVoided ? cashGiven : null;
    const figures = [FontFeature.tabularFigures()];
    final recorded = title == 'Sale recorded';
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (recorded)
                _RecordedBanner(title: title, sale: sale, change: given != null && given > sale.total ? given - sale.total : null)
              else
                Row(children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      gradient: sale.isVoided ? null : posKeyFill(brand),
                      color: sale.isVoided ? ink.tint : null,
                      borderRadius: BorderRadius.circular(14),
                      border: sale.isVoided ? Border.all(color: brand.glassBorder) : null,
                    ),
                    child: Icon(Icons.receipt_long_rounded, size: 22, color: sale.isVoided ? brand.muted : Colors.white),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(title, style: TextStyle(fontFamily: displayFont, fontSize: 19, fontWeight: FontWeight.w800, letterSpacing: -0.1, color: ink.heading)),
                      Text('${formatNu(sale.total)} · ${sale.methodText}',
                          style: TextStyle(fontSize: 13, color: brand.muted, fontFeatures: figures, decoration: sale.isVoided ? TextDecoration.lineThrough : null)),
                    ]),
                  ),
                  if (sale.isVoided) StatusChip(label: 'Voided', color: brand.danger, icon: Icons.block_rounded),
                ]),
              const SizedBox(height: 16),
              ReceiptPaper(child: SaleReceipt(sale: sale, place: place, contact: contact, cashGiven: given)),
              if (!sale.isVoided) ...[
                const SizedBox(height: 10),
                _ReceiptShare(sale: sale, place: place, contact: contact, cashGiven: given),
              ],
              const SizedBox(height: 12),
              if (canMarkPaid && !recorded) ...[
                FilledButton.tonalIcon(
                  onPressed: () => _markPaid(context, ref),
                  icon: const Icon(Icons.price_check_rounded, size: 18),
                  label: Text('Mark as paid · ${formatNu(sale.total)}'),
                ),
                const SizedBox(height: 10),
              ],
              // Straight on to the next customer: the key is in reach, and Enter presses it.
              if (recorded)
                PosPrimaryButton(
                  autofocus: true,
                  onPressed: () => Navigator.pop(context, false),
                  height: 56,
                  icon: Icons.add_shopping_cart_rounded,
                  label: 'Next sale',
                )
              else
                Row(children: [
                  if (canVoid && !sale.isVoided)
                    TextButton(
                      onPressed: () => _void(context, ref),
                      style: TextButton.styleFrom(foregroundColor: brand.danger),
                      child: const Text('Void sale'),
                    ),
                  const Spacer(),
                  PosPrimaryButton(label: 'Done', expand: false, height: 48, onPressed: () => Navigator.pop(context, false)),
                ]),
            ],
          ),
        ),
      ),
    );
  }
}

/// A sale's receipt as a till prints it: Health Pro's logo, the place and
/// how to reach it, SALES RECEIPT (TAX INVOICE and the TPN when GST was charged) with its number, date, cashier and
/// customer, the items in
/// columns (Qty, Rate, Amount; the rate under the name when narrow), the
/// sums, the total between double rules, the payment (and [cashGiven]'s
/// change), the void if it was voided, and a thank-you.
class SaleReceipt extends StatelessWidget {
  final Sale sale;
  final String place;
  final String contact;
  final int? cashGiven;

  const SaleReceipt({super.key, required this.sale, required this.place, this.contact = '', this.cashGiven});

  @override
  Widget build(BuildContext context) {
    PrintLogo.load(); // The printed receipt's logo, ready for Print.
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    const figures = [FontFeature.tabularFigures()];
    final given = cashGiven;
    String amount(int nu) => formatNu(nu).replaceFirst('Nu. ', '');
    final body = TextStyle(fontSize: 13.5, color: ink.heading, fontFeatures: figures);
    final label = TextStyle(fontSize: 13.5, color: brand.muted);
    final head = TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1, color: brand.muted);
    Widget pair(String name, String value, {Color? color, bool strong = false}) => Padding(
          padding: EdgeInsets.symmetric(vertical: strong ? 4 : 2),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(name,
                style: strong ? TextStyle(fontSize: 15, fontWeight: FontWeight.w900, letterSpacing: 1.2, color: ink.heading) : label),
            const SizedBox(width: 12),
            Expanded(
              child: Text(value,
                  textAlign: TextAlign.right,
                  style: strong
                      ? TextStyle(fontFamily: displayFont, fontSize: 22, fontWeight: FontWeight.w900, color: ink.heading, fontFeatures: figures)
                      : body.copyWith(fontWeight: FontWeight.w600, color: color)),
            ),
          ]),
        );
    Widget doubleRule() => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(children: [
            Container(height: 1.2, color: ink.heading),
            const SizedBox(height: 2),
            Container(height: 1.2, color: ink.heading),
          ]),
        );
    return LayoutBuilder(builder: (context, size) {
      // Too narrow for a Rate column: the rate goes under the item's name.
      final wide = size.maxWidth >= 300;
      Widget cells(Widget item, String qty, String? rate, String total, TextStyle style) => Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: item),
              SizedBox(width: 40, child: Text(qty, textAlign: TextAlign.center, style: style)),
              if (wide) SizedBox(width: 64, child: Text(rate ?? '', textAlign: TextAlign.right, style: style)),
              SizedBox(width: 72, child: Text(total, textAlign: TextAlign.right, style: style)),
            ],
          );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Health Pro's logo heads every bill.
          const Center(child: HealthProLogo(height: 34)),
          const SizedBox(height: 10),
          Text(place, textAlign: TextAlign.center, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: ink.heading)),
          if (contact.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(contact, textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: brand.muted)),
            ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 5),
            decoration: BoxDecoration(border: Border.symmetric(horizontal: BorderSide(color: brand.fieldBorder))),
            child: Text(saleTitle(sale).toUpperCase(),
                textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900, letterSpacing: 2.4, color: ink.heading)),
          ),
          const SizedBox(height: 8),
          if (sale.withGst && sale.gstNumber != null) pair('TPN', sale.gstNumber!),
          pair('Receipt No.', sale.receiptNo == null ? '-' : '${sale.receiptNo}'),
          pair('Date', '${formatDate(BhutanTime.toBhutan(sale.createdAt))}, ${formatTime(sale.createdAt)}'),
          if (sale.sellerName != null) pair('Cashier', firstWord(sale.sellerName!)),
          if (sale.customerName != null) pair('Customer', sale.customerName!),
          if (sale.customerPhone != null) pair('Phone', localPhone(sale.customerPhone!)),
          const DashedLine(height: 18),
          cells(Text('ITEM', style: head), 'QTY', 'RATE', 'AMOUNT', head),
          const SizedBox(height: 4),
          for (final l in sale.lines)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: cells(
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(l.name, style: body.copyWith(fontWeight: FontWeight.w700)),
                  if (!wide || (sale.withGst && l.gstExempt))
                    Text(
                        [
                          if (!wide) '@ ${amount(l.unitPrice)}',
                          if (sale.withGst && l.gstExempt) 'No GST',
                        ].join(' · '),
                        style: TextStyle(fontSize: 12, color: brand.muted, fontFeatures: figures)),
                ]),
                '${l.quantity}',
                amount(l.unitPrice),
                amount(l.total),
                body.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
          const DashedLine(height: 18),
          for (final (name, value) in sale.sums)
            name == sale.discountLabel ? pair(name, '− ${formatNu(sale.discount)}', color: brand.success) : pair(name, value),
          doubleRule(),
          pair('TOTAL', formatNu(sale.total), strong: true),
          doubleRule(),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(children: [
              Expanded(child: Text(sale.isSplit ? 'Split payment' : sale.onCredit ? 'On credit' : 'Paid by', style: label)),
              const SizedBox(width: 8),
              MethodBadge(sale.method, owed: sale.isOwed, text: sale.methodText),
            ]),
          ),
          for (final (name, value) in sale.paidLines) pair(name, value),
          if (sale.reference != null) pair(sale.onCredit ? 'Note' : 'Reference', sale.reference!),
          if (sale.creditPaidLine != null) pair('Credit paid', sale.creditPaidLine!, color: brand.success),
          if (sale.isOwed) pair('To pay', sale.toPayLine, color: brand.danger),
          if (given != null && given >= sale.total) ...[
            pair('Cash received', formatNu(given)),
            pair('Change', formatNu(given - sale.total), color: brand.success),
          ],
          if (sale.isVoided) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: brand.danger.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(10)),
              child: Text(
                'Voided${sale.voidedAt == null ? '' : ' ${formatMoment(sale.voidedAt!)}'}: ${sale.voidReason ?? ''}',
                style: TextStyle(color: brand.danger, fontWeight: FontWeight.w600),
              ),
            ),
          ],
          const DashedLine(height: 18),
          Text('Thank you! Please come again.',
              textAlign: TextAlign.center, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: ink.heading)),
        ],
      );
    });
  }
}

/// A receipt's two buttons, side by side and the same size: Print (this
/// device's receipt printer, its settings in the square key between) and
/// WhatsApp: straight to the customer's phone when the sale has one,
/// otherwise to a number asked for then (or a chat chosen in WhatsApp).
class _ReceiptShare extends ConsumerWidget {
  final Sale sale;
  final String place;
  final String contact;
  final int? cashGiven;

  const _ReceiptShare({required this.sale, required this.place, required this.contact, this.cashGiven});

  Future<void> _send(BuildContext context) async {
    final phone = sale.customerPhone ?? await showAppDialog<String>(context: context, builder: (_) => const _WhatsAppNumberDialog());
    if (phone == null || !context.mounted) return;
    await openWhatsApp(context, phone, message: saleMessage(place, sale));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    final phone = sale.customerPhone;
    final who = phone == null ? null : (sale.customerName == null ? localPhone(phone) : firstWord(sale.customerName!));
    const height = 46.0;
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
    final side = BorderSide(color: brand.fieldBorder);
    final style = OutlinedButton.styleFrom(
      minimumSize: const Size.fromHeight(height),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      shape: shape,
      side: side,
      foregroundColor: ink.heading,
      textStyle: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
    );
    return Row(children: [
      if (PagePrinter.available) ...[
        Expanded(
          child: OutlinedButton.icon(
            style: style,
            onPressed: () => printReceipt(context, ref, salePrinted(place, sale, cashGiven: cashGiven, contact: contact.isEmpty ? null : contact)),
            icon: const Icon(Icons.print_outlined, size: 19),
            label: const Text('Print'),
          ),
        ),
        const SizedBox(width: 8),
        IconButton.outlined(
          tooltip: 'Receipt printer: ${ref.watch(receiptPrinterProvider).label}',
          style: IconButton.styleFrom(fixedSize: const Size.square(height), shape: shape, side: side, foregroundColor: brand.muted),
          icon: const Icon(Icons.settings_outlined, size: 19),
          onPressed: () => showReceiptPrinterSetup(context),
        ),
        const SizedBox(width: 8),
      ],
      Expanded(
        child: Tooltip(
          message: who == null ? 'Send the receipt on WhatsApp' : 'Send to $who on WhatsApp',
          child: OutlinedButton.icon(
            style: style,
            onPressed: () => _send(context),
            icon: const Icon(Icons.chat_outlined, size: 19),
            label: const Text('WhatsApp', maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ),
      ),
    ]);
  }
}

/// The number to send a receipt to on WhatsApp ('+97517123456'), or '' to
/// choose the chat in WhatsApp.
class _WhatsAppNumberDialog extends StatefulWidget {
  const _WhatsAppNumberDialog();

  @override
  State<_WhatsAppNumberDialog> createState() => _WhatsAppNumberDialogState();
}

class _WhatsAppNumberDialogState extends State<_WhatsAppNumberDialog> {
  final _phone = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  void _send() {
    final phone = Validators.normalizePhone(_phone.text.trim());
    if (phone == null) {
      setState(() => _error = 'Enter their phone number, e.g. 17123456.');
      return;
    }
    Navigator.pop(context, phone);
  }

  @override
  Widget build(BuildContext context) {
    return AppDialog(
      icon: Icons.chat_outlined,
      title: const Text('Send the receipt on WhatsApp'),
      content: SizedBox(
        width: 360,
        child: TextField(
          controller: _phone,
          autofocus: true,
          maxLength: 20,
          keyboardType: TextInputType.phone,
          textInputAction: TextInputAction.send,
          onChanged: (_) => setState(() => _error = null),
          onSubmitted: (_) => _send(),
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.phone_outlined, size: 20),
            labelText: "Customer's phone",
            hintText: '17123456',
            errorText: _error,
            counterText: '',
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, ''), child: const Text('Choose in WhatsApp')),
        FilledButton(onPressed: _send, child: const Text('Send')),
      ],
    );
  }
}

/// Just rung up: a tick, what was paid and how, and the change to give, big,
/// as a till shows it before the drawer shuts.
class _RecordedBanner extends StatelessWidget {
  final String title;
  final Sale sale;
  final int? change;

  const _RecordedBanner({required this.title, required this.sale, this.change});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    const figures = [FontFeature.tabularFigures()];
    return PopIn(
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 16, 18, 16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: posKeyFill(brand),
          boxShadow: [
            BoxShadow(color: brand.accent.withValues(alpha: brand.isLight ? 0.3 : 0.4), blurRadius: 22, spreadRadius: -10, offset: const Offset(0, 10)),
          ],
        ),
        child: Row(children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), shape: BoxShape.circle),
            child: const Icon(Icons.check_rounded, color: Colors.white, size: 30),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(color: Colors.white, fontFamily: displayFont, fontSize: 20, fontWeight: FontWeight.w800)),
              Text('${formatNu(sale.total)} · ${sale.methodText}',
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontFeatures: figures)),
            ]),
          ),
          if (change != null) ...[
            const SizedBox(width: 12),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              const Text('CHANGE TO GIVE', style: TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.2)),
              Text(formatNu(change!),
                  style: const TextStyle(color: Colors.white, fontFamily: displayFont, fontSize: 28, fontWeight: FontWeight.w900, fontFeatures: figures)),
            ]),
          ],
        ]),
      ),
    );
  }
}

/// A receipt's paper: white in the light, a lighter card in the dark, torn
/// off the till's roll top and bottom ([PosTornEdge]), on a soft shadow.
class ReceiptPaper extends StatelessWidget {
  final Widget child;

  const ReceiptPaper({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    return PhysicalShape(
      clipper: const PosTornEdge(),
      color: brand.pick(Colors.white, Colors.white.withValues(alpha: 0.05)),
      elevation: brand.isLight ? 2 : 0,
      shadowColor: LightColors.logoNavy.withValues(alpha: 0.3),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20 + PosTornEdge.depth, 20, 18 + PosTornEdge.depth),
        child: child,
      ),
    );
  }
}

/// A receipt's dashed rule.
class DashedLine extends StatelessWidget {
  final double height;

  const DashedLine({super.key, this.height = 22});

  @override
  Widget build(BuildContext context) {
    final color = context.brand.fieldBorder;
    return SizedBox(
      height: height,
      child: LayoutBuilder(builder: (context, c) {
        final dashes = (c.maxWidth / 8).floor();
        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [for (var i = 0; i < dashes; i++) Container(width: 4, height: 1.2, color: color)],
        );
      }),
    );
  }
}

/// Paying by QR: the organisation's bank-issued code, the amount to type in
/// the bank app, and the account written out; how to set it up when there's
/// none yet.
class PayQrPanel extends ConsumerWidget {
  final String venueId;
  final int amount;
  final double size;

  const PayQrPanel({super.key, required this.venueId, required this.amount, this.size = 180});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    return ref.watch(counterPayQrProvider(venueId)).when(
          loading: () => Shimmer(child: SkeletonBox(height: size + 60, radius: 16)),
          error: (_, __) => Text("The payment QR code couldn't be loaded.", textAlign: TextAlign.center, style: TextStyle(color: brand.muted)),
          data: (pay) {
            if (pay == null) {
              return Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: brand.warning.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(14)),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(Icons.qr_code_2_rounded, color: brand.readable(brand.warning)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      "No payment QR yet. The owner adds the bank's QR code and account in Membership settings, "
                      'then it shows here with the amount.',
                      style: TextStyle(color: ink.body, height: 1.35),
                    ),
                  ),
                ]),
              );
            }
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (pay.hasImage)
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), boxShadow: brand.cardShadow),
                    child: Image.network(
                      pay.qrImageUrl!,
                      width: size,
                      height: size,
                      fit: BoxFit.contain,
                      semanticLabel: 'Bank-issued payment QR code${pay.accountName.isEmpty ? '' : ' for ${pay.accountName}'}',
                      errorBuilder: (_, __, ___) => SizedBox(width: size, height: size, child: const Center(child: Icon(Icons.broken_image_outlined))),
                    ),
                  ),
                const SizedBox(height: 10),
                Text(formatNu(amount),
                    style: TextStyle(fontFamily: displayFont, fontSize: 28, fontWeight: FontWeight.w900, color: ink.heading, fontFeatures: const [FontFeature.tabularFigures()])),
                Text('Scan, then type this amount in the bank app', textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, color: brand.muted)),
                if (pay.hasAccount) ...[
                  const SizedBox(height: 10),
                  Text(pay.accountName, textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w800, color: ink.heading)),
                  if (pay.bankName.isNotEmpty) Text(pay.bankName, textAlign: TextAlign.center, style: TextStyle(color: brand.muted)),
                  SelectableText(
                    pay.spacedNumber,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontWeight: FontWeight.w800, fontSize: 16, letterSpacing: 1, color: ink.heading, fontFeatures: const [FontFeature.tabularFigures()]),
                  ),
                ],
              ],
            );
          },
        );
  }
}

/// What the customer sees when the screen is turned to them while selling:
/// their bill, the total, and the organisation's QR code to pay it.
Future<void> showCustomerBill(
  BuildContext context, {
  required String venueId,
  required String place,
  required Cart cart,
  String? customer,
}) =>
    showAppDialog<void>(
      context: context,
      builder: (_) => _CustomerBill(venueId: venueId, place: place, cart: cart, customer: customer),
    );

class _CustomerBill extends StatelessWidget {
  final String venueId;
  final String place;
  final Cart cart;
  final String? customer;

  const _CustomerBill({required this.venueId, required this.place, required this.cart, this.customer});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    const figures = [FontFeature.tabularFigures()];
    Widget money(String label, String value, {bool strong = false, Color? color}) => Padding(
          padding: EdgeInsets.symmetric(vertical: strong ? 6 : 3),
          child: Row(children: [
            Expanded(
                child: Text(label,
                    style: TextStyle(color: strong ? ink.heading : brand.muted, fontWeight: strong ? FontWeight.w800 : null, letterSpacing: strong ? 1.2 : null))),
            Text(value,
                style: TextStyle(
                    fontSize: strong ? 24 : 14, fontWeight: strong ? FontWeight.w900 : FontWeight.w600, color: color ?? ink.heading, fontFeatures: figures)),
          ]),
        );
    final bill = ReceiptPaper(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Center(child: HealthProLogo(height: 30)),
          const SizedBox(height: 8),
          Text(place, textAlign: TextAlign.center, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: ink.heading)),
          Text(customer == null || customer!.trim().isEmpty ? 'Your bill' : 'Bill for ${customer!.trim()}',
              textAlign: TextAlign.center, style: TextStyle(color: brand.muted)),
          const DashedLine(),
          for (final l in cart.lines)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(l.name, style: TextStyle(fontWeight: FontWeight.w700, color: ink.heading)),
                    Text('${l.quantity} × ${formatNu(l.price)}${cart.withGst && l.gstExempt ? ' · no GST' : ''}',
                        style: TextStyle(fontSize: 12.5, color: brand.muted, fontFeatures: figures)),
                  ]),
                ),
                Text(formatNu(l.total), style: TextStyle(fontWeight: FontWeight.w700, color: ink.heading, fontFeatures: figures)),
              ]),
            ),
          const DashedLine(),
          if (cart.discount > 0 || cart.withGst) ...[
            money('Subtotal', formatNu(cart.subtotal)),
            if (cart.discount > 0) money(cart.discountLabel, '− ${formatNu(cart.discount)}', color: brand.success),
            if (cart.withGst) money('GST ${cart.gstRate}%', formatNu(cart.gst)),
          ],
          money('TO PAY', formatNu(cart.total), strong: true),
        ],
      ),
    );
    final qr = Column(mainAxisSize: MainAxisSize.min, children: [
      Text('Scan to pay', style: TextStyle(fontFamily: displayFont, fontSize: 18, fontWeight: FontWeight.w800, color: ink.heading)),
      const SizedBox(height: 12),
      PayQrPanel(venueId: venueId, amount: cart.total, size: 200),
    ]);
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 780),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: LayoutBuilder(builder: (context, c) {
            final wide = c.maxWidth >= 620;
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (wide)
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(child: bill),
                    const SizedBox(width: 24),
                    SizedBox(width: 280, child: qr),
                  ])
                else ...[
                  qr,
                  const SizedBox(height: 18),
                  bill,
                ],
                const SizedBox(height: 16),
                Align(
                  alignment: Alignment.centerRight,
                  child: PosPrimaryButton(label: 'Back to the sale', expand: false, height: 48, onPressed: () => Navigator.pop(context)),
                ),
              ],
            );
          }),
        ),
      ),
    );
  }
}

/// How a payment method shows at the counter.
IconData methodIcon(PaymentMethod m) => switch (m) {
      PaymentMethod.cash => Icons.payments_rounded,
      PaymentMethod.bank => Icons.account_balance_rounded,
      PaymentMethod.other => Icons.more_horiz_rounded,
      PaymentMethod.credit => Icons.schedule_rounded,
    };


/// A green light with its glow: a cash drawer open now. Still, so a page
/// with one settles.
class LiveDot extends StatelessWidget {
  final double size;

  const LiveDot({super.key, this.size = 10});

  @override
  Widget build(BuildContext context) {
    final tone = context.brand.success;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: tone,
        shape: BoxShape.circle,
        boxShadow: [BoxShadow(color: tone.withValues(alpha: 0.28), spreadRadius: size * 0.35)],
      ),
    );
  }
}

/// A figure on a plain card: a small icon and the label, the value big
/// (counting up to [count] when given, written by [format]), and a note.
/// With [onTap] it lifts on hover and opens what's behind it.
class PosStat extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final num? count;
  final String Function(num value)? format;
  final String note;
  final Widget? trailing;
  final VoidCallback? onTap;

  const PosStat({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    required this.note,
    this.count,
    this.format,
    this.trailing,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    final style = TextStyle(
        fontFamily: displayFont,
        fontSize: 27, height: 1.15, fontWeight: FontWeight.w800, letterSpacing: -0.25, color: ink.heading, fontFeatures: const [FontFeature.tabularFigures()]);
    final radius = BorderRadius.circular(16);
    final decoration = BoxDecoration(
      color: ink.card,
      borderRadius: radius,
      border: Border.all(color: brand.glassBorder),
      boxShadow: brand.isLight ? brand.cardShadow : null,
    );
    final body = Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(color: ink.tint, borderRadius: BorderRadius.circular(9), border: Border.all(color: brand.glassBorder)),
            child: Icon(icon, size: 16, color: brand.muted),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: brand.muted)),
          ),
          if (trailing != null) trailing!,
        ]),
        const SizedBox(height: 12),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: count == null
              ? Text(value, maxLines: 1, style: style)
              : AnimatedCount(value: count!, format: format ?? AnimatedCount.whole, style: style),
        ),
        const SizedBox(height: 2),
        Text(note, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: brand.muted)),
      ]),
    );
    if (onTap == null) return DecoratedBox(decoration: decoration, child: body);
    // Painted on the ink, so the press shows on the card.
    return HoverLift(
      radius: 16,
      child: Material(
        type: MaterialType.transparency,
        child: Ink(decoration: decoration, child: InkWell(onTap: onTap, borderRadius: radius, child: body)),
      ),
    );
  }
}

/// A back-office panel: a card like the counter's ticket, its rows clipped to
/// its corners.
class PosPanel extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;

  const PosPanel({super.key, required this.child, this.padding = const EdgeInsets.fromLTRB(12, 12, 12, 8)});

  @override
  Widget build(BuildContext context) {
    final ink = ConsoleInk.of(context);
    return Container(
      clipBehavior: Clip.antiAlias,
      padding: padding,
      decoration: BoxDecoration(
        color: ink.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: context.brand.glassBorder),
        boxShadow: ink.shadow,
      ),
      child: child,
    );
  }
}

/// A group's heading in a back-office list: its name and how many, and
/// [trailing] figures at the right.
class PosGroupHeader extends StatelessWidget {
  final String title;
  final int? count;
  final String? trailing;

  const PosGroupHeader({super.key, required this.title, this.count, this.trailing});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 6, 4, 10),
      child: Row(children: [
        Flexible(
          child: Text(title,
              maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800, letterSpacing: -0.1, color: ink.heading)),
        ),
        if (count != null) ...[
          const SizedBox(width: 8),
          Container(
            constraints: const BoxConstraints(minWidth: 24),
            height: 22,
            padding: const EdgeInsets.symmetric(horizontal: 7),
            alignment: Alignment.center,
            decoration: BoxDecoration(color: ink.tint, borderRadius: BorderRadius.circular(11), border: Border.all(color: brand.glassBorder)),
            child: Text('$count',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: brand.muted, fontFeatures: const [FontFeature.tabularFigures()])),
          ),
        ],
        const Spacer(),
        if (trailing != null)
          Text(trailing!,
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: brand.muted, fontFeatures: const [FontFeature.tabularFigures()])),
      ]),
    );
  }
}

/// A column name over a back-office table.
class PosColumnName extends StatelessWidget {
  final String text;
  final TextAlign align;

  const PosColumnName(this.text, {super.key, this.align = TextAlign.left});

  @override
  Widget build(BuildContext context) => Text(text.toUpperCase(),
      textAlign: align,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: 1, color: context.brand.muted));
}

/// 'Today', 'Yesterday' or 'Mon, 7 Dec': a day's name in a sales list.
String salesDayName(DateTime day, DateTime today) {
  final days = BhutanTime.daysBetween(day, today);
  if (days == 0) return 'Today';
  if (days == 1) return 'Yesterday';
  const names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  return '${names[day.weekday - 1]}, ${formatShortDate(day)}';
}

/// A receipt's number as a till prints it: #70.
class ReceiptNo extends StatelessWidget {
  final int? number;

  const ReceiptNo(this.number, {super.key});

  @override
  Widget build(BuildContext context) {
    final ink = ConsoleInk.of(context);
    return Container(
      constraints: const BoxConstraints(minWidth: 52),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: ink.tint,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: context.brand.glassBorder),
      ),
      child: Text(number == null ? '–' : '#$number',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: ink.heading, fontFeatures: const [FontFeature.tabularFigures()])),
    );
  }
}

/// The widths of a sales table's columns, shared by [SaleRow] and [SaleTableHeader].
abstract final class _SaleColumns {
  static const receipt = 84.0;
  static const time = 96.0;
  static const moment = 136.0;
  static const seller = 110.0;
  static const method = 160.0;
  static const total = 104.0;
  static const chevron = 28.0;
}

/// A row of a sales list, as a POS lists its receipts: the receipt number,
/// when, what (and for whom), who sold it, how it was paid and the total.
/// Wide enough ([wideFrom]), it lines up under a [SaleTableHeader]; voided,
/// it is struck through.
class SaleRow extends StatelessWidget {
  static const wideFrom = 720.0;

  final Sale sale;
  final VoidCallback onTap;
  final bool showDate;

  const SaleRow({super.key, required this.sale, required this.onTap, this.showDate = false});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    final at = BhutanTime.toBhutan(sale.createdAt);
    final voided = sale.isVoided;
    const figures = [FontFeature.tabularFigures()];
    final struck = voided ? TextDecoration.lineThrough : null;
    final when = showDate ? '${formatShortDate(at)}, ${formatTime(sale.createdAt)}' : formatTime(sale.createdAt);
    final seller = sale.sellerName == null ? null : firstWord(sale.sellerName!);
    final what = Text(sale.summary,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontWeight: FontWeight.w700, color: voided ? brand.muted : ink.heading, decoration: struck));
    final total = Text(formatNu(sale.total),
        textAlign: TextAlign.right,
        maxLines: 1,
        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: voided ? brand.muted : ink.heading, decoration: struck, fontFeatures: figures));
    final how = voided ? StatusChip(label: 'Voided', color: brand.danger) : MethodBadge(sale.method, owed: sale.isOwed, text: sale.methodText);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: LayoutBuilder(builder: (context, c) {
        if (c.maxWidth >= wideFrom) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
            child: Row(children: [
              SizedBox(width: _SaleColumns.receipt, child: Align(alignment: Alignment.centerLeft, child: ReceiptNo(sale.receiptNo))),
              SizedBox(
                width: showDate ? _SaleColumns.moment : _SaleColumns.time,
                child: Text(when, maxLines: 1, style: TextStyle(color: brand.muted, fontFeatures: figures)),
              ),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  what,
                  if (sale.customerName != null)
                    Text(sale.customerName!, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: brand.muted)),
                ]),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: _SaleColumns.seller,
                child: Text(seller ?? '–', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: ink.body)),
              ),
              SizedBox(width: _SaleColumns.method, child: Align(alignment: Alignment.centerLeft, child: how)),
              SizedBox(width: _SaleColumns.total, child: total),
              SizedBox(width: _SaleColumns.chevron, child: Icon(Icons.chevron_right_rounded, size: 20, color: brand.muted)),
            ]),
          );
        }
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          child: Row(children: [
            ReceiptNo(sale.receiptNo),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                what,
                Text(
                  [when, if (sale.customerName != null) sale.customerName!, if (seller != null) 'by $seller'].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12.5, color: brand.muted),
                ),
              ]),
            ),
            const SizedBox(width: 10),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [total, const SizedBox(height: 4), how]),
          ]),
        );
      }),
    );
  }
}

/// The column names over [SaleRow]s laid out as a table; nothing when too
/// narrow for one.
class SaleTableHeader extends StatelessWidget {
  final bool showDate;

  const SaleTableHeader({super.key, this.showDate = false});

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        if (c.maxWidth < SaleRow.wideFrom) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
          child: Row(children: [
            const SizedBox(width: _SaleColumns.receipt, child: PosColumnName('Receipt')),
            SizedBox(width: showDate ? _SaleColumns.moment : _SaleColumns.time, child: PosColumnName(showDate ? 'When' : 'Time')),
            const Expanded(child: PosColumnName('Items')),
            const SizedBox(width: 12),
            const SizedBox(width: _SaleColumns.seller, child: PosColumnName('Sold by')),
            const SizedBox(width: _SaleColumns.method, child: PosColumnName('Paid with')),
            const SizedBox(width: _SaleColumns.total, child: PosColumnName('Total', align: TextAlign.right)),
            const SizedBox(width: _SaleColumns.chevron),
          ]),
        );
      });
}
