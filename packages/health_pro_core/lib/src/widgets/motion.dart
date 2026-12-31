import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../sound/loading_sounds.dart';
import '../theme/brand.dart';

// Motion every service shares: numbers that count up, cards that arrive one
// after another and lift under the mouse, and shimmering shapes where a page
// is still loading. All of it stands still when they ask for less motion
// (MediaQuery.disableAnimations, which HealthProApp sets from their Reduce
// motion).

/// Whether their own Reduce motion (Account -> Appearance) asks for less
/// motion. Off by default.
bool reduceMotion(BuildContext context) => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

/// The platform's timings and curves, so every movement feels like one app:
/// quick for what answers a hand (a press, a hover), longer for what arrives.
abstract final class Motion {
  /// A press giving way, a toggle flipping.
  static const press = Duration(milliseconds: 140);

  /// Lighting up or lifting under the mouse.
  static const hover = Duration(milliseconds: 180);

  /// A menu or a section opening.
  static const dropdown = Duration(milliseconds: 220);

  /// A dialog arriving (and a little quicker leaving).
  static const modal = Duration(milliseconds: 260);
  static const modalOut = Duration(milliseconds: 180);

  /// Moving to another page.
  static const page = Duration(milliseconds: 280);

  /// The menu's light gliding to the page picked: its front edge there first,
  /// its back edge catching up.
  static const slide = Duration(milliseconds: 550);

  /// A sign-in code being checked (CodeCheck): the digits flying up and
  /// spinning away into the ring that counts; then, let in, the tick and its
  /// burst, held long enough to read before the page under it shows.
  static const scatter = Duration(milliseconds: 1000);
  static const celebrate = Duration(milliseconds: 1400);

  /// A card arriving; the next of a row [stagger] after it.
  static const card = Duration(milliseconds: 420);
  static const stagger = Duration(milliseconds: 50);

  /// What arrives on a page ([StepIn], [FadeSlideIn]): off the mark at once,
  /// then a long, soft settle ([arrive]).
  static const rise = Duration(milliseconds: 600);
  static const arrive = Curves.easeOutExpo;

  /// A dialog dropping in from a little above and landing with a touch of give.
  static const drop = Duration(milliseconds: 380);

  /// A page building itself up ([StepIn]): blocks that show within [reveal]
  /// of it opening (or of its data arriving) step in, the lowest [revealSpread]
  /// after the top one.
  static const reveal = Duration(milliseconds: 800);
  static const revealSpread = Duration(milliseconds: 420);

  /// Numbers counting up to what they are; charts drawing in.
  static const count = Duration(milliseconds: 900);
  static const chart = Duration(milliseconds: 900);

  /// Light to dark and back.
  static const theme = Duration(milliseconds: 360);

  /// Arriving and settling; leaving; both ways.
  static const ease = Curves.easeOutCubic;
  static const easeIn = Curves.easeInCubic;
  static const easeInOut = Curves.easeInOutCubic;

  /// A small overshoot, for a confirmation popping in (never a bounce).
  static const pop = Curves.easeOutBack;

  /// [d], or nothing when [context] asks for less motion.
  static Duration of(BuildContext context, Duration d) => reduceMotion(context) ? Duration.zero : d;
}

/// A thin progress rail that follows the page as its main scrollable moves.
/// Inspired by the section-progress cue on long-form 108.bt pages.
class ScrollProgressOverlay extends StatefulWidget {
  final Widget child;
  final double top;

  const ScrollProgressOverlay({super.key, required this.child, required this.top});

  @override
  State<ScrollProgressOverlay> createState() => _ScrollProgressOverlayState();
}

class _ScrollProgressOverlayState extends State<ScrollProgressOverlay> {
  double _progress = 0;

