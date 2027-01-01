import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../theme/brand.dart';
import '../utils/friendly_error.dart';
import '../utils/print_stub.dart' if (dart.library.js_interop) '../utils/print_web.dart';
import '../utils/receipt_print.dart';
import 'app_dialog.dart';
import 'feedback.dart';
import 'print_logo.dart';
import 'shortcuts.dart';

/// This device's receipt printer (a normal printer until one is chosen),
/// kept on the device: each computer or phone at the desk has its own.
final receiptPrinterProvider = NotifierProvider<ReceiptPrinterController, ReceiptPrinter>(ReceiptPrinterController.new);

class ReceiptPrinterController extends Notifier<ReceiptPrinter> {
  static const _key = 'receipt_printer';

  /// Chosen here before the saved one was read: that one is kept.
  bool _chosen = false;

  @override
  ReceiptPrinter build() {
    _load();
    return ReceiptPrinter.page;
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = ReceiptPrinter.from(prefs.getString(_key));
      if (!_chosen) state = saved;
    } catch (_) {
      // Nothing kept on this device: a normal printer.
    }
  }

  Future<void> set(ReceiptPrinter printer) async {
    _chosen = true;
    state = printer;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, printer.value);
    } catch (_) {
      // Not kept on this device; it still applies until the app closes.
    }
  }
}

/// Prints [receipt] on this device's receipt printer: the browser's print
/// window opens with it sized for the roll (or a page, as [pageHtml] when
/// given). Says what went wrong, e.g. pop-ups blocked.
void printReceipt(BuildContext context, WidgetRef ref, PrintedReceipt receipt, {String? pageHtml}) {
  PrintLogo.load(); // Normally read already, as the receipt showed.
  final printer = ref.read(receiptPrinterProvider);
  try {
    PagePrinter.printHtml(!printer.isThermal && pageHtml != null ? pageHtml : receiptHtml(receipt, printer));
  } catch (e) {
    showFeedback(context, friendlyError(e), problem: true);
  }
}

/// Choosing this device's receipt printer: a normal printer, or a thermal
/// one and its roll; how to connect it; and a test print.
Future<void> showReceiptPrinterSetup(BuildContext context) =>
    showAppDialog<void>(context: context, builder: (_) => const _ReceiptPrinterDialog());

class _ReceiptPrinterDialog extends ConsumerWidget {
  const _ReceiptPrinterDialog();

  static const _icons = {
    ReceiptPrinter.page: Icons.print_outlined,
    ReceiptPrinter.thermal58: Icons.receipt_outlined,
    ReceiptPrinter.thermal80: Icons.receipt_long_outlined,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    PrintLogo.load();
    final brand = context.brand;
    final chosen = ref.watch(receiptPrinterProvider);
    return AppDialog(
      icon: Icons.print_outlined,
      title: const Text('Receipt printer'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('For this device. Each computer or phone at the desk keeps its own.',
                  style: TextStyle(color: brand.muted, fontSize: 13.5)),
              const SizedBox(height: 12),
              for (final p in ReceiptPrinter.values)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Material(
                    color: p == chosen ? brand.accent.withValues(alpha: brand.isLight ? 0.08 : 0.16) : Colors.transparent,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(color: p == chosen ? brand.accent.withValues(alpha: 0.5) : brand.glassBorder),
                    ),
                    child: ListTile(
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      leading: Icon(_icons[p], color: p == chosen ? brand.accentText : brand.muted),
                      title: Text(p.label, style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text(p.description),
                      trailing: p == chosen ? Icon(Icons.check_circle_rounded, color: brand.accentText) : null,
                      selected: p == chosen,
                      onTap: () => ref.read(receiptPrinterProvider.notifier).set(p),
                    ),
                  ),
                ),
              const SizedBox(height: 4),
              Text(
                chosen.isThermal
                    ? 'Connect the printer to this device (USB or Bluetooth) and install its driver. Print a test: in '
                        'the print window choose the printer, set Margins to None and turn off Headers and footers. '
                        'The browser remembers them for next time.'
                    : 'Receipts print on a page from the browser\'s print window.',
                style: TextStyle(color: brand.muted, fontSize: 12.5, height: 1.4),
              ),
            ],
          ),
        ),
      ),
      actions: [
        if (PagePrinter.available)
          TextButton.icon(
            onPressed: () => printReceipt(context, ref, PrintedReceipt.test('Health Pro', DateTime.now().toUtc())),
            icon: const Icon(Icons.print_outlined, size: 18),
            label: const Text('Print a test'),
          ),
        FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Done')),
      ],
    );
  }
}

/// 'Print' for a receipt, on this device's receipt printer, with the printer
/// beside it to change. Only where printing works (the website).
class PrintReceiptButton extends ConsumerWidget {
  final PrintedReceipt Function() receipt;

  /// The receipt on a page, when the page printer prints its own.
  final String Function()? pageHtml;

  const PrintReceiptButton({super.key, required this.receipt, this.pageHtml});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!PagePrinter.available) return const SizedBox.shrink();
    PrintLogo.load(); // The logo, ready for the tap.
    final printer = ref.watch(receiptPrinterProvider);
    void print() => printReceipt(context, ref, receipt(), pageHtml: pageHtml?.call());
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        WithShortcut(
          keys: WindowKeys.print,
          label: 'Print',
          onPressed: print,
          child: TextButton.icon(
              onPressed: print, icon: const Icon(Icons.print_outlined, size: 18), label: ShortcutLabel('Print', WindowKeys.print.label)),
        ),
        IconButton(
          tooltip: 'Receipt printer: ${printer.label}',
          visualDensity: VisualDensity.compact,
          iconSize: 18,
          icon: const Icon(Icons.settings_outlined),
          onPressed: () => showReceiptPrinterSetup(context),
        ),
      ],
    );
  }
}
