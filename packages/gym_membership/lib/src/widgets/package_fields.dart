import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:health_pro_core/health_pro_core.dart';

import '../data/gym_models.dart';
import '../data/gym_repository.dart';
import '../data/money.dart';
import '../data/registered_member.dart';
import 'payment_qr.dart';

/// Selling a package at the desk: which of the gym's packages, for how many
/// months, when it ends (worked out), what they paid and how. Inside a
/// [Form]: its fields check themselves when the form is validated.
class PackageFields extends ConsumerStatefulWidget {
  final String venueId;

  /// The day the package starts: the date of joining, or the day after the
  /// current package ends.
  final DateTime start;

  /// The sale, or null while no package is chosen.
  final ValueChanged<PackageSale?> onChanged;

  /// Chosen to start with: the package they asked for, when it's on sale.
  final String? initialPlanId;

  const PackageFields(
      {super.key,
      required this.venueId,
      required this.start,
      required this.onChanged,
      this.initialPlanId});

  @override
  ConsumerState<PackageFields> createState() => _PackageFieldsState();
}

class _PackageFieldsState extends ConsumerState<PackageFields> {
  GymPlan? _plan;
  int _months = 1;
  final _amount = TextEditingController();
  final _reference = TextEditingController();
  PaymentMethod _method = PaymentMethod.cash;

  /// Split payment: how much by each method; what is left on credit.
  bool _split = false;
  CreditTerms _terms = const CreditTerms();

  /// All on credit: by when. And a note, for a split's rest too.
  DateTime? _dueOn;
  final _note = TextEditingController();

  int get _total => int.tryParse(_amount.text.trim()) ?? 0;
  bool get _onCredit => _split ? _terms.paid.isNotEmpty && _terms.restOf(_total) > 0 : _method == PaymentMethod.credit;

  /// The gym's offer picked, if any, and why they pay less.
  GymOffer? _offer;
  final _reason = TextEditingController();

  /// Until staff type their own amount, it follows the package and months.
  bool _amountTouched = false;

  /// [PackageFields.initialPlanId] has been looked for in the gym's packages.
  bool _startedWith = false;

  @override
  void dispose() {
    _amount.dispose();
    _reference.dispose();
    _note.dispose();
    _reason.dispose();
    super.dispose();
  }

  void _emit() {
    final plan = _plan;
    widget.onChanged(plan == null
        ? null
        : PackageSale(
            plan: plan,
            months: _months,
            amount: int.tryParse(_amount.text.trim()) ?? 0,
            method: _split ? _terms.methodOf(_total) : _method,
            reference: _onCredit ? _note.text : _split ? null : _reference.text,
            credit: _split ? _terms : _onCredit && _dueOn != null ? CreditTerms(dueOn: _dueOn) : null,
            offer: _offer,
            discountReason: _reason.text,
          ));
  }

  /// The price the form suggests: the package's for those months, less the
  /// offer picked.
  int _suggested(GymPlan plan) {
    final full = packagePrice(plan, _months);
    return _offer == null ? full : _offer!.priceFrom(full);
  }

  void _choose(GymPlan? plan, {int? months}) {
    setState(() {
      _plan = plan;
      _months = months ?? (plan == null ? 1 : defaultMonths(plan));
      if (plan != null && !_amountTouched) {
        _amount.text = '${_suggested(plan)}';
      }
    });
    _emit();
  }

  /// Picking an offer (or none) sets the amount to its price.
  void _pickOffer(GymOffer? offer) {
    setState(() {
      _offer = offer;
      _amountTouched = false;
      if (_plan != null) _amount.text = '${_suggested(_plan!)}';
    });
    _emit();
  }

