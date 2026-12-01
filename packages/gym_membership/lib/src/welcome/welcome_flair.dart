import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:health_pro_core/health_pro_core.dart';

/// The Welcome page's finishing touches: the lights drifting over the top's
/// green, the row of what Health Pro has under its words, and the way back
/// to the top.

// ─── Lights on the green ──────────────────────────────────────────────────

/// Soft shades drifting slowly over the top's green, so it feels alive while
/// staying plain (the user's call: no lines or bright marks on it): deeper
/// greens behind the words, so white stays easy to read on them.
/// Faded in from [lead] (the left, or the top on a phone), where the photos
/// sink into the same deep green, so there's no edge. They go round once in
/// [period] and rest while [running] is false (the top out of sight); still
/// with Reduce motion.
class HeroAurora extends StatefulWidget {
  final ValueListenable<bool> running;
  final Axis lead;
  final double fade;

  const HeroAurora({super.key, required this.running, required this.lead, required this.fade});

  static const period = Duration(seconds: 24);

  @override
  State<HeroAurora> createState() => _HeroAuroraState();
}

class _HeroAuroraState extends State<HeroAurora> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: HeroAurora.period);
  bool _still = false;

  @override
  void initState() {
    super.initState();
    widget.running.addListener(_update);
  }

  @override
  void didUpdateWidget(HeroAurora old) {
    super.didUpdateWidget(old);
    if (old.running != widget.running) {
      old.running.removeListener(_update);
      widget.running.addListener(_update);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = reduceMotion(context);
    _update();
  }

  void _update() {
    if (_still || !widget.running.value) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    widget.running.removeListener(_update);
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(painter: _AuroraPainter(_c, lead: widget.lead, fade: widget.fade)),
      ),
    );
  }
}

class _AuroraPainter extends CustomPainter {
  final Animation<double> t;
  final Axis lead;
  final double fade;

  _AuroraPainter(this.t, {required this.lead, required this.fade}) : super(repaint: t);

  /// Each light: its colour, its size (a share of the longer side), where it
  /// circles (a share of the width and height) and how far it wanders.
  static const _lights = [
    // Deep, behind the words.
    (Color(0x8C0A4D2B), 0.62, Offset(0.32, 0.3), Offset(0.14, 0.12), 0.0),
    // Teal, drifting across the middle.
    (Color(0x52116E63), 0.5, Offset(0.66, 0.52), Offset(0.18, 0.16), 2.1),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final area = Offset.zero & size;
    final turn = 2 * math.pi * t.value;
    final reach = math.max(size.width, size.height);
    canvas.saveLayer(area, Paint());
    for (final (color, radius, centre, wander, phase) in _lights) {
      // A slow figure of eight: once round across, twice up and down.
      final at = Offset(
        size.width * (centre.dx + wander.dx * math.sin(turn + phase)),
        size.height * (centre.dy + wander.dy * math.sin(2 * turn + phase)),
      );
      final r = reach * radius * (1 + 0.06 * math.sin(turn * 3 + phase));
      canvas.drawCircle(
        at,
        r,
        Paint()..shader = RadialGradient(colors: [color, color.withValues(alpha: 0)]).createShader(Rect.fromCircle(center: at, radius: r)),
      );
    }
    // In from the photos' side over [fade], so the two greens meet without a line.
    final across = lead == Axis.horizontal;
    canvas.drawRect(
      area,
      Paint()
        ..blendMode = BlendMode.dstIn
        ..shader = LinearGradient(
          begin: across ? Alignment.centerLeft : Alignment.topCenter,
          end: across ? Alignment.centerRight : Alignment.bottomCenter,
          colors: const [Color(0x00000000), Colors.black],
        ).createShader(across ? Rect.fromLTWH(0, 0, fade, size.height) : Rect.fromLTWH(0, 0, size.width, fade)),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_AuroraPainter old) => old.t != t || old.lead != lead || old.fade != fade;
}

// ─── What Health Pro has, on the green ─────────────────────────────────────

/// Under Explore services on the top's green: the 3D pictures of the first
/// kinds of service with places, overlapping (and how many more), beside how
/// many places, kinds and dzongkhags Health Pro has, counting up as the page
/// opens. Real numbers only. Each picture rises under the mouse and names
/// its kind.
class HeroProof extends StatelessWidget {
  /// The kinds with places, in the team's order.
  final List<VenueType> kinds;
  final int places;
  final int dzongkhags;

  /// The bright touch on the green.
  final Color lime;

  /// The green the pictures' rims cut out of.
  final Color rim;

  /// After the words above have come in.
  final Duration delay;

  const HeroProof({
    super.key,
    required this.kinds,
    required this.places,
    required this.dzongkhags,
    required this.lime,
    required this.rim,
    this.delay = Duration.zero,
  });

