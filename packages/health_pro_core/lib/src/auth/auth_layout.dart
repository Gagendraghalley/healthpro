import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../legal/legal_pages.dart';
import '../theme/brand.dart';
import '../theme/welcome_theme.dart';
import '../widgets/feedback.dart';
import '../widgets/logo.dart';
import '../widgets/motion.dart';
import 'auth_sheet.dart';
import 'code_check.dart';
import 'code_dial.dart';

/// What the photo says beside the form: Health Pro's perks in a bar along
/// the foot (signing in), or a welcome with a short list of them (joining).
enum AuthSide { signIn, join }

/// The frame of the sign-in, sign-up and code pages: a navy panel on the
/// left with the logo, a headline and what Health Pro offers, fading into
/// the Bhutan photo on the right, and the form on a white card over it. On a phone the photo is a
/// banner and the form a sheet under it. Back at the top left. Opened over another page on a computer, it is a white panel
/// down the right instead (AuthSheetRoute).
class AuthLayout extends StatelessWidget {
  final AuthSide side;
  final String title;
  final String? subtitle;
  final List<Widget> children;

  /// Where the back button goes. Given, the button always shows (signing in
  /// and up go back to the Welcome page); else it shows only when there is
  /// a page to go back to, and goes there.
  final VoidCallback? onBack;

  /// A long page (signing up) at its full size, scrolling on a short window.
  /// Else the page is always whole on the screen and never scrolls: the form
  /// shrinks a little where the window is too short for it.
  final bool scrolls;

  const AuthLayout({
    super.key,
    required this.side,
    required this.title,
    this.subtitle,
    required this.children,
    this.onBack,
    this.scrolls = false,
  });

  /// The photo behind every sign-in page (assets/PHOTO_CREDITS.md): save
  /// another over it to change it.
  static const photo = 'assets/auth/background.jpg';

  /// The photo's width over its height (1672 x 941).
  static const photoAspect = 1672 / 941;

  /// The photo fills the window from this width; under it, it's a banner.
  static const wideFrom = 900.0;

  /// The card's width on a computer.
  static const cardWidth = 420.0;

  /// The panel's width, opened over a page on a computer.
  static const sheetWidth = 420.0;

  @override
  Widget build(BuildContext context) {
    // Read above the page's Scaffold, which takes it away from what's under it.
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    if (AuthSheetRoute.isSheet(context)) return _sheet(context, keyboard);
    final wide = MediaQuery.sizeOf(context).width >= wideFrom;
    final backButton = onBack != null
        ? _BackButton(tooltip: 'Back to home', onPressed: onBack!)
        : Navigator.of(context).canPop()
            ? _BackButton(tooltip: 'Back', onPressed: () => Navigator.of(context).maybePop())
            : null;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      // The top is cream in the light (the Welcome page's look), the night in the dark.
      value: context.brand.isLight ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: wide ? _ground(context) : context.colors.surface,
        body: _AuthInputs(child: _onScreen(keyboard, wide ? _wide(context, backButton) : _narrow(context, backButton))),
      ),
    );
  }

  /// The title, its line and the fields arrive one after another, a beat
  /// behind the card; the fields as one, so nothing shuffles when an error
  /// appears among them.
  Widget _form(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        FadeSlideIn(
          delay: const Duration(milliseconds: 120),
          offset: 12,
          child: Text(
            title,
            style: TextStyle(fontFamily: displayFont, fontSize: 21, height: 1.2, letterSpacing: -0.15, fontWeight: FontWeight.w700, color: context.brand.ink),
          ),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 4),
          FadeSlideIn(
            delay: const Duration(milliseconds: 180),
            offset: 12,
            child: Text(subtitle!, style: TextStyle(fontSize: 13.5, height: 1.35, color: context.brand.muted)),
          ),
        ],
        const SizedBox(height: 18),
        FadeSlideIn(
          delay: const Duration(milliseconds: 240),
          offset: 12,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: children),
        ),
      ],
    );
  }

  /// The page at the window's height ([_OneScreen]), unless it [scrolls].
  Widget _onScreen(double keyboard, Widget page) => scrolls ? page : _OneScreen(keyboard: keyboard, child: page);

  /// [child] filling the room it's given at [padding]: scrolling if the page
  /// [scrolls], else shrunk to fit it.
  Widget _fill(EdgeInsets padding, Widget child) =>
      scrolls ? SingleChildScrollView(padding: padding, child: child) : Padding(padding: padding, child: _ShrinkToFit(child: child));

  /// The card on a computer whole in the window, shrunk to fit where it's
  /// short; or scrolling, if the page [scrolls].
  Widget _wideRoom(Widget card) {
    const padding = EdgeInsets.fromLTRB(16, 20, 48, 20);
    return scrolls
        ? Center(child: SingleChildScrollView(padding: padding, child: card))
        : Padding(padding: padding, child: Center(child: FittedBox(fit: BoxFit.scaleDown, child: card)));
  }

  Widget _wide(BuildContext context, Widget? backButton) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Stack(
      fit: StackFit.expand,
      children: [
        // The same photo on every sign-in page: it stays put as they move
        // between them, and only the card changes.
        _WidePhoto(navy: _ground(context)),
        // In the light, the Welcome page's soft blue and gold light on the cream.
        if (!dark) ...[
          const Positioned(left: -160, top: -200, child: WelcomeGlow(color: Color(0x262F9150), size: 620)),
          const Positioned(left: 120, bottom: -260, child: WelcomeGlow(color: Color(0x33C8A441), size: 560)),
        ],
        SafeArea(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(40, 28, 28, 32),
                  child: _Showcase(side: side, backButton: backButton),
                ),
              ),
              // The card whole in the window, shrunk to fit where it's short; or scrolling, for a long page.
              _wideRoom(
                FadeSlideIn(
                  delay: const Duration(milliseconds: 80),
                  child: _CardGlass(
                    width: cardWidth,
                    child: Stack(
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Padding(padding: const EdgeInsets.fromLTRB(30, 28, 30, 20), child: _form(context)),
                            const _TrustLine(band: true),
                          ],
                        ),
                        // An orange line growing along the card's top.
                        Positioned(
                          left: 0,
                          right: 0,
                          top: 0,
                          height: 3,
                          child: _GrowIn(
                            delay: const Duration(milliseconds: 380),
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [
                                    context.brand.highlight.withValues(alpha: 0),
                                    context.brand.highlight,
                                    context.brand.highlight.withValues(alpha: 0),
                                  ],
                                ),
                              ),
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
        ),
      ],
    );
  }

  /// The panel down the right: a bar along the top with Back (to the step
  /// under it), the logo and Close, then the mark, the title and the form
  /// on the paper, a soft green light at its top in the light.
  Widget _sheet(BuildContext context, double keyboard) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final brand = context.brand;
    return Container(
      width: sheetWidth,
      decoration: BoxDecoration(
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: dark ? 0.5 : 0.22), blurRadius: 40)],
      ),
      child: Scaffold(
        // On the Welcome page's cream in the light, its white fields standing out as its search does.
        backgroundColor: brand.pick(WelcomeColors.cream, context.colors.surface),
        body: Stack(
          children: [
            if (!dark) const Positioned(right: -170, top: -190, child: WelcomeGlow(color: Color(0x242F9150), size: 460)),
            SafeArea(
              child: _AuthInputs(
                child: _onScreen(
                  keyboard,
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        height: 56,
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 0),
                        decoration: BoxDecoration(
                          border: Border(
                            bottom: BorderSide(color: brand.pick(brand.ink.withValues(alpha: 0.07), Theme.of(context).dividerColor)),
                          ),
                        ),
                        child: Row(
                          children: [
                            if (AuthSheetRoute.hasStepBehind(context)) ...[
                              _SheetBarButton(
                                tooltip: 'Back',
                                icon: Icons.arrow_back_rounded,
                                onPressed: () => Navigator.of(context).maybePop(),
                              ),
                              const SizedBox(width: 8),
                            ] else
                              const SizedBox(width: 16),
                            const HealthProLogo(height: 32),
                            const Spacer(),
                            _SheetBarButton(
                              tooltip: 'Close',
                              icon: Icons.close_rounded,
                              onPressed: () => AuthSheetRoute.close(context),
                            ),
                          ],
                        ),
                      ),
                      // The whole form in the panel, shrunk to fit where the window is short (or scrolling).
                      Expanded(
                        child: _fill(
                          const EdgeInsets.fromLTRB(28, 22, 28, 16),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            mainAxisSize: MainAxisSize.min,
                            children: [_form(context), const SizedBox(height: 12), const _TrustLine()],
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
      ),
    );
  }

  Widget _narrow(BuildContext context, Widget? backButton) {
    final insets = MediaQuery.paddingOf(context);
    final navy = _ground(context);
    final light = context.brand.isLight;
    final join = side == AuthSide.join;
    // The photo along the top fading down into the navy, the logo on it and
    // the headline in what room the form leaves (none on a short screen).
    final banner = ColoredBox(
      color: navy,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: insets.top + 190,
            child: Stack(
              fit: StackFit.expand,
              children: [
                const Hero(tag: _Photo.heroTag, child: ClipRect(child: _Drift(child: _Photo()))),
                // The photo is bright: a shade at the top for the buttons, lighter over the
                // gear, then deepening into the navy under the headline.
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        navy.withValues(alpha: 0.6),
                        navy.withValues(alpha: 0.25),
                        navy.withValues(alpha: 0.5),
                        navy,
                      ],
                      stops: const [0, 0.3, 0.55, 0.9],
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(20, insets.top + 8, 12, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (backButton != null) ...[backButton, const SizedBox(width: 10)],
                    // Catching the light once it has arrived.
                    Expanded(
                      child: FadeSlideIn(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: _Sheen(
                              delay: const Duration(milliseconds: 700),
                              child: HealthProLogo(height: 44, onDark: !light),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                // The headline over the form where there's room for it, a touch smaller if need be.
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, room) => room.maxHeight < 120
                        ? const SizedBox.shrink()
                        : Align(
                            alignment: Alignment.bottomLeft,
                            child: Padding(
                              padding: const EdgeInsets.only(top: 12, right: 8),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.bottomLeft,
                                child: SizedBox(
                                  width: room.maxWidth - 8,
                                  child: _Pitch(
                                    eyebrow: 'Services across Bhutan',
                                    lines: join ? ('Join', 'Health Pro.') : ('All your well-being,', 'all in one place.'),
                                    body: 'One account for members, trainers and organisations.',
                                    size: 28,
                                    compact: true,
                                  ),
                                ),
                              ),
                            ),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    final form = FadeSlideIn(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [_form(context), const SizedBox(height: 12), const _TrustLine()],
      ),
    );
    // The sheet over the banner's foot (its navy behind the rounded top),
    // sliding up into place as the page opens: as tall as the form, which
    // shrinks to fit under [maxHeight].
    Widget sheet({double? maxHeight}) => ColoredBox(
          color: navy,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxHeight ?? double.infinity),
            child: FadeSlideIn(
              offset: 40,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: context.colors.surface,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                  // In the light, lifted off the cream with the Welcome page's soft navy shadow.
                  boxShadow: light ? WelcomeColors.shadow(alpha: 0.12, blur: 30, dy: -6) : null,
                ),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(20, 22, 20, insets.bottom + 12),
                  child: Align(
                    alignment: Alignment.topCenter,
                    heightFactor: 1,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 480),
                      child: maxHeight == null ? form : _ShrinkToFit(child: form),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
    // A long page scrolls, the banner its full height over it.
    if (scrolls) {
      return SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [SizedBox(height: insets.top + 280, child: banner), sheet()],
        ),
      );
    }
    // The logo's line at the top, under the status bar, is the least the banner keeps.
    final logoRoom = insets.top + 72;
    return LayoutBuilder(
      builder: (context, box) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [Expanded(child: banner), sheet(maxHeight: math.max(0.0, box.maxHeight - logoRoom))],
      ),
    );
  }
}

/// The page at the window's full height, never scrolling; while a keyboard
/// covers its foot ([keyboard], its height) it scrolls instead of squeezing,
/// so the field being typed in can be brought into view.
class _OneScreen extends StatelessWidget {
  final double keyboard;
  final Widget child;

  const _OneScreen({required this.keyboard, required this.child});

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        // The same scroller either way, so the fields keep their focus as the keyboard comes and goes.
        builder: (context, box) => SingleChildScrollView(
          physics: keyboard > 0 ? const ClampingScrollPhysics() : const NeverScrollableScrollPhysics(),
          child: SizedBox(height: box.maxHeight + keyboard, child: child),
        ),
      );
}

/// [child] laid out at the width it's given and, where the height is too
/// little for it, shrunk as a whole until it fits.
class _ShrinkToFit extends StatelessWidget {
  final Widget child;

  const _ShrinkToFit({required this.child});

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) => FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.topCenter,
          child: SizedBox(width: box.maxWidth, child: child),
        ),
      );
}

