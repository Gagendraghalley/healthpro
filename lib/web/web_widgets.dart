import 'package:flutter/material.dart';

import '../core/constants/app_images.dart';
import '../core/strings/app_strings.dart';
import '../core/theme/app_tokens.dart';
import '../shared/widgets/brand_pattern.dart';
import 'web_art.dart';
import 'web_fonts.dart';
import 'web_layout.dart';
import 'web_palette.dart';

/// The pieces the web's own page layouts are built from.

/// The web's shadow for a panel at rest, or [lifted] under the pointer: a
/// close one for the edge and a wide, soft one for the depth, as light
/// falls in a room rather than a single hard drop.
List<BoxShadow> webShadow(AppPalette p, {bool lifted = false}) => [
      BoxShadow(
        color: Colors.black.withValues(alpha: p.isDark ? 0.35 : (lifted ? 0.06 : 0.035)),
        blurRadius: lifted ? 6 : 3,
        offset: const Offset(0, 1),
      ),
      BoxShadow(
        color: (p.isDark ? Colors.black : const Color(0xFF5E2A10)).withValues(alpha: p.isDark ? 0.4 : (lifted ? 0.11 : 0.045)),
        blurRadius: lifted ? 40 : 22,
        offset: Offset(0, lifted ? 18 : 8),
      ),
    ];

/// The mark and 'Kuzu Help', in the page's ink and the brand's orange (the
/// lettering image's dark brown would vanish in dark mode). [markOnly]: the
/// mark alone, for a narrow sidebar. [onTap]: where it leads, usually home.
/// [onNight]: in white and the glow's orange, on a WebNightPanel.
class WebLogo extends StatelessWidget {
  final double size;
  final bool markOnly;
  final bool onNight;
  final VoidCallback? onTap;

  const WebLogo({super.key, this.size = 34, this.markOnly = false, this.onNight = false, this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final logo = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Image.asset(AppImages.mark, height: size),
        if (!markOnly) ...[
          SizedBox(width: size * 0.28),
          Text.rich(
            TextSpan(children: [
              TextSpan(text: 'Kuzu ', style: TextStyle(color: onNight ? WebNight.ink : p.ink)),
              TextSpan(text: 'Help', style: TextStyle(color: onNight ? WebNight.ember : p.brand)),
            ]),
            style: TextStyle(fontSize: size * 0.58, fontWeight: FontWeight.w800, letterSpacing: -0.5, height: 1),
          ),
        ],
      ],
    );
    final onTap = this.onTap;
    return Semantics(
      label: AppStrings.appName,
      button: onTap != null,
      excludeSemantics: true,
      child: onTap == null
          ? logo
          : MouseRegion(cursor: SystemMouseCursors.click, child: GestureDetector(onTap: onTap, child: logo)),
    );
  }
}

/// A headline over two lines, the second in the brand's orange deepening
/// to its maroon: 'Book a ground. / Play your game.' [onNight]: white, the
/// second line gold catching into orange, on a WebNightPanel.
class WebHeadline extends StatelessWidget {
  final String text; // the lines, split at \n
  final double size;
  final bool onNight;

  const WebHeadline(this.text, {super.key, required this.size, this.onNight = false});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final lines = text.split('\n');
    final style = TextStyle(
      fontFamily: WebFonts.display,
      fontSize: size,
      fontWeight: FontWeight.w700,
      letterSpacing: -size * 0.025,
      height: 1.06,
      color: onNight ? WebNight.ink : p.ink,
    );
    final colors = onNight ? WebNight.headline : [p.accent, p.brand, Color.lerp(p.brand, p.heading, 0.7)!];
    return Semantics(
      header: true,
      label: lines.join(' '),
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(lines.first, style: style),
          if (lines.length > 1)
            ShaderMask(
              blendMode: BlendMode.srcIn,
              shaderCallback: (bounds) => LinearGradient(colors: colors).createShader(bounds),
              child: Text(lines.skip(1).join(' '), style: style),
            ),
        ],
      ),
    );
  }
}

/// The website's boldest panels: the night's deep maroon-black (WebNight),
/// lit by an orange glow rising from [glow] and a fainter gold one across
/// from it, the logo's diamonds faint at the top and a hairline of light at
/// the edge. [art] lies over the light and under [child]: a court's lines,
/// usually. [expand]: [child] fills the panel rather than sizing it.
class WebNightPanel extends StatelessWidget {
  final Widget child;
  final BorderRadius borderRadius;
  final Alignment glow;
  final List<Widget> art;
  final bool expand;
  final bool shadow;

