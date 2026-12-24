part of 'gym_welcome_page.dart';

// ─── Finishing touches: accent words, film grain, the last call's photos ────

/// A few words of a heading set apart, as an editorial page sets them:
/// Instrument Serif Italic (accentSerifFont) at 1.12 times the heading's
/// [size], inked with Health Pro's own gradient (on the paper the brand's
/// green into bronze; in the dark, or [onDark] on a deep green band, gold
/// into rose). The ink is 220% as wide as the words with a light glint in
/// its middle, and slides across once, [delay] after the heading comes into
/// view, so the glint sweeps the words; still with Reduce motion. Held as
/// one word: it never wraps inside.
class _Em extends StatefulWidget {
  final String text;
  final double size;
  final bool onDark;
  final Duration delay;

  const _Em(this.text, {required this.size, this.onDark = false, this.delay = const Duration(milliseconds: 450)});

  /// How much bigger than the words round them.
  static const scale = 1.12;

  @override
  State<_Em> createState() => _EmState();
}

class _EmState extends State<_Em> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));
  Timer? _wait;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotion(context)) {
      _wait?.cancel();
      _c.value = 1;
    } else if (_Revealed.of(context) && _wait == null && _c.value == 0) {
      _wait = Timer(widget.delay, () {
        if (mounted) _c.forward();
      });
    }
  }

  @override
  void dispose() {
    _wait?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = widget.onDark;
    // Green into bronze on the paper; gold into rose in the dark.
    final a = dark ? const Color(0xFFF0C66E) : _C._pick(const Color(0xFF0E6B43), const Color(0xFFF0C66E));
    final b = dark ? const Color(0xFFE99AA2) : _C._pick(const Color(0xFFA0652A), const Color(0xFFE99AA2));
    final glint = dark ? const Color(0xFFFFF4DC) : _C._pick(const Color(0xFFE9D3A6), const Color(0xFFFFF4DC));
    final style = TextStyle(
      fontFamily: accentSerifFont,
      fontStyle: FontStyle.italic,
      fontWeight: FontWeight.w400,
      fontSize: widget.size * _Em.scale,
      height: 1.08,
      letterSpacing: 0,
      color: Colors.white,
    );
    return AnimatedBuilder(
      animation: _c,
      child: Padding(
        // Room for the italic's lean past its last letter.
        padding: EdgeInsets.only(right: widget.size * 0.08),
        child: Text(widget.text, style: style),
      ),
      builder: (context, child) {
        // From 100% to 0%, as a background slides: the glint crosses left to right.
        final at = 1 - Curves.easeInOutCubic.transform(_c.value);
        return ShaderMask(
          blendMode: BlendMode.srcIn,
          shaderCallback: (bounds) {
            final full = bounds.width * 2.2;
            return LinearGradient(
              colors: [a, b, glint, a, b],
              stops: const [0, 0.44, 0.5, 0.56, 1],
            ).createShader(Rect.fromLTWH(-(full - bounds.width) * at, 0, full, bounds.height));
          },
          child: child,
        );
      },
    );
  }
}

/// A fine film grain over the whole page, fixed while it scrolls: a tile of
/// noise drawn once (about 5.5% strong, no blending), repeated at the
/// screen's own pixels. It never takes a press or a screen reader's notice.
class _Grain extends StatefulWidget {
  const _Grain();

  /// The tile, made once for every page.
  static Future<ui.Image>? _tile;

  static Future<ui.Image> tile() => _tile ??= () {
        const side = 160;
        final random = math.Random(7);
        final pixels = Uint8List(side * side * 4);
        // Grey at about 5.5%, stored premultiplied (as the engine reads it).
        const alpha = 14;
        for (var i = 0; i < side * side; i++) {
          final v = random.nextInt(256) * alpha ~/ 255;
          pixels[i * 4] = v;
          pixels[i * 4 + 1] = v;
          pixels[i * 4 + 2] = v;
          pixels[i * 4 + 3] = alpha;
        }
        final done = Completer<ui.Image>();
        ui.decodeImageFromPixels(pixels, side, side, ui.PixelFormat.rgba8888, done.complete);
        return done.future;
      }();

  @override
  State<_Grain> createState() => _GrainState();
}

class _GrainState extends State<_Grain> {
  ui.Image? _image;

  @override
  void initState() {
    super.initState();
    _Grain.tile().then((image) {
      if (mounted) setState(() => _image = image);
    });
  }

