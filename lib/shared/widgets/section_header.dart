import 'package:flutter/material.dart';

import '../../core/strings/app_strings.dart';
import '../../core/theme/app_tokens.dart';
import '../../web/web_layout.dart';

/// A section's title in bold, after a short orange marker like a
/// scoreboard's, with an optional button on the right. [required] adds a
/// red * (a form section that must be filled in).
class SectionHeader extends StatelessWidget {
  final String title;
  final Widget? action;
  final bool required;

  const SectionHeader(this.title, {super.key, this.action, this.required = false});

  @override
  Widget build(BuildContext context) {
    final action = this.action;
    // A wide browser window: a plain title, as web pages set them.
    final wide = WebLayout.isWide(context);
    final style = Theme.of(context).textTheme.titleMedium?.copyWith(
          fontSize: wide ? 17 : 18,
          fontWeight: wide ? FontWeight.w700 : FontWeight.w800,
          letterSpacing: -0.3,
        );
    return Row(
      children: [
        if (!wide)
          Container(
            width: 4,
            height: 18,
            margin: const EdgeInsets.only(right: 10),
            decoration: BoxDecoration(color: context.palette.brand, borderRadius: BorderRadius.circular(1)),
          ),
        Expanded(
          child: Semantics(
            header: true,
            child: required
                ? Text.rich(
                    TextSpan(
                      text: title,
                      children: [TextSpan(text: ' *', style: TextStyle(color: context.palette.danger))],
                    ),
                    style: style,
                    semanticsLabel: AppStrings.requiredField(title),
                  )
                : Text(title, style: style),
          ),
        ),
        if (action != null) action,
      ],
    );
  }
}