  static const _shown = 5;
  static const _size = 44.0;
  static const _overlap = 14.0;

  @override
  Widget build(BuildContext context) {
    // Kinds that share a picture show it once.
    final pictures = <String>{};
    final first = [
      for (final kind in kinds)
        if (pictures.add(kind.artAsset)) kind,
    ].take(_shown).toList();
    final more = kinds.length - first.length;
    final faces = [
      for (final (i, kind) in first.indexed)
        PopIn(delay: delay + Motion.stagger * i, child: _KindFace(kind: kind, size: _size, rim: rim)),
      if (more > 0)
        PopIn(
          delay: delay + Motion.stagger * first.length,
          child: _Face(
            size: _size,
            rim: rim,
            fill: lime,
            child: Text('+$more', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: rim, letterSpacing: -0.3)),
          ),
        ),
    ];
    final stack = SizedBox(
      width: faces.isEmpty ? 0 : _size + (_size - _overlap) * (faces.length - 1),
      height: _size + 6,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          for (final (i, face) in faces.indexed) Positioned(left: (_size - _overlap) * i, top: 3, child: face),
        ],
      ),
    );
    final plural = places == 1 ? 'place' : 'places';
    final kindWords = kinds.length == 1 ? 'kind of service' : 'kinds of service';
    final dzongkhagWords = dzongkhags == 1 ? 'dzongkhag' : 'dzongkhags';
    final count = Motion.of(context, const Duration(milliseconds: 1800));
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        _Counted(
          value: places,
          duration: count,
          delay: delay,
          builder: (n) => Text.rich(
            TextSpan(children: [
              TextSpan(text: '$n', style: TextStyle(color: lime)),
              TextSpan(text: ' $plural on Health Pro'),
            ]),
            style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800, height: 1.3, color: Colors.white, letterSpacing: -0.2),
          ),
        ),
        const SizedBox(height: 3),
        Text(
          '${kinds.length} $kindWords in $dzongkhags $dzongkhagWords',
          style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500, height: 1.35, color: Colors.white.withValues(alpha: 0.8)),
        ),
      ],
    );
    return Semantics(
      container: true,
      child: Wrap(
        spacing: 16,
        runSpacing: 12,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (faces.isNotEmpty) stack,
          FadeSlideIn(delay: delay + Motion.stagger * faces.length, offset: 12, child: words),
        ],
      ),
    );
  }
}

/// [value] counted up from nought over [duration], after [delay].
class _Counted extends StatefulWidget {
  final int value;
  final Duration duration;
  final Duration delay;
  final Widget Function(int n) builder;

  const _Counted({required this.value, required this.duration, required this.delay, required this.builder});

  @override
  State<_Counted> createState() => _CountedState();
}

class _CountedState extends State<_Counted> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this);
  late Animation<double> _t = _c;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (widget.duration == Duration.zero) {
      _c.value = 1;
      return;
    }
    _c.duration = widget.delay + widget.duration;
    _t = CurvedAnimation(
      parent: _c,
      curve: Interval(widget.delay.inMilliseconds / _c.duration!.inMilliseconds, 1, curve: Curves.easeOutCubic),
    );
    _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(animation: _t, builder: (context, _) => widget.builder((widget.value * _t.value).round()));
  }
}

/// A kind's 3D picture on a white disc, lifting a little under the mouse,
/// its name in a tip.
class _KindFace extends StatefulWidget {
  final VenueType kind;
  final double size;
  final Color rim;

  const _KindFace({required this.kind, required this.size, required this.rim});

  @override
  State<_KindFace> createState() => _KindFaceState();
}

class _KindFaceState extends State<_KindFace> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final picture = widget.size * 0.66;
    return Tooltip(
      message: widget.kind.name,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: AnimatedSlide(
          offset: Offset(0, _hover && !reduceMotion(context) ? -0.14 : 0),
          duration: Motion.hover,
          curve: Motion.ease,
          child: _Face(
            size: widget.size,
            rim: widget.rim,
            fill: Colors.white,
            child: Image.asset(
              widget.kind.artAsset,
              package: 'health_pro_core',
              width: picture,
              height: picture,
              filterQuality: FilterQuality.medium,
              excludeFromSemantics: true,
              errorBuilder: (_, __, ___) =>
                  Icon(widget.kind.iconData, size: picture * 0.8, color: widget.kind.colorOr(widget.rim)),
            ),
          ),
        ),
      ),
    );
  }
}

/// A disc of [fill] with a rim of the green round it, so the discs
/// overlapping stay apart.
class _Face extends StatelessWidget {
  final double size;
  final Color rim;
  final Color fill;
  final Widget child;

