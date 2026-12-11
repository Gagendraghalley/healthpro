import 'package:flutter/material.dart';
import 'package:health_pro_core/health_pro_core.dart';

/// The till's look, shared by the counter and the back office: its main key
/// in the theme's colour, its dark display for what's to pay, an item's
/// initials on its key, the dashed key for something else, and a receipt's
/// torn edge. One colour throughout (the one they picked); none per category.

/// The main key's fill: the theme's colour, a little lighter at the top left
/// and deeper at the bottom right.
LinearGradient posKeyFill(Brand brand) {
  final a = brand.accent;
  return LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color.lerp(a, Colors.white, 0.08)!, Color.lerp(a, Colors.black, 0.3)!],
  );
}

/// The till's main key (Charge, Complete sale, Next sale, Open cash drawer):
/// the theme's colour with a soft glow under it; quiet and flat while there's
/// nothing to press, a spinner while it works. Full width unless [expand] is
/// false (a dialog's footer); without an [icon] it's a plain [FilledButton].
class PosPrimaryButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final double height;
  final bool busy;
  final bool autofocus;
  final bool expand;

  const PosPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.height = 60,
    this.busy = false,
    this.autofocus = false,
    this.expand = true,
  });

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    final lit = onPressed != null || busy;
    final radius = BorderRadius.circular(expand ? 16 : 14);
    final style = FilledButton.styleFrom(
      backgroundColor: Colors.transparent,
      disabledBackgroundColor: Colors.transparent,
      foregroundColor: Colors.white,
      disabledForegroundColor: busy ? Colors.white : brand.muted,
      shadowColor: Colors.transparent,
      minimumSize: expand ? Size.fromHeight(height) : Size(112, height),
      padding: EdgeInsets.symmetric(horizontal: expand ? 20 : 22),
      shape: RoundedRectangleBorder(borderRadius: radius),
      textStyle: TextStyle(fontFamily: brandFont, fontSize: height >= 60 ? 18 : (height >= 52 ? 16.5 : 15.5), fontWeight: FontWeight.w800),
    );
    const spinner = SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white));
    final text = Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()]));
    return Pressable(
      enabled: onPressed != null && !busy,
      child: AnimatedContainer(
        duration: Motion.of(context, Motion.hover),
        curve: Motion.ease,
        decoration: BoxDecoration(
          borderRadius: radius,
          gradient: lit ? posKeyFill(brand) : null,
          color: lit ? null : ink.tint,
          border: Border.all(color: lit ? Colors.transparent : brand.glassBorder),
          boxShadow: lit
              ? [
                  // Drawn in under the key by as much as it drops, so only the glow shows below.
                  BoxShadow(
                    color: brand.accent.withValues(alpha: brand.isLight ? 0.3 : 0.4),
                    blurRadius: 22,
                    spreadRadius: -10,
                    offset: const Offset(0, 10),
                  ),
                ]
              : const [],
        ),
        child: icon == null
            ? FilledButton(
                onPressed: busy ? null : onPressed,
                autofocus: autofocus,
                style: style,
                child: busy
                    ? Row(mainAxisSize: MainAxisSize.min, children: [spinner, const SizedBox(width: 10), Flexible(child: text)])
                    : text,
              )
            : FilledButton.icon(
                onPressed: busy ? null : onPressed,
                autofocus: autofocus,
                style: style,
                icon: busy ? spinner : Icon(icon, size: 22),
                label: text,
              ),
      ),
    );
  }
}

/// The till's forms in a dialog (open and close a cash drawer, PINs, the
/// price list, something else): a header with its icon on the theme's colour
/// (or [leading] in its place), the title and a line under it and a close
/// key; the form, scrolling if it must; and a footer bar with the actions, the
/// main one last, [footerStart] at the left. [busy] holds the close key.
class PosDialog extends StatelessWidget {
  final IconData? icon;
  final Widget? leading;
  final String title;
  final String? subtitle;
  final Widget child;
  final List<Widget> actions;
  final Widget? footerStart;
  final double width;
  final bool busy;

  const PosDialog({
    super.key,
    required this.title,
    required this.child,
    required this.actions,
    this.icon,
    this.leading,
    this.subtitle,
    this.footerStart,
    this.width = 460,
    this.busy = false,
  });

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: width),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 22, 14, 4),
              child: Row(children: [
                leading ??
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        gradient: posKeyFill(brand),
                        borderRadius: BorderRadius.circular(14),
                        boxShadow: [
                          BoxShadow(color: brand.accent.withValues(alpha: 0.3), blurRadius: 14, spreadRadius: -6, offset: const Offset(0, 6)),
                        ],
                      ),
                      child: Icon(icon ?? Icons.point_of_sale_rounded, size: 22, color: Colors.white),
                    ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                    Text(title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 19, height: 1.2, fontWeight: FontWeight.w800, letterSpacing: -0.2, color: ink.heading)),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(subtitle!, style: TextStyle(fontSize: 13, height: 1.3, color: brand.muted)),
                    ],
                  ]),
                ),
                const SizedBox(width: 8),
                IconButton(
                  tooltip: 'Close',
                  icon: const Icon(Icons.close_rounded),
                  onPressed: busy ? null : () => Navigator.maybePop(context),
                ),
              ]),
            ),
            Flexible(
              child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(24, 16, 24, 22), child: child),
            ),
            Container(
              decoration: BoxDecoration(color: ink.tint, border: Border(top: BorderSide(color: brand.glassBorder))),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              // The actions wrap onto a second line rather than overflow a narrow phone.
              child: Row(children: [
                if (footerStart != null) footerStart!,
                Expanded(
                  child: Wrap(
                    alignment: WrapAlignment.end,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 8,
                    children: actions,
                  ),
                ),
              ]),
            ),
          ],
        ),
      ),
    );
  }
}

