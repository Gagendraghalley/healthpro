import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../theme/brand.dart';
import '../utils/formatters.dart';
import '../widgets/app_dialog.dart';
import '../widgets/feedback.dart';
import '../widgets/form_fields.dart';
import '../widgets/shortcuts.dart';
import 'part_amount_field.dart';
import 'payment.dart';
import 'payment_repository.dart';

/// Marks a payment on credit ([paymentId], [amount] still owed by [who],
/// [dueOn]) paid: all of it or some (the rest stays owed), how it was paid
/// and its reference.
/// [counter]: a counter sale, whose cash goes into the person's open cash
/// drawer. [payable]: an expense ([paymentId]) the organisation owes [who].
/// True when it was recorded.
Future<bool> showSettleCreditDialog(
  BuildContext context, {
  required String paymentId,
  required int amount,
  String? who,
  DateTime? dueOn,
  bool counter = false,
  bool payable = false,
}) async =>
    await showAppDialog<bool>(
      context: context,
      builder: (_) => _SettleCreditDialog(paymentId: paymentId, amount: amount, who: who, dueOn: dueOn, counter: counter, payable: payable),
    ) ??
    false;

class _SettleCreditDialog extends ConsumerStatefulWidget {
  final String paymentId;
  final int amount;
  final String? who;
  final DateTime? dueOn;
  final bool counter;
  final bool payable;

  const _SettleCreditDialog(
      {required this.paymentId, required this.amount, required this.who, required this.dueOn, required this.counter, required this.payable});

  @override
  ConsumerState<_SettleCreditDialog> createState() => _SettleCreditDialogState();
}

class _SettleCreditDialogState extends ConsumerState<_SettleCreditDialog> {
  final _form = GlobalKey<FormState>();
  final _reference = TextEditingController();
  PaymentMethod _method = PaymentMethod.cash;
  late int _amount = widget.amount;
  DateTime? _newDue;
  bool _saving = false;

  bool get _some => _amount > 0 && _amount < widget.amount;

  @override
  void dispose() {
    _reference.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    final ok = await runAction(
      context,
      () => widget.payable
          ? ref.read(paymentRepositoryProvider).settleExpense(widget.paymentId, _method, reference: _reference.text, amount: _amount, dueOn: _newDue)
          : ref.read(paymentRepositoryProvider).settleCredit(widget.paymentId, _method, reference: _reference.text, amount: _amount, dueOn: _newDue),
      success: _some ? '${formatNu(_amount)} recorded, ${formatNu(widget.amount - _amount)} still to pay' : 'Marked paid',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return AppDialog(
      icon: Icons.price_check_rounded,
      title: const Text('Mark as paid'),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _form,
          // On a phone the day for the rest makes it taller than the screen.
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  widget.payable
                      ? 'You owe ${widget.who ?? 'them'} ${formatNu(widget.amount)}.'
                      : widget.who == null
                      ? '${formatNu(widget.amount)} is owed.'
                      : '${widget.who} owes ${formatNu(widget.amount)}.',
                  style: TextStyle(color: context.brand.body),
                ),
                const SizedBox(height: 16),
                PartAmountField(
                  owed: widget.amount,
                  dueOn: widget.dueOn,
                  enabled: !_saving,
                  onChanged: (v, due) => setState(() {
                    _amount = v;
                    _newDue = due;
                  }),
                ),
                const SizedBox(height: 16),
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
                if (widget.counter && _method == PaymentMethod.cash) ...[
                  const SizedBox(height: 10),
                  const FormHint('The cash goes into your open cash drawer.'),
                ],
                const SizedBox(height: 14),
                TextFormField(
                  controller: _reference,
                  maxLength: 100,
                  decoration: InputDecoration(
                    labelText: _method == PaymentMethod.bank ? 'Journal number (optional)' : 'Reference (optional)',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.of(context).pop(false), child: const ShortcutLabel('Cancel', WindowKeys.close)),
        SubmitButton(_some ? 'Record ${formatNu(_amount)}' : 'Mark as paid', onPressed: _saving ? null : _save),
      ],
    );
  }
}