/// The card on a computer. In the light, frosted glass over the photo: the
/// photo shows faintly through a white that is brightest at the top, inside a
/// fine white rim, lifted by a wide soft shadow and a close one. In the dark,
/// the app's card as before.
class _CardGlass extends StatelessWidget {
  final double width;
  final Widget child;

  const _CardGlass({required this.width, required this.child});

  @override
  Widget build(BuildContext context) {
    if (!context.brand.isLight) {
      return Container(
        width: width,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: context.colors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: context.brand.glassBorder),
          boxShadow: const [BoxShadow(color: Color(0x47000000), blurRadius: 50, offset: Offset(0, 24))],
        ),
        child: child,
      );
    }
    final radius = BorderRadius.circular(26);
    return Container(
      width: width,
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          // A hairline round the glass, then the wide shadow and the close one.
          BoxShadow(color: WelcomeColors.ink.withValues(alpha: 0.07), spreadRadius: 0.8),
          ...WelcomeColors.shadow(alpha: 0.16, blur: 70, dy: 30),
          ...WelcomeColors.shadow(alpha: 0.06, blur: 14, dy: 4),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(color: Colors.white, width: 1.2),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.white.withValues(alpha: 0.95), Colors.white.withValues(alpha: 0.82)],
              ),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Under the form: a lock with "Secure sign-in" (it all travels encrypted
/// and the code is kept scrambled, as the privacy policy says), and the
/// privacy policy and terms a tap away. On a computer, a soft band across
/// the card's foot ([band]).
class _TrustLine extends StatelessWidget {
  final bool band;

  const _TrustLine({this.band = false});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    const words = TextStyle(fontFamily: brandFont, fontWeight: FontWeight.w600, fontSize: 12.5);
    Widget link(String label, LegalDoc doc) => TextButton(
          onPressed: () => showLegal(context, doc),
          style: TextButton.styleFrom(
            foregroundColor: brand.muted,
            minimumSize: const Size(0, 30),
            padding: const EdgeInsets.symmetric(horizontal: 6),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            textStyle: words,
          ),
          child: Text(label),
        );
    final row = Row(
      children: [
        Container(
          width: 22,
          height: 22,
          decoration: BoxDecoration(shape: BoxShape.circle, color: brand.accent.withValues(alpha: 0.12)),
          child: Icon(Icons.lock_rounded, size: 12, color: brand.accentText),
        ),
        const SizedBox(width: 8),
        Expanded(child: Text('Secure sign-in', overflow: TextOverflow.ellipsis, style: words.copyWith(color: brand.muted))),
        link('Privacy', LegalDoc.privacy),
        Text('·', style: words.copyWith(color: brand.muted)),
        link('Terms', LegalDoc.terms),
      ],
    );
    if (!band) return row;
    return Container(
      padding: const EdgeInsets.fromLTRB(30, 6, 24, 6),
      decoration: BoxDecoration(
        color: brand.pick(WelcomeColors.pale.withValues(alpha: 0.55), Colors.white.withValues(alpha: 0.025)),
        border: Border(top: BorderSide(color: brand.pick(WelcomeColors.line, Theme.of(context).dividerColor))),
      ),
      child: row,
    );
  }
}

