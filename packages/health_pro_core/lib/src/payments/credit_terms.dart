import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/brand.dart';
import '../utils/bhutan_time.dart';
import '../utils/formatters.dart';
import '../utils/money_input.dart';
import 'payment.dart';

/// One part of a split payment: [amount] by [method].
class PaidPart {
  final PaymentMethod method;
  final int amount;
  final String? reference;

  const PaidPart(this.method, this.amount, {this.reference});

  /// 'Nu. 1,400 by Cash (Ref. 123)'.
  String get line => '${formatNu(amount)} by ${method.label}${reference == null ? '' : ' (Ref. $reference)'}';

  Map<String, dynamic> toJson() => {'method': method.value, 'amount': amount, 'reference': reference?.trim() ?? ''};

  factory PaidPart.fromJson(Map<String, dynamic> json) => PaidPart(
        PaymentMethod.from(json['method'] as String),
        (json['amount'] as num).toInt(),
        reference: json['reference'] as String?,
      );
}

/// How a split or a credit is paid (the database's payment_terms): each part
/// [paid] now, by its method, and whatever is left on credit by [dueOn].
/// Nothing left, nothing on credit; nothing paid now, all of it is.
class CreditTerms {
  final DateTime? dueOn;
  final List<PaidPart> paid;

  const CreditTerms({this.dueOn, this.paid = const []});

  int get paidNow => paid.fold(0, (n, p) => n + p.amount);

  /// What is left of [total] on credit.
  int restOf(int total) => total - paidNow;

  /// What is still wrong with it for a split of [total]; null when it is ready.
  String? problemWith(int total) {
    if (paid.isEmpty) return 'Enter how much is paid by each method';
    final rest = restOf(total);
    if (rest < 0) return 'That is ${formatNu(-rest)} more than the total of ${formatNu(total)}';
    return rest > 0 && dueOn == null ? 'Choose the date the rest is to be paid by' : null;
  }

  /// The payment's method as the lists show it: credit when some of [total]
  /// is left, or else the largest part's.
  PaymentMethod methodOf(int total) => restOf(total) > 0 || paid.isEmpty
      ? PaymentMethod.credit
      : paid.reduce((a, b) => b.amount > a.amount ? b : a).method;

  /// What the database is told: 'split' with parts, or [method] itself.
  static String? wireMethod(PaymentMethod? method, CreditTerms? terms) =>
      terms != null && terms.paid.isNotEmpty ? 'split' : method?.value;

  Map<String, dynamic> toJson() => {
        if (dueOn != null)
          'due_on': '${dueOn!.year.toString().padLeft(4, '0')}-${dueOn!.month.toString().padLeft(2, '0')}-${dueOn!.day.toString().padLeft(2, '0')}',
        if (paid.isNotEmpty) 'paid': [for (final p in paid) p.toJson()],
      };
}

/// A split payment of [total]: how much by each method (Nu. 100 by bank
/// transfer, 1,400 in cash), and when some is left, the day it is to be paid
/// by. 'The rest' fills in what is left. Inside a [Form] it checks itself;
/// without one, ask [CreditTerms.problemWith].
class SplitPaymentFields extends StatefulWidget {
  final int total;
  final ValueChanged<CreditTerms> onChanged;

  /// The bank's QR for the part by bank transfer, when there is one to show.
  final Widget Function(int amount)? bankQr;

  /// What it says of what is left; 'Nu. 500 goes on credit.' without it.
  final String Function(int rest)? restText;

  const SplitPaymentFields({super.key, required this.total, required this.onChanged, this.bankQr, this.restText});

  @override
  State<SplitPaymentFields> createState() => _SplitPaymentFieldsState();
}

class _SplitPaymentFieldsState extends State<SplitPaymentFields> {
  final _amounts = {for (final m in PaymentMethod.received) m: MoneyController()};
  final _references = {for (final m in PaymentMethod.received) m: TextEditingController()};
  DateTime? _dueOn;

