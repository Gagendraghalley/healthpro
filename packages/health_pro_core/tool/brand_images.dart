// Makes every logo image from the Health Pro brand files (tool/brand/):
// the in-app logos (assets/images/), the launch screens, the app icons and
// Android's notification icon.
//
//   cd packages/health_pro_core && flutter test tool/brand_images.dart
//
// Two logos, each in 3D on paper; it lifts them off the paper (dropping the
// soft shadows), and makes each a version for dark backgrounds, its dark
// outline and 'Health' white. The mark is the heart alone.
// - health-pro-logo-green.png, the logo: the deep green heart with the bright
//   green cross, green 'Health' and teal 'Pro', on pale grey. The app's in
//   both themes (assets/images/), the splash and every launch screen, and the
//   shared link's picture.
// - health-pro-logo.png, the original: the navy heart with the blue cross and
//   the name, navy 'Health' and gold 'Pro', on cream. Only the app icons'
//   (the home screen, the favicon, Android's notification) now.
// If the logo's shape changes, update HealthProLogo.aspectRatio (with
// web/index.html and LaunchScreen.storyboard) to the size it prints (it fails
// if the widget's no longer matches). With
// PREVIEW=<folder> set, it writes samples there and touches nothing else.
// The in-app logos and the web splash are WebP, made with cwebp (brew
// install webp).
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health_pro_core/health_pro_core.dart';

const logoSource = 'tool/brand/health-pro-logo.png';
const greenLogoSource = 'tool/brand/health-pro-logo-green.png';
const navy = Color(0xFF0A1A3E);

Future<Pixels> load(String path) async {
  final codec = await ui.instantiateImageCodec(File(path).readAsBytesSync());
  final image = (await codec.getNextFrame()).image;
  final rgba = (await image.toByteData(format: ui.ImageByteFormat.rawStraightRgba))!.buffer.asUint8List();
  return Pixels(image.width, image.height, Uint8List.fromList(rgba));
}

/// RGBA pixels, straight alpha.
class Pixels {
  final int width, height;
  final Uint8List rgba;

  Pixels(this.width, this.height, this.rgba);

  Pixels.blank(this.width, this.height) : rgba = Uint8List(width * height * 4);

  int at(int x, int y) => (y * width + x) * 4;

  Pixels crop(Rect r) {
    final out = Pixels.blank(r.width.round(), r.height.round());
    for (var y = 0; y < out.height; y++) {
      for (var x = 0; x < out.width; x++) {
        final sx = x + r.left.round(), sy = y + r.top.round();
        if (sx < 0 || sy < 0 || sx >= width || sy >= height) continue;
        out.rgba.setRange(out.at(x, y), out.at(x, y) + 4, rgba, at(sx, sy));
      }
    }
    return out;
  }

  /// The smallest box holding everything at least [minAlpha] opaque, in
  /// columns [from] to [to].
  Rect bounds({int from = 0, int? to, int minAlpha = 24}) {
    var left = width, top = height, right = -1, bottom = -1;
    for (var y = 0; y < height; y++) {
      for (var x = from; x < (to ?? width); x++) {
        if (rgba[at(x, y) + 3] < minAlpha) continue;
        left = math.min(left, x);
        right = math.max(right, x);
        top = math.min(top, y);
        bottom = math.max(bottom, y);
      }
    }
    return Rect.fromLTRB(left.toDouble(), top.toDouble(), right + 1.0, bottom + 1.0);
  }

  Future<ui.Image> toImage() async {
    final codec = await ui.instantiateImageCodec(encodePng(this));
    return (await codec.getNextFrame()).image;
  }
}

/// The paper's colour: the middle value of each channel along the picture's
/// edge (the cream isn't quite even).
List<int> paperOf(Pixels p) {
  final channels = [<int>[], <int>[], <int>[]];
  void take(int x, int y) {
    for (var c = 0; c < 3; c++) {
      channels[c].add(p.rgba[p.at(x, y) + c]);
    }
  }

  for (var x = 0; x < p.width; x += 4) {
    take(x, 0);
    take(x, p.height - 1);
  }
  for (var y = 0; y < p.height; y += 4) {
    take(0, y);
    take(p.width - 1, y);
  }
  return [for (final values in channels) (values..sort())[values.length ~/ 2]];
}