  @override
  Widget build(BuildContext context) {
    final plans =
        ref.watch(gymPlansProvider((venueId: widget.venueId, all: false)));
    final list = plans.valueOrNull ?? const <GymPlan>[];
    if (!_startedWith && widget.initialPlanId != null && plans.hasValue) {
      _startedWith = true;
      final asked = list.where((p) => p.id == widget.initialPlanId).firstOrNull;
      if (asked != null && _plan == null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _plan == null) _choose(asked);
        });
      }
    }
    final plan = _plan;
    final end = packageEnd(widget.start, _months);
    final today = BhutanTime.today();
    final amount = int.tryParse(_amount.text.trim()) ?? 0;
    final offers = (ref.watch(gymOffersProvider(widget.venueId)).valueOrNull ??
            const <GymOffer>[])
        .where((o) => o.isActive)
        .toList();
    final full = plan == null ? 0 : packagePrice(plan, _months);
    final discount = plan != null && amount < full ? full - amount : 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (plans.hasValue && list.isEmpty)
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: FormHint(
                'This service has no packages on sale yet. Add them under Plans & prices.'),
          ),
        SearchableDropdown<String>(
          value: plan?.id,
          decoration: const InputDecoration(labelText: 'Package *'),
          options: [
            for (final p in list)
              DropdownOption(p.id,
                  '${p.name} · ${p.price == 0 ? 'Free' : formatNu(p.price)} / ${formatDuration(p.durationDays)}'),
          ],
          onChanged: (id) => _choose(list.where((p) => p.id == id).firstOrNull),
          validator: (id) => id == null ? 'Choose the package' : null,
        ),
        const SizedBox(height: 14),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: SearchableDropdown<int>(
                key: ValueKey('months-${plan?.id}'),
                value: _months,
                decoration: const InputDecoration(labelText: 'Signed for *'),
                options: [
                  for (final m in packageMonthOptions)
                    DropdownOption(m, m == 1 ? '1 month' : '$m months'),
                ],
                onChanged:
                    plan == null ? null : (m) => _choose(plan, months: m),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: InputDecorator(
                decoration: const InputDecoration(
                    labelText: 'Expiry date', helperText: 'Worked out for you'),
                child: Text(
                  plan == null ? '—' : formatDate(end),
                  style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: plan != null && end.isBefore(today)
                          ? context.brand.danger
                          : null),
                ),
              ),
            ),
          ],
        ),
        if (plan != null && end.isBefore(today))
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: FormHint(
                'This package has already ended: they will show as an old member until they renew.'),
          ),
        if (plan != null && offers.isNotEmpty) ...[
          const SizedBox(height: 14),
          SearchableDropdown<String>(
            value: _offer?.id ?? '',
            decoration: const InputDecoration(
                labelText: 'Offer', prefixIcon: Icon(Icons.local_offer_outlined)),
            options: [
              const DropdownOption('', 'No offer'),
              for (final o in offers) DropdownOption(o.id, '${o.name} · ${o.label}'),
            ],
            onChanged: (id) =>
                _pickOffer(offers.where((o) => o.id == id).firstOrNull),
          ),
        ],
        const SizedBox(height: 14),
        TextFormField(
          controller: _amount,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(
            labelText: _split
                ? 'Total amount'
                : _method == PaymentMethod.credit
                    ? 'Amount on credit'
                    : 'Amount received',
            prefixText: 'Nu. ',
            helperText: plan == null
                ? null
                : _offer == null
                    ? 'Suggested from the package price: ${formatNu(full)}'
                    : 'Full price ${formatNu(full)}; with ${_offer!.name}: '
                        '${formatNu(_suggested(plan))}',
          ),
          onChanged: (_) {
            _amountTouched = true;
            setState(() {});
            _emit();
          },
          validator: (v) =>
              plan == null ? null : Validators.wholeNumber(v, max: 1000000),
        ),
        if (discount > 0) ...[
          const SizedBox(height: 14),
          TextFormField(
            controller: _reason,
            maxLength: 200,
            decoration: InputDecoration(
              labelText: _offer == null
                  ? 'Reason for the discount *'
                  : 'Note on the discount',
              hintText: 'Referred by Sonam, staff rate...',
              helperText: '${formatNu(discount)} off the full price of '
                  '${formatNu(full)}. The owner sees who gave it and why.',
              prefixIcon: const Icon(Icons.local_offer_outlined),
            ),
            onChanged: (_) => _emit(),
            validator: (v) => _offer == null && (v ?? '').trim().isEmpty
                ? 'Say why they pay less (or pick an offer)'
                : null,
          ),
        ],
        if (amount > 0) ...[
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final m in PaymentMethod.values)
                ChoiceChip(
                  label: Text(m.label),
                  selected: !_split && _method == m,
                  onSelected: (_) {
                    setState(() {
                      _split = false;
                      _terms = const CreditTerms();
                      _method = m;
                    });
                    _emit();
                  },
                ),
              ChoiceChip(
                label: const Text('Split payment'),
                selected: _split,
                onSelected: (_) {
                  setState(() {
                    _split = true;
                  });
                  _emit();
                },
              ),
            ],
          ),
          if (_split) ...[
            const SizedBox(height: 14),
            SplitPaymentFields(
              total: amount,
              bankQr: (part) => _DeskPaymentQr(venueId: widget.venueId, amount: part, plan: plan),
              restText: (rest) => '${formatNu(rest)} goes on credit. It shows as owed in Payments & income until you open its receipt '
                  'and mark it paid.',
              onChanged: (terms) {
                setState(() => _terms = terms);
                _emit();
              },
            ),
          ] else if (_method != PaymentMethod.credit) ...[
            if (_method != PaymentMethod.cash) _DeskPaymentQr(venueId: widget.venueId, amount: amount, plan: plan),
            const SizedBox(height: 14),
            TextFormField(
              key: const ValueKey('reference'),
              controller: _reference,
              maxLength: 100,
              decoration: InputDecoration(
                labelText: _method == PaymentMethod.bank ? 'Journal number (optional)' : 'Reference (optional)',
                counterText: '',
              ),
              onChanged: (_) => _emit(),
            ),
          ] else ...[
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: FormHint('They pay ${formatNu(amount)} later. '
                  'It shows as owed in Payments & income until you open its receipt and mark it paid.'),
            ),
            const SizedBox(height: 14),
            CreditDueField(
              value: _dueOn,
              onChanged: (d) {
                setState(() => _dueOn = d);
                _emit();
              },
            ),
          ],
          if (_onCredit) ...[
            const SizedBox(height: 14),
            TextFormField(
              key: const ValueKey('note'),
              controller: _note,
              maxLength: 100,
              decoration: const InputDecoration(labelText: 'Note (optional)', hintText: 'e.g. Pays on salary day', counterText: ''),
              onChanged: (_) => _emit(),
            ),
          ],
        ],
      ],
    );
  }
}

