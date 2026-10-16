import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_images.dart';
import '../../../core/router/route_names.dart';
import '../../../core/router/start_route.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/error_messages.dart';
import '../../../shared/widgets/error_view.dart';
import '../../../web/web_splash.dart';
import '../providers/auth_providers.dart';

/// A1 Splash
/// Purpose: Decide where to send the user when the app opens.
/// Backend: Checks for a session; reads the user's role from profiles.
/// Done when: Each user type lands on the correct screen, and a visitor who
/// logged in to book a ground is back on it.
class SplashScreen extends ConsumerWidget {
  const SplashScreen({super.key});

  /// Same size and white background as the native launch screens
  /// (ios/ LaunchImage, android/ launch_logo), so nothing jumps when Flutter starts.
  static const logoSize = 240.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(startRouteProvider, (_, next) {
      if (next is! AsyncData<String>) return;
      final start = next.value;
      final router = GoRouter.of(context);
      // A new account sets its password (A5) first, then comes back here.
      final back = start == Routes.setPassword ? null : ref.read(afterLoginRouteProvider);
      if (back != null) ref.read(afterLoginRouteProvider.notifier).state = null;
      router.go(start);
      // Over the home screen, so back leads there; not over unfinished
      // worker set-up, which comes first.
      if (back != null && homeRoutes.contains(start)) {
        WidgetsBinding.instance.addPostFrameCallback((_) => router.push(back));
      }
    });
    final start = ref.watch(startRouteProvider);
    final failed = start.hasError && !start.isLoading;

    return Scaffold(
      // The logo on white, in dark mode too: as the launch screens (and the
      // website's loader) show it, and its dark brown name needs.
      backgroundColor: failed ? context.palette.surface : Colors.white,
      body: failed
          ? SafeArea(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  ErrorView(
                    message: ErrorMessages.from(start.error!),
                    onRetry: () => ref.invalidate(startRouteProvider),
                  ),
                  // A way out if the problem is with this account.
                  TextButton(
                    onPressed: () async {
                      await ref.read(authActionsProvider).signOut();
                      ref.invalidate(startRouteProvider);
                    },
                    child: const Text(AppStrings.logout),
                  ),
                ],
              ),
            )
          // On the website, the page's animated loader, carried on (lib/web/).
          : kIsWeb
              ? const WebSplash()
              : Center(
                  child: Image.asset(
                    AppImages.logoStacked,
                    width: logoSize,
                    semanticLabel: AppStrings.appName,
                  ),
                ),
    );
  }
}