/// A small heading over part of a form: 'COUNT THE CASH', 'YOUR PIN'.
class PosFormLabel extends StatelessWidget {
  final String text;

  const PosFormLabel(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.only(bottom: 8), child: PosEyebrow(text));
}

/// A till's display, where what's to pay shows: the deepest shade of the
/// theme's colour in the light, with white figures; a quiet well in the dark.
/// [radius] null fills a pane edge to edge.
class PosDisplay extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double? radius;

  const PosDisplay({super.key, required this.child, this.padding = const EdgeInsets.all(18), this.radius = 18});

  /// The figures on it.
  static Color strong(BuildContext context) => context.brand.isLight ? Colors.white : ConsoleInk.of(context).heading;

  /// Its labels and notes.
  static Color soft(BuildContext context) => context.brand.isLight ? Colors.white.withValues(alpha: 0.7) : context.brand.muted;

  /// A rule across it.
  static Color rule(BuildContext context) => context.brand.isLight ? Colors.white.withValues(alpha: 0.14) : context.brand.glassBorder;

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final light = brand.isLight;
    final a = brand.accent;
    final corners = radius == null ? null : BorderRadius.circular(radius!);
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        borderRadius: corners,
        gradient: light
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color.lerp(a, Colors.black, 0.42)!, Color.lerp(a, Colors.black, 0.7)!],
              )
            : null,
        color: light ? null : ConsoleInk.of(context).tint,
        // As thick as a card's edge, so it lines up with white tiles beside it.
        border: radius == null ? null : Border.all(color: light ? Colors.transparent : brand.glassBorder),
      ),
      // A soft light from the top left, as on glass.
      foregroundDecoration: light
          ? BoxDecoration(
              borderRadius: corners,
              gradient: RadialGradient(
                center: const Alignment(-0.9, -1.1),
                radius: 1.2,
                colors: [Colors.white.withValues(alpha: 0.1), Colors.white.withValues(alpha: 0)],
              ),
            )
          : null,
      child: DefaultTextStyle.merge(style: TextStyle(color: strong(context)), child: child),
    );
  }
}

/// A small label in capitals over a figure: 'TOTAL', 'TO PAY'.
class PosEyebrow extends StatelessWidget {
  final String text;
  final Color? color;

  const PosEyebrow(this.text, {super.key, this.color});

  @override
  Widget build(BuildContext context) => Text(text,
      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: 1.4, color: color ?? context.brand.muted));
}

/// An item's initials on its key, as a till shows an item without a photo:
/// quiet grey, filled in the theme's colour when [lit] (on the ticket).
class PosMonogram extends StatelessWidget {
  final String name;
  final double size;
  final bool lit;

  const PosMonogram({super.key, required this.name, this.size = 36, this.lit = false});

  /// 'DP' from 'Day pass', 'PT' from 'Personal training (1 hr)', 'TO' from 'Towels'.
  static String initials(String name) {
    final words = [
      for (final w in name.trim().split(RegExp(r'\s+')))
        if (w.isNotEmpty && RegExp(r'^[\p{L}\p{N}]', unicode: true).hasMatch(w)) w,
    ];
    if (words.isEmpty) return '•';
    if (words.length == 1) return words.first.characters.take(2).toString().toUpperCase();
    return '${words[0].characters.first}${words[1].characters.first}'.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    return AnimatedContainer(
      duration: Motion.of(context, Motion.hover),
      curve: Motion.ease,
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        gradient: lit ? posKeyFill(brand) : null,
        color: lit ? null : ink.tint,
        borderRadius: BorderRadius.circular(size * 0.3),
        border: Border.all(color: lit ? Colors.transparent : brand.glassBorder),
      ),
      child: Text(initials(name),
          maxLines: 1,
          style: TextStyle(fontSize: size * 0.34, fontWeight: FontWeight.w800, letterSpacing: 0.4, color: lit ? Colors.white : brand.muted)),
    );
  }
}

/// A dashed outline with rounded corners: a key that adds something.
class PosDashedOutline extends CustomPainter {
  final Color color;
  final double radius;
  final double width;

  const PosDashedOutline({required this.color, required this.radius, this.width = 1.5});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width;
    final path = Path()..addRRect(RRect.fromRectAndRadius((Offset.zero & size).deflate(width / 2), Radius.circular(radius)));
    const dash = 6.0;
    const gap = 5.0;
    for (final metric in path.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += dash + gap) {
        canvas.drawPath(metric.extractPath(d, d + dash), paint);
      }
    }
  }

  @override
  bool shouldRepaint(PosDashedOutline old) => old.color != color || old.radius != radius || old.width != width;
}

/// A receipt's torn edge, top and bottom: small teeth, as paper torn off a
/// till's roll.
class PosTornEdge extends CustomClipper<Path> {
  /// How deep the teeth are.
  static const depth = 6.0;

  const PosTornEdge();

  @override
  Path getClip(Size size) {
    final teeth = (size.width / 12).floor().clamp(1, 1000);
    final step = size.width / teeth;
    final path = Path()..moveTo(0, depth);
    for (var i = 0; i < teeth; i++) {
      path
        ..lineTo(i * step + step / 2, 0)
        ..lineTo((i + 1) * step, depth);
    }
    path.lineTo(size.width, size.height - depth);
    for (var i = teeth; i > 0; i--) {
      path
        ..lineTo(i * step - step / 2, size.height)
        ..lineTo((i - 1) * step, size.height - depth);
    }
    return path..close();
  }

  @override
  bool shouldReclip(PosTornEdge oldClipper) => false;
}