  const WebNightPanel({
    super.key,
    required this.child,
    this.borderRadius = BorderRadius.zero,
    this.glow = const Alignment(0.75, -0.9),
    this.art = const [],
    this.expand = false,
    this.shadow = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: WebNight.background,
        borderRadius: borderRadius,
        // Drawn in tight, under the panel: a page's scroll view clips what
        // reaches past its padding, and a wide glow would end in a hard edge.
        boxShadow: shadow
            ? [
                BoxShadow(
                  color: WebNight.flame.withValues(alpha: 0.16),
                  blurRadius: 30,
                  spreadRadius: -10,
                  offset: const Offset(0, 18),
                ),
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.16),
                  blurRadius: 12,
                  spreadRadius: -4,
                  offset: const Offset(0, 6),
                ),
              ]
            : null,
      ),
      foregroundDecoration: BoxDecoration(
        borderRadius: borderRadius,
        border: Border.all(color: WebNight.line),
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: Stack(
          fit: expand ? StackFit.expand : StackFit.loose,
          children: [
            Positioned.fill(child: ExcludeSemantics(child: CustomPaint(painter: _NightLightPainter(glow)))),
            const Positioned.fill(child: ExcludeSemantics(child: DiamondLattice(opacity: 0.035))),
            ...art,
            child,
          ],
        ),
      ),
    );
  }
}

/// The night's two lights: orange from [glow], gold across from it.
class _NightLightPainter extends CustomPainter {
  final Alignment glow;

  const _NightLightPainter(this.glow);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    void light(Offset center, double radius, List<Color> colors, List<double> stops) {
      final shader = RadialGradient(colors: colors, stops: stops)
          .createShader(Rect.fromCircle(center: center, radius: radius));
      canvas.drawRect(rect, Paint()..shader = shader);
    }

    final longest = size.longestSide;
    light(
      glow.alongSize(size),
      longest * 0.62,
      [
        WebNight.ember.withValues(alpha: 0.42),
        WebNight.flame.withValues(alpha: 0.16),
        WebNight.flame.withValues(alpha: 0),
      ],
      const [0, 0.45, 1],
    );
    light(
      Alignment(-glow.x, -glow.y * 0.9).alongSize(size),
      longest * 0.5,
      [WebNight.gold.withValues(alpha: 0.12), WebNight.gold.withValues(alpha: 0)],
      const [0, 1],
    );
  }

  @override
  bool shouldRepaint(_NightLightPainter oldDelegate) => oldDelegate.glow != glow;
}

/// The top of a web page: a night panel (WebNightPanel) with a pitch's
/// lines lying away in its corner, with [title], [subtitle], an optional
/// [trailing] control, and [child] under them (a search box).
class WebHero extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final Widget? child;

  const WebHero({super.key, required this.title, this.subtitle, this.trailing, this.child});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final subtitle = this.subtitle;
    final trailing = this.trailing;
    final child = this.child;

    return WebNightPanel(
      borderRadius: BorderRadius.circular(Radii.xxl + 6),
      glow: const Alignment(0.95, -1.1),
      shadow: true,
      art: [
        Positioned(
          right: -90,
          top: -20,
          width: 520,
          height: 300,
          child: Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.0012)
              ..rotateX(0.9)
              ..rotateZ(-0.14),
            child: CourtLines(color: Colors.white.withValues(alpha: 0.10), strokeWidth: 1.8),
          ),
        ),
      ],
      child: Padding(
        padding: const EdgeInsets.fromLTRB(36, 34, 36, 34),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          title,
                          style: text.headlineMedium?.copyWith(
                            color: WebNight.ink,
                            fontSize: 32,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.6,
                          ),
                        ),
                      ),
                      if (subtitle != null) ...[
                        const SizedBox(height: 8),
                        Text(subtitle, style: text.bodyLarge?.copyWith(color: WebNight.muted, fontSize: 16)),
                      ],
                    ],
                  ),
                ),
                if (trailing != null) ...[const SizedBox(width: Space.md), trailing],
              ],
            ),
            if (child != null) ...[const SizedBox(height: 26), child],
          ],
        ),
      ),
    );
  }
}

/// Looks like a large search box; [onTap] opens the search page.
class WebSearchField extends StatefulWidget {
  final String hint;
  final VoidCallback onTap;

  const WebSearchField({super.key, required this.hint, required this.onTap});

  @override
  State<WebSearchField> createState() => _WebSearchFieldState();
}

