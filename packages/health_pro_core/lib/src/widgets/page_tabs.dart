import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../shell/app_shell.dart';
import '../shell/service_nav.dart';
import '../theme/brand.dart';
import 'app_page.dart';
import 'motion.dart';
import 'shortcuts.dart';

/// The keys of the pages side by side at the top: Alt with 1 to 9. Not while
/// typing: leaving a page loses what was typed.
final pageTabKeys = [for (var n = 1; n <= 9; n++) ShortcutKeys.altDigit(n, whileTyping: false)];

/// The pages that share one entry of the side menu, as tabs under the top
/// bar: Finance's Bank and Cash. [AppPage] shows them by itself
/// on each of those pages, not on the pages under them (one member, one bank
/// account). Each tab is a page of its own, with its own address.
///
/// They stand on the bar's bottom line: the open one in the accent colour, over
/// a line of light that stretches there from the tab that was open, softly lit,
/// with a glint along it every few seconds (still when they ask for less motion).
class PageTabs extends StatefulWidget implements PreferredSizeWidget {
  final List<NavDestination> tabs;
  final String location;

  const PageTabs({super.key, required this.tabs, required this.location});

  static const height = 48.0;

  /// The tabs of the page open in the app's frame; none for most pages.
  static List<NavDestination> of(BuildContext context) {
    final scope = AppShellScope.maybeOf(context);
    return scope?.service?.tabsAt(scope.location) ?? const [];
  }

  /// The room they take under the top bar: 0 where there are none.
  static double heightOf(BuildContext context) => of(context).isEmpty ? 0 : height;

  @override
  Size get preferredSize => const Size.fromHeight(height);

  @override
  State<PageTabs> createState() => _PageTabsState();
}

class _PageTabsState extends State<PageTabs> with TickerProviderStateMixin {
  // Each tab is a page of its own, so a new row is built with each: where the
  // last one's line was, for this one's to glide from.
  static (String, double, double)? _last;

  final _row = GlobalKey();
  final _open = GlobalKey();

  /// Where the open tab is in the row, its left edge and width; and where the
  /// line sets off from.
  (double, double)? _at;
  (double, double)? _from;

  late final AnimationController _glide, _shine;

  /// The first glint waits for the line to arrive. The rest between glints is a
  /// timer, so nothing is drawn (and no battery used) until the next.
  static const _settle = Duration(milliseconds: 450);
  static const _rest = Duration(seconds: 3);
  Timer? _next;
  bool? _still;

  // A glint after [wait], and again after each rest while the tab is open.
  void _glint(Duration wait) {
    _next?.cancel();
    _shine.value = 1;
    if (_still ?? false) return;
    _next = Timer(wait, () => _shine.forward(from: 0).whenComplete(() => _glint(_rest)));
  }

  String get _group => widget.tabs.first.route ?? '';

