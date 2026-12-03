import 'dart:js_interop';
import 'dart:math' as math;
import 'dart:typed_data';

@JS('createImageBitmap')
external JSPromise<_Bitmap> _createImageBitmap(_Blob image);

@JS('Blob')
extension type _Blob._(JSObject _) implements JSObject {
  external factory _Blob(JSArray<JSAny> parts);
  external JSPromise<JSArrayBuffer> arrayBuffer();
}

/// A blob's kind and quality, as the browser takes them.
extension type _Kind._(JSObject _) implements JSObject {
  external factory _Kind({String type, double quality});
}

extension type _Bitmap._(JSObject _) implements JSObject {
  external int get width;
  external int get height;
  external void close();
}

@JS('OffscreenCanvas')
extension type _Canvas._(JSObject _) implements JSObject {
  external factory _Canvas(int width, int height);
  external _Paint? getContext(String kind);
  external JSPromise<_Blob> convertToBlob(_Kind kind);
}

extension type _Paint._(JSObject _) implements JSObject {
  external set fillStyle(String colour);
  external set imageSmoothingQuality(String quality);
  external void fillRect(num x, num y, num width, num height);
  external void drawImage(_Bitmap image, num x, num y, num width, num height);
}

/// A photo as a JPEG at most [maxSide] across, made by the browser. Its
/// gallery picker keeps a PNG as PNG (its quality does nothing there), many
/// times bigger than the same photo as a JPEG: a service's cover photo came
/// to 2.6 MB. Null when the browser can't (an old one): the photo as it was.
abstract final class PhotoJpeg {
  static Future<Uint8List?> from(Uint8List bytes, {required int maxSide, required double quality}) async {
    try {
      final bitmap = await _createImageBitmap(_Blob(<JSAny>[bytes.toJS].toJS)).toDart;
      final scale = math.min(1.0, maxSide / math.max(bitmap.width, bitmap.height));
      final width = math.max(1, (bitmap.width * scale).round());
      final height = math.max(1, (bitmap.height * scale).round());
      final canvas = _Canvas(width, height);
      // A JPEG can't be see-through: what was turns white, not black.
      canvas.getContext('2d')!
        ..fillStyle = '#FFFFFF'
        ..fillRect(0, 0, width, height)
        ..imageSmoothingQuality = 'high'
        ..drawImage(bitmap, 0, 0, width, height);
      bitmap.close();
      final jpeg = await canvas.convertToBlob(_Kind(type: 'image/jpeg', quality: quality)).toDart;
      return (await jpeg.arrayBuffer().toDart).toDart.asUint8List();
    } catch (_) {
      return null;
    }
  }
}
