import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../core/constants/app_constants.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/error_messages.dart';
import '../../../core/utils/price_utils.dart';
import '../../../core/utils/text_utils.dart';
import '../../../shared/models/subscription.dart';
import '../../../shared/models/venue.dart';
import '../../../shared/widgets/app_sheet.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../../../shared/widgets/form_error.dart';
import '../../../shared/widgets/icon_tile.dart';
import '../../../shared/widgets/info_note.dart';
import '../../../shared/widgets/photo_picker.dart';
import '../../../shared/widgets/primary_button.dart';
import '../../../shared/widgets/required_label.dart';
import '../../../shared/widgets/sheet_title.dart';
import '../data/subscription_repository.dart';
import '../providers/subscription_providers.dart';

/// The manager's part of their Subscription page: what to do about paying
/// now. 'I've paid' in the last days of their period (or once it has
/// ended); their payment while it waits to be checked, which they can take
/// back; why one wasn't confirmed; or the day they can next pay.
class ManagerPaymentCard extends ConsumerWidget {
  final Venue venue;
  final VenueSubscription subscription;

  const ManagerPaymentCard({super.key, required this.venue, required this.subscription});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final s = subscription;
    final claims = ref.watch(paymentClaimsProvider(venue.id)).valueOrNull ?? const <PaymentClaim>[];
    final lastPaid = (ref.watch(subscriptionPeriodsProvider(venue.id)).valueOrNull ?? const <SubscriptionPeriod>[])
        .where((period) => period.kind == SubscriptionKind.paid)
        .map((period) => period.createdAt)
        .fold<DateTime?>(null, (latest, at) => latest == null || at.isAfter(latest) ? at : latest);
    final waiting = PaymentClaim.waitingIn(claims);
    final rejected = PaymentClaim.rejectedIn(claims, lastPaid: lastPaid);

    if (waiting != null) return _WaitingCard(claim: waiting);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (rejected != null) ...[
          InfoNote(
            icon: Icons.report_gmailerrorred_outlined,
            iconColor: p.danger,
            text: '${AppStrings.paymentNotConfirmed}. ${AppStrings.paymentNotConfirmedWhy(rejected.adminNote)}',
          ),
          const SizedBox(height: 12),
        ],
        if (s.canPayNextMonth()) ...[
          FilledButton.icon(
            icon: const Icon(Icons.task_alt_rounded),
            label: const Text(AppStrings.ivePaid),
            onPressed: () => showAppSheet<void>(
              context: context,
              showDragHandle: true,
              isScrollControlled: true,
              useSafeArea: true,
              builder: (_) => ClaimPaymentSheet(venueId: venue.id, subscription: s),
            ),
          ),
          const SizedBox(height: 8),
          Text(AppStrings.ivePaidHint, style: TextStyle(color: p.inkSoft, height: 1.4)),
        ] else
          InfoNote(icon: Icons.event_available_outlined, text: AppStrings.payFromDay(s.payableFrom)),
      ],
    );
  }
}

/// Their payment, sent and waiting to be checked, and the way to take it back.
class _WaitingCard extends ConsumerStatefulWidget {
  final PaymentClaim claim;

  const _WaitingCard({required this.claim});

  @override
  ConsumerState<_WaitingCard> createState() => _WaitingCardState();
}

class _WaitingCardState extends ConsumerState<_WaitingCard> {
  bool _saving = false;

  Future<void> _withdraw() async {
    final ok = await confirm(
      context,
      title: AppStrings.withdrawPaymentTitle,
      message: AppStrings.withdrawPaymentMessage,
      confirmLabel: AppStrings.withdrawPayment,
    );
    if (!ok || !mounted) return;
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(subscriptionRepositoryProvider).withdrawClaim(widget.claim.id);
      refreshSubscription(ref, widget.claim.venueId);
      messenger.showSnackBar(const SnackBar(content: Text(AppStrings.paymentWithdrawn)));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(ErrorMessages.from(e))));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final c = widget.claim;
    return Card(
      color: p.highlight,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: p.accent.withValues(alpha: 0.4)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 8, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const IconTile(icon: Icons.hourglass_top_rounded, size: 40),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(AppStrings.paymentWaiting, style: TextStyle(fontWeight: FontWeight.w800)),
                      const SizedBox(height: 2),
                      Text(AppStrings.claimLine(c.amountNu, c.paymentMethod, c.paymentReference)),
                      const SizedBox(height: 4),
                      Text(AppStrings.paymentWaitingSince(c.createdAt), style: TextStyle(color: p.muted, height: 1.35)),
                    ],
                  ),
                ),
              ],
            ),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: _saving
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                    )
                  : TextButton(onPressed: _withdraw, child: const Text(AppStrings.withdrawPayment)),
            ),
          ],
        ),
      ),
    );
  }
}

/// The manager tells Kuzu Help they've paid for the next month: how much
/// (their fee, to start with), how, the journal number (needed for a
/// transfer), a photo of the receipt and a note. An admin checks it.
class ClaimPaymentSheet extends ConsumerStatefulWidget {
  final String venueId;
  final VenueSubscription subscription;

  const ClaimPaymentSheet({super.key, required this.venueId, required this.subscription});

  @override
  ConsumerState<ClaimPaymentSheet> createState() => _ClaimPaymentSheetState();
}

