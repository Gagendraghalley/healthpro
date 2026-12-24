part of 'gym_welcome_page.dart';

// ─── Organisations near you: Bhutan's map that flies into the town ─────────

/// The map's colours. The stage is the night in both themes (deep forest
/// green in the light, the app's navy in the dark, the chosen dzongkhag
/// warmed with its orange; never near black), so the town's streets read as
/// light on it.
abstract final class _MapInk {
  static Color get sea => _C._pick(const Color(0xFF0F3B2B), const Color(0xFF0E1834));
  static Color get bar => _C._pick(const Color(0xFF0D3426), const Color(0xFF0C1530));
  static Color get land => _C._pick(const Color(0xFF17513C), const Color(0xFF1B2747));
  static Color get landLit => _C._pick(const Color(0xFF1E6249), const Color(0xFF233257));
  static Color get edge => _C._pick(const Color(0x667FC6A2), const Color(0x4D8FA3C8));
  static Color get lit => _C._pick(const Color(0xFF2C7D57), const Color(0xFF543B39));
  static Color get litEdge => _C._pick(const Color(0xD9EBC66C), const Color(0xB3FF9A4D));
  static Color get label => _C._pick(const Color(0xA6FFFFFF), const Color(0x99DCE3F0));
  static Color get street => _C._pick(const Color(0x6694C7AD), const Color(0x598FA3C8));
  static Color get road => _C._pick(const Color(0xA6A9D8BE), const Color(0x8CA9B8D6));
  static Color get main => _C._pick(const Color(0xFFD8EFA9), const Color(0xFFFFB680));
  static Color get river => _C._pick(const Color(0xCC5DB7D6), const Color(0xB352A6C4));

  /// The frosted glass the tabs and the key sit on.
  static Color get glass => _C._pick(const Color(0x990A2C1F), const Color(0xA6070E22));

  /// A place that takes joins online, and one that doesn't.
  static const gold = Color(0xFFF2C14E);
  static const white = Color(0xFFFFFFFF);

  /// The cards over the map (a pin's, a dzongkhag's): white in the light, a
  /// step above the night in the dark.
  static Color get card => _C._pick(Colors.white, const Color(0xFF1C2844));
  static Color get cardText => _C._pick(WelcomeColors.navy, const Color(0xFFF3F5FA));
  static Color get cardMuted => _C._pick(WelcomeColors.body, const Color(0xFFC5CCDA));
}

/// What the map and the list beside it share: the place lit under the mouse
/// or the keyboard's focus (its pin and its row light together), and the way
/// to fly the map to a dzongkhag (null: all of Bhutan).
class _MapLink extends ChangeNotifier {
  String? _lit;
  String? get lit => _lit;
  set lit(String? id) {
    if (id == _lit) return;
    _lit = id;
    notifyListeners();
  }

  /// The dzongkhag the map shows (null: all of Bhutan): the list shows only
  /// its places.
  final region = ValueNotifier<String?>(null);

  void Function(String? region)? _fly;
  void fly(String? region) => _fly?.call(region);

  @override
  void dispose() {
    region.dispose();
    super.dispose();
  }
}

/// Organisations near you: the section's words, then the map of Bhutan
/// (about 1.6 of the width, low and wide) beside the list of its places
/// (about 1), which follows the map; one over the other on a tablet or
/// phone.
class _PlacesBand extends ConsumerStatefulWidget {
  final _Layout layout;
  final VoidCallback onRegister;

  const _PlacesBand({super.key, required this.layout, required this.onRegister});

  @override
  ConsumerState<_PlacesBand> createState() => _PlacesBandState();
}

class _PlacesBandState extends ConsumerState<_PlacesBand> {
  final _link = _MapLink();

