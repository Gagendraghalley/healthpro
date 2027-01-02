import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/brand.dart';
import '../utils/formatters.dart';
import '../utils/money_input.dart';
import '../widgets/form_fields.dart';
import 'credit_terms.dart';

/// How much of the [owed] Nu. is paid now: all of it (as it starts) or less,
/// typed or by All and Half; then what is still to pay and by when, [dueOn]
/// unless another day is chosen. Inside a [Form]. [onChanged] gets the amount
/// (0 while it isn't one), and the new day when the rest is given one.
class PartAmountField extends StatefulWidget {
  final int owed;
  final DateTime? dueOn;
  final bool enabled;
  final void Function(int amount, DateTime? newDue) onChanged;

  const PartAmountField({super.key, required this.owed, required this.onChanged, this.dueOn, this.enabled = true});

  @override
  State<PartAmountField> createState() => _PartAmountFieldState();
}

class _PartAmountFieldState extends State<PartAmountField> {
  late final _amount = MoneyController(text: '${widget.owed}');

  late DateTime? _dueOn = widget.dueOn;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  int get _value => _amount.amount ?? 0;

  void _changed() {
    setState(() {});
    final some = _value > 0 && _value < widget.owed;
    widget.onChanged(_value, some && _dueOn != widget.dueOn ? _dueOn : null);
  }

  void _set(int amount) {
    _amount.text = '$amount';
    _changed();
  }

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final rest = widget.owed - _value;
    final half = (widget.owed / 2).ceil();
    Widget quick(String label, int amount) => ChoiceChip(
          label: Text(label),
          selected: _value == amount,
          onSelected: widget.enabled ? (_) => _set(amount) : null,
        );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextFormField(
          key: const ValueKey('part-amount'),
          controller: _amount,
          enabled: widget.enabled,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(8)],
          decoration: const InputDecoration(labelText: 'Amount paid now *', prefixText: 'Nu. '),
          validator: (_) => _value < 1
              ? 'Enter how much is paid now'
              : rest < 0
                  ? 'Only ${formatNu(widget.owed)} is owed'
                  : null,
          onChanged: (_) => _changed(),
        ),
        if (widget.owed > 1) ...[
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            quick('All · ${formatNu(widget.owed)}', widget.owed),
            quick('Half · ${formatNu(half)}', half),
          ]),
        ],
        const SizedBox(height: 10),
        if (_value > 0 && rest > 0) ...[
          Text(
            '${formatNu(rest)} still to pay.',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: brand.readable(brand.warning)),
          ),
          const SizedBox(height: 14),
          CreditDueField(
            value: _dueOn,
            label: 'Rest to be paid by *',
            onChanged: (d) {
              _dueOn = d;
              _changed();
            },
          ),
        ] else
          const FormHint('Paying only some? Change the amount: the rest stays owed.'),
      ],
    );
  }
}
