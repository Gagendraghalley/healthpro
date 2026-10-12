import 'package:flutter/material.dart';

import '../../core/strings/app_strings.dart';
import '../../core/theme/app_tokens.dart';

/// A field's label with a red * after it: it must be filled in. Screen
/// readers say 'required' instead of the star.
class RequiredLabel extends StatelessWidget {
  final String text;

  const RequiredLabel(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Text.rich(
        TextSpan(
          text: text,
          children: [TextSpan(text: ' *', style: TextStyle(color: context.palette.danger))],
        ),
        semanticsLabel: AppStrings.requiredField(text),
      );
}

/// At the top of a form: what the * means.
class RequiredNote extends StatelessWidget {
  const RequiredNote({super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Text.rich(
          TextSpan(children: [
            TextSpan(text: '* ', style: TextStyle(color: context.palette.danger, fontWeight: FontWeight.w700)),
            TextSpan(text: AppStrings.requiredNote, style: TextStyle(color: context.palette.muted)),
          ]),
        ),
      );
}

/// What's wrong with a part of a form that isn't a text field (a list of
/// choices, a squad, a checkbox), in red under it.
class InlineError extends StatelessWidget {
  final String message;

  const InlineError(this.message, {super.key});

  @override
  Widget build(BuildContext context) => Semantics(
        liveRegion: true,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
          child: Text(
            message,
            style: TextStyle(color: context.palette.danger, fontSize: 12.5, fontWeight: FontWeight.w600),
          ),
        ),
      );
}

/// After a form's validate() failed: scrolls to the first field showing an
/// error, so it's seen even when it's far up the page.
void revealFirstError(GlobalKey<FormState> form) {
  final context = form.currentContext;
  if (context == null) return;
  Element? first;
  void visit(Element element) {
    if (first != null) return;
    if (element is StatefulElement && element.state is FormFieldState && (element.state as FormFieldState).hasError) {
      first = element;
      return;
    }
    element.visitChildren(visit);
  }

  context.visitChildElements(visit);
  final field = first;
  if (field != null) {
    Scrollable.ensureVisible(field, duration: const Duration(milliseconds: 300), alignment: 0.2);
  }
}