/// The photo's slow zoom out: in close on the gear, it pulls back over 14
/// seconds, then eases in again over 6, calm enough to sit behind a form;
/// still when they ask for less motion. Where it is in the swing comes from
/// the clock, so moving between the sign-in pages doesn't jump it.
class _Drift extends StatefulWidget {
  final Widget child;

  const _Drift({required this.child});

  @override
  State<_Drift> createState() => _DriftState();
}

class _DriftState extends State<_Drift> with SingleTickerProviderStateMixin {
  static const _period = Duration(seconds: 20);

  /// The share of the swing spent zooming out; the rest eases back in.
  static const _out = 0.7;

  late final AnimationController _swing = AnimationController(vsync: this, duration: _period);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotion(context)) {
      _swing.value = 0;
    } else if (!_swing.isAnimating) {
      _swing.value = DateTime.now().millisecondsSinceEpoch % _period.inMilliseconds / _period.inMilliseconds;
      _swing.repeat();
    }
  }

  @override
  void dispose() {
    _swing.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _swing,
      child: RepaintBoundary(child: widget.child),
      builder: (context, child) {
        final t = _swing.value;
        final closer = t < _out
            ? 1 - Motion.easeInOut.transform(t / _out)
            : Motion.easeInOut.transform((t - _out) / (1 - _out));
        // The gym gear, on the photo's left.
        return Transform.scale(scale: 1 + 0.16 * closer, alignment: const Alignment(-0.5, 0.05), child: child);
      },
    );
  }
}

/// The photo, cropped to fill; navy if it can't be read. The first time,
/// it fades up from the navy and zooms out into place: once, then still.
class _Photo extends StatelessWidget {
  const _Photo();

  static const heroTag = 'health-pro-auth-photo';

  @override
  Widget build(BuildContext context) {
    final still = reduceMotion(context);
    return Image.asset(
      AuthLayout.photo,
      package: HealthProLogo.package,
      fit: BoxFit.cover,
      // Keeping the gym gear (the photo's left) when the window crops it.
      alignment: const Alignment(-0.6, -0.6),
      excludeFromSemantics: true,
      gaplessPlayback: true,
      frameBuilder: (context, child, frame, synchronous) {
        // Already in memory (another sign-in page): no entrance.
        if (synchronous || still) return child;
        final shown = frame != null;
        return AnimatedOpacity(
          opacity: shown ? 1 : 0,
          duration: const Duration(milliseconds: 700),
          curve: Motion.ease,
          child: AnimatedScale(
            scale: shown ? 1 : 1.2,
            duration: const Duration(milliseconds: 2600),
            curve: Motion.ease,
            child: child,
          ),
        );
      },
      errorBuilder: (_, __, ___) => const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [BrandColors.midnight, BrandColors.night],
          ),
        ),
      ),
    );
  }
}

/// Behind the headline, fading into the photo: the Welcome page's cream in
/// the light, the night in the dark.
Color _ground(BuildContext context) => context.brand.pick(WelcomeColors.cream, BrandColors.night);

/// The back button's fill: the logo's navy in the light, the night in the dark.
Color _navy(BuildContext context) => context.brand.pick(WelcomeColors.navy, BrandColors.night);

/// On a computer: the photo on the right, its gym gear just clear of the
/// card, with the navy panel on the left fading into it, and a light shade
/// along the top.
class _WidePhoto extends StatelessWidget {
  final Color navy;

  const _WidePhoto({required this.navy});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth, h = box.maxHeight;
        final cardLeft = w - AuthLayout.cardWidth - 48;
        // As tall as the window, and always reaching past the card.
        final photoWidth = math.max(h * AuthLayout.photoAspect, 820.0);
        final photoHeight = photoWidth / AuthLayout.photoAspect;
        // The gear ends about 37% of the way across the photo.
        final photoLeft = cardLeft - 16 - 0.37 * photoWidth;
        // Solid navy over the photo's left edge, clear just into the gear.
        final solid = (photoLeft / w).clamp(0.18, 0.6);
        final clear = math.min(0.95, solid + 0.18 * photoWidth / w);
        return Stack(
          children: [
            Positioned(
              left: photoLeft,
              top: (h - photoHeight) / 2,
              width: photoWidth,
              height: photoHeight,
              child: const Hero(tag: _Photo.heroTag, child: ClipRect(child: _Drift(child: _Photo()))),
            ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: [navy, navy, navy.withValues(alpha: 0)], stops: [0, solid, clear]),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: h * 0.3,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [navy.withValues(alpha: 0.35), navy.withValues(alpha: 0)],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// A light sweeping across [child] a couple of times, [delay] after it
/// shows; then it rests.
class _Sheen extends StatefulWidget {
  final Widget child;
  final Duration delay;

  const _Sheen({required this.child, this.delay = Duration.zero});

  @override
  State<_Sheen> createState() => _SheenState();
}

class _SheenState extends State<_Sheen> with SingleTickerProviderStateMixin {
  static const _sweeps = 2;
  static const _sweep = Duration(milliseconds: 1000);
  // Made at once, so one that never swept (less motion) can still be put
  // away.
  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: widget.delay + _sweep * _sweeps);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!reduceMotion(context) && !_c.isAnimating && !_c.isCompleted) _c.forward();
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
        final after = _c.value * _c.duration!.inMilliseconds - widget.delay.inMilliseconds;
        if (after <= 0 || _c.isCompleted) return child!;
        final t = Motion.easeInOut.transform((after / _sweep.inMilliseconds) % 1);
        return ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (bounds) => LinearGradient(
            colors: [Colors.white.withValues(alpha: 0), Colors.white.withValues(alpha: 0.5), Colors.white.withValues(alpha: 0)],
            stops: const [0.35, 0.5, 0.65],
            transform: _SheenSlide(t),
          ).createShader(bounds),
          child: child,
        );
      },
    );
  }
}

/// Moves the sheen from beyond the left edge to beyond the right.
class _SheenSlide extends GradientTransform {
  final double t;

  const _SheenSlide(this.t);

  @override
  Matrix4? transform(Rect bounds, {TextDirection? textDirection}) =>
      Matrix4.translationValues(bounds.width * (t * 2.4 - 1.2), 0, 0);
}

/// [child] growing out from its left end, [delay] after it shows.
class _GrowIn extends StatelessWidget {
  final Widget child;
  final Duration delay;

  const _GrowIn({required this.child, this.delay = Duration.zero});

  @override
  Widget build(BuildContext context) {
    if (reduceMotion(context)) return child;
    final total = delay + const Duration(milliseconds: 700);
    final start = delay.inMilliseconds / total.inMilliseconds;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: total,
      builder: (context, t, child) {
        final local = t <= start ? 0.0 : Motion.ease.transform((t - start) / (1 - start));
        return Transform(
            alignment: Alignment.centerLeft, transform: Matrix4.diagonal3Values(local, 1, 1), child: child);
      },
      child: child,
    );
  }
}

/// The navy side on a computer: the logo, a headline, and what Health Pro
/// gives, numbered along the foot.
class _Showcase extends StatelessWidget {
  final AuthSide side;
  final Widget? backButton;

  const _Showcase({required this.side, required this.backButton});

