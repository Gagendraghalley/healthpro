import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show PathMetric;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:health_pro_core/health_pro_core.dart';

/// One of Bhutan's main towns the Welcome page has a map of (the towns of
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

/// The visitor's town at night (the user's call, after cult.fit's map; the
/// town nearest them, the user's call, and in the top's greens): its real
/// streets laid flat and tipped back into the distance, deep green with the
/// roads lighter green, the main roads lightest with a lime light down them;
/// a glossy pin standing on every one of [places] there, at the spot it was
/// registered at, smaller the farther off, and a large one with Health Pro's
/// heart over the town's centre. The map draws back from the town until
/// every one of [focus] is on it (the user's call: every place registered in
/// the area the page shows gets its pin).
/// [caption] over the near end, where the map fades to deep green. The map
/// settles into place and the pins drop in, one after another, once [shown]
/// (again when the town changes), the caption rising in under them; on each
/// [beat] a ring spreads out under the large pin, and the town lives a step
/// on: the view sways a little, light traffic runs down the main roads, the
/// street lights twinkle and the glow over the centre breathes. Still with
/// Reduce motion.
class TownMap extends ConsumerStatefulWidget {
  final MapTown town;
  final List<Venue> places;

  /// The places the map must show, all of them (those of the area the page
  /// shows); the rest of [places] get a pin when they fall on it.
  final List<Venue> focus;

  final bool shown;
  final int beat;

  /// A near pin's width; those farther off are smaller.
  final double pinSize;

  final void Function(Venue place) onPlace;
  final VoidCallback onCentre;

  /// The words, given the places that got a pin (those on the map as it is
  /// drawn), so what they count is what the map shows.
  final Widget Function(List<Venue> pinned) caption;

  /// The [caption] at the left, over the map fading into the night there,
  /// and the town to its right (a low band, on a computer); else under it.
  final bool aside;

  const TownMap({
    super.key,
    required this.town,
    required this.places,
    this.focus = const [],
    required this.shown,
    required this.beat,
    required this.pinSize,
    required this.onPlace,
    required this.onCentre,
    required this.caption,
    this.aside = false,
  });

  @override
  ConsumerState<TownMap> createState() => _TownMapState();
}

class _TownMapState extends ConsumerState<TownMap> with TickerProviderStateMixin {
  _Streets? _streets;