  @override
  void dispose() {
    _link.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final layout = widget.layout;
    final places = ref.watch(_placesProvider);
    void open(_Place place) => context.push(GymRoutes.gymFor(place.id));
    return Padding(
      padding: EdgeInsets.symmetric(vertical: layout.section * 0.4),
      child: _Frame(
        layout: layout,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Intro(
              layout: layout,
              eyebrow: 'ORGANISATIONS NEAR YOU',
              title: 'Every place on Health Pro, on your town’s map',
              accent: 'your town’s map',
              em: true,
              text: 'Every verified place, pinned where it is. Tap a pin to open its page.',
            ),
            const SizedBox(height: 30),
            LayoutBuilder(
              builder: (context, box) {
                const gap = 20.0;
                final beside = layout.wide;
                final mapWidth = beside ? (box.maxWidth - gap) * 1.6 / 2.6 : box.maxWidth;
                // Low and wide: about 430 high on a computer, under 420 on a tablet, near square on a phone.
                final height = beside
                    ? (mapWidth * 0.6).clamp(400.0, 480.0)
                    : layout.medium
                        ? (mapWidth * 0.52).clamp(340.0, 420.0)
                        : (mapWidth * 1.08).clamp(320.0, 420.0);
                final map = SizedBox(
                  width: mapWidth,
                  height: height,
                  child: _PlacesMap(places: places, link: _link, layout: layout, onOpen: open, onRegister: widget.onRegister),
                );
                final list = SizedBox(height: beside ? height : 440, child: _PlacesList(places: places, link: _link, layout: layout, onOpen: open));
                return beside
                    ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [map, const SizedBox(width: gap), Expanded(child: list)])
                    : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [map, const SizedBox(height: 16), list]);
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// One thing drawn over the map at a spot on it: a dzongkhag's name, a lit
/// dzongkhag's cluster, or a place's pin ([order]: when it rises or drops in).
enum _MarkKind { label, cluster, pin }

class _Mark {
  final _MarkKind kind;
  final Offset at;
  final int order;

  const _Mark(this.kind, this.at, this.order);
}

/// The map of Bhutan in a card, with frosted glass over it: at the top a row
/// to fly to Bhutan or to the busiest dzongkhags (with how many; the rest
/// under More), and the key (a gold pin takes joins online, a white one
/// doesn't) at the foot (under the row on a phone). The camera frames what it
/// shows inside the room they leave.
///
/// The stage's camera is a box on the map, flown with the screen's frames:
/// its width changes logarithmically, its centre moving by how far the zoom
/// has got in width (flightAt), so the town never leaves the frame on the
/// way in. How close it is ([_PlacesMapState._z]: 0 all of Bhutan, 1 the
/// town) sets the rest: the names fade as it leaves Bhutan, the town's real
/// streets (OpenStreetMap) fade in from about a third of the way, the lit
/// dzongkhag's green clears so the town stands on the night, and from three
/// quarters the pins drop in one by one. Pins and names are widgets over the
/// map, placed each frame, so they stay sharp at every zoom.
///
/// In view for the first time (half of it), the dzongkhags rise into place,
/// then it flies into the busiest one (the visitor's, when known) by itself,
/// unless they have already pressed something. Hovering a dzongkhag says how
/// many places it has; pressing one with places flies in, one without offers
/// to register one there. With Reduce motion it opens on the town, and every
/// move is a jump.
class _PlacesMap extends ConsumerStatefulWidget {
  final List<_Place> places;
  final _MapLink link;
  final _Layout layout;
  final void Function(_Place place) onOpen;
  final VoidCallback onRegister;

  const _PlacesMap({required this.places, required this.link, required this.layout, required this.onOpen, required this.onRegister});

  @override
  ConsumerState<_PlacesMap> createState() => _PlacesMapState();
}

class _PlacesMapState extends ConsumerState<_PlacesMap> with TickerProviderStateMixin {
  /// The camera: the box of the map the stage shows, in map units.
  final _view = ValueNotifier<Rect>(Rect.zero);
  late final AnimationController _fly;
  late final AnimationController _rise;
  late final AnimationController _pins;

  /// The dzongkhag under the mouse and where (country view), and one without
  /// places pressed (its note stays until the next press).
  final _hover = ValueNotifier<(String, Offset)?>(null);
  final _empty = ValueNotifier<String?>(null);

  BhutanMapData? _data;
  Size _stage = Size.zero;

  /// Where the camera is going (null: Bhutan), and the dzongkhag whose
  /// town's streets are drawn.
  String? _region;
  String? _town;
  bool _flown = false;

  /// The width of the close view [_z] counts to.
  double _closeWidth = 0;
  Rect? _from, _to, _over;

  bool _started = false;
  bool _touched = false;
  bool _pinsShown = false;
  bool _clustersShown = true;
  Timer? _auto;
  ScrollPosition? _position;
  final _streetsCache = <String, List<ui.Path>>{};

  /// Each lit dzongkhag's places that have a spot on the map, in the
  /// strip's order; and how many places each has, with a spot or not (what
  /// the bar, the clusters and the list count).
  late Map<String, List<_Place>> _byRegion;
  late Map<String, int> _counts;

  @override
  void initState() {
    super.initState();
    _fly = AnimationController(vsync: this)..addListener(_flying);
    _rise = AnimationController(vsync: this, duration: const Duration(milliseconds: 1300));
    _pins = AnimationController(vsync: this);
    widget.link._fly = (region) {
      _touched = true;
      _flyTo(region);
    };
    _group();
  }

  @override
  void didUpdateWidget(_PlacesMap old) {
    super.didUpdateWidget(old);
    if (!identical(old.places, widget.places)) _group();
  }

  void _group() {
    _byRegion = {};
    _counts = {};
    for (final p in widget.places) {
      _counts[p.dzongkhag] = (_counts[p.dzongkhag] ?? 0) + 1;
      if (p.venue.hasLocation) (_byRegion[p.dzongkhag] ??= []).add(p);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _position?.removeListener(_check);
    _position = Scrollable.maybeOf(context)?.position;
    _position?.addListener(_check);
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  @override
  void dispose() {
    _auto?.cancel();
    _position?.removeListener(_check);
    widget.link._fly = null;
    _fly.dispose();
    _rise.dispose();
    _pins.dispose();
    _view.dispose();
    _hover.dispose();
    _empty.dispose();
    super.dispose();
  }

  bool get _still => reduceMotion(context);

  /// The dzongkhags with places, the most first.
  List<String> get _regions => _counts.keys.toList()..sort((a, b) => _counts[b] != _counts[a] ? _counts[b]!.compareTo(_counts[a]!) : a.compareTo(b));

  /// Where it flies by itself: the visitor's dzongkhag when it has places,
  /// else the busiest.
  String? get _first {
    final mine = ref.read(_shownAreaProvider)?.dzongkhag;
    if (mine != null && _counts.containsKey(mine)) return mine;
    final regions = _regions;
    return regions.isEmpty ? null : regions.first;
  }

  /// The room the glass over the map takes: the tabs at the top (and the
  /// key under them on a phone), the key and the credit at the foot.
  EdgeInsets get _insets => widget.layout.medium ? const EdgeInsets.fromLTRB(18, 64, 18, 46) : const EdgeInsets.fromLTRB(12, 96, 12, 34);

  /// The camera that shows [box] whole in the room the glass leaves, about
  /// its middle.
  Rect _fit(Rect box) {
    if (_stage.isEmpty) return box;
    final room = _insets.deflateSize(_stage);
    if (room.width <= 0 || room.height <= 0) return box;
    final aspect = room.width / room.height;
    var w = box.width, h = box.height;
    if (w / h > aspect) {
      h = w / aspect;
    } else {
      w = h * aspect;
    }
    final s = room.width / w;
    final shift = Offset((_insets.left - _insets.right) / 2, (_insets.top - _insets.bottom) / 2) / s;
    return Rect.fromCenter(center: box.center - shift, width: _stage.width / s, height: _stage.height / s);
  }

  /// The box round [region]'s places, with room for their pins.
  Rect _boxOf(String region) {
    final data = _data!;
    final points = [for (final p in _byRegion[region] ?? const <_Place>[]) data.project(p.venue.latitude!, p.venue.longitude!)];
    if (points.isEmpty) return data.regions[region]?.bounds ?? data.whole;
    var box = Rect.fromPoints(points.first, points.first);
    for (final p in points) {
      box = box.expandToInclude(Rect.fromPoints(p, p));
    }
    // At least some 5 km across, then a margin, a little more above for the pins.
    final w = math.max(box.width, 15.0), h = math.max(box.height, 11.0);
    box = Rect.fromCenter(center: box.center, width: w, height: h);
    final margin = math.max(w, h) * 0.22 + 2;
    return Rect.fromLTRB(box.left - margin, box.top - margin * 1.5, box.right + margin, box.bottom + margin);
  }

  /// How close the camera is: 0 all of Bhutan, 1 the town.
  double get _z {
    final data = _data;
    if (data == null || _stage.isEmpty) return 0;
    final country = _fit(data.whole).width;
    final close = _closeWidth;
    final w = _view.value.width;
    if (close <= 0 || close >= country || w <= 0) return 0;
    return (math.log(country / w) / math.log(country / close)).clamp(0.0, 1.0);
  }

  /// The camera at [region] at once (Bhutan when null).
  Rect _target(String? region) => _fit(region == null ? _data!.whole : _boxOf(region));

  void _flyTo(String? region, {bool jump = false}) {
    final data = _data;
    if (data == null || _stage.isEmpty) {
      _region = region;
      return;
    }
    _empty.value = null;
    _hover.value = null;
    if (_rise.value == 0 && !_rise.isAnimating) _still ? _rise.value = 1 : _rise.forward();
    final to = _target(region);
    if (region != null) _closeWidth = to.width;
    setState(() => _region = region);
    widget.link.region.value = region;
    if (jump || _still || _view.value.isEmpty) {
      _fly.stop();
      _view.value = to;
      if (region != null) _town = region;
      _moved();
      return;
    }
    _from = _view.value;
    _to = to;
    // From one town to another: back out over both, then in.
    _over = region != null && _z > 0.5 ? flightOver(_from!, to) : null;
    if (region != null && _over == null) _town = region;
    _fly.duration = Duration(milliseconds: _over == null ? 2000 : 2600);
    _fly.forward(from: 0);
  }

  void _flying() {
    final from = _from, to = _to;
    if (from == null || to == null) return;
    final t = _fly.value;
    _view.value = flightAt(from, to, t, over: _over);
    // Half way between two towns, the new one's streets.
    if (_over != null && t >= 0.5 && _region != null && _town != _region) setState(() => _town = _region);
    _moved();
  }

  /// After each step of the camera: the pins drop in once it is close, and
  /// go as it leaves; the clusters show only from afar.
  void _moved() {
    final z = _z;
    final pins = z >= 0.75;
    if (pins && !_pinsShown) {
      final n = _region == null ? 0 : (_byRegion[_region]?.length ?? 0).clamp(0, 24);
      _pins.duration = Duration(milliseconds: 520 + 70 * n);
      _still ? _pins.value = 1 : _pins.forward(from: 0);
    } else if (!pins && _pinsShown) {
      _pins.value = 0;
    }
    final clusters = z < 0.33;
    if (pins != _pinsShown || clusters != _clustersShown) {
      setState(() {
        _pinsShown = pins;
        _clustersShown = clusters;
      });
    }
  }

  /// Half of the stage in view for the first time: the dzongkhags rise, then
  /// it flies in by itself (not if they have pressed something by then).
  void _check() {
    if (_started || !mounted || _data == null || _stage.isEmpty) return;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize || !box.attached) return;
    final top = _topOnScreen(context, box);
    final height = box.size.height;
    final screen = MediaQuery.sizeOf(context).height;
    final seen = (math.min(top + height, screen) - math.max(top, 0)) / height;
    if (seen < 0.5) return;
    _started = true;
    if (_still) return; // already on the town, at once
    _rise.forward();
    _auto = Timer(const Duration(milliseconds: 1900), () {
      if (!mounted || _touched || _first == null) return;
      _flyTo(_first);
    });
  }

  /// The camera's first place, once the map and the stage's size are known:
  /// Bhutan (it flies in from there), or at once the town with Reduce motion.
  void _place() {
    if (_flown) {
      // A new size: the same box, fitted again.
      _fly.stop();
      final to = _target(_region);
      if (_region != null) _closeWidth = to.width;
      _view.value = to;
      _moved();
      return;
    }
    _flown = true;
    if (_still) {
      _rise.value = 1;
      final first = _first;
      if (first != null) {
        _flyTo(first, jump: true);
        return;
      }
    }
    final first = _first;
    if (first != null) _closeWidth = _target(first).width;
    _view.value = _target(null);
    _moved();
  }

  Offset _toMap(Offset local) {
    final view = _view.value;
    final s = _stage.width / view.width;
    return view.topLeft + local / s;
  }

  Offset _toStage(Offset point) {
    final view = _view.value;
    final s = _stage.width / view.width;
    return (point - view.topLeft) * s;
  }

  void _hovering(Offset local) {
    final data = _data;
    if (data == null || _z > 0.3) {
      _hover.value = null;
      return;
    }
    final region = data.regionAt(_toMap(local));
    _hover.value = region == null ? null : (region, local);
  }

  void _tapped(Offset local) {
    _touched = true;
    _auto?.cancel();
    final data = _data;
    if (data == null) return;
    if (_z > 0.3) {
      _empty.value = null;
      return;
    }
    final region = data.regionAt(_toMap(local));
    if (region != null && _counts.containsKey(region)) {
      _flyTo(region);
    } else {
      _empty.value = region == _empty.value ? null : region;
    }
  }

  List<ui.Path>? _streets(BhutanMapData data) {
    final region = _town;
    if (region == null) return null;
    final places = _byRegion[region] ?? const <_Place>[];
    final town = MapTown.pick(dzongkhag: region, here: _middle(places));
    final roads = ref.watch(townRoadsProvider(town.key)).valueOrNull;
    if (roads == null) return null;
    return _streetsCache[town.key] ??= data.streets(town, roads);
  }

  /// [places]' middle.
  static LatLng? _middle(List<_Place> places) {
    if (places.isEmpty) return null;
    var lat = 0.0, lng = 0.0;
    for (final p in places) {
      lat += p.venue.latitude!;
      lng += p.venue.longitude!;
    }
    return LatLng(lat / places.length, lng / places.length);
  }

  @override
  Widget build(BuildContext context) {
    final layout = widget.layout;
    final data = ref.watch(bhutanMapProvider).valueOrNull;
    final hasStreets = data != null && _streets(data) != null;
    // The visitor's area chosen (or found) after the map has started: fly there.
    ref.listen(_shownAreaProvider, (before, now) {
      final region = now?.dzongkhag;
      if (region == null || region == before?.dzongkhag || !_counts.containsKey(region)) return;
      if (_started || _flown) {
        _touched = true;
        _flyTo(region);
      }
    });
    final regions = _regions;
    final corners = BorderRadius.circular(layout.wide ? 26 : 22);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: corners,
        boxShadow: [
          BoxShadow(color: _C.navyBlue.withValues(alpha: 0.26), blurRadius: 50, spreadRadius: -14, offset: const Offset(0, 26)),
          BoxShadow(color: _C.shade.withValues(alpha: 0.12), blurRadius: 14, offset: const Offset(0, 6)),
        ],
      ),
      child: ClipRRect(
        borderRadius: corners,
        child: ColoredBox(
          color: _MapInk.sea,
          child: LayoutBuilder(
            builder: (context, box) {
              final size = box.biggest;
              if (data != null && (size != _stage || _data != data)) {
                _stage = size;
                _data = data;
                // Laid out: fitted to the stage's shape (again, on a new size).
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (!mounted) return;
                  _place();
                  _check();
                });
              }
              final phone = !layout.medium;
              final side = phone ? 12.0 : 16.0;
              Widget shade(Alignment from, double alpha) => IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: from,
                          end: -from,
                          colors: [_MapInk.bar.withValues(alpha: alpha), _MapInk.bar.withValues(alpha: 0)],
                        ),
                      ),
                    ),
                  );
              return Stack(
                children: [
                  if (data != null) Positioned.fill(child: _stageOf(data, size)),
                  // Soft night under the glass, so it reads over any part of the map.
                  Positioned(left: 0, right: 0, top: 0, height: phone ? 120 : 96, child: shade(Alignment.topCenter, 0.7)),
                  Positioned(left: 0, right: 0, bottom: 0, height: 64, child: shade(Alignment.bottomCenter, 0.55)),
                  Positioned(
                    left: side,
                    right: side,
                    top: side,
                    child: _MapBar(
                      regions: [for (final r in regions) (r, _counts[r]!)],
                      chosen: _region,
                      shown: phone ? 2 : (size.width >= 640 ? 4 : 3),
                      onChoose: (region) {
                        _touched = true;
                        _auto?.cancel();
                        _flyTo(region);
                      },
                    ),
                  ),
                  if (phone)
                    Positioned(left: side, top: side + 46, child: const _MapKey())
                  else
                    Positioned(left: side, bottom: 12, child: const _MapKey()),
                  // The streets' credit, only while they show.
                  if (hasStreets)
                    Positioned(
                      right: 10,
                      bottom: 10,
                      child: ValueListenableBuilder<Rect>(valueListenable: _view, builder: (context, view, child) => _Credit(shown: _streetsShown(_z))),
                    ),
                  // A fine light edge round the card.
                  Positioned.fill(
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(borderRadius: corners, border: Border.all(color: Colors.white.withValues(alpha: 0.07))),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _stageOf(BhutanMapData data, Size size) {
    final lit = _counts.keys.toSet();
    // The names in from the west, the order they rise in.
    final rising = data.regions.values.toList()..sort((a, b) => a.label.dx.compareTo(b.label.dx));
    final riseOrder = {for (final (i, r) in rising.indexed) r.name: i};
    final regions = _regions;
    // Only the chosen dzongkhag's pins (none from afar); the north first, so
    // the pins lower down stand over those behind them.
    final pinned = [...?_byRegion[_region]]..sort((a, b) => b.venue.latitude!.compareTo(a.venue.latitude!));
    final marks = <_Mark>[
      for (final r in rising)
        if (!lit.contains(r.name)) _Mark(_MarkKind.label, r.label, riseOrder[r.name]!),
      for (final r in regions) _Mark(_MarkKind.cluster, _clusterAt(data, r), riseOrder[r] ?? 0),
      for (final p in pinned) _Mark(_MarkKind.pin, data.project(p.venue.latitude!, p.venue.longitude!), _pinOrder(p)),
    ];
    final children = <Widget>[
      for (final r in rising)
        if (!lit.contains(r.name)) IgnorePointer(child: _RegionName(r.name)),
      for (final r in regions)
        ExcludeSemantics(
          excluding: !_clustersShown,
          child: ExcludeFocus(
          excluding: !_clustersShown,
          child: _Cluster(
            region: r,
            count: _counts[r]!,
            active: _clustersShown,
            onTap: () {
              _touched = true;
              _auto?.cancel();
              _flyTo(r);
            },
          ),
        ),
        ),
      // Only once they show: a hidden pin is neither reached nor read out.
      for (final p in pinned)
        ExcludeSemantics(
          excluding: !_pinsShown,
          child: ExcludeFocus(excluding: !_pinsShown, child: _Pin(place: p, link: widget.link, onOpen: () => widget.onOpen(p))),
        ),
    ];
    final streets = _streets(data);
    final town = _town == null ? null : MapTown.pick(dzongkhag: _town, here: _middle(_byRegion[_town] ?? const []));
    return Stack(
      clipBehavior: Clip.hardEdge,
      children: [
        Positioned.fill(
          child: MouseRegion(
            onHover: (e) => _hovering(e.localPosition),
            onExit: (_) => _hover.value = null,
            cursor: SystemMouseCursors.basic,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (d) => _tapped(d.localPosition),
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _MapPainter(
                    data: data,
                    lit: lit,
                    view: _view,
                    z: () => _z,
                    rise: _rise,
                    riseOrder: riseOrder,
                    hover: _hover,
                    streets: streets,
                    town: town == null ? null : data.project(town.lat, town.lng),
                    townRadius: town == null ? 0 : (town.span * 2.4) * data.unitsPerMetre,
                  ),
                ),
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: Flow(
            delegate: _MarksFlow(
              marks: marks,
              view: _view,
              z: () => _z,
              rise: _rise,
              riseCount: rising.length,
              pins: _pins,
            ),
            children: children,
          ),
        ),
        // The lit place's card, over its pin.
        Positioned.fill(child: IgnorePointer(child: _PinCardLayer(state: this, size: size))),
        // A dzongkhag's name and count under the mouse.
        ValueListenableBuilder<(String, Offset)?>(
          valueListenable: _hover,
          builder: (context, hover, _) {
            if (hover == null || hover.$1 == _empty.value) return const SizedBox.shrink();
            final (region, at) = hover;
            final n = _counts[region] ?? 0;
            return Positioned(
              left: (at.dx + 14).clamp(6.0, math.max(6.0, size.width - 190)),
              top: (at.dy - 44).clamp(6.0, math.max(6.0, size.height - 40)),
              child: IgnorePointer(child: _MapNote(title: region, line: n == 0 ? 'No places yet' : (n == 1 ? '1 place · tap to zoom in' : '$n places · tap to zoom in'))),
            );
          },
        ),
        // A dzongkhag without places, pressed: register one there.
        ValueListenableBuilder<String?>(
          valueListenable: _empty,
          builder: (context, region, _) {
            final shape = region == null ? null : data.regions[region];
            if (shape == null) return const SizedBox.shrink();
            final at = _toStage(shape.label);
            const width = 250.0;
            return Positioned(
              left: (at.dx - width / 2).clamp(8.0, math.max(8.0, size.width - width - 8)),
              top: (at.dy + 10).clamp(8.0, math.max(8.0, size.height - 96)),
              width: width,
              child: _EmptyNote(region: region!, onRegister: widget.onRegister, onClose: () => _empty.value = null),
            );
          },
        ),
      ],
    );
  }

  /// A lit dzongkhag's cluster: in the middle of its places on the map, else
  /// where its name goes.
  Offset _clusterAt(BhutanMapData data, String region) {
    final middle = _middle(_byRegion[region] ?? const []);
    return middle == null ? (data.regions[region]?.label ?? Offset.zero) : data.project(middle.latitude, middle.longitude);
  }

  /// When [place]'s pin drops in: its order among its dzongkhag's.
  int _pinOrder(_Place place) => (_byRegion[place.dzongkhag] ?? const <_Place>[]).indexOf(place);
}

/// Draws the map: the dzongkhags (rising in from the west at first; those
/// with places lit green with a fine gold edge, clearing as the camera
/// closes in), and, close up, the town's streets, roads and river under a
/// round fade so they end softly. Every line one screen pixel or so wide at
/// any zoom.
class _MapPainter extends CustomPainter {
  final BhutanMapData data;
  final Set<String> lit;
  final ValueListenable<Rect> view;
  final double Function() z;
  final Animation<double> rise;
  final Map<String, int> riseOrder;
  final ValueListenable<(String, Offset)?> hover;
  final List<ui.Path>? streets;
  final Offset? town;
  final double townRadius;

  _MapPainter({
    required this.data,
    required this.lit,
    required this.view,
    required this.z,
    required this.rise,
    required this.riseOrder,
    required this.hover,
    required this.streets,
    required this.town,
    required this.townRadius,
  }) : super(repaint: Listenable.merge([view, rise, hover]));

  @override
  void paint(Canvas canvas, Size size) {
    final box = view.value;
    if (box.isEmpty) return;
    final s = size.width / box.width;
    final close = z();
    final hovered = hover.value?.$1;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    // A soft light over the middle of the night.
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0, -0.2),
          radius: 0.9,
          colors: [Colors.white.withValues(alpha: 0.05), Colors.white.withValues(alpha: 0)],
        ).createShader(Offset.zero & size),
    );
    // A fine grid of dots on the night, going as the camera closes in.
    final dots = 0.07 * (1 - close);
    if (dots > 0.004) {
      canvas.drawRawPoints(
        ui.PointMode.points,
        _dotsFor(size),
        Paint()
          ..color = Colors.white.withValues(alpha: dots)
          ..strokeWidth = 1.5
          ..strokeCap = StrokeCap.round,
      );
    }
    canvas.save();
    canvas.scale(s);
    canvas.translate(-box.left, -box.top);
    final hair = 1 / s;
    final n = riseOrder.length;
    for (final region in data.regions.values) {
      final t = _riseAt(rise.value, riseOrder[region.name] ?? 0, n);
      if (t <= 0) continue;
      final on = lit.contains(region.name);
      canvas.save();
      if (t < 1) canvas.translate(0, (1 - t) * 16 / s);
      final fill = on ? _MapInk.lit : (region.name == hovered ? _MapInk.landLit : _MapInk.land);
      // Close in, the land clears to one quiet night, so the town's streets carry it.
      final fillAlpha = 1 - close * (on ? 0.94 : 0.75);
      canvas.drawPath(region.path, Paint()..color = fill.withValues(alpha: fill.a * fillAlpha * t));
      if (on && region.name == hovered) {
        canvas.drawPath(region.path, Paint()..color = Colors.white.withValues(alpha: 0.08 * t));
      }
      canvas.drawPath(
        region.path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = hair * (on ? 1.3 : 0.9)
          ..strokeJoin = StrokeJoin.round
          ..color = (on ? _MapInk.litEdge : _MapInk.edge).withValues(alpha: (on ? _MapInk.litEdge : _MapInk.edge).a * t * (1 - close * (on ? 0.85 : 0.6))),
      );
      canvas.restore();
    }
    // The town: hidden from afar, fading in from about a third of the way.
    final roads = streets, centre = town;
    final shown = _streetsShown(close);
    if (roads != null && centre != null && close >= 0.15 && shown > 0) {
      final area = Rect.fromCircle(center: centre, radius: townRadius);
      // Kept inside the round fade: nothing reaches the edge of its box.
      canvas.save();
      canvas.clipPath(Path()..addOval(area));
      canvas.saveLayer(area, Paint()..color = Color.fromRGBO(0, 0, 0, shown));
      Paint line(Color color, double px) => Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = hair * px
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = color;
      canvas.drawPath(roads[4], line(_MapInk.river, 2.4));
      canvas.drawPath(roads[3], line(_MapInk.street.withValues(alpha: _MapInk.street.a * 0.7), 0.7));
      canvas.drawPath(roads[2], line(_MapInk.street, 0.9));
      canvas.drawPath(roads[1], line(_MapInk.road, 1.4));
      canvas.drawPath(roads[0], line(_MapInk.main, 2.2));
      // Its edge fades out round the town, no hard box.
      canvas.drawRect(
        area.inflate(hair * 6),
        Paint()
          ..blendMode = BlendMode.dstIn
          ..shader = const RadialGradient(colors: [Color(0xFF000000), Color(0xFF000000), Color(0x00000000)], stops: [0, 0.5, 1]).createShader(area),
      );
      canvas.restore();
      canvas.restore();
    }
    canvas.restore();
    // A soft vignette at the corners.
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = const RadialGradient(
          radius: 1,
          colors: [Color(0x00000000), Color(0x00000000), Color(0x33000000)],
          stops: [0, 0.6, 1],
        ).createShader(Offset.zero & size),
    );
    canvas.restore();
  }

  /// The dots' grid for a stage of [size], made once.
  static Float32List _dotsFor(Size size) {
    if (size == _dotsSize && _dots != null) return _dots!;
    const step = 16.0;
    final points = <double>[
      for (var y = step / 2; y < size.height; y += step)
        for (var x = step / 2; x < size.width; x += step) ...[x, y],
    ];
    _dotsSize = size;
    return _dots = Float32List.fromList(points);
  }

  static Size? _dotsSize;
  static Float32List? _dots;

  @override
  bool shouldRepaint(_MapPainter old) =>
      old.data != data || !setEquals(old.lit, lit) || old.streets != streets || old.town != town || old.townRadius != townRadius;
}

/// How far the [order]th of [count] has risen, [t] of the way through the
/// rise: one after another, from the west.
double _riseAt(double t, int order, int count) {
  if (t >= 1) return 1;
  final start = count <= 1 ? 0.0 : order / count * 0.5;
  return Curves.easeOutCubic.transform(((t - start) / 0.5).clamp(0.0, 1.0));
}

/// Places the names, clusters and pins over the map at their spots, each
/// frame, without building them again: names fading as the camera leaves
/// Bhutan, clusters as it closes in, and pins dropping in one by one, with a
/// little spring, once it is close.
class _MarksFlow extends FlowDelegate {
  final List<_Mark> marks;
  final ValueListenable<Rect> view;
  final double Function() z;
  final Animation<double> rise;
  final int riseCount;
  final AnimationController pins;

  _MarksFlow({required this.marks, required this.view, required this.z, required this.rise, required this.riseCount, required this.pins})
      : super(repaint: Listenable.merge([view, rise, pins]));

  @override
  BoxConstraints getConstraintsForChild(int i, BoxConstraints constraints) => BoxConstraints.loose(const Size(280, 160));

  @override
  void paintChildren(FlowPaintingContext context) {
    final box = view.value;
    if (box.isEmpty) return;
    final size = context.size;
    final s = size.width / box.width;
    final close = z();
    final elapsed = (pins.value * (pins.duration?.inMilliseconds ?? 0)).toDouble();
    final taken = <Offset>[];
    for (var i = 0; i < marks.length && i < context.childCount; i++) {
      final mark = marks[i];
      final at = (mark.at - box.topLeft) * s;
      if (at.dx < -160 || at.dy < -120 || at.dx > size.width + 160 || at.dy > size.height + 160) continue;
      final child = context.getChildSize(i) ?? Size.zero;
      double opacity;
      var x = at.dx - child.width / 2, y = at.dy - child.height / 2;
      switch (mark.kind) {
        case _MarkKind.label:
          opacity = (1 - close * 4).clamp(0.0, 1.0) * _riseAt(rise.value, mark.order, riseCount);
        case _MarkKind.cluster:
          opacity = (1 - close * 3).clamp(0.0, 1.0) * _riseAt(rise.value, mark.order, riseCount);
        case _MarkKind.pin:
          if (close < 0.75 || pins.value == 0) continue;
          // Places on one spot stand side by side, each reachable.
          var spot = at;
          for (var k = 1; k < 9 && taken.any((o) => (o - spot).distanceSquared < 15 * 15); k++) {
            spot = at + Offset((k.isOdd ? 1 : -1) * 17.0 * ((k + 1) ~/ 2), 0);
          }
          taken.add(spot);
          final t = ((elapsed - mark.order.clamp(0, 24) * 70) / 520).clamp(0.0, 1.0);
          if (t <= 0) continue;
          opacity = Curves.easeOut.transform(t);
          x = spot.dx - child.width / 2;
          y = spot.dy - child.height - (1 - Curves.easeOutBack.transform(t)) * 18;
      }
      if (opacity <= 0.01) continue;
      context.paintChild(i, transform: Matrix4.translationValues(x, y, 0), opacity: opacity.clamp(0.0, 1.0));
    }
  }

  @override
  bool shouldRepaint(_MarksFlow old) => !identical(old.marks, marks);
}

/// A dzongkhag's name on the map (those with places show their cluster).
class _RegionName extends StatelessWidget {
  final String name;

  const _RegionName(this.name);

  @override
  Widget build(BuildContext context) {
    return Text(
      name,
      style: TextStyle(
        fontSize: 10.5,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.3,
        color: _MapInk.label,
        shadows: const [Shadow(color: Color(0x66000000), blurRadius: 6)],
      ),
    );
  }
}

/// A lit dzongkhag from afar: a gold bubble with how many places it has (a
/// little bigger the more), that beckons (on each of the page's beats a ring
/// spreads from it); its name over it under the mouse; pressing it flies in.
class _Cluster extends StatefulWidget {
  final String region;
  final int count;
  final bool active;
  final VoidCallback onTap;

  const _Cluster({required this.region, required this.count, required this.active, required this.onTap});

  @override
  State<_Cluster> createState() => _ClusterState();
}

class _ClusterState extends State<_Cluster> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800));
  bool _lit = false;
  int? _beat;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final beat = _Beat.of(context);
    if (_beat != null && beat != _beat && widget.active && !reduceMotion(context) && _inView(context)) _c.forward(from: 0);
    _beat = beat;
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.count;
    // A little bigger the more places it has.
    final d = 24.0 + math.min(n, 30) * 0.4;
    return Semantics(
      button: true,
      label: '${widget.region}, ${n == 1 ? '1 place' : '$n places'}. Zoom in',
      excludeSemantics: true,
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        onFocusChange: (on) => setState(() => _lit = on),
        actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => widget.onTap())},
        child: MouseRegion(
          onEnter: (_) => setState(() => _lit = true),
          onExit: (_) => setState(() => _lit = false),
          child: GestureDetector(
            onTap: widget.onTap,
            child: SizedBox.square(
              dimension: d,
              child: AnimatedBuilder(
                animation: _c,
                builder: (context, _) {
                  final t = Curves.easeOut.transform(_c.value);
                  return Stack(
                    clipBehavior: Clip.none,
                    alignment: Alignment.center,
                    children: [
                      if (_c.isAnimating)
                        OverflowBox(
                          maxWidth: d * 2.2,
                          maxHeight: d * 2.2,
                          child: Container(
                            width: d + d * 1.1 * t,
                            height: d + d * 1.1 * t,
                            decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: _MapInk.gold.withValues(alpha: 0.7 * (1 - t)), width: 1.5)),
                          ),
                        ),
                      AnimatedScale(
                        scale: _lit ? 1.14 : 1,
                        duration: Motion.of(context, Motion.hover),
                        curve: Motion.pop,
                        child: Container(
                          width: d,
                          height: d,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: const LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [Color(0xFFFBDD8A), _MapInk.gold, Color(0xFFD59A2A)],
                            ),
                            border: Border.all(color: Colors.white, width: 1.8),
                            boxShadow: [
                              BoxShadow(color: _MapInk.gold.withValues(alpha: _lit ? 0.75 : 0.5), blurRadius: _lit ? 18 : 12),
                              const BoxShadow(color: Color(0x4D000000), blurRadius: 6, offset: Offset(0, 2)),
                            ],
                          ),
                          child: Text(
                            '$n',
                            style: TextStyle(
                              fontSize: d < 28 ? 11.5 : 13,
                              fontWeight: FontWeight.w800,
                              height: 1,
                              color: const Color(0xFF3B2A05),
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                        ),
                      ),
                      // Its name over it, under the mouse or the keyboard's focus.
                      Positioned(
                        bottom: d + 7,
                        child: IgnorePointer(
                          child: AnimatedOpacity(
                            opacity: _lit ? 1 : 0,
                            duration: Motion.of(context, Motion.hover),
                            child: _MapNote(title: widget.region, line: '${n == 1 ? '1 place' : '$n places'} · tap to zoom in'),
                          ),
                        ),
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

/// A place's pin: gold if it takes joins online, white if not; it opens the
/// place's page (Enter too), and lights with its row in the list.
class _Pin extends StatelessWidget {
  final _Place place;
  final _MapLink link;
  final VoidCallback onOpen;

  const _Pin({required this.place, required this.link, required this.onOpen});

  static const size = Size(22, 29);

  @override
  Widget build(BuildContext context) {
    final booking = place.booking;
    void light(bool on) => on ? link.lit = place.id : (link.lit == place.id ? link.lit = null : null);
    return Semantics(
      link: true,
      label: [place.name, place.area, if (booking != null) _bookingLabel(booking)].join(', '),
      excludeSemantics: true,
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        onFocusChange: light,
        actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => onOpen())},
        child: MouseRegion(
          onEnter: (_) => light(true),
          onExit: (_) => light(false),
          child: GestureDetector(
          onTap: onOpen,
          child: ListenableBuilder(
            listenable: link,
            builder: (context, _) {
              final lit = link.lit == place.id;
              return AnimatedScale(
                scale: lit ? 1.25 : 1,
                alignment: Alignment.bottomCenter,
                duration: Motion.of(context, Motion.hover),
                curve: Motion.pop,
                child: CustomPaint(size: size, painter: _PinPainter(gold: place.price != null, lit: lit)),
              );
            },
          ),
        ),
        ),
      ),
    );
  }
}

/// A pin: a drop standing on its point, with a dark eye, its shadow on the
/// ground; lit, a soft gold ring round its point.
class _PinPainter extends CustomPainter {
  final bool gold;
  final bool lit;

  const _PinPainter({required this.gold, this.lit = false});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final r = w / 2 - 1.5;
    final c = Offset(w / 2, r + 1.5);
    if (lit) {
      canvas.drawOval(Rect.fromCenter(center: Offset(w / 2, h - 1.5), width: w * 1.1, height: 7), Paint()..color = _MapInk.gold.withValues(alpha: 0.45));
    }
    canvas.drawOval(Rect.fromCenter(center: Offset(w / 2, h - 1.5), width: w * 0.5, height: 3.5), Paint()..color = const Color(0x66000000));
    final drop = Path()
      ..moveTo(w / 2, h - 2)
      ..cubicTo(w / 2 - r * 0.5, h - r * 1.2, c.dx - r, c.dy + r * 0.55, c.dx - r, c.dy)
      ..arcToPoint(Offset(c.dx + r, c.dy), radius: Radius.circular(r))
      ..cubicTo(c.dx + r, c.dy + r * 0.55, w / 2 + r * 0.5, h - r * 1.2, w / 2, h - 2)
      ..close();
    canvas.drawShadow(drop, Colors.black, 3, false);
    final face = gold ? _MapInk.gold : _MapInk.white;
    canvas.drawPath(
      drop,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color.lerp(face, Colors.white, 0.35)!, Color.lerp(face, gold ? const Color(0xFF9A6A12) : const Color(0xFF9FB5AA), 0.3)!],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(drop, Paint()..style = PaintingStyle.stroke..strokeWidth = 1..color = Colors.white.withValues(alpha: 0.85));
    canvas.drawCircle(c, r * 0.36, Paint()..color = gold ? const Color(0xFF5A3D06) : _C.forest);
  }

  @override
  bool shouldRepaint(_PinPainter old) => old.gold != gold || old.lit != lit;
}

/// The lit place's card over its pin: its photo, name and how to join;
/// under the pin near the top, kept inside at the sides.
class _PinCardLayer extends StatelessWidget {
  final _PlacesMapState state;
  final Size size;

  const _PinCardLayer({required this.state, required this.size});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([state.widget.link, state._view, state._pins]),
      builder: (context, _) {
        final id = state.widget.link.lit;
        final place = id == null ? null : state.widget.places.where((p) => p.id == id).firstOrNull;
        if (place == null || !place.venue.hasLocation || place.dzongkhag != state._region || !state._pinsShown || state._pins.value == 0) {
          return const SizedBox.shrink();
        }
        final at = state._toStage(state._data!.project(place.venue.latitude!, place.venue.longitude!));
        if (at.dx < 0 || at.dy < 0 || at.dx > size.width || at.dy > size.height) return const SizedBox.shrink();
        const width = 272.0, height = 76.0;
        final pin = _Pin.size.height * 1.25;
        final below = at.dy - pin - height - 10 < 6;
        final left = (at.dx - width / 2).clamp(6.0, math.max(6.0, size.width - width - 6)).toDouble();
        final top = below ? at.dy + 8 : at.dy - pin - height - 8;
        final booking = place.booking;
        final kindName = place.kind?.name;
        final price = place.priceText;
        final line = [if (kindName != null) kindName, if (price != null) price].join(' · ');
        return Stack(
          children: [
            Positioned(
              left: left,
              top: top,
              width: width,
              height: height,
              child: Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: _MapInk.card,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: _MapInk.gold.withValues(alpha: 0.5)),
                  boxShadow: const [BoxShadow(color: Color(0x59000000), blurRadius: 22, offset: Offset(0, 10))],
                ),
                child: Row(
                  children: [
                    ClipRRect(borderRadius: BorderRadius.circular(11), child: SizedBox(width: 60, height: 60, child: _PlacePhoto(place, width: 60))),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(place.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, height: 1.2, color: _MapInk.cardText)),
                          if (line.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(line, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w500, height: 1.2, color: _MapInk.cardMuted)),
                          ],
                          if (booking != null) ...[const SizedBox(height: 6), _BookingPill(booking, plain: true)],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// A small dark note on the map: a dzongkhag's name and how many places.
class _MapNote extends StatelessWidget {
  final String title;
  final String line;

  const _MapNote({required this.title, required this.line});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
      decoration: BoxDecoration(
        color: _MapInk.card,
        borderRadius: BorderRadius.circular(12),
        boxShadow: const [BoxShadow(color: Color(0x4D000000), blurRadius: 16, offset: Offset(0, 6))],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: _MapInk.cardText)),
          Text(line, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: _MapInk.cardMuted)),
        ],
      ),
    );
  }
}