  /// The three ways in, one account for all: on sign in and sign up alike.
  static const _ways = ['Members join a gym, pool or studio', 'Trainers coach at their places', 'Organisations run their place'];

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        // A short or narrow window keeps just the logo.
        final room = box.maxHeight >= 600 && box.maxWidth >= 340;
        final join = side == AuthSide.join;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (backButton != null) ...[backButton!, const SizedBox(width: 14)],
                // Smaller when the navy side is narrow.
                // Catching the light once it has arrived.
                Flexible(
                  child: FadeSlideIn(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: _Sheen(
                        delay: const Duration(milliseconds: 700),
                        child: HealthProLogo(height: 96, onDark: !context.brand.isLight),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            if (room) ...[
              const Spacer(flex: 2),
              _Pitch(
                eyebrow: 'Services across Bhutan',
                lines: join ? ('Join', 'Health Pro.') : ('All your well-being,', 'all in one place.'),
                body: join
                    ? 'One account for members, trainers and organisations.'
                    : 'One account for members, trainers and organisations.',
                size: (box.maxWidth * 0.062).clamp(36.0, 64.0),
              ),
              const Spacer(flex: 3),
              _Steps(_ways, wide: box.maxWidth >= 520),
            ] else
              const Spacer(),
          ],
        );
      },
    );
  }
}

/// The headline down the navy side: a small spaced-out line, two big ones
/// (the second in the brand's orange), and a sentence under them.
class _Pitch extends StatelessWidget {
  final String eyebrow;
  final (String, String) lines;
  final String body;
  final double size;

  /// Smaller words and gaps, on a phone.
  final bool compact;

  const _Pitch({
    required this.eyebrow,
    required this.lines,
    required this.body,
    required this.size,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    if (context.brand.isLight) return _welcome(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: staggered([
        Text(
          eyebrow.toUpperCase(),
          style: TextStyle(
            color: const Color(0xFFA5B4E0),
            fontSize: compact ? 12 : 14,
            letterSpacing: compact ? 3 : 3.6,
            fontWeight: FontWeight.w700,
          ),
        ),
        Padding(
          padding: EdgeInsets.only(top: compact ? 12 : 18),
          // Always the two lines: a touch smaller where a line won't fit.
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: '${lines.$1}\n'),
                  TextSpan(text: lines.$2, style: TextStyle(color: context.brand.highlight)),
                ],
              ),
              style: TextStyle(
                color: Colors.white,
                fontSize: size,
                height: 1.04,
                letterSpacing: -0.035 * size,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.only(top: compact ? 12 : 22),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Text(
              body,
              style: TextStyle(
                color: const Color(0xFFC9D3EA),
                fontSize: compact ? 15.5 : 19,
                height: 1.45,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ),
      ]),
    );
  }

  /// In the light, as the Welcome page's hero: the eyebrow between gold
  /// rules, the two lines in ink with the second in gold, polished, and the
  /// sentence in its body grey.
  Widget _welcome(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: staggered([
        WelcomeEyebrow(eyebrow),
        Padding(
          padding: EdgeInsets.only(top: compact ? 14 : 20),
          // Always the two lines: a touch smaller where a line won't fit.
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: WelcomeHeading('${lines.$1}\n${lines.$2}', accent: lines.$2, size: size),
          ),
        ),
        Padding(
          padding: EdgeInsets.only(top: compact ? 12 : 20),
          // Two short lines: in one long one it ran over the photo's gear.
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 330),
            child: Text(
              body,
              style: TextStyle(color: WelcomeColors.body, fontSize: compact ? 15 : 18, height: 1.6, fontWeight: FontWeight.w500),
            ),
          ),
        ),
      ]),
    );
  }
}

/// What Health Pro gives, along the foot: each under a thin rule, its number
/// in the brand's orange over its words. One row, or rows of two where the
/// navy side is narrow.
class _Steps extends StatelessWidget {
  final List<String> labels;
  final bool wide;

  const _Steps(this.labels, {required this.wide});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    if (brand.isLight) return _glass(context);
    final rule = brand.pick(WelcomeColors.tan, const Color(0xFF2A4790));
    final number = brand.pick(WelcomeColors.goldDeep, brand.highlight);
    final words = brand.pick(WelcomeColors.ink, Colors.white);
    final shade = brand.isLight ? const <Shadow>[] : const [Shadow(color: Color(0x66000000), blurRadius: 10)];
    // Each rule drawn in, then its words, one after another.
    final items = <Widget>[
      for (final (i, label) in labels.indexed)
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            _GrowIn(
              delay: Duration(milliseconds: 420 + 90 * i),
              child: Container(height: 2, color: rule),
            ),
            const SizedBox(height: 16),
            FadeSlideIn(
              delay: Duration(milliseconds: 480 + 90 * i),
              offset: 8,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${i + 1}'.padLeft(2, '0'),
                    style: TextStyle(color: number, fontSize: 15, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    label,
                    style: TextStyle(color: words, fontSize: 16, height: 1.3, fontWeight: FontWeight.w700, shadows: shade),
                  ),
                ],
              ),
            ),
          ],
        ),
    ];
    Widget row(List<Widget> cells) => Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (i, cell) in cells.indexed) ...[
              if (i > 0) const SizedBox(width: 24),
              Expanded(child: cell),
            ],
          ],
        );
    final steps = ConstrainedBox(
      constraints: BoxConstraints(maxWidth: 146.0 * labels.length + 24 * (labels.length - 1)),
      child: wide
          ? row(items)
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < items.length; i += 2) ...[
                  if (i > 0) const SizedBox(height: 22),
                  row([items[i], if (i + 1 < items.length) items[i + 1] else const SizedBox()]),
                ],
              ],
            ),
    );
    return steps;
  }

  /// In the light, on a pane of frosted glass, so the ink words read where
  /// the row runs onto the photo: each number in a mint chip over its words,
  /// hairlines between them, coming in one after another.
  Widget _glass(BuildContext context) {
    final divider = Container(width: 1, margin: const EdgeInsets.symmetric(horizontal: 18), color: WelcomeColors.ink.withValues(alpha: 0.08));
    final items = <Widget>[
      for (final (i, label) in labels.indexed)
        FadeSlideIn(
          delay: Duration(milliseconds: 420 + 90 * i),
          offset: 8,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Colors.white, WelcomeColors.goldSoft],
                  ),
                  border: Border.all(color: WelcomeColors.goldDeep.withValues(alpha: 0.18)),
                ),
                child: Text(
                  '${i + 1}'.padLeft(2, '0'),
                  style: const TextStyle(color: WelcomeColors.goldDeep, fontSize: 11.5, fontWeight: FontWeight.w800),
                ),
              ),
              const SizedBox(height: 10),
              Text(label, style: const TextStyle(color: WelcomeColors.ink, fontSize: 14.5, height: 1.35, fontWeight: FontWeight.w700)),
            ],
          ),
        ),
    ];
    Widget row(List<Widget> cells) => IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, cell) in cells.indexed) ...[
                if (i > 0) divider,
                Expanded(child: cell),
              ],
            ],
          ),
        );
    final radius = BorderRadius.circular(22);
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: 140.0 * labels.length + 37 * (labels.length - 1) + 44),
      child: DecoratedBox(
        decoration: BoxDecoration(borderRadius: radius, boxShadow: WelcomeColors.shadow(alpha: 0.1, blur: 34, dy: 14)),
        child: ClipRRect(
          borderRadius: radius,
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
            child: Container(
              padding: const EdgeInsets.fromLTRB(22, 18, 22, 20),
              decoration: BoxDecoration(
                borderRadius: radius,
                border: Border.all(color: Colors.white.withValues(alpha: 0.9), width: 1.2),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Colors.white.withValues(alpha: 0.86), Colors.white.withValues(alpha: 0.76)],
                ),
              ),
              child: wide
                  ? row(items)
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (var i = 0; i < items.length; i += 2) ...[
                          if (i > 0) const SizedBox(height: 18),
                          row([items[i], if (i + 1 < items.length) items[i + 1] else const SizedBox()]),
                        ],
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Back and Close on the panel's bar: a soft round button.
class _SheetBarButton extends StatelessWidget {
  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;

  const _SheetBarButton({required this.tooltip, required this.icon, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: Icon(icon, size: 19),
      style: IconButton.styleFrom(
        foregroundColor: brand.ink,
        backgroundColor: brand.pick(brand.ink.withValues(alpha: 0.045), Colors.transparent),
        side: brand.isLight ? BorderSide(color: brand.ink.withValues(alpha: 0.06)) : null,
        fixedSize: const Size.square(36),
        minimumSize: const Size.square(36),
      ),
    );
  }
}

/// Back, in a frosted circle on the photo.
class _BackButton extends StatelessWidget {
  final String tooltip;
  final VoidCallback onPressed;

  const _BackButton({required this.tooltip, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    // In the light, a disc of frosted white with a green arrow, lifted off the cream and the photo.
    if (context.brand.isLight) {
      return DecoratedBox(
        decoration: BoxDecoration(shape: BoxShape.circle, boxShadow: WelcomeColors.shadow(alpha: 0.14, blur: 18, dy: 6)),
        child: ClipOval(
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
            child: Material(
              color: Colors.white.withValues(alpha: 0.78),
              shape: CircleBorder(side: BorderSide(color: Colors.white.withValues(alpha: 0.95), width: 1.2)),
              child: IconButton(
                tooltip: tooltip,
                color: WelcomeColors.blueText,
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed: onPressed,
              ),
            ),
          ),
        ),
      );
    }
    // Navy, so it shows on the bright photo.
    return Material(
      color: _navy(context).withValues(alpha: 0.88),
      shape: CircleBorder(side: BorderSide(color: Colors.white.withValues(alpha: 0.3))),
      child: IconButton(
        tooltip: tooltip,
        color: Colors.white,
        icon: const Icon(Icons.arrow_back_rounded),
        onPressed: onPressed,
      ),
    );
  }
}

/// The card's fields: white, with soft borders, and a soft glow round the one
/// being typed in: green in the light, orange in the dark.
class _AuthInputs extends StatelessWidget {
  final Widget child;

  const _AuthInputs({required this.child});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brand = context.brand;
    final dark = theme.brightness == Brightness.dark;
    final radius = BorderRadius.circular(14);
    // Unlit borders carry no glow, so it grows in and out with the border.
    InputBorder outline(Color color, {double width = 1, double glow = 0}) =>
        _GlowBorder(borderRadius: radius, borderSide: BorderSide(color: color, width: width), glow: brand.accent, strength: glow);
    final edge = brand.fieldBorder;
    return Theme(
      data: theme.copyWith(
        inputDecorationTheme: theme.inputDecorationTheme.copyWith(
          fillColor: brand.card,
          prefixIconColor: WidgetStateColor.resolveWith(
              (states) => states.contains(WidgetState.focused) && !dark ? brand.accentText : brand.muted),
          suffixIconColor: brand.muted,
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          border: outline(edge),
          enabledBorder: outline(edge),
          focusedBorder: outline(brand.accent, width: 1.6, glow: 1),
          floatingLabelStyle: WidgetStateTextStyle.resolveWith((states) => TextStyle(
                color: states.contains(WidgetState.error)
                    ? theme.colorScheme.error
                    : states.contains(WidgetState.focused)
                        // On white, the orange that reads as text.
                        ? brand.accentText
                        : brand.muted,
              )),
        ),
      ),
      child: child,
    );
  }
}

