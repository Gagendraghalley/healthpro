import 'package:flutter/material.dart';

import '../../core/theme/app_tokens.dart';

/// A form's main button pinned to the foot of the screen (a Scaffold's
/// bottomNavigationBar), on the card colour with a hairline above it, so
/// Save is always in reach however long the form is.
class FormFooter extends StatelessWidget {
  final Widget child;

  const FormFooter({super.key, required this.child});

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
