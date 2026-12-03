import 'dart:typed_data';

/// Turning a photo into a JPEG is for the website, where the browser keeps a
/// PNG as PNG; on the phones the photo stays as the picker made it.
abstract final class PhotoJpeg {
  static Future<Uint8List?> from(Uint8List bytes, {required int maxSide, required double quality}) async => null;
}