/// A field's rounded outline with a glow of [glow] round it at [strength]
/// (0 to 1): a soft halo just outside the edge and a faint ring a few
/// pixels out. The field's own border animation moves between two of them,
/// so the glow grows in as typing starts and fades as it ends.
class _GlowBorder extends OutlineInputBorder {
  final Color glow;
  final double strength;

  const _GlowBorder({super.borderSide, super.borderRadius, required this.glow, this.strength = 0});

  @override
  _GlowBorder copyWith({BorderSide? borderSide, BorderRadius? borderRadius, double? gapPadding}) => _GlowBorder(
      borderSide: borderSide ?? this.borderSide, borderRadius: borderRadius ?? this.borderRadius, glow: glow, strength: strength);

  @override
  _GlowBorder scale(double t) =>
      _GlowBorder(borderSide: borderSide.scale(t), borderRadius: borderRadius * t, glow: glow, strength: strength);

  @override
  ShapeBorder? lerpFrom(ShapeBorder? a, double t) {
    if (a is! OutlineInputBorder) return super.lerpFrom(a, t);
    return _GlowBorder(
      borderSide: BorderSide.lerp(a.borderSide, borderSide, t),
      borderRadius: BorderRadius.lerp(a.borderRadius, borderRadius, t)!,
      glow: glow,
      strength: (a is _GlowBorder ? a.strength : 0) + (strength - (a is _GlowBorder ? a.strength : 0)) * t,
    );
  }

  @override
  ShapeBorder? lerpTo(ShapeBorder? b, double t) {
    if (b is! OutlineInputBorder) return super.lerpTo(b, t);
    final end = b is _GlowBorder ? b.strength : 0.0;
    return _GlowBorder(
      borderSide: BorderSide.lerp(borderSide, b.borderSide, t),
      borderRadius: BorderRadius.lerp(borderRadius, b.borderRadius, t)!,
      glow: glow,
      strength: strength + (end - strength) * t,
    );
  }

  @override
  void paint(Canvas canvas, Rect rect,
      {double? gapStart, double gapExtent = 0.0, double gapPercentage = 0.0, TextDirection? textDirection}) {
    if (strength > 0.01) {
      final edge = borderRadius.toRRect(rect);
      // Only outside the field, so its white stays white.
      canvas.drawRRect(
          edge,
          Paint()
            ..color = glow.withValues(alpha: 0.34 * strength)
            ..maskFilter = const MaskFilter.blur(BlurStyle.outer, 9));
      canvas.drawRRect(
          edge.inflate(2.5),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3
            ..color = glow.withValues(alpha: 0.12 * strength));
    }
    super.paint(canvas, rect, gapStart: gapStart, gapExtent: gapExtent, gapPercentage: gapPercentage, textDirection: textDirection);
  }

  @override
  bool operator ==(Object other) => other is _GlowBorder && super == other && other.glow == glow && other.strength == strength;

  @override
  int get hashCode => Object.hash(super.hashCode, glow, strength);
}

// ─── The card's parts ─────────────────────────────────────────────────────

