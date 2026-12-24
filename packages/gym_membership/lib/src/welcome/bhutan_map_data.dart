import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'town_map.dart';

/// One of Bhutan's 20 dzongkhags on the Welcome page's map: its shape and
/// where its name goes, in the map's units.
class MapRegion {
  final String name;
  final ui.Path path;
  final ui.Offset label;

  MapRegion(this.name, this.path, this.label);

  ui.Rect get bounds => path.getBounds();
}

/// Bhutan as the Welcome page's map draws it (assets/welcome/bhutan_map.json,
/// made by tool/bhutan_map.py from Natural Earth's admin-1, public domain):
/// plate carrée, longitude scaled by cos(mid-latitude), about 1000 units
/// across the country. [project] puts any place on it the same way.
class BhutanMapData {
  /// The map's top left corner.
  final double lng0;
  final double lat0;

  /// Units a degree of latitude; a degree of longitude is [k] * [cos].
  final double k;
  final double cos;

  /// The whole map, padding included, in units.
  final ui.Size size;
  final Map<String, MapRegion> regions;

  BhutanMapData({required this.lng0, required this.lat0, required this.k, required this.cos, required this.size, required this.regions});

  factory BhutanMapData.parse(String json) {
    final data = jsonDecode(json) as Map<String, dynamic>;
    final regions = <String, MapRegion>{};
    for (final MapEntry(key: name, value: raw) in (data['regions'] as Map<String, dynamic>).entries) {
      final region = raw as Map<String, dynamic>;
      final at = (region['at'] as List).cast<num>();
      regions[name] = MapRegion(name, parseSvgPath(region['d'] as String), ui.Offset(at[0].toDouble(), at[1].toDouble()));
    }
    return BhutanMapData(
      lng0: (data['lng0'] as num).toDouble(),
      lat0: (data['lat0'] as num).toDouble(),
      k: (data['k'] as num).toDouble(),
      cos: (data['cos'] as num).toDouble(),
      size: ui.Size((data['w'] as num).toDouble(), (data['h'] as num).toDouble()),
      regions: regions,
    );
  }

  /// [lat], [lng] on the map.
  ui.Offset project(double lat, double lng) => ui.Offset((lng - lng0) * k * cos, (lat0 - lat) * k);

  /// Map units a metre (about 0.003: a unit is some 330 m).
  double get unitsPerMetre => k / 110540;

  ui.Rect get whole => ui.Offset.zero & size;

  /// The dzongkhag at [point] (map units), if any.
  String? regionAt(ui.Offset point) {
    for (final region in regions.values) {
      if (region.bounds.contains(point) && region.path.contains(point)) return region.name;
    }
    return null;
  }

  /// [town]'s streets on the map, one path for each kind (0 main road, 1 road,
  /// 2 street, 3 track, 4 river), from metres east and south of its centre.
  List<ui.Path> streets(MapTown town, TownRoads roads) {
    final centre = project(roads.lat, roads.lng);
    final sx = k * cos / (111320 * math.cos(roads.lat * math.pi / 180));
    final sy = k / 110540;
    final paths = List.generate(5, (_) => ui.Path());
    for (final road in roads.roads) {
      final p = road.points;
      if (p.length < 4) continue;
      final path = paths[road.kind.clamp(0, 4)];
      path.moveTo(centre.dx + p[0] * sx, centre.dy + p[1] * sy);
      for (var i = 2; i + 1 < p.length; i += 2) {
        path.lineTo(centre.dx + p[i] * sx, centre.dy + p[i + 1] * sy);
      }
    }
    return paths;
  }
}

/// The map of Bhutan, loaded once (kept here, not in the asset bundle's own
/// cache).
final bhutanMapProvider = FutureProvider<BhutanMapData>((ref) async {
  return BhutanMapData.parse(await rootBundle.loadString('packages/gym_membership/assets/welcome/bhutan_map.json', cache: false));
});

/// An SVG path's move, line and close commands (M m L l Z z), as the map's
/// builder writes them, as a path.
ui.Path parseSvgPath(String d) {
  final path = ui.Path();
  final tokens = RegExp(r'[MmLlZz]|-?(?:\d+\.?\d*|\.\d+)').allMatches(d).map((m) => m[0]!).toList();
  var command = 'M';
  var x = 0.0, y = 0.0, startX = 0.0, startY = 0.0;
  var i = 0;
  while (i < tokens.length) {
    final token = tokens[i];
    final letter = token.codeUnitAt(0);
    final isCommand = (letter >= 65 && letter <= 90) || (letter >= 97 && letter <= 122);
    if (isCommand) {
      command = token;
      i++;
      if (command == 'z' || command == 'Z') {
        path.close();
        x = startX;
        y = startY;
      }
      continue;
    }
    if (i + 1 >= tokens.length) break;
    final a = double.parse(tokens[i]), b = double.parse(tokens[i + 1]);
    i += 2;
    switch (command) {
      case 'M':
        x = a;
        y = b;
        path.moveTo(x, y);
        (startX, startY) = (x, y);
        command = 'L';
      case 'm':
        x += a;
        y += b;
        path.moveTo(x, y);
        (startX, startY) = (x, y);
        command = 'l';
      case 'L':
        x = a;
        y = b;
        path.lineTo(x, y);
      case 'l':
        x += a;
        y += b;
        path.lineTo(x, y);
    }
  }
  return path;
}

/// The camera's flight from [from] to [to] (map units), [t] of its time
/// through (0 to 1; eased in and out here): the width changes
/// logarithmically, so each step zooms by the same share, and the centre
/// moves by how far the zoom has got in width (not by time), so the target
/// never drifts out of the frame on the way in. Far apart and both close up,
/// it draws back over the two first (through [over]), each leg eased.
ui.Rect flightAt(ui.Rect from, ui.Rect to, double t, {ui.Rect? over}) {
  if (over != null) {
    return t < 0.5 ? flightAt(from, over, t * 2) : flightAt(over, to, t * 2 - 1);
  }
  final e = t < 0.5 ? 4 * t * t * t : 1 - math.pow(-2 * t + 2, 3) / 2;
  final w0 = from.width, w1 = to.width;
  final aspect = from.height / from.width;
  final w = w0 * math.pow(w1 / w0, e);
  final p = (w0 - w1).abs() < 1e-6 ? e : ((w0 - w) / (w0 - w1)).clamp(0.0, 1.0);
  final centre = ui.Offset.lerp(from.center, to.center, p)!;
  return ui.Rect.fromCenter(center: centre, width: w, height: w * aspect);
}

/// Whether the flight from [from] to [to] should draw back over the two
/// first, and the view it passes through: when they are far apart for how
/// close each is.
ui.Rect? flightOver(ui.Rect from, ui.Rect to) {
  final apart = (from.center - to.center).distance;
  final widest = math.max(from.width, to.width);
  if (apart < widest * 0.8) return null;
  final w = math.max(widest, apart * 1.6);
  final aspect = from.height / from.width;
  return ui.Rect.fromCenter(center: ui.Offset.lerp(from.center, to.center, 0.5)!, width: w, height: w * aspect);
}