  bool _onScroll(ScrollNotification notification) {
    if (notification.depth != 0 || notification is! ScrollUpdateNotification) return false;
    final range = notification.metrics.maxScrollExtent;
    final next = range <= 0 ? 0.0 : (notification.metrics.extentBefore / range).clamp(0.0, 1.0).toDouble();
    if ((next - _progress).abs() > 0.004) setState(() => _progress = next);
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollNotification>(
      onNotification: _onScroll,
      child: Stack(
        fit: StackFit.expand,
        children: [
          widget.child,
          Positioned(
            top: widget.top,
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: AnimatedOpacity(
                  opacity: _progress > 0 ? 1 : 0,
                  duration: reduceMotion(context) ? Duration.zero : const Duration(milliseconds: 160),
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: _progress),
                    duration: reduceMotion(context) ? Duration.zero : const Duration(milliseconds: 140),
                    curve: Curves.easeOutCubic,
                    builder: (context, value, _) => SizedBox(
                      height: 10,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Positioned(
                            left: 0,
                            right: 0,
                            top: 4,
                            child: Container(
                              height: 2,
                              decoration: BoxDecoration(
                                color: context.brand.highlight.withValues(alpha: 0.18),
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          ),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: FractionallySizedBox(
                              widthFactor: value,
                              child: Container(
                                height: 3,
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(colors: [
                                    context.brand.highlight,
                                    context.brand.themedShade(const Color(0xFFFFB16E)),
                                  ]),
                                  borderRadius: BorderRadius.horizontal(right: Radius.circular(4)),
                                ),
                              ),
                            ),
                          ),
                          Align(
                            alignment: Alignment(value * 2 - 1, 0),
                            child: Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: context.brand.highlight,
                                shape: BoxShape.circle,
                                boxShadow: [BoxShadow(color: context.brand.highlight.withValues(alpha: 0.4), blurRadius: 8)],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A number that counts up to [value] when it first shows, and glides to a
/// new one when it changes. [format] writes it: `(v) => formatNu(v.round())`.
class AnimatedCount extends StatelessWidget {
  final num value;
  final String Function(num value) format;
  final TextStyle? style;
  final Duration duration;

  const AnimatedCount({
    super.key,
    required this.value,
    required this.format,
    this.style,
    this.duration = const Duration(milliseconds: 900),
  });

  /// A whole number: 0, 12, 1,250.
  static String whole(num v) => _grouped(v.round());

  static String _grouped(int n) {
    final s = n.abs().toString();
    final out = StringBuffer(n < 0 ? '-' : '');
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) out.write(',');
      out.write(s[i]);
    }
    return out.toString();
  }

  @override
  Widget build(BuildContext context) {
    final text = format(value);
    if (reduceMotion(context)) return Text(text, style: style);
    return Semantics(
      label: text,
      child: ExcludeSemantics(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: value.toDouble()),
          duration: duration,
          curve: Curves.easeOutCubic,
          builder: (context, v, _) => Text(v == value.toDouble() ? text : format(v), style: style),
        ),
      ),
    );
  }
}

/// [child] rises a little under the mouse, its shadow deepening: something
/// that opens. [radius] is the child's corners, for the shadow.
/// With a [tone] its edge and shadow take that colour too, and a [HoverPop]
/// inside it answers.
class HoverLift extends StatefulWidget {
  final Widget child;
  final double lift;
  final double radius;
  final bool enabled;
  final Color? tone;

  const HoverLift({super.key, required this.child, this.lift = 6, this.radius = 20, this.enabled = true, this.tone});

  @override
  State<HoverLift> createState() => _HoverLiftState();
}

class _HoverLiftState extends State<HoverLift> {
  bool _hover = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    final motion = !reduceMotion(context);
    final up = _hover && motion;
    final pressed = _pressed && motion;
    final scale = pressed ? 0.985 : up ? 1.015 : 1.0;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final tone = widget.tone;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Listener(
        onPointerDown: (_) => setState(() => _pressed = true),
        onPointerUp: (_) => setState(() => _pressed = false),
        onPointerCancel: (_) => setState(() => _pressed = false),
        child: AnimatedContainer(
          duration: pressed ? Motion.press : Motion.hover,
          curve: Motion.ease,
          transform: Matrix4.translationValues(0, up ? -widget.lift : pressed ? 1.0 : 0.0, 0)
            ..multiply(Matrix4.diagonal3Values(scale, scale, 1)),
          transformAlignment: Alignment.center,
          foregroundDecoration: tone == null
              ? null
              : BoxDecoration(
                  borderRadius: BorderRadius.circular(widget.radius),
                  border: Border.all(color: tone.withValues(alpha: _hover ? 0.55 : 0), width: 1.4),
                ),
          // The light theme's shadow is a soft navy haze, not a dark smudge.
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.radius),
            boxShadow: [
              BoxShadow(
                color: (tone ?? (dark ? Colors.black : LightColors.navy)).withValues(alpha: up ? (tone != null ? 0.26 : dark ? 0.38 : 0.12) : 0),
                blurRadius: up ? (dark ? 30 : 24) : 0,
                offset: Offset(0, dark ? 12 : 10),
                spreadRadius: dark ? 0 : -4,
              ),
            ],
          ),
          child: HoverScope(hovered: _hover, child: widget.child),
        ),
      ),
    );
  }
}

