import 'package:flutter/material.dart';

import '../core/strings/app_strings.dart';
import '../core/theme/app_tokens.dart';
import '../core/utils/price_utils.dart';
import '../features/grounds/widgets/sport_icon.dart';
import '../shared/widgets/brand_pattern.dart';
import 'web_art.dart';
import 'web_palette.dart';
import 'web_strings.dart';

/// A picture of the app at work, drawn from its own parts: tonight's times
/// at a ground with one chosen, a confirmation, and a tournament taking
/// teams. Illustration only; tapping it opens the real grounds. [backdrop]:
/// on a soft peach panel, for a light page; without, the cards float on
/// what is behind. [onNight]: the panel is frosted glass with a pitch's
/// lines in it, for a WebNightPanel.
class WebAppPicture extends StatelessWidget {
  final VoidCallback? onTap;
  final double height;
  final bool backdrop;
  final bool onNight;

  const WebAppPicture({super.key, this.onTap, this.height = 500, this.backdrop = true, this.onNight = false});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ExcludeSemantics(
      child: MouseRegion(
        cursor: onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onTap,
          // Drawn at one size and scaled to fit, so the cards keep their places.
          child: SizedBox(
            height: height,
            child: FittedBox(
              fit: BoxFit.contain,
              alignment: Alignment.center,
              child: SizedBox(width: _width, height: _height, child: _composition(p)),
            ),
          ),
        ),
      ),
    );
  }

  static const _width = 540.0;
  static const _height = 520.0;

  Widget _composition(AppPalette p) => Stack(
        clipBehavior: Clip.none,
        children: [
          // The soft ground the cards sit on.
          if (backdrop && onNight)
            Positioned.fill(
              left: 36,
              top: 24,
              bottom: 24,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(32),
                  border: Border.all(color: WebNight.line),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Colors.white.withValues(alpha: 0.10), Colors.white.withValues(alpha: 0.025)],
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(22),
                  child: CourtLines(color: Colors.white.withValues(alpha: 0.08), strokeWidth: 1.4),
                ),
              ),
            )
          else if (backdrop)
            Positioned.fill(
              left: 36,
              top: 24,
              bottom: 24,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(32),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [p.brandTint, Color.alphaBlend(p.brand.withValues(alpha: 0.16), p.brandTint)],
                  ),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(32),
                  child: const DiamondLattice(opacity: 0.05),
                ),
              ),
            ),
          const Positioned(left: 0, right: 56, top: 70, child: _MockGroundCard()),
          const Positioned(right: 0, top: 0, child: _Float(offset: 5, seconds: 5, child: _MockCupCard())),
          const Positioned(
            right: 18,
            bottom: 22,
            child: _Float(offset: 6, seconds: 4, child: _MockConfirmed()),
          ),
        ],
      );
}

BoxDecoration _floating(AppPalette p, {double radius = 20}) => BoxDecoration(
      color: p.surface,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: p.line),
      boxShadow: [
        BoxShadow(
            color: Colors.black.withValues(alpha: p.isDark ? 0.45 : 0.10), blurRadius: 40, offset: const Offset(0, 18)),
        BoxShadow(
            color: Colors.black.withValues(alpha: p.isDark ? 0.3 : 0.04), blurRadius: 6, offset: const Offset(0, 2)),
      ],
    );

