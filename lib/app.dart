import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/router/app_router.dart';
import 'core/strings/app_strings.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_mode.dart';
import 'web/web_theme.dart';

class BhutanServicesApp extends ConsumerWidget {
  const BhutanServicesApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(appRouterProvider);
    return MaterialApp.router(
      title: AppStrings.appName,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ref.watch(themeModeProvider), // Settings → Dark mode
      routerConfig: router,
      // Wide browser windows get the web's refinements (lib/web/); phones never do.
      builder: kIsWeb ? (context, child) => WebTheme.scope(context, child!) : null,
      debugShowCheckedModeBanner: false,
    );
  }
}