/// The logo off its [paper]. Everything close to the paper (the paper, the
/// soft shadows, the paper inside the heart and the letters' holes) and a
/// thin band round every shape takes the least opacity that, over the paper,
/// gives the colour it has, and the colour without the paper in it ("colour
/// to alpha"); so edges keep no cream fringe on dark. The faintest part (the
/// shadows' haze) goes entirely. The rest stays as it is, solid: the glossy
/// highlights on the cross and the gold too.
Pixels liftOffPaper(Pixels src, List<int> paper) {
  final w = src.width, h = src.height, px = src.rgba;
  // By how much darker than the paper it is: the paper is lighter in the
  // middle, which must still count as paper (nothing in the logo is lighter
  // than it in every channel).
  double needed(int i) {
    var a = 0.0;
    for (var c = 0; c < 3; c++) {
      a = math.max(a, (paper[c] - px[i + c]) / paper[c]);
    }
    return a;
  }

  final light = Uint8List(w * h);
  for (var p = 0; p < w * h; p++) {
    if (needed(p * 4) < 0.25) light[p] = 1;
  }
  final edge = _grow(light, w, h, 2);

  final out = Pixels.blank(w, h);
  for (var p = 0; p < w * h; p++) {
    final i = p * 4;
    if (edge[p] == 0) {
      out.rgba.setRange(i, i + 3, px, i);
      out.rgba[i + 3] = 255;
      continue;
    }
    final a = ((needed(i) - 0.12) / 0.88).clamp(0.0, 1.0);
    if (a == 0) continue;
    for (var c = 0; c < 3; c++) {
      out.rgba[i + c] = ((px[i + c] - (1 - a) * paper[c]) / a).round().clamp(0, 255);
    }
    out.rgba[i + 3] = (a * 255).round();
  }
  return out;
}

/// For dark backgrounds, the original logo: [logo] with its navy (the heart's
/// outline, 'Health') white, each pixel keeping its opacity; the letters'
/// darker sides a light grey, so they keep their depth. The blue cross and
/// the gold 'Pro' stay as they are. The warm grey shadows (pale on navy) go,
/// all but the near-black creases.
Pixels whiteNavy(Pixels logo) {
  final out = Pixels(logo.width, logo.height, Uint8List.fromList(logo.rgba));
  for (var i = 0; i < out.rgba.length; i += 4) {
    if (out.rgba[i + 3] == 0) continue;
    final hsv = HSVColor.fromColor(Color.fromARGB(255, out.rgba[i], out.rgba[i + 1], out.rgba[i + 2]));
    final blueFamily = hsv.hue >= 180 && hsv.hue <= 260 && hsv.saturation >= 0.12;
    final gold = hsv.hue >= 15 && hsv.hue <= 75 && hsv.saturation > 0.3;
    if (blueFamily) {
      if (hsv.value >= 0.45 && hsv.saturation >= 0.35) continue; // the cross
      final grey = (190 + 65 * ((hsv.value - 0.1) / 0.25).clamp(0.0, 1.0)).round();
      out.rgba.fillRange(i, i + 3, grey);
    } else if (!gold && hsv.value >= 0.15) {
      out.rgba[i + 3] = 0;
    }
  }
  return out;
}

