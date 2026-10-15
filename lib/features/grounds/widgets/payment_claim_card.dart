import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/error_messages.dart';
import '../../../shared/models/subscription.dart';
import '../../../shared/widgets/app_sheet.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../../../shared/widgets/form_error.dart';
import '../../../shared/widgets/icon_tile.dart';
import '../../../shared/widgets/photo_viewer.dart';
import '../../../shared/widgets/primary_button.dart';
import '../../../shared/widgets/required_label.dart';
import '../../../shared/widgets/sheet_title.dart';
import '../data/subscription_repository.dart';
import '../providers/subscription_providers.dart';

/// Admins: a manager's 'I've paid', to check: how much, how, the journal
/// number, their note and the receipt's photo, with what to look at twice
/// (not the ground's fee; a journal number given before). Approve records
/// the month in one tap; Reject asks why, for the manager.
class PaymentClaimCard extends ConsumerStatefulWidget {
  final PaymentClaim claim;
  final String? venueName; // shown on Billing, where there are several
  final int? feeNu;
  final Iterable<SubscriptionPeriod> periods; // to spot a journal number used before
  final Iterable<PaymentClaim> claims;

  const PaymentClaimCard({
    super.key,
    required this.claim,
    this.venueName,
    this.feeNu,
    this.periods = const [],
    this.claims = const [],
  });

  @override
  ConsumerState<PaymentClaimCard> createState() => _PaymentClaimCardState();
}

class _PaymentClaimCardState extends ConsumerState<PaymentClaimCard> {
  bool _saving = false;

  Future<void> _approve() async {
    final c = widget.claim;
    final ok = await confirm(
      context,
      title: AppStrings.approvePaymentTitle,
      message: AppStrings.approvePaymentMessage(widget.venueName ?? AppStrings.subscription, c.amountNu),
      confirmLabel: AppStrings.approve,
    );
    if (!ok || !mounted) return;
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(subscriptionRepositoryProvider).approveClaim(c.id);
      refreshSubscription(ref, c.venueId);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text(AppStrings.paymentApproved)));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(ErrorMessages.from(e))));
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _reject() async {
    final rejected = await showAppSheet<bool>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _RejectSheet(claim: widget.claim),
    );
    if (rejected == true && mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text(AppStrings.paymentRejected)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final c = widget.claim;
    final checks = c.checks(feeNu: widget.feeNu, periods: widget.periods, claims: widget.claims);
    final warnings = [
      if (checks.amountDiffers) AppStrings.feeIs(widget.feeNu!),
      if (checks.usedFor case final invoice?) AppStrings.journalUsedBefore(invoice),
      if (checks.usedInClaim) AppStrings.journalInAnotherClaim,
    ];
    final proof = c.proofPath;
    return Card(
      color: p.highlight,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: p.accent.withValues(alpha: 0.4)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const IconTile(icon: Icons.fact_check_outlined, size: 40),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.venueName == null ? AppStrings.paymentToCheck : AppStrings.saysPaid(widget.venueName!),
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                      ),
                      const SizedBox(height: 2),
                      Text(AppStrings.claimLine(c.amountNu, c.paymentMethod, c.paymentReference)),
                      Text(AppStrings.timeAgo(c.createdAt), style: TextStyle(color: p.muted, fontSize: 13)),
                    ],
                  ),
                ),
                if (proof != null) _ProofThumb(path: proof),
              ],
            ),
            if (c.note case final note?) ...[
              const SizedBox(height: 8),
              Text('“$note”', style: TextStyle(color: p.inkSoft, fontStyle: FontStyle.italic)),
            ],
            for (final warning in warnings) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  Icon(Icons.warning_amber_rounded, size: 18, color: p.danger),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(warning, style: TextStyle(color: p.danger, fontWeight: FontWeight.w600, fontSize: 13)),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            if (_saving)
              const Center(child: CircularProgressIndicator())
            else
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(foregroundColor: p.danger),
                      onPressed: _reject,
                      child: const Text(AppStrings.reject),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      icon: const Icon(Icons.check_rounded),
                      label: const Text(AppStrings.approve),
                      onPressed: _approve,
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// The receipt's photo, small; tap to see it whole. Its link works for a
/// few minutes (the bucket is private).
class _ProofThumb extends ConsumerWidget {
  final String path;

  const _ProofThumb({required this.path});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final url = ref.watch(proofUrlProvider(path)).valueOrNull;
    return Semantics(
      label: AppStrings.receipt,
      button: true,
      child: url == null
          ? const SizedBox.square(dimension: 56, child: Center(child: CircularProgressIndicator(strokeWidth: 2)))
          : PhotoThumb(url: url, size: 56),
    );
  }
}

/// Why the payment isn't confirmed: shown to the manager.
class _RejectSheet extends ConsumerStatefulWidget {
  final PaymentClaim claim;

  const _RejectSheet({required this.claim});

  @override
  ConsumerState<_RejectSheet> createState() => _RejectSheetState();
}

class _RejectSheetState extends ConsumerState<_RejectSheet> {
  final _formKey = GlobalKey<FormState>();
  final _reason = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final navigator = Navigator.of(context);
    try {
      await ref.read(subscriptionRepositoryProvider).rejectClaim(widget.claim.id, _reason.text.trim());
      refreshSubscription(ref, widget.claim.venueId);
      navigator.pop(true);
    } catch (e) {
      if (mounted) {
        setState(() => _error = e is PostgrestException && e.code == '22023'
            ? AppStrings.enterRejectReason
            : ErrorMessages.from(e));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.claim;
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(24, 0, 24, 16 + MediaQuery.viewInsetsOf(context).bottom),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SheetTitle(AppStrings.rejectPaymentTitle),
              const SizedBox(height: 4),
              Text(AppStrings.claimLine(c.amountNu, c.paymentMethod, c.paymentReference),
                  style: TextStyle(color: context.palette.inkSoft)),
              const SizedBox(height: 16),
              TextFormField(
                controller: _reason,
                maxLength: 300,
                maxLines: 3,
                minLines: 2,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  label: RequiredLabel(AppStrings.rejectReason),
                  hintText: AppStrings.rejectReasonHint,
                ),
                validator: (v) => (v ?? '').trim().isEmpty ? AppStrings.enterRejectReason : null,
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                FormError(_error!),
              ],
              const SizedBox(height: 16),
              PrimaryButton(label: AppStrings.reject, isLoading: _saving, onPressed: _save),
            ],
          ),
        ),
      ),
    );
  }
}