/// A dzongkhag with no places yet, pressed: "No places here yet", and an
/// invitation to register one there.
class _EmptyNote extends StatelessWidget {
  final String region;
  final VoidCallback onRegister;
  final VoidCallback onClose;

  const _EmptyNote({required this.region, required this.onRegister, required this.onClose});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
      decoration: BoxDecoration(
        color: _MapInk.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _MapInk.gold.withValues(alpha: 0.45)),
        boxShadow: const [BoxShadow(color: Color(0x59000000), blurRadius: 22, offset: Offset(0, 10))],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('No places in $region yet', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: _MapInk.cardText)),
                const SizedBox(height: 3),
                Text('Run one here?', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _MapInk.cardMuted)),
                const SizedBox(height: 6),
                _ArrowLink(label: 'Register it', onTap: onRegister),
              ],
            ),
          ),
          IconButton(
            onPressed: onClose,
            tooltip: 'Close',
            visualDensity: VisualDensity.compact,
            iconSize: 16,
            icon: Icon(Icons.close_rounded, color: _MapInk.cardMuted),
          ),
        ],
      ),
    );
  }
}

/// How much of the town's streets show at closeness [close] (0 all of
/// Bhutan, 1 the town): from about a third of the way in.
double _streetsShown(double close) => ((close - 0.3) / 0.45).clamp(0.0, 1.0);

