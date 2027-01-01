import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:health_pro_core/health_pro_core.dart';

import '../data/gym_repository.dart';
import '../data/receipts.dart';
import '../data/receivables.dart';
import '../gym_permissions.dart';
import 'member_card.dart' show cardPicture;

/// Opens [paymentId]'s receipt: the paper, and printing it (on the
/// website, on this device's receipt printer), saving or sharing its
/// picture, and (for the gym's staff, not [forMember]) sending it to the
/// member on WhatsApp (a package's invoice). A package on credit still owed
/// has Mark as paid, for staff who take payments at its branch.
Future<void> showReceipt(BuildContext context, String paymentId, {bool forMember = false}) => showAppDialog<void>(
    context: context, builder: (_) => ReceiptDialog(paymentId: paymentId, forMember: forMember));

class ReceiptDialog extends ConsumerStatefulWidget {
  final String paymentId;

  /// The member's own receipt: no WhatsApp to themselves.
  final bool forMember;

  const ReceiptDialog({super.key, required this.paymentId, this.forMember = false});

  @override
  ConsumerState<ReceiptDialog> createState() => _ReceiptDialogState();
}

class _ReceiptDialogState extends ConsumerState<ReceiptDialog> {
  final _paper = GlobalKey();
  bool _busy = false;