  @override
  void dispose() {
    for (final c in [..._amounts.values, ..._references.values]) {
      c.dispose();
    }
    super.dispose();
  }

  int _of(PaymentMethod m) => _amounts[m]!.amount ?? 0;

  CreditTerms get _terms {
    String? reference(PaymentMethod m) => _references[m]!.text.trim().isEmpty ? null : _references[m]!.text.trim();
    final paid = [for (final m in PaymentMethod.received) if (_of(m) > 0) PaidPart(m, _of(m), reference: reference(m))];
    return CreditTerms(paid: paid, dueOn: _dueOn);
  }

  void _changed() {
    setState(() {});
    widget.onChanged(_terms);
  }

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final terms = _terms;
    final rest = terms.restOf(widget.total);
    final (text, tone) = terms.paid.isEmpty
        ? ('Enter how much is paid by each. What is left goes on credit.', brand.muted)
        : rest < 0
            ? (terms.problemWith(widget.total)!, brand.danger)
            : rest == 0
                ? ('All ${formatNu(widget.total)} is paid. Nothing goes on credit.', brand.success)
                : (widget.restText?.call(rest) ?? '${formatNu(rest)} goes on credit.', brand.warning);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final m in PaymentMethod.received) ...[
          TextFormField(
            key: ValueKey('part-${m.value}'),
            controller: _amounts[m],
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(8)],
            decoration: InputDecoration(
              labelText: m.label,
              prefixText: 'Nu. ',
              suffixIcon: _of(m) == 0 && rest > 0
                  ? TextButton(
                      key: ValueKey('rest-${m.value}'),
                      onPressed: () {
                        _amounts[m]!.text = '$rest';
                        _changed();
                      },
                      child: const Text('The rest'),
                    )
                  : null,
            ),
            onChanged: (_) => _changed(),
          ),
          const SizedBox(height: 10),
          if (m != PaymentMethod.cash && _of(m) > 0) ...[
            if (m == PaymentMethod.bank && widget.bankQr != null) ...[widget.bankQr!(_of(m)), const SizedBox(height: 10)],
            TextFormField(
              key: ValueKey('ref-${m.value}'),
              controller: _references[m],
              maxLength: 100,
              decoration: InputDecoration(
                labelText: m == PaymentMethod.bank ? 'Journal number (optional)' : 'Reference (optional)',
                counterText: '',
              ),
              onChanged: (_) => _changed(),
            ),
            const SizedBox(height: 10),
          ],
        ],
        FormField<void>(
          validator: (_) => _terms.paid.isEmpty || _terms.restOf(widget.total) < 0 ? _terms.problemWith(widget.total) : null,
          builder: (state) => Text(
            text,
            style: TextStyle(
                fontSize: 13, fontWeight: FontWeight.w600, color: state.hasError && terms.problemWith(widget.total) != null && terms.paid.isEmpty
                    ? brand.danger
                    : tone == brand.muted ? tone : brand.readable(tone)),
          ),
        ),
        if (terms.paid.isNotEmpty && rest > 0) ...[
          const SizedBox(height: 14),
          CreditDueField(
            value: _dueOn,
            label: 'Rest to be paid by *',
            onChanged: (d) {
              _dueOn = d;
              _changed();
            },
          ),
        ],
      ],
    );
  }
}

/// How money going out ([total]) is paid: one of the methods, all on credit
/// by a day, or a split. Inside a [Form]. With credit, whoever is owed must
/// be named: that is the form's to ask ([onChanged]'s method is credit).
class PaidWithFields extends StatefulWidget {
  final int total;
  final void Function(PaymentMethod method, CreditTerms? terms) onChanged;
  final PaymentMethod method;
  final DateTime? dueOn;

  /// Off for something already recorded: its parts are on their own.
  final bool canSplit;