/// The page's main action, a spinner while it works: in the light the
/// Welcome page's pill, navy running into blue with a blue glow and an
/// arrow; in the dark an orange button with the app's standard corners.
class AuthPrimaryButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final bool busy;
  final VoidCallback? onPressed;

  const AuthPrimaryButton({super.key, required this.label, this.icon, this.busy = false, required this.onPressed});

  /// In the light, before it can be pressed: soft mint, the way the green runs.
  static const _waiting = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [WelcomeColors.pale, WelcomeColors.sand],
  );

  @override
  Widget build(BuildContext context) {
    final accent = context.brand.accent;
    final light = context.brand.isLight;
    final radius = BorderRadius.circular(light ? 23 : 12);
    final ready = busy || onPressed != null;
    // Flat while there's nothing to press yet (not while it's working): in
    // the light a soft mint pill with faint green words that fills with the
    // green once it can be pressed, in the dark faded; a light sweeping
    // across it once the page has arrived.
    return AnimatedOpacity(
      opacity: ready || light ? 1 : 0.5,
      duration: Motion.of(context, Motion.hover),
      child: Pressable(
        enabled: !busy && onPressed != null,
        child: _Sheen(
          delay: const Duration(milliseconds: 1100),
          child: AnimatedContainer(
            duration: Motion.of(context, Motion.hover),
            decoration: BoxDecoration(
              borderRadius: radius,
              gradient: light
                  ? (ready ? WelcomeColors.brand : _waiting)
                  : LinearGradient(colors: [context.brand.themedShade(const Color(0xFFFF8A3D)), accent]),
              // A fine light edge in the light, as the panel's mark has; a soft green one while waiting.
              border: light
                  ? Border.all(color: ready ? Colors.white.withValues(alpha: 0.14) : WelcomeColors.fieldLine.withValues(alpha: 0.7))
                  : null,
              boxShadow: [
                BoxShadow(
                  color: (light ? WelcomeColors.blue : accent).withValues(alpha: ready ? (light ? 0.3 : 0.38) : 0),
                  blurRadius: 24,
                  spreadRadius: -8,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
            child: FilledButton(
              onPressed: busy ? null : onPressed,
              style: FilledButton.styleFrom(
                backgroundColor: Colors.transparent,
                disabledBackgroundColor: Colors.transparent,
                foregroundColor: Colors.white,
                disabledForegroundColor:
                    light && !ready ? WelcomeColors.blueText.withValues(alpha: 0.5) : Colors.white.withValues(alpha: 0.85),
                shadowColor: Colors.transparent,
                minimumSize: const Size.fromHeight(46),
                shape: RoundedRectangleBorder(borderRadius: radius),
                textStyle: const TextStyle(fontFamily: brandFont, fontWeight: FontWeight.w700, fontSize: 15.5),
              ),
              // The words give way to a spinner, and back, without a jump.
              child: AnimatedSwitcher(
                duration: Motion.of(context, Motion.press),
                transitionBuilder: (child, a) => FadeTransition(
                  opacity: a,
                  child: ScaleTransition(scale: Tween(begin: 0.85, end: 1.0).animate(a), child: child),
                ),
                child: busy
                    ? const SizedBox(
                        key: ValueKey('busy'),
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                    : Row(
                        key: const ValueKey('ready'),
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (icon != null) ...[Icon(icon, size: 21), const SizedBox(width: 10)],
                          Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
                          // The Welcome page's buttons end in an arrow.
                          if (light && icon == null) ...[const SizedBox(width: 8), const Icon(Icons.arrow_forward_rounded, size: 18)],
                        ],
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Show or hide the 6-digit sign-in code: the eye opens and closes rather
/// than swapping.
class CodeEye extends StatelessWidget {
  final bool hidden;
  final VoidCallback onPressed;

  /// Smaller ([compactSize] square), to sit at the end of the boxes' line.
  final bool compact;
  static const compactSize = 40.0;

  const CodeEye({super.key, required this.hidden, required this.onPressed, this.compact = false});

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: hidden ? 'Show code' : 'Hide code',
      onPressed: onPressed,
      padding: compact ? EdgeInsets.zero : null,
      constraints: compact ? const BoxConstraints.tightFor(width: compactSize, height: compactSize) : null,
      style: compact ? IconButton.styleFrom(tapTargetSize: MaterialTapTargetSize.shrinkWrap) : null,
      icon: AnimatedSwitcher(
        duration: Motion.of(context, Motion.hover),
        transitionBuilder: (child, a) => FadeTransition(
          opacity: a,
          child: ScaleTransition(scale: Tween(begin: 0.7, end: 1.0).animate(a), child: child),
        ),
        child: Icon(hidden ? Icons.visibility_off_outlined : Icons.visibility_outlined, key: ValueKey(hidden)),
      ),
    );
  }
}

/// A code typed into boxes, one digit each: the 6-digit sign-in code, or
/// the 6-digit code from an email. One unseen field under the boxes takes
/// the typing, so pasting and the keyboard's code suggestion fill them all.
/// Rounded squares, the one waiting glowing. In a [card], the code is
/// checked with [CodeBoxesState.check] (CodeCheck).
class CodeBoxes extends StatefulWidget {
  final TextEditingController controller;

  /// How many digits, and so how many boxes.
  final int length;

  /// Above the boxes; with [onToggleHidden], the eye sits at its right.
  final String? label;

  /// A quieter line under [label].
  final String? hint;

  /// Dots instead of the digits.
  final bool hidden;
  final VoidCallback? onToggleHidden;

  final bool autofocus;
  final FocusNode? focusNode;
  final Iterable<String>? autofillHints;
  final TextInputAction? textInputAction;
  final FormFieldValidator<String>? validator;

  /// The last box was filled.
  final ValueChanged<String>? onCompleted;
  final ValueChanged<String>? onSubmitted;

  /// The code was refused (wrong, or too short): the boxes shake as it
  /// turns true.
  final bool refused;

  /// A Paste code button under the boxes, for a code from an email (phones
  /// have no other way to paste into the boxes).
  final bool showPaste;

  /// On a card of its own: [label] and [hint] centred at its top, the boxes
  /// in the middle with room round them, [footer] at its foot.
  final bool card;
  final Widget? footer;

  /// A whole code in [text] ("895955", "895 955", "8-9-5-9-5-5", or inside
  /// a sentence), else every digit in it.
  static String codeIn(String text, int length) {
    final run = RegExp('(?:^|[^0-9])([0-9](?:[ -]?[0-9]){${length - 1}})(?![0-9])').firstMatch(text);
    return (run?[1] ?? text).replaceAll(_notDigit, '');
  }

  const CodeBoxes({
    super.key,
    required this.controller,
    this.length = 6,
    this.label,
    this.hint,
    this.hidden = false,
    this.onToggleHidden,
    this.autofocus = false,
    this.focusNode,
    this.autofillHints,
    this.textInputAction,
    this.validator,
    this.onCompleted,
    this.onSubmitted,
    this.refused = false,
    this.showPaste = false,
    this.card = false,
    this.footer,
  });

  @override
  State<CodeBoxes> createState() => CodeBoxesState();
}

class CodeBoxesState extends State<CodeBoxes> with TickerProviderStateMixin {
  /// The row of boxes, for CodeCheck to lift the digits out of.
  final _row = GlobalKey();

  /// Checks the code with [action] over the page (CodeCheck): the digits fly
  /// out and spin away into a ring counting while it's checked; let in, a
  /// green tick bursts out under [title] and [message] while what [action]'s
  /// caller opens next shows behind it. Refused, the digits fly back into
  /// their boxes and [action]'s error goes on to the caller. Off a [card], or
  /// with less motion, just [action].
  Future<void> check(Future<void> Function() action, {required String title, required String message}) async {
    final card = context.findRenderObject(), row = _row.currentContext?.findRenderObject();
    if (!widget.card || reduceMotion(context) || card is! RenderBox || row is! RenderBox || !card.hasSize || !row.hasSize) {
      return action();
    }
    final text = widget.controller.text;
    final run = CodeCheck.show(
      context,
      card: card,
      row: row,
      digits: [for (var i = 0; i < widget.length; i++) i < text.length ? (widget.hidden ? '•' : text[i]) : ''],
      label: widget.label ?? '',
      hint: widget.hint,
    );
    try {
      await action();
    } catch (_) {
      await run.refuse();
      rethrow;
    }
    run.letIn(title: title, message: message);
  }

  FocusNode? _ownFocus;
  FocusNode get _focus => widget.focusNode ?? (_ownFocus ??= FocusNode());

  /// The boxes bobbing one after another once the last is filled.
  late final AnimationController _done;

  /// The boxes shaking when the code is refused.
  late final AnimationController _shake;

  int _length = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    _done = AnimationController(vsync: this, duration: Motion.card * 2);
    _shake = AnimationController(vsync: this, duration: Motion.card * 1.2);
    _length = widget.controller.text.length;
    widget.controller.addListener(_changed);
    _focus.addListener(_changed);
  }

  @override
  void didUpdateWidget(CodeBoxes oldWidget) {
    final old = oldWidget;
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(_changed);
      widget.controller.addListener(_changed);
    }
    if (old.focusNode != widget.focusNode) {
      (old.focusNode ?? _ownFocus)?.removeListener(_changed);
      _focus.addListener(_changed);
    }
    if (widget.refused && !old.refused) _shakeThem();
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    _focus.removeListener(_changed);
    _ownFocus?.dispose();
    _done.dispose();
    _shake.dispose();
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    final length = widget.controller.text.length;
    if (length == widget.length && _length < widget.length && !reduceMotion(context)) _done.forward(from: 0);
    _length = length;
    setState(() {});
  }

  void _shakeThem() {
    if (mounted && !reduceMotion(context)) _shake.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final label = widget.label;
    return FormField<String>(
      validator: (_) => widget.validator?.call(widget.controller.text),
      builder: (field) {
        final text = widget.controller.text;
        final error = field.errorText;
        // Refused here too: a shake as the message appears.
        if (error != null && _error == null) WidgetsBinding.instance.addPostFrameCallback((_) => _shakeThem());
        _error = error;
        // The box the next digit goes in (the last one once they're full).
        final active = _focus.hasFocus ? text.length.clamp(0, widget.length - 1) : -1;
        final card = widget.card;
        final title = label == null ? null : Text(label, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: brand.ink));
        // On a card, the eye at the end of the boxes' line.
        final inlineEye = card && widget.onToggleHidden != null;
        final eye = widget.onToggleHidden == null
            ? null
            : CodeEye(hidden: widget.hidden, onPressed: widget.onToggleHidden!, compact: inlineEye);
        final column = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (title != null)
              SizedBox(
                height: CodeCheck.titleHeight,
                // On a card, centred.
                child: card ? Center(child: title) : Row(children: [Expanded(child: title), if (eye != null) eye]),
              ),
            if (widget.hint != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(widget.hint!, textAlign: card ? TextAlign.center : null, style: TextStyle(fontSize: 13, color: brand.muted)),
              ),
            if (!card && (label != null || widget.hint != null)) const SizedBox(height: 10),
            Semantics(
              label: label ?? '${widget.length}-digit code',
              textField: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  _focus.requestFocus();
                  // Asked for again, so the keyboard comes back if it was put away.
                  SystemChannels.textInput.invokeMethod<void>('TextInput.show');
                },
                child: SizedBox(
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Positioned.fill(
                        child: IgnorePointer(
                          child: Opacity(
                            opacity: 0,
                            child: TextField(
                              controller: widget.controller,
                              focusNode: _focus,
                              autofocus: widget.autofocus,
                              keyboardType: TextInputType.number,
                              maxLength: widget.length,
                              showCursor: false,
                              enableInteractiveSelection: false,
                              autofillHints: widget.autofillHints,
                              textInputAction: widget.textInputAction,
                              inputFormatters: [_CodeFormatter(widget.length)],
                              decoration: const InputDecoration(counterText: ''),
                              onChanged: (v) {
                                if (field.hasError) field.validate();
                                if (v.length == widget.length) widget.onCompleted?.call(v);
                              },
                              onSubmitted: widget.onSubmitted,
                            ),
                          ),
                        ),
                      ),
                      LayoutBuilder(
                        builder: (context, box) {
                          // Rounded squares side by side in the middle, [gap] apart
                          // (and the eye after them, when it's on their line); a
                          // little smaller on a card, under the dial.
                          final gap = box.maxWidth < 300 ? 6.0 : (card ? 8.0 : 10.0);
                          final room = box.maxWidth - (inlineEye ? CodeEye.compactSize + gap : 0);
                          final size = ((room - gap * (widget.length - 1)) / widget.length).clamp(28.0, card ? 40.0 : 54.0);
                          // A touch darker than the card in the light, as a field
                          // waiting to be filled, with its edge and soft drop. The
                          // dark theme's card as before.
                          final fill = brand.pick(Color.alphaBlend(brand.ink.withValues(alpha: 0.025), brand.card), brand.card);
                          // Shaking when refused; each box bobbing in turn once
                          // they're all filled.
                          final boxes = AnimatedBuilder(
                            animation: Listenable.merge([_shake, _done]),
                            builder: (context, _) {
                              final s = _shake.value;
                              final shake = s == 0 || s == 1 ? 0.0 : math.sin(s * math.pi * 6) * 10 * (1 - s);
                              double bob(int i) {
                                final d = _done.value;
                                if (d == 0 || d == 1) return 1;
                                final t = ((d - i * 0.09) / 0.45).clamp(0.0, 1.0);
                                return 1 + 0.1 * math.sin(t * math.pi);
                              }

                              return Transform.translate(
                                offset: Offset(shake, 0),
                                child: Row(
                                  key: _row,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    for (var i = 0; i < widget.length; i++) ...[
                                      if (i > 0) SizedBox(width: gap),
                                      // Arriving one after another.
                                      PopIn(
                                        delay: Duration(milliseconds: 260 + 55 * i),
                                        child: Transform.scale(
                                          scale: bob(i),
                                          child: AnimatedContainer(
                                            duration: Motion.of(context, Motion.hover),
                                            curve: Motion.ease,
                                            width: size,
                                            height: size,
                                            alignment: Alignment.center,
                                            decoration: BoxDecoration(
                                              borderRadius: BorderRadius.circular(size * 0.26),
                                              // Filled ones warm a little; the one waiting glows.
                                              color: i < text.length ? Color.alphaBlend(brand.accent.withValues(alpha: 0.07), fill) : fill,
                                              border: Border.all(
                                                color: error != null
                                                    ? brand.danger
                                                    : i == active
                                                        ? brand.accent
                                                        : i < text.length
                                                            ? brand.accent.withValues(alpha: 0.45)
                                                            : brand.fieldBorder,
                                                width: i == active ? 1.8 : 1,
                                              ),
                                              // The waiting one glowing, filled ones a little;
                                              // a soft drop under the rest in the light.
                                              boxShadow: i == active && error == null
                                                  ? [BoxShadow(color: brand.accent.withValues(alpha: 0.32), blurRadius: 18, spreadRadius: 1)]
                                                  : i < text.length && error == null
                                                  ? [BoxShadow(color: brand.accent.withValues(alpha: 0.12), blurRadius: 10, offset: const Offset(0, 2))]
                                                  : [
                                                      BoxShadow(
                                                          color: brand.pick(const Color(0x1417243B), Colors.transparent),
                                                          blurRadius: 6,
                                                          offset: const Offset(0, 2)),
                                                    ],
                                            ),
                                            // Each digit popping in as it's typed;
                                            // the waiting box showing where it goes.
                                            child: AnimatedSwitcher(
                                              duration: Motion.of(context, Motion.dropdown),
                                              transitionBuilder: (child, a) => FadeTransition(
                                                opacity: a,
                                                child: ScaleTransition(
                                                  scale: Tween(begin: 0.4, end: 1.0).animate(CurvedAnimation(parent: a, curve: Motion.pop)),
                                                  child: child,
                                                ),
                                              ),
                                              child: i < text.length
                                                  ? Text(
                                                      widget.hidden ? '•' : text[i],
                                                      key: ValueKey('$i ${widget.hidden ? '•' : text[i]}'),
                                                      style: TextStyle(fontSize: (size * 0.42).clamp(18.0, 24.0), fontWeight: FontWeight.w800, color: brand.ink),
                                                    )
                                                  : i == active
                                                      ? Container(
                                                          key: const ValueKey('caret'),
                                                          width: 2.5,
                                                          height: size * 0.38,
                                                          decoration: BoxDecoration(
                                                            color: brand.accent,
                                                            borderRadius: BorderRadius.circular(2),
                                                          ),
                                                        )
                                                      : const SizedBox.shrink(key: ValueKey('empty')),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              );
                            },
                          );
                          final line = inlineEye ? Row(mainAxisSize: MainAxisSize.min, children: [boxes, SizedBox(width: gap), eye!]) : boxes;
                          if (!card) return line;
                          // On a card, the dial over them, shaking with them when refused.
                          return Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const SizedBox(height: 2),
                              AnimatedBuilder(
                                animation: _shake,
                                builder: (context, child) {
                                  final s = _shake.value;
                                  return Transform.translate(offset: Offset(s == 0 || s == 1 ? 0 : math.sin(s * math.pi * 6) * 10 * (1 - s), 0), child: child);
                                },
                                child: CodeDial(
                                  text: text,
                                  length: widget.length,
                                  // Smaller on a shorter screen, so the page fits it.
                                  size: math.min(box.maxWidth * 0.38, MediaQuery.sizeOf(context).height * 0.15).clamp(96.0, 136.0),
                                  hidden: widget.hidden,
                                  focused: _focus.hasFocus,
                                  refused: error != null || widget.refused,
                                ),
                              ),
                              const SizedBox(height: 12),
                              line,
                            ],
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  error,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12.5, color: brand.danger),
                ),
              ),
            if (widget.showPaste)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Center(
                  child: TextButton.icon(
                    onPressed: () => _paste(field),
                    icon: const Icon(Icons.content_paste_rounded, size: 18),
                    label: const Text('Paste code'),
                  ),
                ),
              ),
            if (widget.footer != null) widget.footer!,
          ],
        );
        if (!card) return column;
        return DecoratedBox(
          decoration: codeCardDecoration(brand),
          child: Padding(padding: CodeCheck.padding, child: column),
        );
      },
    );
  }

  /// Paste code: the code on the clipboard fills the boxes.
  Future<void> _paste(FormFieldState<String> field) async {
    var copied = '';
    try {
      copied = (await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '';
    } catch (_) {
      // The browser said no: the same as nothing copied.
    }
    if (!mounted) return;
    var code = CodeBoxes.codeIn(copied, widget.length);
    if (code.isEmpty) {
      showFeedback(context, 'No code copied yet. Copy it from the email, then tap Paste code.', problem: true);
      return;
    }
    if (code.length > widget.length) code = code.substring(0, widget.length);
    widget.controller.value = TextEditingValue(text: code, selection: TextSelection.collapsed(offset: code.length));
    _focus.requestFocus();
    if (field.hasError) field.validate();
    if (code.length == widget.length) widget.onCompleted?.call(code);
  }
}

final _notDigit = RegExp('[^0-9]');

/// Keeps a code to digits, at most [length]. A whole code arriving at once
/// (pasted, autofilled, or the keyboard's suggestion) takes the place of
/// what was typed, whatever is around it: "895 955", "8-9-5-9-5-5" or
/// "Your code is 895955".
class _CodeFormatter extends TextInputFormatter {
  final int length;

  const _CodeFormatter(this.length);

  @override
  TextEditingValue formatEditUpdate(TextEditingValue old, TextEditingValue next) {
    final before = old.text, after = next.text;
    // What this edit put in: the part between what stayed the same at each end.
    var start = 0;
    while (start < before.length && start < after.length && before[start] == after[start]) {
      start++;
    }
    var end = 0;
    while (end < before.length - start &&
        end < after.length - start &&
        before[before.length - 1 - end] == after[after.length - 1 - end]) {
      end++;
    }
    final added = CodeBoxes.codeIn(after.substring(start, after.length - end), length);
    var code = added.length == length ? added : after.replaceAll(_notDigit, '');
    if (code.length > length) code = code.substring(0, length);
    return TextEditingValue(text: code, selection: TextSelection.collapsed(offset: code.length));
  }
}

/// Another way through: a white button with a soft border.
class AuthSecondaryButton extends StatelessWidget {
  final String label;
  final IconData? icon;

  /// In place of [icon]: a picture of its own (Google's 'G').
  final Widget? leading;
  final VoidCallback? onPressed;

  const AuthSecondaryButton({super.key, required this.label, this.icon, this.leading, required this.onPressed})
      : assert(icon != null || leading != null);

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final radius = BorderRadius.circular(brand.isLight ? 22 : 12);
    return Pressable(
      enabled: onPressed != null,
      // In the light, lifted a touch off the paper.
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: brand.isLight ? const [BoxShadow(color: Color(0x0F0C1C18), blurRadius: 10, offset: Offset(0, 3))] : null,
        ),
        child: OutlinedButton.icon(
          onPressed: onPressed,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(44),
            backgroundColor: brand.card,
            // Ink in the light: the colour is the main button's.
            foregroundColor: brand.pick(brand.ink, Colors.white),
            side: BorderSide(color: brand.fieldBorder),
            // The Welcome page's pill in the light.
            shape: RoundedRectangleBorder(borderRadius: radius),
            textStyle: const TextStyle(fontFamily: brandFont, fontWeight: FontWeight.w600, fontSize: 14.5),
          ),
          icon: leading ?? Icon(icon, size: 19, color: brand.accent),
          label: Text(label),
        ),
      ),
    );
  }
}

/// A line with a word in the middle: 'or'.
class AuthDivider extends StatelessWidget {
  final String text;

  const AuthDivider({super.key, this.text = 'or'});

  @override
  Widget build(BuildContext context) {
    // Small spaced capitals between two hairlines.
    final line = Expanded(child: Divider(height: 1, color: context.brand.pick(context.brand.fieldBorder, Theme.of(context).dividerColor)));
    return Row(
      children: [
        line,
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Text(
            text.toUpperCase(),
            style: TextStyle(color: context.brand.muted, fontSize: 11.5, fontWeight: FontWeight.w600, letterSpacing: 1.1),
          ),
        ),
        line,
      ],
    );
  }
}

/// The card's foot: 'Don't have an account? Sign up'.
class AuthSwitchLink extends StatelessWidget {
  final String question;
  final String action;
  final VoidCallback onPressed;

  const AuthSwitchLink({super.key, required this.question, required this.action, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(question, style: TextStyle(color: context.brand.muted, fontSize: 14)),
        TextButton(
          onPressed: onPressed,
          style: TextButton.styleFrom(
            // On white, the blue that reads as text (the same orange in the dark).
            foregroundColor: context.brand.accentText,
            minimumSize: const Size(0, 34),
            padding: const EdgeInsets.symmetric(horizontal: 6),
            textStyle: const TextStyle(fontFamily: brandFont, fontWeight: FontWeight.w700, fontSize: 14),
          ),
          child: Text(action),
        ),
      ],
    );
  }
}

/// A short note on a soft tint: what happens next.
class AuthNote extends StatelessWidget {
  final IconData icon;
  final String text;

  const AuthNote({super.key, required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    final accent = context.brand.accent;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent.withValues(alpha: 0.18)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: accent),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: TextStyle(fontSize: 13.5, height: 1.4, color: context.brand.muted))),
        ],
      ),
    );
  }
}

/// What went wrong, on a soft red. It fades in with one short shake (a
/// head shaking 'no'), and again when the message changes.
class AuthError extends StatelessWidget {
  final String text;

  const AuthError(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    if (reduceMotion(context)) return _box(context);
    return TweenAnimationBuilder<double>(
      key: ValueKey(text),
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 460),
      builder: (context, t, child) {
        final dx = 6 * (1 - t) * math.sin(t * 3 * 2 * math.pi);
        return Opacity(
          opacity: Motion.ease.transform((t * 2.5).clamp(0, 1)),
          child: Transform.translate(offset: Offset(dx, 0), child: child),
        );
      },
      child: _box(context),
    );
  }

  Widget _box(BuildContext context) {
    final danger = context.brand.danger;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: danger.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: danger.withValues(alpha: 0.22)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline_rounded, color: danger, size: 20),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: TextStyle(color: danger, fontWeight: FontWeight.w600, height: 1.35))),
        ],
      ),
    );
  }
}