/// Tells what's inside a card ([HoverLift] puts one in) whether the mouse is
/// over it.
class HoverScope extends InheritedWidget {
  final bool hovered;

  const HoverScope({super.key, required this.hovered, required super.child});

  @override
  bool updateShouldNotify(HoverScope old) => hovered != old.hovered;
}

/// [child] comes in again, rising and fading, each time the mouse arrives on
/// the card around it; [order] is its turn among the card's lines. It keeps
/// its place, so nothing else moves.
class HoverReplay extends StatefulWidget {
  final int order;
  final Widget child;

  const HoverReplay({super.key, this.order = 0, required this.child});

  @override
  State<HoverReplay> createState() => _HoverReplayState();
}

class _HoverReplayState extends State<HoverReplay> with SingleTickerProviderStateMixin {
  // Its wait is part of the run, so leaving and coming back starts clean.
  late final Duration _wait = Motion.stagger * (1.4 * widget.order);
  late final AnimationController _run = AnimationController(vsync: this, duration: Motion.card + _wait, value: 1);
  late final Animation<double> _in = CurvedAnimation(
    parent: _run,
    curve: Interval(_wait.inMilliseconds / (Motion.card + _wait).inMilliseconds, 1, curve: Motion.ease),
  );
  bool _hovered = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final hovered = context.dependOnInheritedWidgetOfExactType<HoverScope>()?.hovered ?? false;
    if (hovered && !_hovered && !reduceMotion(context)) _run.forward(from: 0);
    _hovered = hovered;
  }

  @override
  void dispose() {
    _run.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: _in,
        child: AnimatedBuilder(
          animation: _in,
          builder: (_, child) => Transform.translate(offset: Offset(0, 12 * (1 - _in.value)), child: child),
          child: widget.child,
        ),
      );
}

/// The small arrow in the corner of a card that opens: faint, then in
/// [color] and stepping up and out while the mouse is over the card.
class HoverArrow extends StatelessWidget {
  final Color color;

  const HoverArrow({super.key, required this.color});

  @override
  Widget build(BuildContext context) {
    final hovered = context.dependOnInheritedWidgetOfExactType<HoverScope>()?.hovered ?? false;
    final up = hovered && !reduceMotion(context);
    return AnimatedContainer(
      duration: Motion.dropdown,
      curve: Motion.ease,
      width: 24,
      height: 24,
      transform: Matrix4.translationValues(up ? 1.5 : 0, up ? -1.5 : 0, 0),
      decoration: BoxDecoration(shape: BoxShape.circle, color: color.withValues(alpha: hovered ? 0.14 : 0)),
      child: Icon(Icons.arrow_outward_rounded, size: 14, color: hovered ? color : context.brand.muted.withValues(alpha: 0.55)),
    );
  }
}

/// A fine line of [color] that draws itself along a card's foot while the
/// mouse is over it.
class HoverLine extends StatelessWidget {
  final Color color;

  const HoverLine({super.key, required this.color});

  @override
  Widget build(BuildContext context) {
    final hovered = context.dependOnInheritedWidgetOfExactType<HoverScope>()?.hovered ?? false;
    return Align(
      alignment: Alignment.centerLeft,
      child: AnimatedFractionallySizedBox(
        duration: reduceMotion(context) ? Duration.zero : Motion.modal,
        curve: Motion.ease,
        alignment: Alignment.centerLeft,
        widthFactor: hovered ? 1 : 0,
        child: DecoratedBox(
          decoration: BoxDecoration(gradient: LinearGradient(colors: [color, color.withValues(alpha: 0.1)])),
          child: const SizedBox(height: 2.5, width: double.infinity),
        ),
      ),
    );
  }
}

/// [child] (a card's icon) grows and tips a little while the mouse is over
/// the [HoverLift] around it.
class HoverPop extends StatelessWidget {
  final Widget child;