/// © OpenStreetMap, as the streets' licence asks, opening its copyright
/// page; fading with the streets, and gone (not reached or read out) while
/// they are (the country's map is Natural Earth's, public domain).
class _Credit extends StatelessWidget {
  /// How much of the streets show.
  final double shown;

  const _Credit({required this.shown});

  @override
  Widget build(BuildContext context) {
    final hidden = shown <= 0;
    return IgnorePointer(
      ignoring: hidden,
      child: ExcludeSemantics(
        excluding: hidden,
        child: Opacity(
          opacity: shown,
          child: Semantics(
            link: true,
            label: '© OpenStreetMap',
            excludeSemantics: true,
            child: InkWell(
              onTap: () => openExternal(context, Uri.parse('https://www.openstreetmap.org/copyright')),
              borderRadius: BorderRadius.circular(6),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                child: Text('© OpenStreetMap', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: Colors.white.withValues(alpha: 0.6))),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Frosted glass over the map: the map's night blurred through a soft green
/// tint, a fine light edge, a soft shadow.
class _Glass extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;

  const _Glass({required this.child, this.padding = EdgeInsets.zero});

  @override
  Widget build(BuildContext context) {
    final round = BorderRadius.circular(999);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: round,
        boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 20, spreadRadius: -4, offset: Offset(0, 8))],
      ),
      child: ClipRRect(
        borderRadius: round,
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 14, sigmaY: 14),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              color: _MapInk.glass,
              borderRadius: round,
              border: Border.all(color: Colors.white.withValues(alpha: 0.13)),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Over the map, on frosted glass: all of Bhutan, then the busiest
/// dzongkhags with how many places ("Thimphu 20"), the rest under More;
/// scrolling sideways if they still don't fit.
class _MapBar extends StatelessWidget {
  final List<(String, int)> regions;
  final String? chosen;
  final int shown;
  final ValueChanged<String?> onChoose;

  const _MapBar({required this.regions, required this.chosen, required this.shown, required this.onChoose});

  @override
  Widget build(BuildContext context) {
    final first = regions.take(shown).toList();
    final rest = regions.skip(shown).toList();
    final picked = rest.where((r) => r.$1 == chosen).firstOrNull;
    return Align(
      alignment: Alignment.centerLeft,
      child: _Glass(
        padding: const EdgeInsets.all(4),
        child: ScrollConfiguration(
          behavior: ScrollConfiguration.of(context).copyWith(dragDevices: ui.PointerDeviceKind.values.toSet(), scrollbars: false),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _MapTab(label: 'Bhutan', icon: Icons.public_rounded, on: chosen == null, onTap: () => onChoose(null)),
                for (final (name, n) in first) _MapTab(label: name, count: n, on: chosen == name, onTap: () => onChoose(name)),
                if (rest.isNotEmpty)
                  MenuAnchor(
                    alignmentOffset: const Offset(0, 10),
                    style: MenuStyle(
                      backgroundColor: WidgetStatePropertyAll(_MapInk.card),
                      surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
                      elevation: const WidgetStatePropertyAll(12),
                      shadowColor: const WidgetStatePropertyAll(Color(0x66000000)),
                      shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                      padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(vertical: 6)),
                      maximumSize: const WidgetStatePropertyAll(Size(260, 320)),
                    ),
                    menuChildren: [
                      for (final (name, n) in rest)
                        MenuItemButton(
                          onPressed: () => onChoose(name),
                          child: SizedBox(
                            width: 168,
                            child: Row(
                              children: [
                                Expanded(child: Text(name, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: _MapInk.cardText))),
                                Text(
                                  '$n',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: _C._pick(const Color(0xFF9A6A12), _MapInk.gold),
                                    fontFeatures: const [FontFeature.tabularFigures()],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                    builder: (context, menu, _) => _MapTab(
                      label: picked?.$1 ?? 'More',
                      count: picked?.$2,
                      on: picked != null,
                      more: true,
                      onTap: () => menu.isOpen ? menu.close() : menu.open(),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One of the map bar's choices, lit white when chosen; More has a chevron.
class _MapTab extends StatefulWidget {
  final String label;
  final int? count;
  final IconData? icon;
  final bool on;
  final bool more;
  final VoidCallback onTap;

  const _MapTab({required this.label, this.count, this.icon, required this.on, this.more = false, required this.onTap});

  @override
  State<_MapTab> createState() => _MapTabState();
}

class _MapTabState extends State<_MapTab> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final on = widget.on;
    final ink = on ? _C.forest : Colors.white.withValues(alpha: _hover ? 1 : 0.84);
    final count = widget.count;
    return Semantics(
      button: true,
      selected: on,
      label: count == null ? (widget.more ? 'More dzongkhags' : widget.label) : '${widget.label}, ${count == 1 ? '1 place' : '$count places'}',
      excludeSemantics: true,
      child: InkWell(
        onTap: widget.onTap,
        onHover: (v) => setState(() => _hover = v),
        onFocusChange: (v) => setState(() => _hover = v),
        borderRadius: BorderRadius.circular(999),
        splashFactory: NoSplash.splashFactory,
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
        child: AnimatedContainer(
          duration: Motion.of(context, Motion.hover),
          curve: Motion.ease,
          padding: EdgeInsets.fromLTRB(widget.icon != null ? 10 : 13, 8, widget.more ? 9 : 13, 8),
          decoration: BoxDecoration(
            color: on ? Colors.white : Colors.white.withValues(alpha: _hover ? 0.1 : 0),
            borderRadius: BorderRadius.circular(999),
            boxShadow: on ? const [BoxShadow(color: Color(0x40000000), blurRadius: 10, offset: Offset(0, 3))] : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.icon != null) ...[Icon(widget.icon, size: 14, color: on ? _C.forest : ink), const SizedBox(width: 6)],
              Text(widget.label, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, height: 1.1, letterSpacing: 0.1, color: ink)),
              if (count != null) ...[
                const SizedBox(width: 6),
                Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    height: 1.1,
                    color: on ? const Color(0xFF9A6A12) : _MapInk.gold,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
              if (widget.more) ...[const SizedBox(width: 3), Icon(Icons.expand_more_rounded, size: 16, color: ink)],
            ],
          ),
        ),
      ),
    );
  }
}

/// The pins' key, on glass: a gold pin takes joins online, a white one doesn't.
class _MapKey extends StatelessWidget {
  const _MapKey();

  @override
  Widget build(BuildContext context) {
    Widget item(bool gold, String label) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            CustomPaint(size: const Size(11, 14), painter: _PinPainter(gold: gold)),
            const SizedBox(width: 6),
            Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, height: 1.1, color: Colors.white.withValues(alpha: 0.8))),
          ],
        );
    return _Glass(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      child: Row(mainAxisSize: MainAxisSize.min, children: [item(true, 'Joins online'), const SizedBox(width: 14), item(false, 'Call or WhatsApp')]),
    );
  }
}

/// The places beside the map, following it: with a dzongkhag chosen (a tab,
/// its cluster, the dzongkhag itself, or the map flying there by itself) only
/// that dzongkhag's, with a way back to all of Bhutan; else every place, by
/// dzongkhag (the busiest first; pressing one's name flies the map there).
/// A row and its pin light together. As tall as the map, scrolling inside,
/// fading at its foot; a new choice fades in.
class _PlacesList extends StatelessWidget {
  final List<_Place> places;
  final _MapLink link;
  final _Layout layout;
  final void Function(_Place place) onOpen;

  const _PlacesList({required this.places, required this.link, required this.layout, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final corners = BorderRadius.circular(layout.wide ? 26 : 22);
    return Container(
      decoration: BoxDecoration(
        color: _C.card,
        borderRadius: corners,
        border: Border.all(color: _C.line),
        boxShadow: _C.shadow(alpha: 0.07, blur: 30, dy: 14),
      ),
      child: ClipRRect(
        borderRadius: corners,
        child: places.isEmpty
            ? Center(child: Text('Places open soon.', style: _bodyText(layout)))
            : ValueListenableBuilder<String?>(
                valueListenable: link.region,
                builder: (context, region, _) {
                  final shown = region == null ? places : [for (final p in places) if (p.dzongkhag == region) p];
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _ListHead(
                        region: region,
                        places: shown,
                        dzongkhags: {for (final p in places) p.dzongkhag}.length,
                        onAll: () => link.fly(null),
                      ),
                      Divider(height: 1, thickness: 1, color: _C.line),
                      Expanded(
                        child: AnimatedSwitcher(
                          duration: Motion.of(context, const Duration(milliseconds: 320)),
                          switchInCurve: Motion.ease,
                          switchOutCurve: Curves.easeIn,
                          transitionBuilder: (child, animation) => FadeTransition(
                            opacity: animation,
                            child: SlideTransition(position: Tween(begin: const Offset(0, 0.015), end: Offset.zero).animate(animation), child: child),
                          ),
                          child: KeyedSubtree(key: ValueKey(region ?? ''), child: _rows(region, shown)),
                        ),
                      ),
                    ],
                  );
                },
              ),
      ),
    );
  }

  Widget _rows(String? region, List<_Place> shown) {
    Widget row(_Place p) => _PlaceRow(place: p, link: link, iconOnly: !layout.medium, onOpen: () => onOpen(p));
    final List<Widget> rows;
    if (region != null) {
      rows = [for (final p in shown) row(p)];
    } else {
      final groups = <String, List<_Place>>{};
      for (final p in shown) {
        (groups[p.dzongkhag] ??= []).add(p);
      }
      final order = groups.keys.toList()
        ..sort((a, b) => groups[b]!.length != groups[a]!.length ? groups[b]!.length.compareTo(groups[a]!.length) : a.compareTo(b));
      rows = [
        for (final r in order) ...[
          _GroupHead(region: r, count: groups[r]!.length, onTap: () => link.fly(r)),
          for (final p in groups[r]!) row(p),
        ],
      ];
    }
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (bounds) => LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: const [Color(0xFF000000), Color(0xFF000000), Color(0x00000000)],
        stops: [0, 1 - 44 / math.max(bounds.height, 45.0), 1],
      ).createShader(bounds),
      child: ListView(padding: const EdgeInsets.fromLTRB(10, 8, 10, 40), children: rows),
    );
  }
}

/// The list's head: the dzongkhag shown (or all of Bhutan), how many places
/// it has, and, for a dzongkhag, the way back to all of Bhutan.
class _ListHead extends StatelessWidget {
  final String? region;
  final List<_Place> places;
  final int dzongkhags;
  final VoidCallback onAll;

  const _ListHead({required this.region, required this.places, required this.dzongkhags, required this.onAll});

  @override
  Widget build(BuildContext context) {
    final n = places.length;
    final pinned = places.where((p) => p.venue.hasLocation).length;
    final count = n == 1 ? '1 place' : '$n places';
    final line = region == null
        ? '$count in ${dzongkhags == 1 ? '1 dzongkhag' : '$dzongkhags dzongkhags'}'
        : [count, if (pinned < n) '$pinned on the map'].join(' · ');
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 16, 14, 14),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: _C.mint, borderRadius: BorderRadius.circular(12)),
            child: Icon(region == null ? Icons.public_rounded : Icons.place_rounded, size: 20, color: _C.mintText),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(region ?? 'All of Bhutan', maxLines: 1, overflow: TextOverflow.ellipsis, style: _titleStyle(19)),
                const SizedBox(height: 2),
                Text(line, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: _C.body)),
              ],
            ),
          ),
          if (region != null) ...[const SizedBox(width: 10), _AllButton(onTap: onAll)],
        ],
      ),
    );
  }
}

