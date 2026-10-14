import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/constants/app_images.dart';
import '../../core/strings/app_strings.dart';
import '../../core/theme/app_tokens.dart';
import '../../web/web_layout.dart';
import '../../web/web_shell.dart';

/// The Kuzu Help mark and name, sized for an app bar title. The bars are deep
/// maroon in both modes, so the name is always set in the brand's
/// dark-background colours (ivory 'Kuzu', saffron 'Help', as in
/// assets/images/logo/…-dark): the lettering image's dark brown 'Kuzu' would
/// disappear on them.
class AppBarLogo extends StatelessWidget {
  const AppBarLogo({super.key});

  static const _ivory = Color(0xFFFAF5EB);

  @override
  Widget build(BuildContext context) {
    // A wide browser window: the sidebar has the logo, and the page's light
    // header names the page instead.
    if (kIsWeb && WebLayout.isWide(context)) {
      return Text(WebShellScope.maybeOf(context)?.title ?? AppStrings.home);
    }
    return Semantics(
      label: AppStrings.appName,
      header: true,
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Image.asset(AppImages.mark, height: 36),
          const SizedBox(width: 8),
          // Shrinks rather than overflows beside the bar's buttons.
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text.rich(
                TextSpan(children: [
                  const TextSpan(text: 'Kuzu ', style: TextStyle(color: _ivory)),
                  TextSpan(text: 'Help', style: TextStyle(color: context.palette.gold)),
                ]),
                maxLines: 1,
                style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800, letterSpacing: -0.6, height: 1),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