  const HoverPop({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final up = (context.dependOnInheritedWidgetOfExactType<HoverScope>()?.hovered ?? false) && !reduceMotion(context);
    return AnimatedRotation(
      turns: up ? -0.02 : 0,
      duration: Motion.dropdown,
      curve: Motion.pop,
      child: AnimatedScale(scale: up ? 1.12 : 1, duration: Motion.dropdown, curve: Motion.pop, child: child),
    );
  }
}

/// [child] fades in and rises into place, [delay] after it first shows;
/// [duration] long (a card's, unless given).
class FadeSlideIn extends StatefulWidget {
  final Widget child;
  final Duration delay;
  final double offset;
  final Duration duration;

  const FadeSlideIn(
      {super.key, required this.child, this.delay = Duration.zero, this.offset = 18, this.duration = Motion.rise});

  @override
  State<FadeSlideIn> createState() => _FadeSlideInState();
}

class _FadeSlideInState extends State<FadeSlideIn> with SingleTickerProviderStateMixin {
  late final Duration _length = widget.duration;
  late final AnimationController _controller =
      AnimationController(vsync: this, duration: widget.delay + _length);
  late final Animation<double> _t = CurvedAnimation(
    parent: _controller,
    curve: Interval(widget.delay.inMilliseconds / (widget.delay + _length).inMilliseconds, 1, curve: Motion.arrive),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (reduceMotion(context)) {
      _controller.value = 1;
    } else {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // What's in it arrives with it: its own blocks don't step in again.
    return _Reveal(
      page: null,
      child: AnimatedBuilder(
        animation: _t,
        child: widget.child,
        builder: (context, child) {
          final t = _t.value;
          return Opacity(
            opacity: t,
            child: Transform.translate(
              offset: Offset(0, widget.offset * (1 - t)),
              child: Transform.scale(scale: 0.985 + 0.015 * t, child: child),
            ),
          );
        },
      ),
    );
  }
}

/// [children] arriving one after another, [step] apart (the first eight;
/// the rest with the eighth).
List<Widget> staggered(Iterable<Widget> children, {Duration step = Motion.stagger, double offset = 18}) {
  var i = 0;
  return [
    for (final c in children) FadeSlideIn(delay: step * (i < 8 ? i++ : 8), offset: offset, child: c),
  ];
}

/// A page building itself up as it opens (every page in the shell, and the
/// Welcome page and the others outside it): the whole page shows from the
/// top down over [Motion.reveal], so everything on it, whatever it's made
/// of, arrives in order; and for that long after it opens, after its data
/// arrives ([RevealRestart], in [AsyncValueView]) or after another tab is
/// picked ([restart], in [ViewTabs]), its blocks ([StepIn]: cards, titles,
/// rows, the page's buttons) also rise in one after another, top to bottom
/// and left to right, each by where it sits on the page.
class PageReveal extends StatefulWidget {
  final Widget child;

  /// Whether the whole of it also shows from the top down (a page); the side
  /// menu's lines only step in.
  final bool sweep;

  const PageReveal({super.key, required this.child, this.sweep = true});

  /// What shows next on the page (another tab's) builds itself up too.
  /// Its time starts with the next frame drawn (the last may be long past).
  /// From a tab further along, [side] 1, its blocks come in from the right;
  /// from one before it, -1, from the left; 0, they rise.
  static void restart(BuildContext context, {double side = 0}) {
    final page = _Reveal.of(context);
    if (page == null) return;
    page
      .._since = null
      .._side = side;
  }

  @override
  State<PageReveal> createState() => _PageRevealState();
}

/// The time of the frame being drawn: the clock animations run on.
Duration _frameTime() => WidgetsBinding.instance.currentSystemFrameTimeStamp;

class _PageRevealState extends State<PageReveal> with SingleTickerProviderStateMixin {
  /// When it opened, or was restarted (null: from the frame being drawn).
  Duration? _since = _frameTime();

  /// Where its blocks come in from ([PageReveal.restart]).
  double _side = 0;
  late final AnimationController _sweep = AnimationController(vsync: this, duration: Motion.reveal);
  bool _started = false;

  bool get _open => _frameTime() - (_since ??= _frameTime()) < Motion.reveal;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (reduceMotion(context) || !widget.sweep) {
      _sweep.value = 1;
    } else {
      _sweep.forward();
    }
  }

  @override
  void dispose() {
    _sweep.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _Reveal(
        page: this,
        child: !widget.sweep
            ? widget.child
            : AnimatedBuilder(
                animation: _sweep,
                builder: (context, child) => _Sweep(t: Curves.easeOut.transform(_sweep.value), child: child),
                child: widget.child,
              ),
      );
}

/// Shows [child] from the top down as [t] goes from 0 to 1: above a soft edge
/// (a third of its height) it's shown, below it not yet. At rest it paints
/// as if it weren't there.
class _Sweep extends SingleChildRenderObjectWidget {
  final double t;