/// Back to all of Bhutan, from a dzongkhag's list.
class _AllButton extends StatefulWidget {
  final VoidCallback onTap;

  const _AllButton({required this.onTap});

  @override
  State<_AllButton> createState() => _AllButtonState();
}

class _AllButtonState extends State<_AllButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Show all of Bhutan',
      excludeSemantics: true,
      child: InkWell(
        onTap: widget.onTap,
        onHover: (v) => setState(() => _hover = v),
        onFocusChange: (v) => setState(() => _hover = v),
        borderRadius: BorderRadius.circular(999),
        splashFactory: NoSplash.splashFactory,
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
        child: AnimatedContainer(
          duration: Motion.of(context, Motion.hover),
          curve: Motion.ease,
          padding: const EdgeInsets.fromLTRB(10, 7, 13, 7),
          decoration: BoxDecoration(
            color: _hover ? _C.mint : _C.card,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: _hover ? _C.mint : _C.line),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.arrow_back_rounded, size: 15, color: _C.mintText),
              const SizedBox(width: 6),
              Text('All Bhutan', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, height: 1.1, color: _C.mintText)),
            ],
          ),
        ),
      ),
    );
  }
}

/// A dzongkhag's name over its places in the list, and how many; pressing
/// it flies the map there (and the list shows only its places).
class _GroupHead extends StatelessWidget {
  final String region;
  final int count;
  final VoidCallback onTap;

