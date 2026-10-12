import 'package:flutter/material.dart';

import '../../core/strings/app_strings.dart';
import '../../core/theme/app_tokens.dart';

/// Bold section title with an optional button on the right. [required]
/// adds a red * (a form section that must be filled in).
class SectionHeader extends StatelessWidget {
  final String title;
  final Widget? action;
  final bool required;

  const SectionHeader(this.title, {super.key, this.action, this.required = false});

  @override
  Widget build(BuildContext context) {
    final action = this.action;
    final style = Theme.of(context).textTheme.titleMedium?.copyWith(
          fontSize: 18,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.3,
        );
    return Row(
      children: [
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