/// For dark backgrounds, the green logo, as clear as on the light page (the
/// user's calls, 8 and 24 Dec 2026: it read dim and soft on the navy). Each
/// part is found by its colour, then closed, so its dark creases and its
/// shine (lifted off with the paper, being lighter than it: holes on dark)
/// count as part of it:
/// - the heart's outline and 'Health' (the deep green, hue about 133-147):
///   pure white, one clean stroke;
/// - the bright green cross (hue about 113-127, with its shaded green edges):
///   lifted, its shading pressed together, so it is a clear bright green
///   rather than sinking into the navy;
/// - the teal 'Pro': lifted, as its dark side sank into the navy.
/// Inside each part every pixel is solid, laid over white as the light page
/// shows it (so the shine is white again); the outlines keep a soft edge, made
/// firmer (a blurred rim looked out of focus). Everything outside the parts
/// (the soft shadows: a muddy rim on dark) goes.
Pixels whiteGreen(Pixels logo) {
  final w = logo.width, h = logo.height;
  final out = Pixels(w, h, Uint8List.fromList(logo.rgba));
  HSVColor hsvAt(int i) => HSVColor.fromColor(Color.fromARGB(255, out.rgba[i], out.rgba[i + 1], out.rgba[i + 2]));
  bool green(HSVColor c) => c.hue >= 80 && c.hue <= 162 && c.saturation >= 0.2;
  bool teal(HSVColor c) => c.hue > 162 && c.hue <= 200 && c.saturation > 0.25;
  final cross = Uint8List(w * h), greens = Uint8List(w * h), teals = Uint8List(w * h);
  for (var p = 0; p < w * h; p++) {
    if (out.rgba[p * 4 + 3] == 0) continue;
    final c = hsvAt(p * 4);
    if (green(c) && c.hue < 129 && c.value >= 0.38 && c.saturation >= 0.3) cross[p] = 1;
    if (green(c)) greens[p] = 1;
    if (teal(c)) teals[p] = 1;
  }
  final nearCross = _grow(_bigPieces(cross, w, h), w, h, 3);
  bool crossAt(int p, HSVColor c) => nearCross[p] == 1 && green(c) && c.hue < 138;
  for (var p = 0; p < w * h; p++) {
    if (greens[p] == 1 && crossAt(p, hsvAt(p * 4))) greens[p] = 0;
  }
  // Each part closed (its creases and shine filled), without the specks of
  // the cross's shaded edges that look like the heart's green. The heart
  // (the biggest white piece) and the cross are closed wider: their shine
  // cuts deep into them, where the letters' gaps must stay open.
  Uint8List closed(Uint8List m, int r) => _shrink(_grow(m, w, h, r), w, h, r);
  final whites = _withoutSpecks(closed(greens, 4), w, h, 500);
  final heart = Uint8List(w * h);
  {
    final (piece, sizes) = _pieces(whites, w, h);
    final biggest = sizes.indexOf(sizes.fold(0, math.max));
    for (var p = 0; p < w * h; p++) {
      if (piece[p] == biggest) heart[p] = 1;
    }
  }
  final heartClosed = closed(heart, 8);
  final tealPart = closed(teals, 4);
  final crossPart = Uint8List(w * h);
  for (var p = 0; p < w * h; p++) {
    if (out.rgba[p * 4 + 3] > 0 && crossAt(p, hsvAt(p * 4))) crossPart[p] = 1;
  }
  final crossClosed = closed(crossPart, 6);
  // Inside a part (2 pixels in from its outline), every pixel is solid: what
  // was half see-through round the shine or a crease would show the navy
  // through, a dark ring. Only the outline keeps its soft edge.
  final whole = Uint8List(w * h);
  for (var p = 0; p < w * h; p++) {
    whole[p] = whites[p] | heartClosed[p] | tealPart[p] | crossClosed[p];
  }
  final inside = _shrink(whole, w, h, 2);
  for (var p = 0; p < w * h; p++) {
    final i = p * 4;
    final alpha = out.rgba[i + 3];
    final hsv = hsvAt(i);
    Color? colour;
    var solid = inside[p] == 1;
    if (crossPart[p] == 1) {
      colour = liftCross(hsv);
    } else if (tealPart[p] == 1) {
      // 'Pro' lifted; its creases a lighter teal than they were.
      solid |= teals[p] == 0;
      final c = teal(hsv) ? hsv : HSVColor.fromAHSV(1, 186, 0.7, hsv.value);
      colour = c.withValue(math.min(1.0, 0.45 + c.value * 0.6)).withSaturation(c.saturation * 0.85).toColor();
    } else if (whites[p] == 1 || heartClosed[p] == 1) {
      solid |= greens[p] == 0;
      colour = Colors.white;
    } else if (crossClosed[p] == 1) {
      solid = true;
      colour = liftCross(hsv);
    }
    if (colour == null) {
      out.rgba[i + 3] = 0; // the shadows
      continue;
    }
    // Made solid (a crease, the shine, what was half see-through round
    // them): over white, as the light page shows it. The shine was
    // see-through (lighter than the paper), so it comes out white.
    final cover = solid ? alpha / 255 : 1.0;
    int over(double c) => (c * 255 * cover + 255 * (1 - cover)).round();
    out.rgba[i] = over(colour.r);
    out.rgba[i + 1] = over(colour.g);
    out.rgba[i + 2] = over(colour.b);
    // The outline's soft edge, firmer: the faintest of it goes, the rest
    // comes up toward solid.
    out.rgba[i + 3] = solid ? 255 : (((alpha / 255 - 0.05) / 0.8).clamp(0.0, 1.0) * 255).round();
  }
  return out;
}

/// The cross on dark: its green brighter and its shading pressed together
/// (the creases were near black on the navy), its hue as it is.
Color liftCross(HSVColor c) =>
    c.withValue(math.min(1.0, 0.42 + c.value * 0.62)).withSaturation(math.min(1.0, c.saturation * 0.95)).toColor();

/// Draws [image] into a [width] x [height] picture by [place]; [background]
/// fills it first.
Future<ui.Image> render(int width, int height, void Function(Canvas c, Size size) place, {Color? background}) {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  if (background != null) canvas.drawColor(background, BlendMode.src);
  place(canvas, Size(width.toDouble(), height.toDouble()));
  return recorder.endRecording().toImage(width, height);
}

void drawInto(Canvas canvas, ui.Image image, Rect to) => canvas.drawImageRect(
      image,
      Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
      to,
      Paint()..filterQuality = FilterQuality.high,
    );