class _ClaimPaymentSheetState extends ConsumerState<ClaimPaymentSheet> {
  static const _transfers = {BillingMethod.mbob, BillingMethod.mpay, BillingMethod.bank};

  final _formKey = GlobalKey<FormState>();
  late final _amount = TextEditingController(text: widget.subscription.feeNu?.toString() ?? '');
  final _reference = TextEditingController();
  final _note = TextEditingController();
  String _method = BillingMethod.mbob;
  Uint8List? _proof;
  bool _saving = false;
  String? _error;

  bool get _needsJournal => _transfers.contains(_method);

  @override
  void dispose() {
    _amount.dispose();
    _reference.dispose();
    _note.dispose();
    super.dispose();
  }

  static int? _amountOf(String text) => switch (int.tryParse(text.trim())) {
        final n? when n >= 1 && n <= 1000000 => n,
        _ => null,
      };

  Future<void> _send() async {
    if (_saving) return;
    if (!_formKey.currentState!.validate()) {
      setState(() => _error = AppStrings.fixFieldsMarked);
      revealFirstError(_formKey);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      await ref.read(subscriptionRepositoryProvider).claimPayment(
            widget.venueId,
            amountNu: _amountOf(_amount.text)!,
            method: _method,
            reference: _reference.text.orNull,
            note: _note.text.orNull,
            proof: _proof,
          );
      refreshSubscription(ref, widget.venueId);
      navigator.pop();
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text(AppStrings.paymentSent)));
    } catch (e) {
      if (!mounted) return;
      if (e is PostgrestException && e.code == 'KH412') refreshSubscription(ref, widget.venueId);
      setState(() => _error = switch (e) {
            PostgrestException(code: 'KH409') => AppStrings.tooEarlyToPay(widget.subscription.payableFrom),
            PostgrestException(code: 'KH412') => AppStrings.paymentAlreadyWaiting,
            PostgrestException(code: '22023') when _needsJournal && _reference.text.trim().isEmpty =>
              AppStrings.enterTransferJournal,
            _ => ErrorMessages.from(e),
          });
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final fee = widget.subscription.feeNu;
    final amount = _amountOf(_amount.text);
    final proof = _proof;
    // A column, not a lazy list: every field is built, so every one is checked on send.
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(24, 0, 24, 16 + MediaQuery.viewInsetsOf(context).bottom),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SheetTitle(AppStrings.ivePaidTitle),
              const SizedBox(height: 8),
              const RequiredNote(),
              TextFormField(
                controller: _amount,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  label: const RequiredLabel(AppStrings.amountYouPaid),
                  prefixText: '${PriceUtils.currency} ',
                  // Not their fee: a nudge, not an error (they may have paid what was agreed).
                  helperText: fee != null && amount != null && amount != fee ? AppStrings.notTheFee(fee) : null,
                  helperStyle: TextStyle(color: p.brand, fontWeight: FontWeight.w600),
                  helperMaxLines: 2,
                ),
                onChanged: (_) => setState(() {}),
                validator: (v) => _amountOf(v ?? '') == null ? AppStrings.enterAmount : null,
              ),
              const SizedBox(height: 16),
              Text(AppStrings.paidBy, style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final method in BillingMethod.all)
                    ChoiceChip(
                      label: Text(AppStrings.billingMethodLabel(method)),
                      selected: _method == method,
                      onSelected: (_) => setState(() => _method = method),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              TextFormField(
                key: ValueKey(_needsJournal), // its label and rule change with how it was paid
                controller: _reference,
                maxLength: 60,
                decoration: InputDecoration(
                  label: _needsJournal
                      ? const RequiredLabel(AppStrings.transferJournalNumber)
                      : const Text(AppStrings.journalNumberOptional),
                  hintText: AppStrings.transferJournalHint,
                  counterText: '',
                ),
                validator: (v) => _needsJournal && (v ?? '').trim().isEmpty ? AppStrings.enterTransferJournal : null,
              ),
              const SizedBox(height: 12),
              Card(
                margin: EdgeInsets.zero,
                child: ListTile(
                  leading: ClipRRect(
                    borderRadius: BorderRadius.circular(Radii.sm),
                    child: SizedBox.square(
                      dimension: 48,
                      child: proof == null
                          ? ColoredBox(color: p.brandTint, child: Icon(Icons.receipt_long_outlined, color: p.brand))
                          : Image.memory(proof, fit: BoxFit.cover),
                    ),
                  ),
                  title: const Text(AppStrings.receiptPhoto),
                  subtitle: Text(proof == null ? AppStrings.receiptPhotoHint : AppStrings.photoReady),
                  trailing: proof == null
                      ? null
                      : IconButton(
                          tooltip: AppStrings.remove,
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () => setState(() => _proof = null),
                        ),
                  onTap: () async {
                    final picked = await pickPhoto(context);
                    if (picked != null) setState(() => _proof = picked);
                  },
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _note,
                maxLength: 300,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: AppStrings.billingNote),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                FormError(_error!),
              ],
              const SizedBox(height: 16),
              PrimaryButton(label: AppStrings.ivePaid, isLoading: _saving, onPressed: _send),
            ],
          ),
        ),
      ),
    );
  }
}
