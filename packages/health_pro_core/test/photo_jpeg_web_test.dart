// In a browser only, where PhotoJpeg works:
//   cd packages/health_pro_core && flutter test --platform chrome test/photo_jpeg_web_test.dart
@TestOn('browser')
library;

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:health_pro_core/src/utils/photo_jpeg_web.dart';

/// 4 x 2: red on the left, see-through on the right.
final png = base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAQAAAACCAYAAAB/qH1jAAAAE0lEQVR4nGM4oaHxH4QZYABdAACuZAhd7SN9PwAAAABJRU5ErkJggg==');

void main() {
  test('a PNG comes back a JPEG, made by the browser', () async {
    final jpeg = await PhotoJpeg.from(png, maxSide: 1200, quality: 0.8);
    expect(jpeg, isNotNull);
    expect(jpeg!.sublist(0, 3), [0xFF, 0xD8, 0xFF], reason: "a JPEG's first bytes");
  });

  test('not a picture: null, so the photo goes up as it was', () async {
    expect(await PhotoJpeg.from(utf8.encode('not a picture'), maxSide: 1200, quality: 0.8), isNull);
  });
}
