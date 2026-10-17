import 'package:flutter/foundation.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image_picker/image_picker.dart';

/// Pick a photo (camera or gallery) and compress it to roughly 100–200 KB.
class ImageUtils {
  static final _picker = ImagePicker();

  /// Tests: what picking a photo gives instead of the camera or gallery
  /// (null: those, as in the app).
  @visibleForTesting
  static Future<Uint8List?> Function(ImageSource source)? debugPicker;

  static Future<Uint8List?> pickAndCompress({required ImageSource source}) async {
    if (debugPicker case final pick?) return pick(source);
    final file = await _picker.pickImage(source: source, maxWidth: 1280);
    if (file == null) return null;
    // In a browser the photo has no path on disk to compress from, only its
    // bytes (the browser's canvas compresses those).
    if (kIsWeb) return FlutterImageCompress.compressWithList(await file.readAsBytes(), quality: 70, minWidth: 800);
    return FlutterImageCompress.compressWithFile(file.path, quality: 70, minWidth: 800);
  }
}
