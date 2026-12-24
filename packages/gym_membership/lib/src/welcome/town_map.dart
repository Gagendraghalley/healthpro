import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:health_pro_core/health_pro_core.dart';

/// One of Bhutan's main towns the Welcome page's map flies into (the towns of
/// dzongkhagTowns): [lat], [lng] its centre, and its roads in
/// assets/welcome/town_[key].bin (made by tool/town_roads.py; keep the two
/// lists in step, a test checks).
class MapTown {
  final String key;

  /// As the page says it: "[name]'s most flexible fitness membership".
  final String name;
  final String dzongkhag;
  final double lat;
  final double lng;

  /// About how many metres across the map shows at the centre, on a wide screen.
  final double span;

  /// The one shown for its dzongkhag when only the dzongkhag is known (its
  /// largest town).
  final bool main;

  const MapTown(this.key, this.name, this.dzongkhag, this.lat, this.lng, {this.span = 2000, this.main = false});

  static const thimphu = MapTown('thimphu', 'Thimphu', 'Thimphu', 27.4728, 89.6393, span: 3000, main: true);

  static const all = [
    MapTown('bumthang', 'Bumthang', 'Bumthang', 27.549, 90.752, main: true),
    MapTown('chhukha', 'Chhukha', 'Chhukha', 27.100, 89.534),
    MapTown('phuentsholing', 'Phuentsholing', 'Chhukha', 26.852, 89.388, span: 2600, main: true),
    MapTown('gedu', 'Gedu', 'Chhukha', 26.922, 89.523),
    MapTown('dagana', 'Dagana', 'Dagana', 27.067, 89.876, main: true),
    MapTown('gasa', 'Gasa', 'Gasa', 27.907, 89.727, main: true),
    MapTown('haa', 'Haa', 'Haa', 27.367, 89.281, main: true),
    MapTown('lhuentse', 'Lhuentse', 'Lhuentse', 27.667, 91.184, main: true),
    MapTown('mongar', 'Mongar', 'Mongar', 27.275, 91.240, main: true),
    MapTown('paro', 'Paro', 'Paro', 27.431, 89.413, span: 2200, main: true),
    MapTown('pemagatshel', 'Pemagatshel', 'Pemagatshel', 27.038, 91.403, main: true),
    MapTown('punakha', 'Punakha', 'Punakha', 27.567, 89.864, main: true),
    MapTown('samdrup_jongkhar', 'Samdrup Jongkhar', 'Samdrup Jongkhar', 26.800, 91.505, main: true),
    MapTown('samtse', 'Samtse', 'Samtse', 26.899, 89.099, main: true),
    MapTown('sarpang', 'Sarpang', 'Sarpang', 26.864, 90.267),
    MapTown('gelephu', 'Gelephu', 'Sarpang', 26.870, 90.486, span: 2400, main: true),
    thimphu,
    MapTown('trashigang', 'Trashigang', 'Trashigang', 27.333, 91.553, main: true),
    MapTown('trashiyangtse', 'Trashiyangtse', 'Trashiyangtse', 27.611, 91.498, main: true),
    MapTown('trongsa', 'Trongsa', 'Trongsa', 27.500, 90.507, main: true),
    MapTown('tsirang', 'Tsirang', 'Tsirang', 27.008, 90.123, main: true),
    MapTown('wangdue', 'Wangdue', 'Wangdue Phodrang', 27.486, 89.899, main: true),
    MapTown('zhemgang', 'Zhemgang', 'Zhemgang', 27.217, 90.658, main: true),
  ];

  /// The town to show for [dzongkhag] (the area the page shows: chosen, or
  /// where the visitor is): of its towns, the one nearest [here] when they
  /// are within 30 km of it, else its main town. Thimphu while no
  /// dzongkhag is known.
  static MapTown pick({String? dzongkhag, LatLng? here}) {
    final towns = [for (final t in all) if (t.dzongkhag == dzongkhag) t];
    if (towns.isEmpty) return thimphu;
    if (here != null) {
      MapTown? nearest;
      var best = 30.0;
      for (final t in towns) {
        final km = distanceKm(here.latitude, here.longitude, t.lat, t.lng);
        if (km < best) {
          best = km;
          nearest = t;
        }
      }
      if (nearest != null) return nearest;
    }
    return towns.firstWhere((t) => t.main, orElse: () => towns.first);
  }

  /// [lat], [lng] as metres east and south of the centre.
  Offset metres(double lat, double lng) => Offset(
        (lng - this.lng) * 111320 * math.cos(this.lat * math.pi / 180),
        -(lat - this.lat) * 110540,
      );
}

/// One of a town's roads (or a river), as metres east and south of its centre.
class TownRoad {
  /// 0 main road, 1 road, 2 street, 3 track, 4 river.
  final int kind;

  /// x, y, x, y...
  final Float32List points;

  const TownRoad(this.kind, this.points);
}

/// A town's roads, as packed by tool/town_roads.py (its notes give the layout).
class TownRoads {
  /// The centre they were measured from.
  final double lat;
  final double lng;
  final List<TownRoad> roads;

  const TownRoads(this.lat, this.lng, this.roads);

  static const none = TownRoads(0, 0, []);

  factory TownRoads.parse(ByteData data) {
    final lat = data.getFloat64(0, Endian.little);
    final lng = data.getFloat64(8, Endian.little);
    final count = data.getUint32(16, Endian.little);
    var at = 20;
    final roads = <TownRoad>[];
    for (var i = 0; i < count; i++) {
      final kind = data.getUint8(at);
      final n = data.getUint16(at + 1, Endian.little);
      at += 3;
      final points = Float32List(n * 2);
      for (var j = 0; j < n * 2; j++) {
        points[j] = data.getInt16(at, Endian.little).toDouble();
        at += 2;
      }
      roads.add(TownRoad(kind, points));
    }
    return TownRoads(lat, lng, roads);
  }
}

/// A town's roads from OpenStreetMap, by [MapTown.key], each loaded once.
final townRoadsProvider = FutureProvider.family<TownRoads, String>((ref, key) async {
  final data = await rootBundle.load('packages/gym_membership/assets/welcome/town_$key.bin');
  return TownRoads.parse(data);
});