  Future<void> _picture(Receipt r) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final png = await cardPicture(_paper);
      if (!mounted) return;
      await saveFile(context, png, name: r.fileName, mimeType: 'image/png');
      if (mounted && kIsWeb) showFeedback(context, 'Receipt saved');
    } catch (e) {
      if (mounted) showFeedback(context, friendlyError(e), problem: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _markPaid(Receipt r) async {
    final paid = await showSettleCreditDialog(context, paymentId: r.paymentId, amount: r.amount, who: r.memberName, dueOn: r.dueOn);
    if (!paid || !mounted) return;
    ref.invalidate(gymReceiptProvider(r.paymentId));
    ref.invalidate(venuePaymentsProvider);
    ref.invalidate(gymReceivablesProvider);
  }

  @override
  Widget build(BuildContext context) {
    final receipt = ref.watch(gymReceiptProvider(widget.paymentId));
    final r = receipt.valueOrNull;
    final canMarkPaid = !widget.forMember &&
        r != null &&
        r.isOwed &&
        r.venueId != null &&
        (ref.watch(venueAccessProvider(r.venueId!)).valueOrNull?.can(GymPermission.payments) ?? false);
    return AppDialog(
      icon: Icons.receipt_long_rounded,
      title: const Text('Receipt'),
      contentPadding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
      content: SizedBox(
        width: 420,
        child: AsyncValueView<Receipt>(
          value: receipt,
          onRetry: () => ref.invalidate(gymReceiptProvider(widget.paymentId)),
          data: (r) => SingleChildScrollView(
            child: RepaintBoundary(key: _paper, child: ReceiptPaper(receipt: r)),
          ),
        ),
      ),
      actions: [
        if (canMarkPaid)
          ButtonShortcut(
            'Y',
            label: 'Mark as paid',
            child: FilledButton.tonalIcon(
              onPressed: () => _markPaid(r),
              icon: const Icon(Icons.price_check_rounded, size: 18),
              label: ShortcutLabel('Mark as paid', 'Y'),
            ),
          ),
        if (r != null) ...[
          PrintReceiptButton(receipt: () => r.printed, pageHtml: () => r.html),
          ButtonShortcut(
            'S',
            label: kIsWeb ? 'Save picture' : 'Share',
            child: TextButton.icon(
              onPressed: _busy ? null : () => _picture(r),
              icon: Icon(kIsWeb ? Icons.download_rounded : Icons.ios_share_rounded, size: 18),
              label: ShortcutLabel(kIsWeb ? 'Save picture' : 'Share', 'S'),
            ),
          ),
          if (r.memberPhone != null && !widget.forMember)
            WithShortcut(
              keys: WindowKeys.whatsApp,
              label: 'WhatsApp',
              onPressed: () => openWhatsApp(context, r.memberPhone!, message: r.message),
              child: TextButton.icon(
                onPressed: () => openWhatsApp(context, r.memberPhone!, message: r.message),
                icon: const Icon(Icons.chat_outlined, size: 18),
                label: ShortcutLabel(r.planName == null ? 'WhatsApp' : 'Send invoice on WhatsApp', WindowKeys.whatsApp.label),
              ),
            ),
        ],
        FilledButton(onPressed: () => Navigator.of(context).pop(), child: const ShortcutLabel('Close', WindowKeys.close)),
      ],
    );
  }
}

/// The receipt as paper: always white with dark ink, whatever the app's
/// theme, so its picture prints and reads like one. Health Pro's logo heads it.
class ReceiptPaper extends StatelessWidget {
  final Receipt receipt;

  const ReceiptPaper({super.key, required this.receipt});

  static const _ink = Color(0xFF0B1530);
  static const _muted = Color(0xFF5B6478);
  static const _line = Color(0xFFD8DEE9);

  @override
  Widget build(BuildContext context) {
    final r = receipt;
    final contact = [r.gymAddress, r.gymPhone, r.gymEmail].whereType<String>().join(' · ');
    const label = TextStyle(color: _muted, fontSize: 13.5, height: 1.35);
    const value = TextStyle(color: _ink, fontSize: 13.5, fontWeight: FontWeight.w600, height: 1.35);
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _line),
      ),
      child: DefaultTextStyle(
        style: const TextStyle(color: _ink, fontSize: 13.5),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Health Pro's logo heads every bill; the paper is white in both themes.
            const Align(alignment: Alignment.centerLeft, child: HealthProLogo(height: 36, onDark: false)),
            const SizedBox(height: 12),
            Text(r.gymName, style: const TextStyle(color: _ink, fontFamily: displayFont, fontSize: 19, fontWeight: FontWeight.w800)),
            if (contact.isNotEmpty) ...[
              const SizedBox(height: 3),
              Text(contact, style: const TextStyle(color: _muted, fontSize: 12, height: 1.35)),
            ],
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: _ink, width: 2), bottom: BorderSide(color: _line)),
              ),
              // Number and date side by side; on a phone's narrow paper the date goes under it.
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 2,
                children: [
                  Text('${r.withGst ? 'TAX INVOICE' : 'RECEIPT'} ${r.number}', style: const TextStyle(fontWeight: FontWeight.w800, letterSpacing: 0.4)),
                  Text(formatMoment(r.paidAt), style: const TextStyle(color: _muted, fontSize: 12.5)),
                ],
              ),
            ),
            const SizedBox(height: 8),
            for (final (l, v) in r.lines)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(width: 118, child: Text(l, style: label)),
                    Expanded(child: Text(v, style: value)),
                  ],
                ),
              ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.only(top: 10),
              decoration: const BoxDecoration(border: Border(top: BorderSide(color: _ink, width: 2))),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  const Expanded(child: Text('Amount', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
                  Text(formatNu(r.amount), style: const TextStyle(fontFamily: displayFont, fontSize: 22, fontWeight: FontWeight.w900)),
                ],
              ),
            ),
            if (r.isRefunded || r.isOwed)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(r.statusLabel, style: const TextStyle(color: Color(0xFFC62828), fontWeight: FontWeight.w800)),
              ),
            const SizedBox(height: 16),
            const Text('Thank you!  ·  Health Pro',
                textAlign: TextAlign.center, style: TextStyle(color: _muted, fontSize: 12)),
          ],
        ),
      ),
    );
  }
}

/// A small 'Receipt' button: opens [paymentId]'s receipt.
class ReceiptButton extends StatelessWidget {
  final String paymentId;

  const ReceiptButton({super.key, required this.paymentId});

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: 'Receipt',
        icon: const Icon(Icons.receipt_long_outlined),
        onPressed: () => showReceipt(context, paymentId),
      );
}

/// A package's invoice straight to the member on WhatsApp (its receipt,
/// paid), in one tap: read as the row shows, so the chat opens on the tap
/// itself. While it loads, or if it can't be read, it opens the receipt.
class PackageInvoiceButton extends ConsumerWidget {
  final String paymentId;

  const PackageInvoiceButton({super.key, required this.paymentId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final receipt = ref.watch(gymReceiptProvider(paymentId)).valueOrNull;
    return IconButton(
      tooltip: 'Send invoice on WhatsApp',
      icon: const Icon(Icons.chat_outlined),
      onPressed: () => receipt?.memberPhone == null
          ? showReceipt(context, paymentId)
          : openWhatsApp(context, receipt!.memberPhone!, message: receipt.message),
    );
  }
}