/// [image] made [width] x [height] cleanly: halved a step at a time, then
/// the last step, so the letters' thin strokes stay sharp rather than smear
/// as they do shrunk many times over at once.
Future<ui.Image> shrink(ui.Image image, int width, int height) async {
  var current = image;
  while (current.width >= width * 2 && current.height >= height * 2) {
    final from = current;
    current = await render((from.width / 2).round(), (from.height / 2).round(), (c, s) => drawInto(c, from, Offset.zero & s));
  }
  final last = current;
  return render(width, height, (c, s) => drawInto(c, last, Offset.zero & s));
}

Future<void> save(String path, ui.Image image, {bool opaque = false}) async {
  final file = File(path)..parent.createSync(recursive: true);
  final data = (await image.toByteData(format: ui.ImageByteFormat.rawStraightRgba))!.buffer.asUint8List();
  // App Store icons may not have an alpha channel: plain RGB for those.
  file.writeAsBytesSync(encodePng(Pixels(image.width, image.height, data), alpha: !opaque));
}

/// [image] as WebP: quality 90 with its transparency exact, a quarter of
/// the PNG's size with no visible change. Through cwebp (brew install webp).
Future<void> saveWebp(String path, ui.Image image) async {
  final png = '$path.png';
  await save(png, image);
  final result = await Process.run(
      'cwebp', ['-quiet', '-q', '90', '-alpha_q', '100', '-m', '6', '-sharp_yuv', png, '-o', path]);
  File(png).deleteSync();
  if (result.exitCode != 0) throw Exception('cwebp could not make $path: ${result.stderr}');
}

