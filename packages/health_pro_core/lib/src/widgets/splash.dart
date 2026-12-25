import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../sound/loading_sounds.dart';
import '../theme/brand.dart';
import '../utils/page_splash_stub.dart' if (dart.library.js_interop) '../utils/page_splash_web.dart';
import 'logo.dart';
import 'logo_beam.dart';

/// The splash screen: the logo on white, a light running round its heart
/// ([LogoBeam]), a slim green bar running under it; in the dark, the logo on
/// the app's navy, the light and the bar orange (the user's call, 24 Dec 2026).
/// The web's splash (index.html) opens in the same theme, so the handover
/// doesn't change look. Shown while the app gets ready (the modules load at
/// start).
///
/// Before Flutter starts, the launch screens show the same logo at the same
/// size and place, so the handover doesn't jump. Keep them in step:
/// - web/index.html (#splash) and web/splash/
/// - Android: res/drawable*/launch_background.xml, res/values*-v31/styles.xml
/// - iOS: Runner/Base.lproj/LaunchScreen.storyboard, LaunchImage
class HealthProSplash extends StatelessWidget {
  const HealthProSplash({super.key});

  /// The logo's width: 240 on a phone, 320 on anything bigger. Its middle is
  /// the screen's middle.
  static double logoWidthFor(Size screen) => screen.shortestSide >= 600 ? 320 : 240;

  /// From the logo's foot to the bar.
  static const barGap = 36.0;

  /// The splash's background (the launch screens' too), and in the dark the
  /// app's navy (web/index.html's too).
  static const lightBackground = Colors.white;
  static const darkBackground = BrandColors.navy;

  /// When the splash began: the web page's own (web/index.html), else the
  /// first one shown. Every splash's animations run from it, so the page's
  /// handing over to the app's, or one splash to the next, carries straight
  /// on rather than starting again (it looked like loading twice).
  static DateTime? _start;

  /// How far into a [cycle] the splash's animations are now, 0 to 1.
  static double phaseOf(Duration cycle) {
    final now = DateTime.now();
    final start = _start ??= now.subtract(Duration(microseconds: ((pageSplashElapsedMs() ?? 0) * 1000).round()));
    return now.difference(start).inMicroseconds % cycle.inMicroseconds / cycle.inMicroseconds;
  }

  /// Reads the logo's picture ahead of the first frame (main, before runApp), so the splash shows it
  /// at once rather than blinking in after the launch screen: the dark one's
  /// when the app opens in the dark. Never takes more than a few seconds, and
  /// never fails.
  static Future<void> precacheLogo({bool onDark = false}) {
    Future<void> read(String path) {
      final done = Completer<void>();
      final image = AssetImage(path, package: HealthProLogo.package);
      final stream = image.resolve(ImageConfiguration.empty);
      late final ImageStreamListener listener;
      void finish() {
        if (!done.isCompleted) done.complete();
        stream.removeListener(listener);
      }

      listener = ImageStreamListener((_, __) => finish(), onError: (_, __) => finish());
      stream.addListener(listener);
      return done.future;
    }

    return read(HealthProLogo.logoFor(onDark: onDark)).timeout(const Duration(seconds: 3), onTimeout: () => const []);
  }

  @override
  Widget build(BuildContext context) {
    final width = logoWidthFor(MediaQuery.sizeOf(context));
    final height = width / HealthProLogo.aspectRatio;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: ColoredBox(
        color: dark ? darkBackground : lightBackground,
        child: LayoutBuilder(
          builder: (context, box) => Stack(
            children: [
              // Alive while it waits: a light running round the heart.
              Center(child: LogoBeam(onDark: dark, child: HealthProLogo(height: height, onDark: dark))),
              Positioned(
                left: 0,
                right: 0,
                top: box.maxHeight / 2 + height / 2 + barGap,
                // The app starting is a load: its breath, and the bubble as the first page shows.
                child: Center(child: LoadingSound(child: _RunningBar(width: width / 2, dark: dark))),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The splash's bar: a streak running along a faint track, in the logo's
/// cross green; the app's orange in the [dark].
class _RunningBar extends StatefulWidget {
  final double width;
  final bool dark;

  const _RunningBar({required this.width, this.dark = false});

  /// The streak's colours, faded in from the left (web/index.html's too).
  static const green = [Color(0x003FA85C), Color(0xFF3FA85C), Color(0xFF2F9150)];
  static const orange = [Color(0x00FF790F), Color(0xFFFF8A2A), BrandColors.orange];

  @override
  State<_RunningBar> createState() => _RunningBarState();
}

class _RunningBarState extends State<_RunningBar> with SingleTickerProviderStateMixin {
  static const _lap = Duration(milliseconds: 1400);
  late final AnimationController _run =
      AnimationController(vsync: this, duration: _lap, value: HealthProSplash.phaseOf(_lap))..repeat();
  late final Animation<double> _eased = CurvedAnimation(parent: _run, curve: Curves.easeInOutCubic);

  @override
  void dispose() {
    _run.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final streak = widget.width * 0.4;
    return Semantics(
      label: 'Loading',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(2),
        child: SizedBox(
          width: widget.width,
          height: 4,
          child: ColoredBox(
            color: widget.dark ? Colors.white.withValues(alpha: 0.1) : BrandColors.navy.withValues(alpha: 0.08),
            child: AnimatedBuilder(
              animation: _eased,
              builder: (context, child) => Stack(
                children: [
                  // From just off the left to just off the right.
                  Positioned(
                    left: -streak + (widget.width + streak) * _eased.value,
                    top: 0,
                    bottom: 0,
                    width: streak,
                    child: child!,
                  ),
                ],
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: const BorderRadius.all(Radius.circular(2)),
                  gradient: LinearGradient(
                    colors: widget.dark ? _RunningBar.orange : _RunningBar.green,
                    stops: const [0, 0.4, 1],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// [HealthProSplash] until [ready], then the page [builder] makes, faded in.
/// Once ready, the page updates in place like any other.
class SplashGate extends StatelessWidget {
  final bool ready;
  final WidgetBuilder builder;

  const SplashGate({super.key, required this.ready, required this.builder});

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 300),
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeIn,
      layoutBuilder: (current, previous) =>
          Stack(fit: StackFit.expand, children: [...previous, if (current != null) current]),
      child: ready
          ? KeyedSubtree(key: const ValueKey('page'), child: builder(context))
          : const HealthProSplash(key: ValueKey('splash')),
    );
  }
}