  @override
  Widget build(BuildContext context) {
    final image = _image;
    if (image == null) return const SizedBox.shrink();
    return IgnorePointer(
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: CustomPaint(size: Size.infinite, painter: _GrainPainter(image, MediaQuery.devicePixelRatioOf(context))),
        ),
      ),
    );
  }
}

class _GrainPainter extends CustomPainter {
  final ui.Image image;
  final double ratio;

  const _GrainPainter(this.image, this.ratio);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..filterQuality = FilterQuality.none
        ..shader = ImageShader(image, TileMode.repeated, TileMode.repeated, Matrix4.diagonal3Values(1 / ratio, 1 / ratio, 1).storage),
    );
  }

  @override
  bool shouldRepaint(_GrainPainter old) => old.image != image || old.ratio != ratio;
}

/// Behind the last call: the places' real photos (their own, then their
/// kinds' from Service types), a wall of them six across (three on a phone)
/// turned a little (-7°), faint (about a quarter) and a little greyed, clear
/// in the middle behind the words, drifting slowly up and back on the page's
/// beat, a row's height every 16 beats, while in view (_Drift; still with
/// Reduce motion). Nothing without photos.
class _PhotoWall extends ConsumerWidget {
  final _Layout layout;

  const _PhotoWall({required this.layout});

  /// Greyed a little (70% of the colour) and faint (24%), in one go.
  static const _faint = ColorFilter.matrix([
    0.7638, 0.2146, 0.0217, 0, 0, //
    0.0638, 0.9146, 0.0217, 0, 0, //
    0.0638, 0.2146, 0.7217, 0, 0, //
    0, 0, 0, 0.24, 0,
  ]);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final places = ref.watch(_placesProvider);
    final photos = <String>{
      for (final p in places)
        if (p.venue.coverPhoto case final photo?) photo,
      for (final p in places)
        if (p.kind?.photo case final photo?) photo,
    }.toList();
    if (photos.isEmpty) return const SizedBox.shrink();
    final columns = layout.medium ? 6 : 3;
    return LayoutBuilder(
      builder: (context, box) {
        const gap = 12.0;
        // Wider and taller than the band, so it still fills it turned.
        final width = box.maxWidth * 1.3;
        final cell = (width - gap * (columns - 1)) / columns;
        final cellHeight = cell * 0.75;
        final rows = ((box.maxHeight * 1.7) / (cellHeight + gap)).ceil() + 2;
        final pixels = (cell * MediaQuery.devicePixelRatioOf(context)).round();
        final wall = Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var r = 0; r < rows; r++)
              Padding(
                padding: EdgeInsets.only(bottom: gap, left: r.isOdd ? cell / 2 : 0),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var c = 0; c < columns; c++)
                      Padding(
                        padding: const EdgeInsets.only(right: gap),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: SizedBox(
                            width: cell,
                            height: cellHeight,
                            child: Image.network(
                              photos[(r * columns + c + r) % photos.length],
                              fit: BoxFit.cover,
                              cacheWidth: pixels,
                              excludeFromSemantics: true,
                              errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        );
        return IgnorePointer(
          child: ExcludeSemantics(
            child: ShaderMask(
              blendMode: BlendMode.dstIn,
              // Clear behind the words, an oval as wide as the band.
              shaderCallback: (bounds) => RadialGradient(
                center: const Alignment(-0.15, 0.1),
                radius: 0.62,
                colors: const [Color(0x00000000), Color(0x00000000), Color(0xFF000000)],
                stops: const [0, 0.42, 1],
                transform: _StretchX(bounds.width / math.max(bounds.height, 1)),
              ).createShader(bounds),
              child: ColorFiltered(
                colorFilter: _faint,
                child: ClipRect(
                  child: OverflowBox(
                    maxWidth: width + cell,
                    maxHeight: rows * (cellHeight + gap),
                    child: _Drift(
                      child: RepaintBoundary(child: wall),
                      builder: (context, drift, wall) => Transform.rotate(
                        angle: -7 * math.pi / 180,
                        child: Transform.translate(offset: Offset(0, -(0.5 - 0.5 * math.cos(drift * math.pi / 16)) * (cellHeight + gap)), child: wall),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// A round gradient drawn as an oval: [factor] times as wide as tall.
class _StretchX extends GradientTransform {
  final double factor;

  const _StretchX(this.factor);

  @override
  Matrix4? transform(Rect bounds, {TextDirection? textDirection}) {
    final c = bounds.center;
    return Matrix4.translationValues(c.dx, c.dy, 0)
      ..scaleByDouble(factor, 1, 1, 1)
      ..translateByDouble(-c.dx, -c.dy, 0, 1);
  }
}