  /// The town's heartbeat, on each of the page's beats once shown: light
  /// running out from the centre down the main roads, and the large pin
  /// beating twice. Just under a beat long, so the page comes to rest
  /// between them.
  late final _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800));

  /// The town's slow life, a glide on each beat (shorter than the beat, so
  /// the page rests between): the view's sway, the traffic, the street lights.
  late final _glide = AnimationController(vsync: this, duration: const Duration(milliseconds: 1700), value: 1);
  late final _drift = _BeatDrift(_glide, () => widget.beat);

  /// Where the mouse is over the map, for the soft light that follows it.
  final _mouse = ValueNotifier<Offset?>(null);

  @override
  void didUpdateWidget(TownMap old) {
    super.didUpdateWidget(old);
    if (old.beat != widget.beat && widget.shown && !reduceMotion(context)) {
      _pulse.forward(from: 0);
      _glide.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    _glide.dispose();
    _mouse.dispose();
    super.dispose();
  }

  _Streets _streetsFor(_View view, List<TownRoad> roads) {
    final kept = _streets;
    if (kept != null &&
        kept.size == view.size &&
        kept.scale == view.scale &&
        kept.origin == view.origin &&
        identical(kept.roads, roads)) {
      return kept;
    }
    return _streets = _Streets.draw(view, roads);
  }

  /// How far down the map pins may stand, the words under it: so far down
  /// it, and this far clear of the bottom at least.
  static const _clearOfWords = 0.62;
  static const _wordsRoom = 190.0;

  /// How much of the map's width the words take, standing aside.
  static const _wordsAside = 0.5;

  /// Whether a pin of [size] standing at [x], [y] is on the map: clear of
  /// its edges, and of the caption (above it, or right of it [TownMap.aside]).
  bool _onMap(_View view, double x, double y, double size) {
    final box = view.size;
    if (widget.aside) {
      return x >= box.width * _wordsAside + size && x <= box.width - size && y >= size * 2 && y <= box.height - 30;
    }
    return x >= size &&
        x <= box.width - size &&
        y >= size * 2 &&
        y <= math.min(box.height * _clearOfWords, box.height - _wordsRoom);
  }

  /// How the map is seen: the town's own span over its centre while every
  /// one of [TownMap.focus] is on it; else centred among them and the town's
  /// centre, drawn back a step at a time until they all are (to some 90
  /// times the span).
  _View _viewFor(Size size) {
    final town = widget.town;
    final spots = [for (final v in widget.focus) if (v.hasLocation) town.metres(v.latitude!, v.longitude!)];
    bool fits(_View view) => spots.every((m) {
          final (x, y, w) = view.project(m.dx, m.dy);
          return w >= 0.3 && _onMap(view, x, y, widget.pinSize * 1.3);
        });
    var view = _View.of(size, town.span, aside: widget.aside);
    if (fits(view)) return view;
    var box = Rect.fromPoints(Offset.zero, Offset.zero);
    for (final m in spots) {
      box = box.expandToInclude(Rect.fromPoints(m, m));
    }
    var span = town.span;
    for (var i = 0; i < 40; i++) {
      view = _View.of(size, span, origin: box.center, fitted: true, aside: widget.aside);
      if (fits(view)) break;
      span *= 1.12;
    }
    return view;
  }

  /// Where each place's pin stands, and how large: the far ones first, so
  /// the near ones stand in front. Every place on the map gets one: one that
  /// would cover another, or the large pin, is moved just clear of it, as
  /// near its own spot as it can be. None off the map or under the caption.
  List<({Venue place, Offset at, double size})> _pins(_View view, Offset centre) {
    final pins = <({Venue place, Offset at, double size})>[];
    final places = [...widget.places.where((v) => v.hasLocation)]..sort((a, b) => a.id.compareTo(b.id));
    bool free(Offset at, double size) =>
        (at - centre).distance >= widget.pinSize * 1.6 &&
        !pins.any((p) => (p.at - at).distance < (p.size + size) * 0.5);
    for (final place in places) {
      final m = widget.town.metres(place.latitude!, place.longitude!);
      final (x, y, w) = view.project(m.dx, m.dy);
      if (w < 0.3) continue;
      final size = (widget.pinSize / w).clamp(widget.pinSize * 0.55, widget.pinSize * 1.3);
      if (!_onMap(view, x, y, size)) continue;
      var at = Offset(x, y);
      // Rings around its spot, wider each time, flattened like the map.
      search:
      for (var ring = 0; ring <= 6; ring++) {
        final steps = ring == 0 ? 1 : 8 * ring;
        for (var k = 0; k < steps; k++) {
          final a = 2 * math.pi * k / steps;
          final spot = Offset(x, y) + Offset(math.cos(a), math.sin(a) * 0.6) * (size * 0.8 * ring);
          if (_onMap(view, spot.dx, spot.dy, size) && free(spot, size)) {
            at = spot;
            break search;
          }
        }
      }
      pins.add((place: place, at: at, size: size));
    }
    return pins..sort((a, b) => a.at.dy.compareTo(b.at.dy));
  }

  @override
  Widget build(BuildContext context) {
    final town = widget.town;
    final roads = ref.watch(townRoadsProvider(town.key)).valueOrNull?.roads ?? const <TownRoad>[];
    // Each place's kind (Gym, Swimming...), as the team set it up in Service types.
    final types = {for (final t in ref.watch(venueTypesProvider).valueOrNull ?? const <VenueType>[]) t.key: t};
    final still = reduceMotion(context);
    final scrollable = Scrollable.maybeOf(context);
    return LayoutBuilder(
      builder: (context, box) {
        final view = _viewFor(box.biggest);
        final streets = _streetsFor(view, roads);
        final (cx, cy, _) = view.project(0, 0);
        final centre = Offset(cx, cy);
        final big = widget.pinSize * 2;
        final pins = _pins(view, centre);
        // However many there are, they're all down within a second or so.
        final step = pins.isEmpty ? Motion.stagger : Motion.stagger * math.min(1.0, 16 / pins.length);
        Widget pin(Offset at, double size, Widget child) => Positioned(
              left: at.dx - size / 2,
              top: at.dy - size / 2 * _PinPainter.tipAt,
              width: size,
              height: size / 2 * (_PinPainter.tipAt + 0.4),
              child: child,
            );
        return MouseRegion(
          onHover: (event) => _mouse.value = event.localPosition,
          onExit: (_) => _mouse.value = null,
          child: ClipRect(
            child: Stack(
              fit: StackFit.expand,
              children: [
                const ColoredBox(color: _Night.ground),
                // A little deeper than the page: it drifts against the scroll.
                Flow(
                  delegate: _Parallax(scrollable: scrollable, item: context, shift: still ? 0 : 18),
                  children: [
                    AnimatedScale(
                      scale: widget.shown || still ? 1.04 : 1.12,
                      duration: Motion.of(context, const Duration(milliseconds: 1800)),
                      curve: Motion.ease,
                      // A new town (or the same drawn back to take in more places)
                      // fades in over the last, its pins dropping in again.
                      child: _Sway(
                        drift: _drift,
                        child: AnimatedSwitcher(
                          duration: Motion.of(context, Motion.card),
                          child: Stack(
                            key: ValueKey((town.key, view.scale, view.origin)),
                            fit: StackFit.expand,
                            children: [
                              RepaintBoundary(child: CustomPaint(painter: _MapPainter(streets))),
                              // The town's life: its traffic, street lights and the glow over its centre.
                              IgnorePointer(
                                child: RepaintBoundary(
                                  child: CustomPaint(painter: _LifePainter(streets, _drift, centre: centre, glow: big * 1.8)),
                                ),
                              ),
                              IgnorePointer(
                                child: RepaintBoundary(child: CustomPaint(painter: _PulsePainter(streets, _pulse))),
                              ),
                              // The near end fades into deep green under the words.
                              IgnorePointer(child: _NearFade(aside: widget.aside)),
                              Positioned(
                                left: centre.dx - big * 2,
                                top: centre.dy - big * 0.4,
                                width: big * 4,
                                height: big * 0.8,
                                child: _Ripple(beat: widget.beat, shown: widget.shown),
                              ),
                              for (final (i, p) in pins.indexed)
                                pin(
                                  p.at,
                                  p.size,
                                  _Drop(
                                    shown: widget.shown,
                                    delay: const Duration(milliseconds: 500) + step * i,
                                    child: _Pin(
                                      label: p.place.name,
                                      kind: types[p.place.type]?.name,
                                      icon: VenueTypeIcons.of(types[p.place.type]?.icon ?? VenueTypeIcons.fallback),
                                      tint: types[p.place.type]?.colorOr(_Night.ink) ?? _Night.ink,
                                      onTap: () => widget.onPlace(p.place),
                                    ),
                                  ),
                                ),
                              pin(
                                centre,
                                big,
                                _Drop(
                                  shown: widget.shown,
                                  delay: const Duration(milliseconds: 250),
                                  child: _Heartbeat(
                                    pulse: _pulse,
                                    child: _Pin(label: 'Find services in ${town.name}', centre: true, onTap: widget.onCentre),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                // The light that follows the mouse.
                IgnorePointer(child: CustomPaint(painter: _SpotPainter(_mouse))),
                // The words rise in as the map settles: at its left, or under it.
                Align(
                  alignment: widget.aside ? Alignment.centerLeft : Alignment.bottomCenter,
                  child: FractionallySizedBox(
                    widthFactor: widget.aside ? _wordsAside : null,
                    child: AnimatedSlide(
                      offset: widget.shown || still ? Offset.zero : Offset(0, widget.aside ? 0.12 : 0.25),
                      duration: Motion.of(context, const Duration(milliseconds: 1100)),
                      curve: Motion.ease,
                      child: AnimatedOpacity(
                        opacity: widget.shown || still ? 1 : 0,
                        duration: Motion.of(context, const Duration(milliseconds: 900)),
                        curve: Motion.ease,
                        child: widget.caption([for (final p in pins) p.place]),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  right: 14,
                  bottom: 8,
                  child: Text(
                    '© OpenStreetMap contributors',
                    style: TextStyle(fontSize: 10, color: Colors.white.withValues(alpha: 0.42), letterSpacing: 0.2),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// The map fading into the night under the words: its near end, or its
/// left side when they stand [aside].
class _NearFade extends StatelessWidget {
  final bool aside;

  const _NearFade({required this.aside});

  @override
  Widget build(BuildContext context) {
    if (aside) {
      return DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              _Night.ground.withValues(alpha: 0.97),
              _Night.ground.withValues(alpha: 0.86),
              _Night.ground.withValues(alpha: 0.4),
              _Night.ground.withValues(alpha: 0),
            ],
            stops: const [0, 0.3, 0.46, 0.62],
          ),
        ),
      );
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            _Night.ground.withValues(alpha: 0),
            _Night.ground.withValues(alpha: 0.7),
            _Night.ground.withValues(alpha: 0.95),
          ],
          stops: const [0.5, 0.78, 1],
        ),
      ),
    );
  }
}

/// Moves the map up to [shift] pixels against the page's scroll: down when
/// it's high on the screen, up when it's low, level in the middle.
class _Parallax extends FlowDelegate {
  final ScrollableState? scrollable;
  final BuildContext item;
  final double shift;

  _Parallax({required this.scrollable, required this.item, required this.shift}) : super(repaint: scrollable?.position);

  @override
  void paintChildren(FlowPaintingContext context) {
    var dy = 0.0;
    final viewport = scrollable?.context.findRenderObject();
    final box = item.findRenderObject();
    if (shift > 0 && viewport is RenderBox && box is RenderBox && viewport.hasSize && box.hasSize) {
      final middle = box.localToGlobal(box.size.center(Offset.zero), ancestor: viewport).dy;
      dy = ((middle / viewport.size.height - 0.5) * 2).clamp(-1.0, 1.0) * shift;
    }
    context.paintChild(0, transform: Matrix4.translationValues(0, dy, 0));
  }

  @override
  bool shouldRepaint(_Parallax old) => old.scrollable != scrollable || old.item != item || old.shift != shift;
}

/// The map's colours, as the green design's: the deep forest green at night,
/// sage roads, the teal of the logo's "Pro" for the river, mint for the lights.
abstract final class _Night {
  static const ground = Color(0xFF0F2A1F);

  /// By kind (TownRoad.kind): main road, road, street, track; the river teal.
  static const roads = [Color(0xFF7FA889), Color(0xFF4F7560), Color(0xFF355746), Color(0xFF284536), Color(0xFF2196A2)];

  /// Down the middle of the main roads.
  static const light = Color(0xFFCFEFD6);

  /// The traffic coming the other way: cool headlights.
  static const headlight = Color(0xFFD6F4F2);

  /// The pins: white at the top, through mint and the cross's leaf green, to deep green at the tip.
  static const pin = [Color(0xFFF4FBF5), Color(0xFFBFE6C9), Color(0xFF5FBF7A), Color(0xFF2F8A4B)];
  static const glow = Color(0xFF9FD8AE);

  /// A place's icon in its pin when its kind has no colour.
  static const ink = Color(0xFF3A6B4F);
}

/// How a town is seen in a box of [size]: flat, turned by [turn], [scale]
/// pixels a metre at its centre, then tipped back by [tilt] and seen from
/// [depth] pixels away, so the far streets draw in and narrow. The centre
/// stands a little below the middle, over the caption.
class _View {
  final Size size;
  final double scale;
  final double turn;
  final double tilt;
  final double depth;
  final double anchor;

  /// How far across the centre stands: the middle, or right of the words.
  final double across;

  /// The spot (metres east and south of the town's centre) the map is
  /// centred on: the centre itself, unless the places need room.
  final Offset origin;

  _View(this.size,
      {required this.scale,
      required this.turn,
      required this.tilt,
      required this.depth,
      required this.anchor,
      this.across = 0.5,
      this.origin = Offset.zero})
      : _ct = math.cos(turn),
        _st = math.sin(turn),
        _cl = math.cos(tilt),
        _sl = math.sin(tilt);

  final double _ct, _st, _cl, _sl;

  /// [span] metres across at the centre. Wide: north to the right (in
  /// Thimphu the valley runs across and the town climbs away up its western
  /// slopes). Narrow: north up, into the distance, the centre higher, clear
  /// of the caption's lines.
  /// Centred on [origin] instead, it stands in the middle of where pins may
  /// go, higher up ([fitted]).
  /// Beside the words ([aside]): the town in the right of the box, a little
  /// smaller, seen from as far as on a taller map.
  factory _View.of(Size size, double span, {Offset origin = Offset.zero, bool fitted = false, bool aside = false}) {
    final wide = size.width >= size.height * 1.3;
    if (aside) {
      return _View(
        size,
        origin: origin,
        scale: size.width * 0.62 / span,
        turn: 1.32,
        tilt: 0.95,
        depth: math.max(size.height * 1.6, 760),
        anchor: 0.54,
        across: 0.74,
      );
    }
    return _View(
      size,
      origin: origin,
      scale: wide ? size.width / span : size.width / (span * 0.45),
      turn: wide ? 1.32 : -0.22,
      tilt: 0.95,
      depth: size.height * 1.6,
      anchor: fitted ? (wide ? 0.34 : 0.32) : (wide ? 0.5 : 0.42),
    );
  }

  /// A point [x] metres east and [y] south of the centre: where it is in the
  /// box, and how far off (1 at the centre's distance, more farther).
  (double, double, double) project(double x, double y) {
    x -= origin.dx;
    y -= origin.dy;
    final px = (x * _ct - y * _st) * scale;
    final py = (x * _st + y * _ct) * scale;
    final w = 1 - py * _sl / depth;
    return (size.width * across + px / w, size.height * anchor + py * _cl / w, w);
  }
}

/// The roads drawn for one size of box: by kind and by how far off, so the
/// farther ones are finer and fainter.
class _Streets {
  /// Bands of distance, and a typical distance in each.
  static const _bands = [0.8, 0.95, 1.1, 1.3, 1.55, 1.85];
  static const _typical = [0.72, 0.88, 1.02, 1.2, 1.42, 1.7, 2.1];

  /// How much each band fades into the night.
  static const _fade = [0.0, 0.0, 0.05, 0.12, 0.22, 0.32, 0.42];

  /// Each kind's width in metres, and the least it's drawn, in pixels.
  static const _metres = [17.0, 11.0, 6.5, 4.0, 30.0];
  static const _least = [1.6, 1.2, 0.8, 0.6, 2.0];

  final Size size;
  final List<TownRoad> roads;
  final double scale;

  /// [kind][band].
  final List<List<Path>> paths;

  /// The near main roads the town's heartbeat runs down, the longest first.
  final List<_Flow> flows;
  final Offset origin;

  /// The street lights along [flows], each with when it twinkles (0 to 1).
  final List<(Offset, double)> lamps;

  const _Streets(this.size, this.roads, this.scale, this.paths, this.flows, this.origin, this.lamps);

  static int _band(double w) {
    for (var i = 0; i < _bands.length; i++) {
      if (w < _bands[i]) return i;
    }
    return _bands.length;
  }

  /// Each road, a stretch at a time: none behind the eye or off the box.
  factory _Streets.draw(_View view, List<TownRoad> roads) {
    final paths = [for (var k = 0; k < 5; k++) [for (var b = 0; b < _typical.length; b++) Path()]];
    final size = view.size;
    const margin = 40.0;
    bool off(double x, double y, double x2, double y2) =>
        (x < -margin && x2 < -margin) ||
        (y < -margin && y2 < -margin) ||
        (x > size.width + margin && x2 > size.width + margin) ||
        (y > size.height + margin && y2 > size.height + margin);
    for (final road in roads) {
      final p = road.points;
      var (ax, ay, aw) = view.project(p[0], p[1]);
      Path? last;
      for (var i = 2; i < p.length; i += 2) {
        final (bx, by, bw) = view.project(p[i], p[i + 1]);
        if (aw > 0.25 && bw > 0.25 && !off(ax, ay, bx, by)) {
          final path = paths[road.kind][_band((aw + bw) / 2)];
          if (!identical(path, last)) path.moveTo(ax, ay);
          path.lineTo(bx, by);
          last = path;
        } else {
          last = null;
        }
        (ax, ay, aw) = (bx, by, bw);
      }
    }
    final flows = _flows(view, paths);
    return _Streets(size, roads, view.scale, paths, flows, view.origin, _lamps(flows));
  }

  /// A street light every so far along the main roads, up to 140 of them.
  static List<(Offset, double)> _lamps(List<_Flow> flows) {
    final lamps = <(Offset, double)>[];
    for (final (i, flow) in flows.indexed) {
      for (var at = 24.0, j = 0; at < flow.metric.length && lamps.length < 140; at += 72, j++) {
        final spot = flow.metric.getTangentForOffset(at)?.position;
        if (spot != null) lamps.add((spot, _hash(i + 31, j)));
      }
    }
    return lamps;
  }

  /// The stretches of the main roads (and the nearer roads) long enough to
  /// see light run down: each from its end nearer the centre, setting off
  /// later the farther out it starts, so the light spreads from the centre.
  static List<_Flow> _flows(_View view, List<List<Path>> paths) {
    final (cx, cy, _) = view.project(0, 0);
    final centre = Offset(cx, cy);
    final reach = view.size.longestSide * 0.6;
    final metrics = [
      for (final (kind, bands) in const [(0, 4), (1, 3)])
        for (var b = 0; b < bands; b++)
          for (final m in paths[kind][b].computeMetrics())
            if (m.length >= 60) m,
    ]..sort((a, b) => b.length.compareTo(a.length));
    return [
      for (final m in metrics.take(36))
        () {
          final start = m.getTangentForOffset(0)!.position;
          final end = m.getTangentForOffset(m.length)!.position;
          final a = (start - centre).distance, b = (end - centre).distance;
          return _Flow(m, outward: a <= b, delay: (math.min(a, b) / reach).clamp(0.0, 1.0) * 0.4);
        }(),
    ];
  }
}

/// One stretch of road the heartbeat runs down: from its start ([outward])
/// or its end, [delay] (of the beat) after the beat.
class _Flow {
  final PathMetric metric;
  final bool outward;
  final double delay;

  const _Flow(this.metric, {required this.outward, required this.delay});
}

/// The heartbeat's light running down the main roads: a bright head with
/// a fading tail and a soft glow, setting off from the centre outward.
class _PulsePainter extends CustomPainter {
  final _Streets streets;
  final Animation<double> pulse;

  _PulsePainter(this.streets, this.pulse) : super(repaint: pulse);

  @override
  void paint(Canvas canvas, Size size) {
    final t = pulse.value;
    if (t <= 0 || t >= 1) return;
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    for (final flow in streets.flows) {
      final local = (t - flow.delay) / 0.6;
      if (local <= 0 || local >= 1) continue;
      final length = flow.metric.length;
      final tail = (length * 0.3).clamp(24.0, 110.0);
      final head = Motion.easeInOut.transform(local) * (length + tail);
      // Light comes up, then fades as it runs out.
      final fade = math.sin(local * math.pi);
      Path part(double from, double to) {
        final a = from.clamp(0.0, length), b = to.clamp(0.0, length);
        return flow.outward ? flow.metric.extractPath(a, b) : flow.metric.extractPath(length - b, length - a);
      }

      canvas.drawPath(part(head - tail, head), line
        ..strokeWidth = 7
        ..color = _Night.glow.withValues(alpha: 0.14 * fade));
      for (var i = 0; i < 3; i++) {
        canvas.drawPath(part(head - tail * (1 - i / 3), head - tail * (2 - i) / 6), line
          ..strokeWidth = 1.4 + i * 0.5
          ..color = _Night.light.withValues(alpha: (0.25 + 0.3 * i) * fade));
      }
    }
  }

  @override
  bool shouldRepaint(_PulsePainter oldDelegate) => !identical(oldDelegate.streets, streets) || oldDelegate.pulse != pulse;
}

/// The page's beats as smooth motion: the beats so far, each one glided in
/// by [parent] (from 0 to 1 on the beat), so the town moves on a step each
/// beat and rests between.
class _BeatDrift extends Animation<double> with AnimationWithParentMixin<double> {
  @override
  final Animation<double> parent;
  final int Function() beat;

  _BeatDrift(this.parent, this.beat);

  @override
  double get value => beat() - 1 + Curves.easeInOutSine.transform(parent.value);
}

/// The view swaying a little with [drift], as if seen from a slow drone:
/// drifting across, turning and leaning in by turns, never repeating.
class _Sway extends StatelessWidget {
  final Animation<double> drift;
  final Widget child;

  const _Sway({required this.drift, required this.child});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: drift,
      child: child,
      builder: (context, child) {
        final d = drift.value;
        return Transform.translate(
          offset: Offset(math.sin(d * 0.31) * 18, math.sin(d * 0.23) * 7),
          child: Transform.rotate(
            angle: math.sin(d * 0.17) * 0.014,
            child: Transform.scale(scale: 1 + 0.025 * (0.5 + 0.5 * math.sin(d * 0.27)), child: child),
          ),
        );
      },
    );
  }
}

/// A steady number in [0, 1) for [a], [b]: where each car and street light
/// starts, the same every time.
double _hash(int a, int b) => (math.sin(a * 12.9898 + b * 78.233) * 43758.5453) % 1.0;

/// The town alive at night, moving on with [drift]: a pool of warm light
/// breathing over its [centre], street lights twinkling along the main
/// roads, and traffic running down them both ways (gold tail lights going,
/// cool headlights coming), fading in and out at each stretch's ends.
class _LifePainter extends CustomPainter {
  final _Streets streets;
  final Animation<double> drift;
  final Offset centre;

  /// How far the centre's light reaches.
  final double glow;

  _LifePainter(this.streets, this.drift, {required this.centre, required this.glow}) : super(repaint: drift);

  @override
  void paint(Canvas canvas, Size size) {
    final d = drift.value;
    final dot = Paint();
    // The centre's light, breathing.
    final breath = 0.5 + 0.5 * math.sin(d * 0.9);
    final reach = glow * (0.85 + 0.3 * breath);
    canvas.drawCircle(
      centre,
      reach,
      dot
        ..shader = RadialGradient(colors: [
          _Night.glow.withValues(alpha: 0.10 + 0.10 * breath),
          _Night.glow.withValues(alpha: 0),
        ]).createShader(Rect.fromCircle(center: centre, radius: reach)),
    );
    dot.shader = null;
    // Street lights, each on its own time.
    for (final (at, phase) in streets.lamps) {
      final s = 0.5 + 0.5 * math.sin(d * 1.9 + phase * 2 * math.pi);
      final a = 0.18 + 0.7 * s * s * s;
      canvas.drawCircle(at, 3.4, dot..color = _Night.glow.withValues(alpha: a * 0.22));
      canvas.drawCircle(at, 1.1, dot..color = _Night.light.withValues(alpha: a));
    }
    // The traffic: a car or two on each stretch, each at its own speed.
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    for (final (i, flow) in streets.flows.indexed) {
      final m = flow.metric;
      final length = m.length;
      final cars = 1 + (length ~/ 260).clamp(0, 2);
      for (var j = 0; j < cars; j++) {
        final going = (i + j).isEven;
        final speed = 70 + 60 * _hash(j + 7, i);
        final f = (_hash(i, j) + d * speed / length) % 1.0;
        final fade = math.min(1.0, math.min(f, 1 - f) * 8);
        if (fade <= 0) continue;
        final at = going ? f * length : (1 - f) * length;
        final tail = math.min(26.0, length * 0.14);
        final colour = going ? _Night.light : _Night.headlight;
        // The tail, fainter the farther behind.
        for (var k = 0; k < 2; k++) {
          final near = tail * k / 2, far = tail * (k + 1) / 2;
          final from = going ? at - far : at + near, to = going ? at - near : at + far;
          canvas.drawPath(m.extractPath(from.clamp(0.0, length), to.clamp(0.0, length)), line
            ..strokeWidth = 1.8 - k * 0.5
            ..color = colour.withValues(alpha: (0.45 - k * 0.25) * fade));
        }
        final head = m.getTangentForOffset(at.clamp(0.0, length))?.position;
        if (head == null) continue;
        canvas.drawCircle(head, 4.2, dot..color = colour.withValues(alpha: 0.2 * fade));
        canvas.drawCircle(head, 1.7, dot..color = colour.withValues(alpha: 0.95 * fade));
      }
    }
  }

  @override
  bool shouldRepaint(_LifePainter old) =>
      !identical(old.streets, streets) || old.drift != drift || old.centre != centre || old.glow != glow;
}

/// A soft lime light on the map under the mouse.
class _SpotPainter extends CustomPainter {
  final ValueListenable<Offset?> mouse;

  _SpotPainter(this.mouse) : super(repaint: mouse);

  @override
  void paint(Canvas canvas, Size size) {
    final at = mouse.value;
    if (at == null) return;
    final radius = math.min(size.shortestSide * 0.7, 260.0);
    canvas.drawCircle(
      at,
      radius,
      Paint()
        ..blendMode = BlendMode.plus
        ..shader = RadialGradient(colors: [_Night.glow.withValues(alpha: 0.13), _Night.glow.withValues(alpha: 0)])
            .createShader(Rect.fromCircle(center: at, radius: radius)),
    );
  }

  @override
  bool shouldRepaint(_SpotPainter oldDelegate) => oldDelegate.mouse != mouse;
}

/// The large pin beating with the town's heart: twice, the second softer,
/// from its tip.
class _Heartbeat extends StatelessWidget {
  final Animation<double> pulse;
  final Widget child;

  const _Heartbeat({required this.pulse, required this.child});

  static double _bump(double t, double from, double peak, double to) =>
      t <= from || t >= to ? 0 : (t < peak ? (t - from) / (peak - from) : (to - t) / (to - peak));

  @override
  Widget build(BuildContext context) {
    const tip = Alignment(0, _PinPainter.tipAt / (_PinPainter.tipAt + 0.4) * 2 - 1);
    return AnimatedBuilder(
      animation: pulse,
      child: child,
      builder: (context, child) {
        final t = pulse.value;
        final beat = 0.09 * _bump(t, 0, 0.07, 0.16) + 0.05 * _bump(t, 0.18, 0.25, 0.36);
        return Transform.scale(scale: 1 + beat, alignment: tip, child: child);
      },
    );
  }
}

class _MapPainter extends CustomPainter {
  final _Streets streets;

  const _MapPainter(this.streets);

  @override
  void paint(Canvas canvas, Size size) {
    final box = Offset.zero & size;
    canvas.drawRect(box, Paint()..color = _Night.ground);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    // The river first, the main roads last, on top; far before near.
    for (final kind in const [4, 3, 2, 1, 0]) {
      for (var b = _Streets._typical.length - 1; b >= 0; b--) {
        final path = streets.paths[kind][b];
        final width = math.max(_Streets._least[kind], _Streets._metres[kind] * streets.scale / _Streets._typical[b]);
        final colour = Color.lerp(_Night.roads[kind], _Night.ground, _Streets._fade[b])!;
        canvas.drawPath(path, line
          ..strokeWidth = width
          ..color = colour);
        // A faint light down the middle of the main roads.
        if (kind == 0) {
          canvas.drawPath(path, line
            ..strokeWidth = width * 0.28
            ..color = _Night.light.withValues(alpha: 0.4 * (1 - _Streets._fade[b] * 2)));
        }
      }
    }
    // Soft light pooled at two corners, teal and green.
    void glow(Offset at, double radius, Color colour) => canvas.drawRect(
          box,
          Paint()
            ..shader = RadialGradient(colors: [colour, colour.withValues(alpha: 0)])
                .createShader(Rect.fromCircle(center: at, radius: radius)),
        );
    glow(Offset(size.width * 0.1, size.height * 0.7), size.shortestSide * 0.8, const Color(0x292F9150));
    glow(Offset(size.width * 0.92, size.height * 0.18), size.shortestSide * 0.7, const Color(0x222196A2));
    // A haze over the distance, and the sides falling away into the night.
    canvas.drawRect(
      box,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [_Night.ground.withValues(alpha: 0.92), _Night.ground.withValues(alpha: 0)],
          stops: const [0, 0.32],
        ).createShader(box),
    );
    final side = math.min(size.width * 0.14, 180.0);
    for (final left in [true, false]) {
      final edge = left ? Rect.fromLTWH(0, 0, side, size.height) : Rect.fromLTWH(size.width - side, 0, side, size.height);
      canvas.drawRect(
        edge,
        Paint()
          ..shader = LinearGradient(
            begin: left ? Alignment.centerLeft : Alignment.centerRight,
            end: left ? Alignment.centerRight : Alignment.centerLeft,
            colors: [_Night.ground.withValues(alpha: 0.85), _Night.ground.withValues(alpha: 0)],
          ).createShader(edge),
      );
    }
  }

  @override
  bool shouldRepaint(_MapPainter oldDelegate) => !identical(oldDelegate.streets, streets);
}

/// [child] dropping into place [delay] after [shown], with a little bounce;
/// where it is at once with Reduce motion.
class _Drop extends StatefulWidget {
  final bool shown;
  final Duration delay;
  final Widget child;

  const _Drop({required this.shown, required this.delay, required this.child});

  @override
  State<_Drop> createState() => _DropState();
}

class _DropState extends State<_Drop> with SingleTickerProviderStateMixin {
  static const _fall = Duration(milliseconds: 560);
  late final AnimationController _c;
  late final Animation<double> _t;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: widget.delay + _fall);
    final start = widget.delay.inMilliseconds / (widget.delay + _fall).inMilliseconds;
    _t = CurvedAnimation(parent: _c, curve: Interval(start, 1, curve: Motion.pop));
    _opacity = CurvedAnimation(parent: _c, curve: Interval(start, start + (1 - start) * 0.4));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _go();
  }

  @override
  void didUpdateWidget(_Drop old) {
    super.didUpdateWidget(old);
    _go();
  }

  void _go() {
    if (reduceMotion(context)) {
      _c.value = 1;
    } else if (widget.shown && !_c.isAnimating && !_c.isCompleted) {
      _c.forward();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (context, child) => Opacity(
        opacity: _opacity.value,
        child: Transform.translate(offset: Offset(0, -36 * (1 - _t.value)), child: child),
      ),
    );
  }
}

/// A map pin, as on Google Maps: a glossy drop standing on its tip, with a
/// window through its head: Health Pro's heart in it for the [centre] one,
/// a place's [icon] (its kind's, in its kind's [tint]) for the others. It
/// lifts a little under the mouse; [label] and its [kind] show over it.
class _Pin extends StatefulWidget {
  final String label;
  final String? kind;
  final IconData? icon;
  final Color tint;
  final bool centre;
  final VoidCallback onTap;

  const _Pin({required this.label, required this.onTap, this.kind, this.icon, this.tint = _Night.ink, this.centre = false});

  @override
  State<_Pin> createState() => _PinState();
}

class _PinState extends State<_Pin> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    // Lifts from its tip.
    const tip = Alignment(0, _PinPainter.tipAt / (_PinPainter.tipAt + 0.4) * 2 - 1);
    return Semantics(
      button: true,
      label: widget.kind == null ? widget.label : '${widget.label}, ${widget.kind}',
      child: Tooltip(
        // The place's name, its kind under it, on a dark glass card.
        richMessage: TextSpan(
          text: widget.label,
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: Colors.white),
          children: [
            if (widget.kind != null)
              TextSpan(
                text: '\n${widget.kind}',
                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 11.5, height: 1.5, color: _Night.light),
              ),
          ],
        ),
        preferBelow: false,
        waitDuration: Duration.zero,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: const Color(0xF20F2A1F),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: _Night.glow.withValues(alpha: 0.35)),
          boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 18, offset: Offset(0, 6))],
        ),
        // The keyboard reaches it too (Enter opens it), and lifts it as the
        // mouse does.
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: widget.onTap,
            onHover: (on) => setState(() => _hover = on),
            onFocusChange: (on) => setState(() => _hover = on),
            customBorder: const CircleBorder(),
            splashFactory: NoSplash.splashFactory,
            overlayColor: const WidgetStatePropertyAll(Colors.transparent),
            child: AnimatedScale(
              scale: _hover ? 1.14 : 1,
              alignment: tip,
              duration: Motion.of(context, Motion.hover),
              curve: Motion.ease,
              child: LayoutBuilder(
                builder: (context, box) {
                  final r = box.maxWidth / 2;
                  final window = widget.centre || widget.icon != null;
                  final hole = r * _PinPainter.holeFor(window: window, centre: widget.centre);
                  return Stack(
                    clipBehavior: Clip.none,
                    children: [
                      // A soft gold ring on the ground round its tip, lit.
                      Positioned(
                        left: r * 0.2,
                        width: r * 1.6,
                        top: r * (_PinPainter.tipAt - 0.24),
                        height: r * 0.48,
                        child: IgnorePointer(
                          child: AnimatedOpacity(
                            opacity: _hover ? 1 : 0,
                            duration: Motion.of(context, Motion.hover),
                            curve: Motion.ease,
                            child: DecoratedBox(
                              decoration: ShapeDecoration(
                                shape: OvalBorder(side: BorderSide(color: _Night.glow.withValues(alpha: 0.85), width: 1.2)),
                                gradient: RadialGradient(colors: [_Night.glow.withValues(alpha: 0.45), _Night.glow.withValues(alpha: 0)]),
                              ),
                            ),
                          ),
                        ),
                      ),
                      Positioned.fill(child: CustomPaint(painter: _PinPainter(window: window, centre: widget.centre))),
                      if (!widget.centre && widget.icon != null)
                        Positioned(
                          left: r - hole,
                          top: r - hole,
                          width: hole * 2,
                          height: hole * 2,
                          child: Center(child: Icon(widget.icon, size: hole * 1.3, color: widget.tint)),
                        ),
                      if (widget.centre)
                        Positioned(
                          left: r - hole * 0.66,
                          top: r - hole * 0.66,
                          width: hole * 1.32,
                          height: hole * 1.32,
                          child: const HealthProLogo(markOnly: true),
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PinPainter extends CustomPainter {
  /// How far down the tip is, in the head's radii (the box is 0.4 deeper,
  /// for the glow on the ground).
  static const tipAt = 2.6;

  /// The hole's radius, in the head's: wide and white as a [window] (for
  /// the heart, or a place's icon), else a small dark one.
  static double holeFor({required bool window, bool centre = false}) => centre ? 0.64 : (window ? 0.6 : 0.4);

  final bool window;
  final bool centre;

  const _PinPainter({required this.window, this.centre = false});

  /// The pin's outline: a round head of radius [r] narrowing to the tip.
  static Path outline(double r) {
    final head = Offset(r, r);
    final tip = Offset(r, r * tipAt);
    final turn = math.acos(r / (tip.dy - head.dy));
    final right = head + Offset(r * math.sin(turn), r * math.cos(turn));
    final left = head + Offset(-r * math.sin(turn), r * math.cos(turn));
    return Path()
      ..moveTo(tip.dx, tip.dy)
      ..lineTo(right.dx, right.dy)
      ..arcToPoint(left, radius: Radius.circular(r), largeArc: true, clockwise: false)
      ..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final head = Offset(r, r);
    final tip = Offset(r, r * tipAt);
    final bounds = Rect.fromLTWH(0, 0, r * 2, tip.dy);
    final body = outline(r);
    // Light on the ground under the tip, and the pin's shadow.
    canvas.drawOval(
      Rect.fromCenter(center: tip, width: r * 1.6, height: r * 0.5),
      Paint()
        ..color = _Night.glow.withValues(alpha: 0.6)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.3),
    );
    canvas.drawPath(
      body.shift(Offset(r * 0.08, r * 0.14)),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.4)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.22),
    );
    canvas.drawPath(
      body,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: _Night.pin,
          stops: [0, 0.38, 0.7, 1],
        ).createShader(bounds),
    );
    // Lit from the upper left, shaded to the lower right: glossy.
    canvas.save();
    canvas.clipPath(body);
    final shine = head + Offset(-r * 0.38, -r * 0.42);
    canvas.drawCircle(
      shine,
      r,
      Paint()
        ..shader = RadialGradient(colors: [Colors.white.withValues(alpha: 0.75), Colors.white.withValues(alpha: 0)])
            .createShader(Rect.fromCircle(center: shine, radius: r)),
    );
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_Night.ground.withValues(alpha: 0), _Night.ground.withValues(alpha: 0.38)],
          stops: const [0.45, 1],
        ).createShader(bounds),
    );
    canvas.restore();
    canvas.drawPath(
      body,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(0.8, r * 0.06)
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.white.withValues(alpha: 0.75), Colors.white.withValues(alpha: 0)],
        ).createShader(bounds),
    );
    // The hole through the head, its rim catching the light at the foot.
    final hole = r * holeFor(window: window, centre: centre);
    canvas.drawCircle(head, hole, Paint()..color = window ? Colors.white : _Night.ground);
    canvas.drawCircle(
      head,
      hole,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1, r * 0.08)
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [_Night.ground.withValues(alpha: 0.55), Colors.white.withValues(alpha: 0.7)],
        ).createShader(Rect.fromCircle(center: head, radius: hole)),
    );
  }

  @override
  bool shouldRepaint(_PinPainter oldDelegate) => oldDelegate.window != window || oldDelegate.centre != centre;
}

/// A ring spreading out on the ground under the large pin and fading, on
/// each [beat] once [shown]. Nothing with Reduce motion.
class _Ripple extends StatefulWidget {
  final int beat;
  final bool shown;

  const _Ripple({required this.beat, required this.shown});

  @override
  State<_Ripple> createState() => _RippleState();
}

class _RippleState extends State<_Ripple> with SingleTickerProviderStateMixin {
  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));
  }

  @override
  void didUpdateWidget(_Ripple old) {
    super.didUpdateWidget(old);
    if (old.beat != widget.beat && widget.shown && !reduceMotion(context)) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (reduceMotion(context)) return const SizedBox.shrink();
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) => CustomPaint(painter: _RipplePainter(Motion.ease.transform(_c.value))),
      ),
    );
  }
}

class _RipplePainter extends CustomPainter {
  final double t;

  const _RipplePainter(this.t);

  @override
  void paint(Canvas canvas, Size size) {
    if (t <= 0 || t >= 1) return;
    final ring = Rect.fromCenter(
      center: size.center(Offset.zero),
      width: size.width * (0.2 + 0.8 * t),
      height: size.height * (0.2 + 0.8 * t),
    );
    canvas.drawOval(
      ring,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = _Night.pin.first.withValues(alpha: 0.7 * (1 - t)),
    );
  }

  @override
  bool shouldRepaint(_RipplePainter oldDelegate) => oldDelegate.t != t;
}