  const _Sweep({required this.t, super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderSweep(t);

  @override
  void updateRenderObject(BuildContext context, _RenderSweep renderObject) => renderObject.t = t;
}

class _RenderSweep extends RenderProxyBox {
  _RenderSweep(this._t);

  static const _edge = 0.35;
  double _t;

  set t(double value) {
    if (value == _t) return;
    final was = _t < 1;
    _t = value;
    if (was != (_t < 1)) markNeedsCompositingBitsUpdate();
    markNeedsPaint();
  }

  @override
  bool get alwaysNeedsCompositing => child != null && _t < 1;

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child == null) return;
    if (_t >= 1) {
      layer = null;
      context.paintChild(child!, offset);
      return;
    }
    final front = _t * (1 + _edge);
    final mask = (layer as ShaderMaskLayer?) ?? ShaderMaskLayer();
    mask
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: const [Color(0xFFFFFFFF), Color(0x00FFFFFF)],
        stops: [(front - _edge).clamp(0.0, 1.0), front.clamp(0.0, 1.0)],
      ).createShader(Offset.zero & size)
      ..maskRect = offset & size
      ..blendMode = BlendMode.dstIn;
    context.pushLayer(mask, (context, offset) => context.paintChild(child!, offset), offset);
    layer = mask;
  }
}

/// Whether blocks under it step in: [page] the page building itself up, or
/// none where something arrives on its own (a [FadeSlideIn]).
class _Reveal extends InheritedWidget {
  final _PageRevealState? page;

  const _Reveal({required this.page, required super.child});

  static _PageRevealState? of(BuildContext context) => context.getInheritedWidgetOfExactType<_Reveal>()?.page;

  @override
  bool updateShouldNotify(_Reveal old) => page != old.page;
}

/// The page's data has arrived: what it shows builds itself up as the page
/// does when it opens ([PageReveal]).
class RevealRestart extends StatefulWidget {
  final Widget child;

  const RevealRestart({super.key, required this.child});

  @override
  State<RevealRestart> createState() => _RevealRestartState();
}

class _RevealRestartState extends State<RevealRestart> {
  bool _done = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_done) return;
    _done = true;
    PageReveal.restart(context);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// A block of a page (a card, the page's buttons, a table's row) that steps
/// in as the page builds itself up ([PageReveal]): it fades in and rises
/// [offset] into place, later the lower and further right it sits; after
/// another tab is picked, it slides in from that tab's side instead. Shown at
/// once when the page is already up, inside something arriving on its own,
/// outside the shell, or with less motion.
class StepIn extends StatefulWidget {
  final Widget child;
  final double offset;

  /// Comes in [offset] from the left rather than rising (the side menu's lines).
  final bool fromLeft;

  const StepIn({super.key, required this.child, this.offset = 18, this.fromLeft = false});

  @override
  State<StepIn> createState() => _StepInState();
}

class _StepInState extends State<StepIn> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(vsync: this, duration: Motion.rise);

  /// How far across it comes in from (0: it rises).
  static const _across = 28.0;
  double _dx = 0;

  /// Where in [_controller]'s run it starts to show (its delay).
  double _start = 0;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final page = _Reveal.of(context);
    if (page == null || !page._open || reduceMotion(context)) {
      _controller.value = 1;
      return;
    }
    _dx = widget.fromLeft ? -widget.offset : page._side * _across;
    // Hidden for a frame, until it's laid out and knows where it sits.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final delay = _delay(page);
      final run = delay + Motion.rise;
      _start = delay.inMicroseconds / run.inMicroseconds;
      _controller
        ..duration = run
        ..forward();
    });
  }

  // Top to bottom over [Motion.revealSpread], and a little left to right.
  Duration _delay(_PageRevealState page) {
    final box = context.findRenderObject();
    final area = page.mounted ? page.context.findRenderObject() : null;
    if (box is! RenderBox || area is! RenderBox || !box.hasSize || !area.hasSize) return Duration.zero;
    final at = box.localToGlobal(Offset.zero) - area.localToGlobal(Offset.zero);
    final down = (at.dy / math.max(1, area.size.height)).clamp(0.0, 1.0);
    final across = (at.dx / math.max(1, area.size.width)).clamp(0.0, 1.0);
    return Motion.revealSpread * down + Motion.stagger * across;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        // One shape throughout, so what's inside keeps its state; at rest
        // (fully shown, in place) it paints as if it weren't there.
        final t = Motion.arrive.transform(((_controller.value - _start) / (1 - _start)).clamp(0.0, 1.0));
        final away = _dx == 0 ? Offset(0, widget.offset) : Offset(_dx, 0);
        return Opacity(
          opacity: t,
          child: Transform.translate(offset: away * (1 - t), child: child),
        );
      },
    );
  }
}