  const PaidWithFields({
    super.key,
    required this.total,
    required this.onChanged,
    this.method = PaymentMethod.cash,
    this.dueOn,
    this.canSplit = true,
  });

  @override
  State<PaidWithFields> createState() => _PaidWithFieldsState();
}

class _PaidWithFieldsState extends State<PaidWithFields> {
  late PaymentMethod _method = widget.method;
  late DateTime? _dueOn = widget.dueOn;
  bool _split = false;
  CreditTerms _terms = const CreditTerms();

  void _changed() {
    setState(() {});
    widget.onChanged(_split ? _terms.methodOf(widget.total) : _method,
        _split ? _terms : _method == PaymentMethod.credit ? CreditTerms(dueOn: _dueOn) : null);
  }

  @override
  Widget build(BuildContext context) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final m in PaymentMethod.values)
              ChoiceChip(
                label: Text(m.label),
                selected: !_split && _method == m,
                onSelected: (_) {
                  _split = false;
                  _terms = const CreditTerms();
                  _method = m;
                  _changed();
                },
              ),
            if (widget.canSplit)
              ChoiceChip(
                label: const Text('Split payment'),
                selected: _split,
                onSelected: (_) {
                  _split = true;
                  _changed();
                },
              ),
          ]),
          if (_split) ...[
            const SizedBox(height: 14),
            SplitPaymentFields(
              total: widget.total,
              restText: (rest) => '${formatNu(rest)} is still to pay. It shows in Payables until it is marked paid.',
              onChanged: (terms) {
                _terms = terms;
                _changed();
              },
            ),
          ] else if (_method == PaymentMethod.credit) ...[
            const SizedBox(height: 14),
            CreditDueField(
              value: _dueOn,
              onChanged: (d) {
                _dueOn = d;
                _changed();
              },
            ),
          ],
        ],
      );
}

/// The day a credit is to be paid by: a week, two weeks or a month from
/// today in one tap, or any day from the calendar. Needed inside a [Form].
class CreditDueField extends FormField<DateTime> {
  CreditDueField({super.key, required DateTime? value, required ValueChanged<DateTime> onChanged, String label = 'To be paid by *'})
      : super(
          initialValue: value,
          validator: (v) => v == null ? 'Choose the date it is to be paid by' : null,
          builder: (state) {
            final context = state.context;
            final today = BhutanTime.today();
            void choose(DateTime day) {
              state.didChange(day);
              onChanged(day);
            }

            Future<void> pick() async {
              final picked = await showDatePicker(
                context: context,
                // An overdue one starts from today: the calendar has no days before it.
                initialDate: state.value == null
                    ? DateTime(today.year, today.month, today.day + 7)
                    : state.value!.isBefore(today) ? today : state.value!,
                firstDate: today,
                lastDate: DateTime(today.year, today.month, today.day + 730),
              );
              if (picked != null) choose(BhutanTime.dateOnly(picked));
            }

            final nextMonthEnd = DateTime(today.year, today.month + 2, 0).day;
            final quick = [
              ('In a week', DateTime(today.year, today.month, today.day + 7)),
              ('In 2 weeks', DateTime(today.year, today.month, today.day + 14)),
              ('In a month', DateTime(today.year, today.month + 1, today.day > nextMonthEnd ? nextMonthEnd : today.day)),
            ];
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                InkWell(
                  onTap: pick,
                  borderRadius: BorderRadius.circular(12),
                  child: InputDecorator(
                    decoration: InputDecoration(
                      labelText: label,
                      errorText: state.errorText,
                      suffixIcon: const Icon(Icons.calendar_month_outlined),
                    ),
                    child: Text(state.value == null ? 'Choose the date' : formatDate(state.value!),
                        style: state.value == null ? TextStyle(color: context.brand.muted) : null),
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final (name, day) in quick)
                    ChoiceChip(label: Text(name), selected: state.value == day, onSelected: (_) => choose(day)),
                ]),
              ],
            );
          },
        );
}