  const _Face({required this.size, required this.rim, required this.fill, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: fill,
        border: Border.all(color: rim, width: 2.5),
        boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 10, offset: Offset(0, 4))],
      ),
      child: child,
    );
  }
}

// ─── Back to the top ───────────────────────────────────────────────────────

/// A round button low in the corner once the page has scrolled past
/// [showAfter], back to the top; the ring round it fills as the page goes
/// down. It fills green under the mouse.
class BackToTopButton extends StatefulWidget {
  final ScrollController scroll;
  final double showAfter;
  final VoidCallback onPressed;

  const BackToTopButton({super.key, required this.scroll, required this.showAfter, required this.onPressed});

  @override
  State<BackToTopButton> createState() => _BackToTopButtonState();
}

class _BackToTopButtonState extends State<BackToTopButton> {
  bool _hover = false;

  static const _size = 52.0;

  @override
  Widget build(BuildContext context) {
    final green = context.brand.accent;
    final quick = Motion.of(context, Motion.card);
    return AnimatedBuilder(
      animation: widget.scroll,
      builder: (context, _) {
        // Nothing known until the page has been laid out once.
        final position = widget.scroll.hasClients && widget.scroll.position.hasContentDimensions ? widget.scroll.position : null;
        final offset = position?.pixels ?? 0;
        final end = position?.maxScrollExtent ?? 0;
        final gone = end <= 0 ? 0.0 : (offset / end).clamp(0.0, 1.0);
        final shown = offset > widget.showAfter;
        return IgnorePointer(
          ignoring: !shown,
          child: AnimatedOpacity(
            opacity: shown ? 1 : 0,
            duration: quick,
            curve: Motion.ease,
            child: AnimatedScale(
              scale: shown ? 1 : 0.6,
              duration: quick,
              curve: Motion.pop,
              child: Tooltip(
                message: 'Back to top',
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  onEnter: (_) => setState(() => _hover = true),
                  onExit: (_) => setState(() => _hover = false),
                  child: GestureDetector(
                    onTap: widget.onPressed,
                    child: AnimatedContainer(
                      duration: Motion.of(context, Motion.hover),
                      curve: Motion.ease,
                      width: _size,
                      height: _size,
                      transform: Matrix4.translationValues(0, _hover && !reduceMotion(context) ? -3 : 0, 0),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _hover ? green : LightColors.card,
                        boxShadow: [
                          BoxShadow(color: LightColors.navy.withValues(alpha: _hover ? 0.22 : 0.14), blurRadius: 22, offset: const Offset(0, 10)),
                        ],
                      ),
                      child: CustomPaint(
                        painter: _RingPainter(gone, track: LightColors.border, fill: _hover ? Colors.white : green),
                        child: Center(
                          child: Icon(Icons.arrow_upward_rounded, size: 22, color: _hover ? Colors.white : LightColors.ink),
                        ),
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

/// How far down the page is, as a ring just inside the button's edge.
class _RingPainter extends CustomPainter {
  final double gone;
  final Color track;
  final Color fill;

  const _RingPainter(this.gone, {required this.track, required this.fill});

  @override
  void paint(Canvas canvas, Size size) {
    final ring = (Offset.zero & size).deflate(4);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(ring, 0, 2 * math.pi, false, paint..color = track.withValues(alpha: 0.6));
    if (gone > 0) canvas.drawArc(ring, -math.pi / 2, 2 * math.pi * gone, false, paint..color = fill);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.gone != gone || old.track != track || old.fill != fill;
}

// ─── A light under the mouse ──────────────────────────────────────────────

/// A soft light of [color] under the mouse at [pointer] (none while it's
/// null), behind a card's words.
class PointerGlowPainter extends CustomPainter {
  final ValueListenable<Offset?> pointer;
  final Color color;
  final double radius;

  /// Just the card's edge lit near the mouse, drawn over the card.
  final bool edge;

  PointerGlowPainter({required this.pointer, required this.color, required this.radius, this.edge = false})
      : super(repaint: pointer);

  @override
  void paint(Canvas canvas, Size size) {
    final at = pointer.value;
    if (at == null || size.isEmpty) return;
    final card = RRect.fromRectAndRadius((Offset.zero & size).deflate(edge ? 0.75 : 0), Radius.circular(radius));
    final reach = edge ? 160.0 : 220.0;
    final shader = RadialGradient(
      colors: edge ? [color, color.withValues(alpha: 0)] : [color.withValues(alpha: 0.15), color.withValues(alpha: 0)],
    ).createShader(Rect.fromCircle(center: at, radius: reach));
    final paint = Paint()..shader = shader;
    if (edge) {
      paint
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2;
    }
    canvas.drawRRect(card, paint);
  }

  @override
  bool shouldRepaint(PointerGlowPainter old) =>
      old.pointer != pointer || old.color != color || old.radius != radius || old.edge != edge;
}