class _WebSearchFieldState extends State<WebSearchField> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      label: widget.hint,
      excludeSemantics: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.text,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOutCubic,
            height: 56,
            constraints: const BoxConstraints(maxWidth: 720),
            padding: const EdgeInsets.fromLTRB(18, 0, 8, 0),
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: BorderRadius.circular(Radii.xl + 4),
              border: Border.all(color: _hovered ? p.brand.withValues(alpha: 0.55) : p.outline.withValues(alpha: 0.7)),
              boxShadow: [
                BoxShadow(
                  color: (_hovered ? WebNight.ember : Colors.black).withValues(alpha: _hovered ? 0.28 : 0.16),
                  blurRadius: _hovered ? 32 : 22,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Row(
              children: [
                Icon(Icons.search_rounded, color: p.brand, size: 22),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    widget.hint,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: p.muted, fontSize: 15.5, fontWeight: FontWeight.w500),
                  ),
                ),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: _hovered ? p.brand : p.brandTint,
                    borderRadius: BorderRadius.circular(Radii.lg + 2),
                  ),
                  child: Icon(Icons.arrow_forward_rounded, color: _hovered ? p.onBrand : p.brand, size: 20),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// [child] fades in and rises the last few pixels into place when it first
/// shows, after [delay]: a page's parts arriving one after another rather
/// than all at once. Shows at once when the system asks for less motion,
/// or when [animate] is false as it first shows (it's there already; the
/// widget stays, so what's under it isn't built anew).
class WebReveal extends StatefulWidget {
  final Widget child;
  final Duration delay;
  final double rise;
  final bool animate;

  const WebReveal({super.key, required this.child, this.delay = Duration.zero, this.rise = 14, this.animate = true});

  @override
  State<WebReveal> createState() => _WebRevealState();
}

class _WebRevealState extends State<WebReveal> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 560));
  late final _curve = CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic);

  @override
  void initState() {
    super.initState();
    if (!widget.animate) {
      _controller.value = 1;
    } else if (widget.delay == Duration.zero) {
      _controller.forward();
    } else {
      Future.delayed(widget.delay, () {
        if (mounted) _controller.forward();
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return widget.child;
    return AnimatedBuilder(
      animation: _curve,
      builder: (context, child) => Opacity(
        opacity: _curve.value,
        child: Transform.translate(offset: Offset(0, widget.rise * (1 - _curve.value)), child: child),
      ),
      child: widget.child,
    );
  }
}

/// The clock for something that moves on a loop: [builder] gets the seconds
/// into a loop of [seconds], running while any of it is on screen and
/// resting while it's scrolled away, or null when the system asks for less
/// motion (draw it at rest). What moves listens to the clock itself
/// (AnimatedBuilder, CustomPaint's repaint), so only that redraws.
class WebLoop extends StatefulWidget {
  final int seconds;
  final Widget Function(BuildContext context, Animation<double>? clock) builder;

  const WebLoop({super.key, required this.seconds, required this.builder});

  @override
  State<WebLoop> createState() => _WebLoopState();
}

class _WebLoopState extends State<WebLoop> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this, duration: Duration(seconds: widget.seconds));
  late final _clock = _controller.drive(Tween<double>(begin: 0, end: widget.seconds.toDouble()));
  ScrollPosition? _position;
  bool _still = false;
  double _screenHeight = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.disableAnimationsOf(context);
    _screenHeight = MediaQuery.sizeOf(context).height;
    _position?.removeListener(_run);
    _position = Scrollable.maybeOf(context)?.position;
    _position?.addListener(_run);
    // After layout, when where it is can be known.
    WidgetsBinding.instance.addPostFrameCallback((_) => _run());
  }

  void _run() {
    if (!mounted) return;
    final box = context.findRenderObject();
    var inSight = false;
    if (box is RenderBox && box.attached && box.hasSize) {
      final top = box.localToGlobal(Offset.zero).dy;
      inSight = top < _screenHeight && top + box.size.height > 0;
    }
    if (inSight && !_still) {
      if (!_controller.isAnimating) _controller.repeat();
    } else {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _position?.removeListener(_run);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _still ? null : _clock);
}

/// A number worth a glance, with what it counts; opens where it leads.
class WebStatTile extends StatefulWidget {
  final IconData icon;
  final Color? color;
  final String label;
  final String value;
  final VoidCallback? onTap;

  const WebStatTile({super.key, required this.icon, required this.label, required this.value, this.color, this.onTap});

  @override
  State<WebStatTile> createState() => _WebStatTileState();
}

