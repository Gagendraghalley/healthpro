import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/route_names.dart';
import '../../../core/strings/app_strings.dart';
import '../../../web/web_shell.dart';

/// App bar button that opens Settings (D1), where users log out.
class SettingsButton extends StatelessWidget {
  const SettingsButton({super.key});

  @override
  Widget build(BuildContext context) {
    // A wide browser window: Settings is in the sidebar.
    if (WebShellScope.hasShortcutsOf(context)) return const SizedBox.shrink();
    return IconButton(
      icon: const Icon(Icons.settings_outlined),
      tooltip: AppStrings.settings,
      onPressed: () => context.push(Routes.settings),
    );
  }
}
