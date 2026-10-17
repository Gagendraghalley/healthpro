import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

/// Hands a file the app made (an income report, a ground's poster) or a
/// message to the phone's share sheet, where the person saves it (Save to
/// Files, Drive) or sends it on (WhatsApp, email).
class FileSharer {
  /// [origin]: the button tapped, which the share sheet points to on iPads.
  Future<void> share(Uint8List bytes, {required String fileName, required String mimeType, Rect? origin}) async {
    await SharePlus.instance.share(ShareParams(
      files: [XFile.fromData(bytes, mimeType: mimeType)],
      fileNameOverrides: [fileName],
      sharePositionOrigin: origin,
    ));
  }

  /// A message, with its link, to send on in any app.
  Future<void> shareText(String text, {Rect? origin}) async {
    await SharePlus.instance.share(ShareParams(text: text, sharePositionOrigin: origin));
  }
}

final fileSharerProvider = Provider<FileSharer>((ref) => FileSharer());
