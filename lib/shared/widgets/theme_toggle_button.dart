import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/strings/app_strings.dart';
import '../../core/theme/theme_mode.dart';

/// Light or dark in one tap: the sun in dark mode, the moon in light, saved
/// for next time as Settings' Dark mode is (themeModeProvider). On the
/// website's bar once logged in, and where there's no Settings to hand:
/// Welcome, and the website's pages for visitors. [color] and [background]
/// suit the bar it's on.
class ThemeToggleButton extends ConsumerWidget {
  final Color? color;
  final Color? background;

  const ThemeToggleButton({super.key, this.color, this.background});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dark = ref.watch(themeModeProvider) == ThemeMode.dark;
    return IconButton(
      tooltip: AppStrings.switchTheme(toDark: !dark),
      style: IconButton.styleFrom(foregroundColor: color, backgroundColor: background, shape: const CircleBorder()),
      icon: Icon(dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined, size: 21),
      onPressed: () => ref.read(themeModeProvider.notifier).setDark(!dark),
    );
  }
}