/// [child] gives a little under a press (it shrinks to [scale]) and springs
/// back on release: a button that answers the hand. Taps go straight
/// through; nothing waits for the animation.
class Pressable extends StatefulWidget {
  final Widget child;
  final double scale;
  final bool enabled;

  const Pressable({super.key, required this.child, this.scale = 0.97, this.enabled = true});

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  void _set(bool down) {
    if (_down != down) setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled || reduceMotion(context)) return widget.child;
    return Listener(
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: AnimatedScale(
        scale: _down ? widget.scale : 1,
        duration: Motion.press,
        curve: _down ? Motion.ease : Motion.pop,
        child: widget.child,
      ),
    );
  }
}

/// [child] pops into place when it first shows (a tick on success, a
/// badge): from small, a hair past full size, and settles.
class PopIn extends StatelessWidget {
  final Widget child;
  final Duration delay;

  const PopIn({super.key, required this.child, this.delay = Duration.zero});

  @override
  Widget build(BuildContext context) {
    if (reduceMotion(context)) return child;
    final total = delay + const Duration(milliseconds: 420);
    final start = delay.inMilliseconds / total.inMilliseconds;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: total,
      builder: (context, t, child) {
        final local = t <= start ? 0.0 : Motion.pop.transform((t - start) / (1 - start));
        return Opacity(
          opacity: local.clamp(0.0, 1.0),
          child: Transform.scale(scale: 0.6 + 0.4 * local, child: child),
        );
      },
      child: child,
    );
  }
}

/// [child] drifts gently up and down a few times ([cycles]), then rests: a
/// floating card that catches the eye without moving forever. Still when
/// motion is reduced.
class GentleFloat extends StatefulWidget {
  final Widget child;
  final double distance;
  final Duration period;
  final int cycles;

  /// Where in its sway it starts (0 to 1), so two floating things don't
  /// move in step.
  final double phase;

  const GentleFloat({
    super.key,
    required this.child,
    this.distance = 7,
    this.period = const Duration(milliseconds: 4200),
    this.cycles = 4,
    this.phase = 0,
  });

  @override
  State<GentleFloat> createState() => _GentleFloatState();
}

class _GentleFloatState extends State<GentleFloat> with SingleTickerProviderStateMixin {
  // Made up front, so dispose never makes one on a widget already gone (with Reduce motion it never starts).
  late final AnimationController _c;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: widget.period * widget.cycles);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started || reduceMotion(context)) return;
    _started = true;
    _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (reduceMotion(context)) return widget.child;
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (context, child) {
        // A sine sway that fades out over the last cycle, so it comes to
        // rest where it began rather than stopping mid-air.
        final turns = _c.value * widget.cycles;
        final fade = (widget.cycles - turns).clamp(0.0, 1.0);
        final dy = -widget.distance * fade * (0.5 - 0.5 * math.cos(2 * math.pi * (turns + widget.phase)));
        return Transform.translate(offset: Offset(0, dy), child: child);
      },
    );
  }
}

// ─── Loading ───────────────────────────────────────────────────────────────

/// A soft light sweeping across [child]'s shapes while something loads.
class Shimmer extends StatefulWidget {
  final Widget child;

  /// Over a deep band in either theme: the dark theme's softer light.
  final bool onDark;

  const Shimmer({super.key, required this.child, this.onDark = false});

  @override
  State<Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<Shimmer> with SingleTickerProviderStateMixin {
  /// Made the first time it shows moving (never with Reduce motion), so
  /// dispose doesn't make one on a widget already gone.
  AnimationController? _controller;

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (reduceMotion(context)) return widget.child;
    final sweep = _controller ??= AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat();
    final dark = widget.onDark || Theme.of(context).brightness == Brightness.dark;
    final light = Colors.white.withValues(alpha: dark ? 0.10 : 0.65);
    return AnimatedBuilder(
      animation: sweep,
      child: widget.child,
      builder: (context, child) => ShaderMask(
        blendMode: BlendMode.srcATop,
        shaderCallback: (bounds) => LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [Colors.transparent, light, Colors.transparent],
          stops: const [0.35, 0.5, 0.65],
          transform: _Slide(sweep.value),
        ).createShader(bounds),
        child: child,
      ),
    );
  }
}

