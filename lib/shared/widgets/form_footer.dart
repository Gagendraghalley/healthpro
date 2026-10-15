import 'package:flutter/material.dart';

import '../../core/theme/app_tokens.dart';

/// A form's main button pinned to the foot of the screen (a Scaffold's
/// bottomNavigationBar), on the card colour with a hairline above it, so
/// Save is always in reach however long the form is.
class FormFooter extends StatelessWidget {
  final Widget child;

  const FormFooter({super.key, required this.child});

  /// Its [button] across the foot on a phone; in a wide window at the right,
  /// as a desktop's forms have it, with [leading] (what went wrong, say) on
  /// the left, or above the button on a phone.
  static Widget button(Widget button, {Widget? leading}) => FormFooter(
        child: LayoutBuilder(
          builder: (context, constraints) => constraints.maxWidth >= 600
              ? Row(
                  children: [
                    Expanded(child: leading ?? const SizedBox.shrink()),
                    const SizedBox(width: Space.md),
                    SizedBox(width: 220, child: button),
                  ],
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (leading != null) ...[leading, const SizedBox(height: Space.sm)],
                    button,
                  ],
                ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: p.surface,
        border: Border(top: BorderSide(color: p.line)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Space.lg, Space.sm, Space.lg, Space.sm),
          child: child,
        ),
      ),
    );
  }
}
