import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../router/app_router.dart';
import '../sound/tap_sounds.dart';
import '../router/core_routes.dart';
import '../theme/app_theme.dart';
import '../theme/brand.dart';
import '../theme/theme_colors.dart';
import '../theme/phone_size.dart';
import '../theme/theme_mode.dart';
import '../widgets/motion.dart';

/// The app, the same on the web, Android and iOS. main.dart wraps it in a
/// ProviderScope that registers the modules.
class HealthProApp extends ConsumerStatefulWidget {
  const HealthProApp({super.key});

  @override
  ConsumerState<HealthProApp> createState() => _HealthProAppState();
}

class _HealthProAppState extends ConsumerState<HealthProApp> {
  GoRouter? _router;

  /// Whether the page showing is outside the app (CoreRoutes.alwaysLight):
  /// light, whatever they chose.
  bool _outside = false;

  bool _outsideNow() => CoreRoutes.alwaysLight.contains(_router?.routerDelegate.currentConfiguration.fullPath);

  /// Every page change. The first page is set while the app builds, so a
  /// change then waits for the frame to end.
  void _pageChanged() {
    if (_outsideNow() == _outside) return;
    void apply() {
      if (mounted && _outsideNow() != _outside) setState(() => _outside = _outsideNow());
    }

    if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) => apply());
    } else {
      apply();
    }
  }

  @override
  void dispose() {
    _router?.routerDelegate.removeListener(_pageChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lessMotion = ref.watch(reduceMotionProvider);
    // The colours they picked (Account -> Appearance), in both themes.
    final colors = ref.watch(themeColorsProvider);
    // Light or dark: the signed-in person's own (light when signed out).
    final chosen = ref.watch(themeModeProvider);
    final router = ref.watch(appRouterProvider);
    if (!identical(router, _router)) {
      _router?.routerDelegate.removeListener(_pageChanged);
      _router = router..routerDelegate.addListener(_pageChanged);
      _outside = _outsideNow();
    }
    return Builder(
      builder: (context) {
        final mode = _outside ? ThemeMode.light : chosen;
        final dark =
            mode == ThemeMode.dark || (mode == ThemeMode.system && MediaQuery.platformBrightnessOf(context) == Brightness.dark);
        return MaterialApp.router(
          title: 'Health Pro',
          // The browser's bar (the web page's theme-color, set from this once the
          // app runs) and Android's app switcher: the pages' cream in the light
          // theme, not the theme's navy or blue over it; in the dark, as before.
          color: dark ? null : LightColors.cream,
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightWith(colors),
          darkTheme: AppTheme.darkWith(colors),
          themeMode: mode,
          // Light and dark cross-fade: every colour (and the side menu's and
          // cards' own, through Brand.darkness) glides to its other self.
          themeAnimationDuration: lessMotion ? Duration.zero : Motion.theme,
          themeAnimationCurve: Motion.easeInOut,
          // Their own Reduce motion decides, off until they turn it on; the
          // phone's accessibility setting doesn't switch it on. On, everything
          // that asks reduceMotion(context) stands still. On a phone, everything
          // is a little smaller (PhoneSized). Whatever is pressed taps (TapSounds).
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: lessMotion),
            child: TapSounds(child: PhoneSized(child: child!)),
          ),
          routerConfig: router,
        );
      },
    );
  }
}

/// Shown instead of the app when it can't start (e.g. missing settings).
class StartupProblemApp extends StatelessWidget {
  final String message;

  const StartupProblemApp(this.message, {super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(message, textAlign: TextAlign.center, style: const TextStyle(fontSize: 17)),
          ),
        ),
      ),
    );
  }
}