class _Slide extends GradientTransform {
  final double t;

  const _Slide(this.t);

  @override
  Matrix4? transform(Rect bounds, {TextDirection? textDirection}) =>
      Matrix4.translationValues(bounds.width * (t * 2 - 1), 0, 0);
}

/// A grey rounded shape where something will be ([color] instead, on a band).
class SkeletonBox extends StatelessWidget {
  final double? width;
  final double height;
  final double radius;
  final Color? color;

  const SkeletonBox({super.key, this.width, required this.height, this.radius = 12, this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: color ?? context.colors.onSurface.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}

/// Where a page is loading: the shape of what's coming (a heading, a row of
/// tiles, cards) shimmering. [LoadingSkeleton.rows] is a few list rows, for a
/// part of a page; [LoadingSkeleton.section] the tiles and cards under a
/// page's own toolbar. Clipped to a box smaller than itself; safe anywhere (no
/// LayoutBuilder, so inside rows of equal height too).
class LoadingSkeleton extends StatelessWidget {
  final String semanticsLabel;
  final bool _rows;
  final bool _section;

  const LoadingSkeleton({super.key, this.semanticsLabel = 'Loading'})
      : _rows = false,
        _section = false;

  /// A few rows of a list.
  const LoadingSkeleton.rows({super.key, this.semanticsLabel = 'Loading'})
      : _rows = true,
        _section = false;

  /// A row of tiles and two cards, with no heading or room for the bar.
  const LoadingSkeleton.section({super.key, this.semanticsLabel = 'Loading'})
      : _rows = false,
        _section = true;

  @override
  Widget build(BuildContext context) {
    final Widget shape;
    if (_rows) {
      shape = Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          children: [
            for (var i = 0; i < 3; i++) ...[
              if (i > 0) const SizedBox(height: 12),
              const _SkeletonRow(),
            ],
          ],
        ),
      );
    } else {
      final w = MediaQuery.sizeOf(context).width;
      final pad = w >= 900 ? 28.0 : 16.0;
      final tiles = w >= 900 ? 4 : 2;
      shape = Padding(
        padding: _section
            ? const EdgeInsets.symmetric(vertical: 8)
            : EdgeInsets.fromLTRB(pad, MediaQuery.paddingOf(context).top + kToolbarHeight + 24, pad, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!_section) ...[
              const SkeletonBox(width: 240, height: 28),
              const SizedBox(height: 10),
              const SkeletonBox(width: 300, height: 14),
              const SizedBox(height: 26),
            ],
            Row(
              children: [
                for (var i = 0; i < tiles; i++) ...[
                  if (i > 0) const SizedBox(width: 16),
                  const Expanded(child: SkeletonBox(height: 104, radius: 20)),
                ],
              ],
            ),
            const SizedBox(height: 20),
            const SkeletonBox(height: 240, radius: 20),
            const SizedBox(height: 20),
            const SkeletonBox(height: 140, radius: 20),
          ],
        ),
      );
    }
    // The loading sounds (LoadingSound): a breath as it waits, a bubble as the data comes.
    return LoadingSound(
      child: Semantics(
        label: semanticsLabel,
        child: ExcludeSemantics(
          child: Shimmer(
            // Its own height in a list; clipped in a smaller box.
            child: ClipRect(
              child: SingleChildScrollView(physics: const NeverScrollableScrollPhysics(), primary: false, child: shape),
            ),
          ),
        ),
      ),
    );
  }
}

class _SkeletonRow extends StatelessWidget {
  const _SkeletonRow();

  @override
  Widget build(BuildContext context) {
    return const Row(
      children: [
        SkeletonBox(width: 44, height: 44, radius: 14),
        SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FractionallySizedBox(widthFactor: 0.55, child: SkeletonBox(height: 13, radius: 6)),
              SizedBox(height: 8),
              FractionallySizedBox(widthFactor: 0.35, child: SkeletonBox(height: 11, radius: 6)),
            ],
          ),
        ),
      ],
    );
  }
}