Uint8List encodePng(Pixels p, {bool alpha = true}) {
  final raw = BytesBuilder();
  for (var y = 0; y < p.height; y++) {
    raw.addByte(0);
    for (var x = 0; x < p.width; x++) {
      final i = p.at(x, y);
      raw.add(p.rgba.sublist(i, i + (alpha ? 4 : 3)));
    }
  }
  final out = BytesBuilder()..add([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
  void chunk(String type, List<int> data) {
    final body = [...type.codeUnits, ...data];
    out
      ..add(_u32(data.length))
      ..add(body)
      ..add(_u32(_crc(body)));
  }

  chunk('IHDR', [..._u32(p.width), ..._u32(p.height), 8, alpha ? 6 : 2, 0, 0, 0]);
  chunk('IDAT', ZLibEncoder(level: 9).convert(raw.toBytes()));
  chunk('IEND', []);
  return out.toBytes();
}

List<int> _u32(int v) => [(v >> 24) & 255, (v >> 16) & 255, (v >> 8) & 255, v & 255];

final _crcTable = List<int>.generate(256, (n) {
  var c = n;
  for (var k = 0; k < 8; k++) {
    c = (c & 1) != 0 ? 0xEDB88320 ^ (c >> 1) : c >> 1;
  }
  return c;
});

int _crc(List<int> bytes) {
  var c = 0xFFFFFFFF;
  for (final b in bytes) {
    c = _crcTable[(c ^ b) & 0xFF] ^ (c >> 8);
  }
  return c ^ 0xFFFFFFFF;
}

/// The pixels of every shape (joined, at least faintly opaque) whose box
/// [keep] takes. The mark and the name share columns (the slanted 'H', the
/// tagline's rule), and the icon's tile frames its mark, so a straight cut
/// won't do.
Uint8List shapesWhere(Pixels p, bool Function(Rect box) keep) {
  final w = p.width, h = p.height;
  final shape = Int32List(w * h)..fillRange(0, w * h, -1);
  final mask = Uint8List(w * h);
  bool solid(int q) => p.rgba[q * 4 + 3] >= 8;
  var next = 0;
  for (var start = 0; start < w * h; start++) {
    if (shape[start] != -1 || !solid(start)) continue;
    final members = <int>[start];
    shape[start] = next;
    var left = w, right = 0, top = h, bottom = 0;
    for (var k = 0; k < members.length; k++) {
      final q = members[k], x = q % w, y = q ~/ w;
      left = math.min(left, x);
      right = math.max(right, x);
      top = math.min(top, y);
      bottom = math.max(bottom, y);
      for (var dy = -1; dy <= 1; dy++) {
        for (var dx = -1; dx <= 1; dx++) {
          final nx = x + dx, ny = y + dy;
          if (nx < 0 || ny < 0 || nx >= w || ny >= h) continue;
          final n = ny * w + nx;
          if (shape[n] != -1 || !solid(n)) continue;
          shape[n] = next;
          members.add(n);
        }
      }
    }
    if (keep(Rect.fromLTRB(left.toDouble(), top.toDouble(), right + 1.0, bottom + 1.0))) {
      for (final q in members) {
        mask[q] = 1;
      }
    }
    next++;
  }
  return mask;
}

/// [mask]'s joined pieces (side by side, not corner to corner): each pixel's
/// piece (-1 outside [mask]) and each piece's size.
(Int32List, List<int>) _pieces(Uint8List mask, int w, int h) {
  final piece = Int32List(w * h)..fillRange(0, w * h, -1);
  final sizes = <int>[];
  for (var start = 0; start < w * h; start++) {
    if (mask[start] == 0 || piece[start] != -1) continue;
    final members = <int>[start];
    piece[start] = sizes.length;
    for (var k = 0; k < members.length; k++) {
      final q = members[k], x = q % w, y = q ~/ w;
      for (final (dx, dy) in [(1, 0), (-1, 0), (0, 1), (0, -1)]) {
        final nx = x + dx, ny = y + dy;
        if (nx < 0 || ny < 0 || nx >= w || ny >= h) continue;
        final n = ny * w + nx;
        if (mask[n] == 0 || piece[n] != -1) continue;
        piece[n] = sizes.length;
        members.add(n);
      }
    }
    sizes.add(members.length);
  }
  return (piece, sizes);
}

/// [mask] with only its big joined pieces, each at least a fifth the size of
/// the biggest: the cross, without the specks of the heart's highlights.
Uint8List _bigPieces(Uint8List mask, int w, int h) {
  final (piece, sizes) = _pieces(mask, w, h);
  final biggest = sizes.fold(0, math.max);
  final out = Uint8List(w * h);
  for (var q = 0; q < w * h; q++) {
    if (piece[q] != -1 && sizes[piece[q]] * 5 >= biggest) out[q] = 1;
  }
  return out;
}

/// [mask] grown by [r] every way (a square), in two passes.
Uint8List _grow(Uint8List mask, int w, int h, int r) {
  Uint8List pass(Uint8List m, bool rows) {
    final out = Uint8List(w * h);
    final lines = rows ? h : w, length = rows ? w : h;
    int index(int line, int i) => rows ? line * w + i : i * w + line;
    for (var line = 0; line < lines; line++) {
      final sums = List<int>.filled(length + 1, 0);
      for (var i = 0; i < length; i++) {
        sums[i + 1] = sums[i] + m[index(line, i)];
      }
      for (var i = 0; i < length; i++) {
        final a = math.max(0, i - r), b = math.min(length, i + r + 1);
        if (sums[b] - sums[a] > 0) out[index(line, i)] = 1;
      }
    }
    return out;
  }

  return pass(pass(mask, true), false);
}

/// [mask] shrunk by [r] pixels each way: [_grow] of what's outside it.
Uint8List _shrink(Uint8List mask, int w, int h, int r) {
  final outside = Uint8List(w * h);
  for (var i = 0; i < mask.length; i++) {
    outside[i] = 1 - mask[i];
  }
  final grown = _grow(outside, w, h, r);
  for (var i = 0; i < grown.length; i++) {
    grown[i] = 1 - grown[i];
  }
  return grown;
}

/// [mask] without its pieces smaller than [size] pixels.
Uint8List _withoutSpecks(Uint8List mask, int w, int h, int size) {
  final (piece, sizes) = _pieces(mask, w, h);
  final out = Uint8List(w * h);
  for (var q = 0; q < w * h; q++) {
    if (piece[q] != -1 && sizes[piece[q]] >= size) out[q] = 1;
  }
  return out;
}

/// [p] with only the pixels in [mask].
Pixels only(Pixels p, Uint8List mask) {
  final out = Pixels(p.width, p.height, Uint8List.fromList(p.rgba));
  for (var q = 0; q < mask.length; q++) {
    if (mask[q] == 0) out.rgba.fillRange(q * 4, q * 4 + 4, 0);
  }
  return out;
}

/// For Android's status bar, which takes only the alpha: [p]'s colour in
/// solid white, and what's white or pale in it (the runner, the glow under
/// the cross) see-through, softly at the edges.
Pixels silhouette(Pixels p) {
  final out = Pixels.blank(p.width, p.height);
  final px = p.rgba;
  for (var i = 0; i < px.length; i += 4) {
    // Coloured (far enough from white) and solid (the glow is faint).
    final colour = (255 - math.min(px[i], math.min(px[i + 1], px[i + 2]))) / 255;
    final solid = ((px[i + 3] / 255 - 0.55) / 0.25).clamp(0.0, 1.0);
    out.rgba.fillRange(i, i + 3, 255);
    out.rgba[i + 3] = (((colour - 0.12) / 0.13).clamp(0.0, 1.0) * solid * 255).round();
  }
  return out;
}

/// One logo's pictures: the whole logo and the mark (the heart alone), each
/// also for dark backgrounds, and the mark as Android's silhouette.
class LogoPictures {
  final ui.Image logo, logoOnDark, mark, markOnDark, markSilhouette;

  LogoPictures(this.logo, this.logoOnDark, this.mark, this.markOnDark, this.markSilhouette);

  double get aspectRatio => logo.width / logo.height;

  /// The bar's logo (HealthProBarLogo) width at its height.
  int get barWidth => (HealthProBarLogo.height * aspectRatio).ceil();
}

/// The logo at [path] off its paper, specks dropped, and [whiten]ed for dark
/// backgrounds. The heart (the mark) is left of the emptiest column between
/// 28% and 40% across (the gap before the 'H'); the name is right of it.
Future<LogoPictures> makeLogo(String path, Pixels Function(Pixels) whiten) async {
  final raw = await load(path);
  final source = liftOffPaper(raw, paperOf(raw));
  final w = source.width, h = source.height;
  final kept = shapesWhere(source, (box) => box.width * box.height >= 6);
  var split = (w * 0.28).round(), least = 1 << 30;
  for (var x = split; x < w * 0.4; x++) {
    var sum = 0;
    for (var y = 0; y < h; y++) {
      if (kept[y * w + x] == 1) sum += source.rgba[source.at(x, y) + 3];
    }
    if (sum < least) (least, split) = (sum, x);
  }
  final mark = Uint8List(w * h);
  for (var q = 0; q < kept.length; q++) {
    mark[q] = q % w < split ? kept[q] : 0;
  }
  // The logo as it is in the brand file (the user's call: the heart full
  // size, its soft shadows kept).
  final all = only(source, kept).bounds();
  final pad = (all.height * 0.06).roundToDouble();
  final logoBox = Rect.fromLTRB(all.left - pad, all.top - pad, all.right + pad, all.bottom + pad);

  final logo = only(source, kept).crop(logoBox);
  final logoOnDark = whiten(only(source, kept)).crop(logoBox);

  // The mark, in a square a little bigger than the heart.
  final markOnly = only(source, mark);
  final markBox = markOnly.bounds();
  final side = math.max(markBox.width, markBox.height) * 1.06;
  final markSquare = Rect.fromCenter(center: markBox.center, width: side, height: side);
  final markPixels = markOnly.crop(markSquare);
  final markOnDark = whiten(markOnly).crop(markSquare);

  final pictures = LogoPictures(await logo.toImage(), await logoOnDark.toImage(), await markPixels.toImage(),
      await markOnDark.toImage(), await silhouette(markPixels).toImage());
  // ignore: avoid_print
  print('$path: logo ${logo.width} x ${logo.height} (aspect ${pictures.aspectRatio.toStringAsFixed(4)}), '
      'mark ${markPixels.width} x ${markPixels.height}, bar logo ${pictures.barWidth} x ${HealthProBarLogo.height.round()}');
  return pictures;
}

void main() {
  testWidgets('brand images', (tester) async {
    await tester.runAsync(() async {
      final original = await makeLogo(logoSource, whiteNavy);
      final green = await makeLogo(greenLogoSource, whiteGreen);
      if ((HealthProLogo.aspectRatio - green.aspectRatio).abs() > 1e-6) {
        throw Exception('Update HealthProLogo.aspectRatio, web/index.html and LaunchScreen.storyboard to the size above.');
      }
      // The bar's logo (HealthProBarLogo): the whole logo (the heart and the
      // name side by side), made at the one size it shows, 1x to 3x. Also for
      // dark backgrounds (the welcome page's footer).
      if (HealthProBarLogo.width != green.barWidth) {
        throw Exception('Update HealthProBarLogo.width to ${green.barWidth}.');
      }

      // The app icons: the original's mark.
      final markImage = original.mark;
      final markSilhouetteImage = original.markSilhouette;
      const barH = HealthProBarLogo.height;

      /// The whole logo [width] wide: as it is in the brand file, or with
      /// 'Health' white for [dark] backgrounds.
      Future<ui.Image> logoAt(double width, {bool dark = false, Color? background}) {
        final logo = green;
        final h = (width / logo.aspectRatio).round();
        return render(width.round(), h, (c, s) => drawInto(c, dark ? logo.logoOnDark : logo.logo, Offset.zero & s),
            background: background);
      }

      /// The mark (or [image]) in a [size] square, [scale] of its side, on
      /// [background].
      Future<ui.Image> markAt(int size, {double scale = 1, Color? background, ui.Image? image}) =>
          render(size, size, (c, s) {
            final d = s.width * scale;
            drawInto(c, image ?? markImage, Rect.fromCenter(center: s.center(Offset.zero), width: d, height: d));
          }, background: background);

      /// How a link to the website shows when shared (index.html's og:image):
      /// the green logo (the Welcome page's, always light) on its mint-white, in its soft green and
      /// gold glows, 1200 x 630 as WhatsApp and Facebook show it.
      Future<ui.Image> sharePicture() => render(1200, 630, (c, s) {
            void glow(Offset centre, double radius, Color colour) => c.drawCircle(
                centre,
                radius,
                Paint()
                  ..shader = RadialGradient(colors: [colour, colour.withValues(alpha: 0)])
                      .createShader(Rect.fromCircle(center: centre, radius: radius)));
            glow(Offset(s.width * 0.84, s.height * 0.18), 460, WelcomeColors.blue.withValues(alpha: 0.14));
            glow(Offset(s.width * 0.14, s.height * 0.92), 420, WelcomeColors.gold.withValues(alpha: 0.2));
            const width = 760.0;
            drawInto(c, green.logo,
                Rect.fromCenter(center: s.center(Offset.zero), width: width, height: width / green.aspectRatio));
          }, background: WelcomeColors.cream);

      final preview = Platform.environment['PREVIEW'];
      if (preview != null) {
        await save('$preview/share.png', await sharePicture(), opaque: true);
        final photoCodec = await ui.instantiateImageCodec(File('assets/auth/background.jpg').readAsBytesSync());
        final photo = (await photoCodec.getNextFrame()).image;
        Future<ui.Image> onPhoto(double logoWidth) async {
          final logo = await logoAt(logoWidth, dark: true);
          return render(1350, 560, (c, s) {
            final crop = Rect.fromLTWH(0, 0, photo.width.toDouble(), photo.width * 560 / 1350);
            c.drawImageRect(photo, crop, Offset.zero & s, Paint()..filterQuality = FilterQuality.high);
            c.drawRect(Offset.zero & s, Paint()..color = navy.withValues(alpha: 0.35));
            c.drawImage(logo, const Offset(190, 95), Paint());
          });
        }
        await save('$preview/on_photo.png', await onPhoto(790));
        await save('$preview/logo_light.png', await logoAt(900, background: Colors.white));
        await save('$preview/logo_dark.png', await logoAt(900, dark: true, background: navy));
        // The sizes the side menu shows it at (54 tall), at 1x and 2x.
        final menu = 54 * HealthProLogo.aspectRatio;
        await save('$preview/menu_1x.png', await logoAt(menu, background: Colors.white));
        await save('$preview/menu_2x.png', await logoAt(menu * 2, background: Colors.white));
        await save('$preview/menu_dark_2x.png', await logoAt(menu * 2, dark: true, background: navy));
        await save('$preview/menu_dark_1x.png', await logoAt(menu, dark: true, background: navy));
        // Close up on dark, 2x: the heart, where its outline must read as one stroke.
        await save('$preview/heart_zoom.png', await render(800, 640, (c, s) {
          c.drawColor(navy, BlendMode.src);
          final l = green.logoOnDark;
          c.drawImageRect(l, Rect.fromLTWH(0, 0, 400, 320), Offset.zero & s, Paint());
        }));
        await save('$preview/mark_dark.png', await markAt(256, image: green.markOnDark, background: navy));
        await save('$preview/app_icon.png', await markAt(512, scale: 0.84, background: Colors.white), opaque: true);
        // Android's status bar and notification, tinted as the phone does.
        await save('$preview/notification_icon.png', await markAt(96, scale: 0.9, image: markSilhouetteImage, background: navy));
        await save('$preview/notification_icon_24.png', await markAt(24, scale: 0.9, image: markSilhouetteImage, background: navy));
        // The sign-in page's (96 tall) on its navy, at 2x.
        await save('$preview/sign_in_2x.png', await logoAt(192 * HealthProLogo.aspectRatio, dark: true, background: navy));
        // The footer's (HealthProBarLogo on dark: the green, the Welcome page
        // is always light) on its navy, at 2x.
        final barW = green.barWidth;
        await save('$preview/footer_2x.png', await render(barW * 2 + 80, (barH * 2).round() + 80, (c, s) {
          c.drawColor(navy, BlendMode.src);
          drawInto(c, green.logoOnDark, Rect.fromLTWH(40, 40, barW * 2.0, barH * 2));
        }));
        // Close up on dark, 3x: 'Pro' and the tagline, where the letters' holes show.
        await save('$preview/edge_zoom.png', await render(1500, 450, (c, s) {
          c.drawColor(navy, BlendMode.src);
          final l = green.logoOnDark;
          c.drawImageRect(l, Rect.fromLTWH(l.width * 0.55, l.height * 0.35, 500, 150), Offset.zero & s, Paint());
        }));
        return;
      }

      const images = 'assets/images';
      const app = '../../apps/health_pro_app';
      const res = '$app/android/app/src/main/res';
      const ios = '$app/ios/Runner/Assets.xcassets';

      // In the app (HealthProLogo, the splash too), in both themes: the logo
      // at the size it is in the brand file (about 150 tall at 3x, the most it
      // shows), the mark 512 square (it shows 54 tall at most); each also for
      // dark backgrounds.
      await saveWebp('$images/logo.webp', green.logo);
      await saveWebp('$images/logo_on_dark.webp', green.logoOnDark);
      await saveWebp('$images/mark.webp', await markAt(512, image: green.mark));
      await saveWebp('$images/mark_on_dark.webp', await markAt(512, image: green.markOnDark));
      // The bar's logo at exactly the pixels it covers on each screen
      // (Flutter picks 1x, 2x or 3x), so nothing shrinks it as it shows.
      final barW = green.barWidth;
      for (final k in [1, 2, 3]) {
        final at = k == 1 ? images : '$images/$k.0x';
        await saveWebp('$at/bar_logo.webp', await shrink(green.logo, barW * k, (barH * k).round()));
        await saveWebp('$at/bar_logo_on_dark.webp', await shrink(green.logoOnDark, barW * k, (barH * k).round()));
      }

      // Launch screens, 240 wide: the logo on white. The web's splash follows
      // the theme the app last opened in (HealthProSplash): its logo for the
      // dark too, on the app's navy.
      await saveWebp('$app/web/splash/logo.webp', await logoAt(720));
      await saveWebp('$app/web/splash/logo_on_dark.webp', await logoAt(720, dark: true));
      await save('$ios/LaunchBackground.imageset/LaunchBackground.png',
          await render(4, 512, (c, s) {}, background: HealthProSplash.lightBackground), opaque: true);
      for (final (dpi, scale) in [('mdpi', 1.0), ('hdpi', 1.5), ('xhdpi', 2.0), ('xxhdpi', 3.0), ('xxxhdpi', 4.0)]) {
        await save('$res/drawable-$dpi/splash_logo.png', await logoAt(240 * scale));
        // Android 12+: the mark in its 288dp icon, inside the 192dp circle.
        await save('$res/drawable-$dpi/splash_icon.png', await markAt((288 * scale).round(), scale: 0.5, image: green.mark));
        await save('$res/mipmap-$dpi/ic_launcher.png',
            await markAt((48 * scale).round(), scale: 0.86, background: Colors.white), opaque: true);
        // Push notifications: the heart in white, its cross see-through, in
        // a 24dp square (Android tints it; AndroidManifest.xml names it).
        await save('$res/drawable-$dpi/ic_notification.png',
            await markAt((24 * scale).round(), scale: 0.9, image: markSilhouetteImage));
      }
      for (final (suffix, scale) in [('', 1), ('@2x', 2), ('@3x', 3)]) {
        await save('$ios/LaunchImage.imageset/LaunchImage$suffix.png', await logoAt(240.0 * scale));
      }

      // App icons: the mark on white. iOS rounds them itself and wants no
      // transparency.
      for (final (name, size) in [
        ('20x20@1x', 20), ('20x20@2x', 40), ('20x20@3x', 60), ('29x29@1x', 29), ('29x29@2x', 58),
        ('29x29@3x', 87), ('40x40@1x', 40), ('40x40@2x', 80), ('40x40@3x', 120), ('60x60@2x', 120),
        ('60x60@3x', 180), ('76x76@1x', 76), ('76x76@2x', 152), ('83.5x83.5@2x', 167), ('1024x1024@1x', 1024),
      ]) {
        await save('$ios/AppIcon.appiconset/Icon-App-$name.png', await markAt(size, scale: 0.84, background: Colors.white),
            opaque: true);
      }
      // The web: home-screen icons (maskable keeps the mark inside the middle
      // 80%), and the favicon, the mark alone.
      for (final size in [192, 512]) {
        await save('$app/web/icons/Icon-$size.png', await markAt(size, scale: 0.84, background: Colors.white), opaque: true);
        await save('$app/web/icons/Icon-maskable-$size.png', await markAt(size, scale: 0.68, background: Colors.white),
            opaque: true);
      }
      await save('$app/web/favicon.png', await markAt(32));
      await save('$app/web/share.png', await sharePicture(), opaque: true);
    });
  });
}