/// At the desk, for a payment that isn't cash: show the gym's QR code with
/// this sale's amount, so the member can scan it before the package is saved.
class _DeskPaymentQr extends ConsumerWidget {
  final String venueId;
  final int amount;
  final GymPlan? plan;

  const _DeskPaymentQr(
      {required this.venueId, required this.amount, required this.plan});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(gymSettingsProvider(venueId));
    if (!settings.hasValue) return const SizedBox.shrink();
    final paymentSettings = settings.value!;
    final account = paymentSettings.account;
    final qrUrl = ref
        .read(gymRepositoryProvider)
        .paymentQrUrl(paymentSettings.paymentQrPath);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: account == null || qrUrl == null
          ? const FormHint(
              'Set up the service\'s bank account and upload its bank-issued QR in Membership settings.')
          : Center(
              child: PaymentQrCard(
                  account: account,
                  qrImageUrl: qrUrl,
                  amount: amount,
                  note: plan?.name,
                  size: 160)),
    );
  }
}

/// A date in a form: tap to pick it from a calendar.
class DateField extends FormField<DateTime> {
  DateField({
    super.key,
    required String label,
    required DateTime? value,
    required ValueChanged<DateTime?> onChanged,
    required DateTime firstDate,
    required DateTime lastDate,
    bool required = false,
    bool clearable = false,
  }) : super(
          initialValue: value,
          validator:
              required ? (v) => v == null ? 'Choose the date' : null : null,
          builder: (state) {
            final context = state.context;
            Future<void> pick() async {
              final picked = await showDatePicker(
                context: context,
                initialDate: state.value ??
                    (lastDate.isBefore(DateTime.now())
                        ? lastDate
                        : DateTime.now()),
                firstDate: firstDate,
                lastDate: lastDate,
              );
              if (picked == null) return;
              final day = DateTime(picked.year, picked.month, picked.day);
              state.didChange(day);
              onChanged(day);
            }

            return InkWell(
              onTap: pick,
              borderRadius: BorderRadius.circular(12),
              child: InputDecorator(
                decoration: InputDecoration(
                  labelText: required ? '$label *' : label,
                  errorText: state.errorText,
                  suffixIcon: clearable && state.value != null
                      ? IconButton(
                          tooltip: 'Clear',
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () {
                            state.didChange(null);
                            onChanged(null);
                          },
                        )
                      : const Icon(Icons.calendar_month_outlined),
                ),
                child: Text(
                    state.value == null ? 'Choose' : formatDate(state.value!),
                    style: state.value == null
                        ? TextStyle(color: context.brand.muted)
                        : null),
              ),
            );
          },
        );
}