  @override
  void initState() {
    super.initState();
    _glide = AnimationController(vsync: this, duration: const Duration(milliseconds: 520), value: 1);
    _shine = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100), value: 1);
    if (_last case (final group, final left, final width) when group == _group) _at = _from = (left, width);
    _show();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = reduceMotion(context);
    if (still == _still) return;
    _still = still;
    if (still) _glide.value = 1;
    _glint(_settle);
  }

  @override
  void didUpdateWidget(PageTabs old) {
    super.didUpdateWidget(old);
    if (old.location == widget.location) return;
    _show();
    _glint(_settle);
  }

  @override
  void dispose() {
    _next?.cancel();
    _glide.dispose();
    _shine.dispose();
    super.dispose();
  }

  // On a phone the row scrolls: the open tab is brought into sight.
  void _show() => WidgetsBinding.instance.addPostFrameCallback((_) {
        final tab = _open.currentContext;
        if (tab != null && tab.mounted) Scrollable.ensureVisible(tab, alignment: 0.5);
      });

  void _measure() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final row = _row.currentContext?.findRenderObject() as RenderBox?;
        final tab = _open.currentContext?.findRenderObject() as RenderBox?;
        if (row == null || tab == null || !row.hasSize || !tab.hasSize) return;
        final at = (tab.localToGlobal(Offset.zero, ancestor: row).dx, tab.size.width);
        _last = (_group, at.$1, at.$2);
        if (at == _at) return;
        setState(() {
          _from = _at ?? at;
          _at = at;
        });
        if (_from != at && !reduceMotion(context)) _glide.forward(from: 0);
      });

  @override
  Widget build(BuildContext context) {
    MediaQuery.textScalerOf(context); // Other text sizes, other widths.
    _measure();
    return PageShortcuts(
      group: 'Pages at the top',
      shortcuts: [
        for (final (i, t) in widget.tabs.indexed)
          if (i < 9) PageShortcut(pageTabKeys[i], t.tabLabel ?? t.label, t.route == widget.location ? null : () => context.go(t.route!)),
      ],
      child: _tabs(context),
    );
  }

  Widget _tabs(BuildContext context) {
    final brand = context.brand;
    final accent = brand.readable(brand.accent);
    return SizedBox(
      height: PageTabs.height,
      child: Align(
        alignment: Alignment.topLeft,
        // Where the row runs past the edge of a phone, it fades out.
        child: ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: (r) => LinearGradient(
              colors: const [Colors.transparent, Colors.black, Colors.black, Colors.transparent],
              stops: [0, 12 / r.width, 1 - 12 / r.width, 1]).createShader(r),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            // The first label lines up with the page's content.
            padding: EdgeInsets.symmetric(horizontal: pageGutter(context) - _Tab.side),
            child: Stack(key: _row, children: [
              if ((_from, _at) case (final from?, final at?))
                Positioned.fill(
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: _LightLine(
                          glide: _glide,
                          shine: _shine,
                          from: from,
                          to: at,
                          color: accent,
                          bright: brand.pick(LightColors.logoGold, const Color(0xFFFFB061))),
                    ),
                  ),
                ),
              SizedBox(
                height: PageTabs.height,
                child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  for (final (i, t) in widget.tabs.indexed)
                    _Tab(
                        key: t.route == widget.location ? _open : null,
                        tab: t,
                        keys: i < 9 ? pageTabKeys[i].label : null,
                        open: t.route == widget.location),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// The line under the open tab: its front edge gets there first and its back
/// edge catches up; a soft light rises from it, brighter as each glint passes.
class _LightLine extends CustomPainter {
  final Animation<double> glide, shine;
  final (double, double) from, to;
  final Color color, bright;

  _LightLine(
      {required this.glide, required this.shine, required this.from, required this.to, required this.color, required this.bright})
      : super(repaint: Listenable.merge([glide, shine]));

  @override
  void paint(Canvas canvas, Size size) {
    final front = Curves.easeOutQuart.transform(glide.value);
    final back = Curves.easeInOutCubic.transform(glide.value);
    final right = to.$1 >= from.$1;
    final left = lerpDouble(from.$1, to.$1, right ? back : front)! + _Tab.side;
    final end = lerpDouble(from.$1 + from.$2, to.$1 + to.$2, right ? front : back)! - _Tab.side;
    final line = Rect.fromLTRB(left, size.height - 3, end, size.height);
    if (line.width <= 0) return;

    // The glint, brightest halfway across; 1 is at rest.
    final cross = shine.value;
    final lit = cross >= 1 ? 0.0 : math.sin(cross * math.pi);

    // The light rising from the line: an oval, so it has no sides.
    final tall = 40 + 8 * lit;
    final round = Rect.fromCircle(center: Offset.zero, radius: tall / 2);
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.translate(line.center.dx, line.bottom);
    canvas.scale(line.width * 1.15 / tall, 1);
    canvas.drawRect(
        round,
        Paint()
          ..shader = RadialGradient(
              colors: [for (final a in [0.2 + 0.14 * lit, 0.07 + 0.05 * lit, 0.0]) bright.withValues(alpha: a)], stops: const [0, 0.5, 1]).createShader(round));
    canvas.restore();

    final shape = RRect.fromRectAndCorners(line, topLeft: const Radius.circular(3), topRight: const Radius.circular(3));
    canvas.drawRRect(shape, Paint()..shader = LinearGradient(colors: [color, bright, color]).createShader(line));
    if (lit <= 0) return;
    final x = lerpDouble(line.left, line.right, Curves.easeInOut.transform(cross))!;
    final glint = Rect.fromCenter(center: Offset(x, line.center.dy), width: 44, height: 3);
    canvas.save();
    canvas.clipRRect(shape);
    canvas.drawRect(
        glint, Paint()..shader = LinearGradient(colors: [for (final a in [0.0, 0.9 * lit, 0.0]) Colors.white.withValues(alpha: a)]).createShader(glint));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_LightLine old) => from != old.from || to != old.to || color != old.color || bright != old.bright;
}

class _Tab extends StatefulWidget {
  final NavDestination tab;
  final String? keys;
  final bool open;

  /// The room either side of a label.
  static const side = 16.0;

  const _Tab({super.key, required this.tab, required this.keys, required this.open});

  @override
  State<_Tab> createState() => _TabState();
}

class _TabState extends State<_Tab> {
  bool _over = false;

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final accent = brand.readable(brand.accent);
    final t = widget.tab;
    final open = widget.open;
    final color = open ? accent : (_over ? context.colors.onSurface : brand.muted);
    return Semantics(
      selected: open,
      button: true,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: open ? null : () => context.go(t.route!),
          onHover: (over) => setState(() => _over = over),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(10)),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: _Tab.side),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(t.icon, size: 18, color: color),
              const SizedBox(width: 8),
              // One weight open or not, so the row never shifts.
              AnimatedDefaultTextStyle(
                duration: Motion.of(context, Motion.hover),
                style: DefaultTextStyle.of(context).style.copyWith(
                    fontSize: 14, fontWeight: FontWeight.w600, color: color),
                child: Text(t.tabLabel ?? t.label),
              ),
              if (t.badge > 0) ...[
                const SizedBox(width: 8),
                Container(
                  constraints: const BoxConstraints(minWidth: 20),
                  height: 20,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: accent.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(10)),
                  child: Text('${t.badge}',
                      style: TextStyle(fontSize: 12, height: 1, fontWeight: FontWeight.w800, color: accent, fontFeatures: const [FontFeature.tabularFigures()])),
                ),
              ],
              // Where to go next, not where they are.
              if (widget.keys != null && !open) ShortcutHint(widget.keys!),
            ]),
          ),
        ),
      ),
    );
  }
}
