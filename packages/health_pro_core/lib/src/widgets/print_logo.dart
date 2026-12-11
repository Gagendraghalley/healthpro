import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';

import '../utils/receipt_print.dart';
import 'logo.dart';

/// The Health Pro logo for every bill printed or saved: receipts and
/// invoices. Read from the app's own picture (HealthProLogo's, on white),
/// never redrawn.
abstract final class PrintLogo {
  static const _asset = 'packages/${HealthProLogo.package}/assets/images/logo.webp';

  static Future<void>? _reading;
  static Future<Uint8List?>? _png;

  /// Reads the logo for printed pages ([printLogoUri]), once. A screen with a
  /// Print button starts it as it shows, so the logo is ready on the tap (a
  /// print window must open on the tap itself, without waiting).
  static Future<void> load() => _reading ??= () async {
        try {
          final bytes = await rootBundle.load(_asset);
          printLogoUri = 'data:image/webp;base64,${base64Encode(bytes.buffer.asUint8List())}';
        } catch (_) {
          _reading = null; // Tried again next time; bills print without it meanwhile.
        }
      }();

  /// The logo as a PNG, for a PDF (which takes no WebP); null if it can't be read.
  static Future<Uint8List?> png() => _png ??= () async {
        try {
          final bytes = await rootBundle.load(_asset);
          final codec = await ui.instantiateImageCodec(bytes.buffer.asUint8List());
          final frame = await codec.getNextFrame();
          final data = await frame.image.toByteData(format: ui.ImageByteFormat.png);
          return data?.buffer.asUint8List();
        } catch (_) {
          _png = null;
          return null;
        }
      }();
}
