import 'package:barcode/barcode.dart';
import 'package:flutter/material.dart';

import '../../core/strings/app_strings.dart';
import '../../core/theme/app_tokens.dart';
import 'app_sheet.dart';
import 'sheet_title.dart';

/// [data] as a QR code a phone's camera reads: dark squares on white, with
/// the margin scanners need around it, in dark mode too.
class QrCode extends StatelessWidget {
  final String data;
  final double size;
  final String semanticLabel;

  const QrCode({super.key, required this.data, required this.semanticLabel, this.size = 220});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      image: true,
      label: semanticLabel,
      excludeSemantics: true,
      child: Container(
        width: size,
        height: size,
        padding: EdgeInsets.all(size * 0.1),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(Radii.lg)),
        child: CustomPaint(painter: _QrPainter(data)),
      ),
    );
  }
}

class _QrPainter extends CustomPainter {
  final String data;

  const _QrPainter(this.data);

  @override
  void paint(Canvas canvas, Size size) {
    // Square edges, so neighbouring modules meet without hairlines.
    final ink = Paint()
      ..color = const Color(0xFF1B1310)
      ..isAntiAlias = false;
    final modules = Barcode.qrCode(errorCorrectLevel: BarcodeQRCorrectionLevel.medium)
        .make(data, width: size.width, height: size.height);
    for (final m in modules) {
      if (m is BarcodeBar && m.black) canvas.drawRect(Rect.fromLTWH(m.left, m.top, m.width, m.height), ink);
    }
  }

  @override
  bool shouldRepaint(_QrPainter old) => old.data != data;
}

/// The website, on a computer: a quiet link ([label]) that shows
/// [OpenOnPhoneSheet] for [link], only when tapped.
class OpenOnPhoneButton extends StatelessWidget {
  final String label;
  final String hint;
  final String link;

  const OpenOnPhoneButton({super.key, required this.label, required this.hint, required this.link});

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      icon: const Icon(Icons.qr_code_2_rounded),
      label: Text(label),
      onPressed: () => showAppSheet(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => OpenOnPhoneSheet(title: label, hint: hint, link: link),
      ),
    );
  }
}

/// The website, on a computer: a QR code of [link] to scan with a phone, so
/// what's open here opens in the phone's browser too (e.g. a ground, to book
/// it there). [title] says what for; [hint], what happens.
class OpenOnPhoneSheet extends StatelessWidget {
  final String title;
  final String hint;
  final String link;

  const OpenOnPhoneSheet({super.key, required this.title, required this.hint, required this.link});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final text = Theme.of(context).textTheme;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SheetTitle(title),
            const SizedBox(height: 16),
            Center(child: QrCode(data: link, semanticLabel: AppStrings.qrCodeOf(title))),
            const SizedBox(height: 16),
            Text(hint, textAlign: TextAlign.center, style: text.bodyMedium?.copyWith(color: p.inkSoft, height: 1.45)),
            const SizedBox(height: 8),
            // To type in, if the camera can't read it.
            SelectableText(link, textAlign: TextAlign.center, style: text.bodySmall?.copyWith(color: p.muted)),
          ],
        ),
      ),
    );
  }
}
