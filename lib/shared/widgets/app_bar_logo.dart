import 'package:flutter/material.dart';

import '../../core/constants/app_images.dart';
import '../../core/strings/app_strings.dart';
import '../../core/theme/app_tokens.dart';

/// The Kuzu Help mark and name, sized for an app bar title. In dark mode the
/// name is set in the brand's dark-background colours (ivory 'Kuzu', saffron
/// 'Help', as in assets/images/logo/…-dark): the lettering image's dark
/// brown 'Kuzu' would disappear.
class AppBarLogo extends StatelessWidget {
  const AppBarLogo({super.key});

  static const _ivory = Color(0xFFFAF5EB);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      label: AppStrings.appName,
      header: true,
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Image.asset(AppImages.mark, height: 36),
          const SizedBox(width: 8),
          if (p.isDark)
            Text.rich(
              TextSpan(children: [
                const TextSpan(text: 'Kuzu ', style: TextStyle(color: _ivory)),
                TextSpan(text: 'Help', style: TextStyle(color: p.gold)),
              ]),
              style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800, letterSpacing: -0.6, height: 1),
            )
          else
            Image.asset(AppImages.wordmark, height: 20),
        ],
      ),
    );
  }
}