class _WebStatTileState extends State<WebStatTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final color = widget.color ?? p.brand;
    final onTap = widget.onTap;
    return MouseRegion(
      cursor: onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.fromLTRB(20, 20, 18, 20),
          transform: Matrix4.translationValues(0, _hovered && onTap != null ? -3 : 0, 0),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(Radii.xl + 6),
            border: Border.all(color: _hovered && onTap != null ? color.withValues(alpha: 0.35) : p.line),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [p.surface, Color.alphaBlend(color.withValues(alpha: p.isDark ? 0.07 : 0.045), p.surface)],
            ),
            boxShadow: webShadow(p, lifted: _hovered && onTap != null),
          ),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [color.withValues(alpha: p.isDark ? 0.24 : 0.16), color.withValues(alpha: p.isDark ? 0.10 : 0.06)],
                  ),
                  borderRadius: BorderRadius.circular(Radii.lg + 4),
                  border: Border.all(color: color.withValues(alpha: 0.18)),
                ),
                child: Icon(widget.icon, color: color, size: 22),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.value,
                      style: TextStyle(
                          color: p.ink,
                          fontFamily: WebFonts.display,
                          fontSize: 26,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.4,
                          height: 1.05),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      widget.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: p.muted, fontSize: 13.5, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
              if (onTap != null)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _hovered ? color : p.surfaceSunken,
                  ),
                  child: Icon(Icons.arrow_outward_rounded, size: 16, color: _hovered ? Colors.white : p.muted),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// [children] side by side, [gap] apart, equally wide and as tall as the tallest.
class WebRow extends StatelessWidget {
  final List<Widget> children;
  final double gap;

  const WebRow({super.key, required this.children, this.gap = 16});

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, child) in children.indexed) ...[
            if (i > 0) SizedBox(width: gap),
            Expanded(child: child),
          ],
        ],
      ),
    );
  }
}

/// A page in two columns: [main] scrolls; [side] beside it stays in view as
/// it does (it scrolls by itself only if taller than the window), like the
/// booking panel on a listing.
class WebSplitPage extends StatelessWidget {
  final List<Widget> main;
  final List<Widget> side;
  final double sideWidth;
  final EdgeInsets padding;

  const WebSplitPage({
    super.key,
    required this.main,
    required this.side,
    this.sideWidth = 360,
    this.padding = const EdgeInsets.fromLTRB(Space.lg, Space.xs, Space.lg, Space.xxxl),
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: ListView(
            padding: EdgeInsets.fromLTRB(padding.left, padding.top, Space.sm, padding.bottom),
            children: main,
          ),
        ),
        SizedBox(
          width: sideWidth + padding.right + Space.sm,
          child: ListView(
            shrinkWrap: true,
            padding: EdgeInsets.fromLTRB(Space.sm, padding.top, padding.right, padding.bottom),
            children: side,
          ),
        ),
      ],
    );
  }
}

/// A titled panel for a page's side column.
class WebPanel extends StatelessWidget {
  final String? title;
  final Widget child;
  final EdgeInsets padding;

  const WebPanel({super.key, this.title, required this.child, this.padding = const EdgeInsets.all(20)});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final title = this.title;
    return Card(
      child: Padding(
        padding: padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (title != null) ...[
              Text(title,
                  style: TextStyle(color: p.ink, fontSize: 16, fontWeight: FontWeight.w700, letterSpacing: -0.2)),
              const SizedBox(height: 14),
            ],
            child,
          ],
        ),
      ),
    );
  }
}

/// A row of tabs (a SegmentedButton): across the page on a phone; in a wide
/// window only as wide as its labels need, at the start, as on the web.
class WebTabs extends StatelessWidget {
  final Widget child;

  const WebTabs({super.key, required this.child});

  @override
  Widget build(BuildContext context) => WebLayout.isWide(context)
      ? Align(alignment: AlignmentDirectional.centerStart, child: child)
      : SizedBox(width: double.infinity, child: child);
}

/// A button that spans the width on a phone, as thumbs like; in a wide
/// window no wider than [maxWidth], at the start, as on the web.
class WebNarrow extends StatelessWidget {
  final Widget child;
  final double maxWidth;

  const WebNarrow({super.key, required this.child, this.maxWidth = 320});

  @override
  Widget build(BuildContext context) => WebLayout.isWide(context)
      ? Align(
          alignment: AlignmentDirectional.centerStart,
          child: ConstrainedBox(constraints: BoxConstraints(maxWidth: maxWidth), child: child),
        )
      : child;
}

/// Two parts of a page, for a ListView's children: one under the other,
/// [phoneGap] apart, on a phone; side by side in a wide window, so a detail
/// page fills the width rather than stretching one column across it. When
/// one part is empty, the other takes the whole width.
List<Widget> webColumns(BuildContext context, List<Widget> first, List<Widget> second, {double phoneGap = Space.section}) {
  if (first.isEmpty || second.isEmpty) return [...first, ...second];
  if (!WebLayout.isWide(context)) return [...first, SizedBox(height: phoneGap), ...second];
  return [
    Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: first)),
        const SizedBox(width: Space.lg),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: second)),
      ],
    ),
  ];
}
