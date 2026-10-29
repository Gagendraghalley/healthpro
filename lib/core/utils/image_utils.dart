import 'package:flutter/foundation.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image_picker/image_picker.dart';

/// Pick a photo (camera or gallery) and compress it to roughly 100–200 KB.
/// [large]: a ground's cover, shown across a computer's screen: up to 2048
/// pixels and clearer, roughly 400 KB–1 MB (venue-photos takes up to 2 MB).
class ImageUtils {
  static final _picker = ImagePicker();

  /// Tests: what picking a photo gives instead of the camera or gallery
  /// (null: those, as in the app).
  @visibleForTesting
  static Future<Uint8List?> Function(ImageSource source)? debugPicker;

  static Future<Uint8List?> pickAndCompress({required ImageSource source, bool large = false}) async {
    if (debugPicker case final pick?) return pick(source);
    final most = large ? 2048.0 : 1280.0;
    final file = await _picker.pickImage(source: source, maxWidth: most, maxHeight: large ? most : null);
    if (file == null) return null;
    // Never larger than picked (the compressor only shrinks), just the quality.
    final quality = large ? 85 : 70;
    final minWidth = large ? 2048 : 800;
    // In a browser the photo has no path on disk to compress from, only its
    // bytes (the browser's canvas compresses those).
    if (kIsWeb) {
      return FlutterImageCompress.compressWithList(await file.readAsBytes(),
          quality: quality, minWidth: minWidth, minHeight: large ? 2048 : 1080);
    }
    return FlutterImageCompress.compressWithFile(file.path, quality: quality, minWidth: minWidth);
  }
}