class _MockGroundCard extends StatelessWidget {
  const _MockGroundCard();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      decoration: _floating(p, radius: 22),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 128,
            // The brand's green, as on a ground's cover without a photo; deeper in dark mode.
            decoration: BoxDecoration(gradient: p.hero),
            child: Stack(
              children: [
                const Positioned.fill(child: DiamondLattice(opacity: 0.08)),
                Center(child: Icon(anySportIcon, size: 46, color: Colors.white.withValues(alpha: 0.85))),
                Positioned(
                  left: 14,
                  top: 14,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(8, 4, 10, 4),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.92),
                      borderRadius: BorderRadius.circular(Radii.pill),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.bolt_rounded, size: 15, color: WebPalette.light.brand),
                        const SizedBox(width: 3),
                        Text(
                          AppStrings.instantBooking,
                          style: TextStyle(color: WebPalette.light.ink, fontSize: 12, fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(WebStrings.mockGround,
                              style: TextStyle(
                                  color: p.ink, fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: -0.4)),
                          const SizedBox(height: 3),
                          Row(
                            children: [
                              Icon(Icons.location_on_outlined, size: 15, color: p.muted),
                              const SizedBox(width: 3),
                              Text(WebStrings.mockPlace, style: TextStyle(color: p.muted, fontSize: 13.5)),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Text.rich(
                      TextSpan(children: [
                        TextSpan(
                          text: PriceUtils.nu(1000),
                          style: TextStyle(color: p.brand, fontSize: 17, fontWeight: FontWeight.w800),
                        ),
                        TextSpan(text: ' ${AppStrings.perHour}', style: TextStyle(color: p.muted, fontSize: 12.5)),
                      ]),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Text(
                  WebStrings.mockTonight.toUpperCase(),
                  style: TextStyle(color: p.muted, fontSize: 11.5, fontWeight: FontWeight.w700, letterSpacing: 0.9),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    for (final (i, slot) in WebStrings.mockSlots.indexed) ...[
                      if (i > 0) const SizedBox(width: 8),
                      Expanded(
                        child: _MockSlot(
                          label: slot,
                          taken: i == WebStrings.mockBookedSlot,
                          chosen: i == WebStrings.mockChosenSlot,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 18),
                Container(
                  height: 46,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: p.brand, borderRadius: BorderRadius.circular(Radii.lg)),
                  child: Text(WebStrings.mockBook,
                      style: TextStyle(color: p.onBrand, fontWeight: FontWeight.w700, fontSize: 14.5)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MockSlot extends StatelessWidget {
  final String label;
  final bool taken;
  final bool chosen;

  const _MockSlot({required this.label, required this.taken, required this.chosen});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final free = p.status(StatusTone.free);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 9),
      decoration: BoxDecoration(
        color: chosen ? p.brandTint : (taken ? p.surfaceSunken : p.surface),
        borderRadius: BorderRadius.circular(Radii.md + 2),
        border: Border.all(color: chosen ? p.brand : p.line, width: chosen ? 1.5 : 1),
      ),
      child: Column(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              style: TextStyle(
                color: taken ? p.muted : p.ink,
                fontSize: 13,
                fontWeight: FontWeight.w700,
                decoration: taken ? TextDecoration.lineThrough : null,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            taken ? WebStrings.taken : WebStrings.free,
            style: TextStyle(
              color: chosen ? p.brand : (taken ? p.muted : free.foreground),
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _MockConfirmed extends StatelessWidget {
  const _MockConfirmed();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final ok = p.status(StatusTone.approved);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 20, 12),
      decoration: _floating(p, radius: 16),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(color: ok.background, shape: BoxShape.circle),
            child: Icon(Icons.check_rounded, color: ok.foreground, size: 22),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(WebStrings.mockConfirmed,
                  style: TextStyle(color: p.ink, fontWeight: FontWeight.w800, fontSize: 14.5)),
              const SizedBox(height: 1),
              Text(WebStrings.mockConfirmedWhen, style: TextStyle(color: p.muted, fontSize: 12.5)),
            ],
          ),
        ],
      ),
    );
  }
}

class _MockCupCard extends StatelessWidget {
  const _MockCupCard();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 18, 12),
      decoration: _floating(p, radius: 16),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: p.gold.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(Radii.lg),
            ),
            child: Icon(Icons.emoji_events_rounded, color: Color.lerp(p.gold, p.heading, 0.35), size: 21),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(WebStrings.mockCup, style: TextStyle(color: p.ink, fontWeight: FontWeight.w800, fontSize: 14.5)),
              const SizedBox(height: 1),
              Text(WebStrings.mockCupInfo, style: TextStyle(color: p.muted, fontSize: 12.5)),
            ],
          ),
        ],
      ),
    );
  }
}

/// [child] drifting gently up and down, [offset] points over [seconds].
class _Float extends StatefulWidget {
  final double offset;
  final int seconds;
  final Widget child;

  const _Float({required this.offset, required this.seconds, required this.child});

  @override
  State<_Float> createState() => _FloatState();
}

class _FloatState extends State<_Float> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this, duration: Duration(seconds: widget.seconds))
    ..repeat(reverse: true);
  late final _curve = CurvedAnimation(parent: _controller, curve: Curves.easeInOutSine);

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
      builder: (context, child) =>
          Transform.translate(offset: Offset(0, widget.offset * (_curve.value * 2 - 1)), child: child),
      child: widget.child,
    );
  }
}