  const _GroupHead({required this.region, required this.count, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '$region, ${count == 1 ? '1 place' : '$count places'}. Show on the map',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 14, 8, 6),
          child: Row(
            children: [
              Text(region.toUpperCase(), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.2, color: _C.navy)),
              const SizedBox(width: 8),
              Text('$count', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: _C.muted, fontFeatures: const [FontFeature.tabularFigures()])),
              const SizedBox(width: 10),
              Expanded(child: Divider(height: 1, thickness: 1, color: _C.line)),
              const SizedBox(width: 8),
              Icon(Icons.arrow_forward_rounded, size: 14, color: _C.muted),
            ],
          ),
        ),
      ),
    );
  }
}

/// One place in the list: its photo, name, kind and area; its lowest price
/// and how to join at the right. Lit with its pin.
class _PlaceRow extends StatelessWidget {
  final _Place place;
  final _MapLink link;
  final bool iconOnly;
  final VoidCallback onOpen;

  const _PlaceRow({required this.place, required this.link, required this.iconOnly, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final booking = place.booking;
    final price = place.priceText;
    final kindName = place.kind?.name;
    final line = [if (kindName != null) kindName, place.area].join(' · ');
    void light(bool on) => on ? link.lit = place.id : (link.lit == place.id ? link.lit = null : null);
    final from = price != null && price.startsWith('from ');
    return Semantics(
      link: true,
      label: [place.name, line, if (price != null) price, if (booking != null) _bookingLabel(booking)].join(', '),
      excludeSemantics: true,
      child: InkWell(
        onTap: onOpen,
        onHover: light,
        onFocusChange: light,
        borderRadius: BorderRadius.circular(14),
        splashFactory: NoSplash.splashFactory,
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
        child: ListenableBuilder(
          listenable: link,
          builder: (context, child) {
            final lit = link.lit == place.id;
            return AnimatedContainer(
              duration: Motion.of(context, Motion.hover),
              curve: Motion.ease,
              margin: const EdgeInsets.symmetric(vertical: 1),
              padding: const EdgeInsets.fromLTRB(8, 8, 12, 8),
              decoration: BoxDecoration(
                color: lit ? _C.pale : _C.card.withValues(alpha: 0),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: lit ? _C.goldLight.withValues(alpha: 0.8) : Colors.transparent),
              ),
              child: child,
            );
          },
          child: Row(
            children: [
              ClipRRect(borderRadius: BorderRadius.circular(12), child: SizedBox(width: 48, height: 48, child: _PlacePhoto(place, width: 48))),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(place.name, maxLines: iconOnly ? 2 : 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, height: 1.25, color: _C.ink)),
                    const SizedBox(height: 3),
                    Text(line, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, height: 1.2, color: _C.body)),
                  ],
                ),
              ),
              if (price != null || booking != null) ...[
                const SizedBox(width: 10),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (price != null)
                      Text.rich(
                        TextSpan(children: [
                          if (from) TextSpan(text: 'from ', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: _C.muted)),
                          TextSpan(text: from ? price.substring(5) : price),
                        ]),
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, height: 1.2, color: _C.ink, fontFeatures: const [FontFeature.tabularFigures()]),
                      ),
                    if (booking != null) ...[
                      if (price != null) const SizedBox(height: 5),
                      _BookingPill(booking, iconOnly: iconOnly, plain: true),
                    ],
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
