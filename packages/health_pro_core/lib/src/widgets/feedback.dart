import 'package:flutter/material.dart';

import '../sound/tap_sounds.dart';
import '../sound/ui_sounds.dart';
import '../theme/brand.dart';
import '../utils/friendly_error.dart';
import 'app_dialog.dart';
import 'motion.dart';
import 'shortcuts.dart';

/// Runs [action], then shows [success] (if given) or what went wrong.
/// Returns whether it worked.
Future<bool> runAction(BuildContext context, Future<void> Function() action, {String? success}) async {
  final messenger = ScaffoldMessenger.of(context);
  final danger = context.brand.danger;
  final done = feedbackDone(context);
  try {
    await action();
    if (success != null) messenger.showSnackBar(feedbackBar(success, color: done));
    return true;
  } catch (e) {
    messenger.showSnackBar(feedbackBar(friendlyError(e), problem: true, color: danger));
    return false;
  }
}

/// A bar's colour when it worked: the Welcome page footer's deepest green in
/// the light, navy in the dark.
Color feedbackDone(BuildContext context) => context.brand.pick(LightColors.logoNavyDeep, BrandColors.navy);

/// Tells the person how something went, at the foot of the page: a tick (or
/// a warning, for a [problem]) that pops in beside [message], with its chime
/// (UiSound.success or .error) as it arrives, on [color] ([feedbackDone] or
/// the theme's danger, from a context). The theme slides it in.
SnackBar feedbackBar(String message, {bool problem = false, Color? color}) => SnackBar(
      backgroundColor: color ?? (problem ? BrandColors.red : BrandColors.navy),
      content: PlaySound(
        problem ? UiSound.error : UiSound.success,
        child: Row(
          children: [
            PopIn(
              delay: const Duration(milliseconds: 120),
              child: Icon(problem ? Icons.error_outline_rounded : Icons.check_circle_rounded,
                  color: problem ? Colors.white : const Color(0xFF4CC983), size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(child: Text(message)),
          ],
        ),
      ),
    );

/// A dialog that arrives: it fades in as it drops from a little above and
/// lands with a touch of give; it leaves quicker than it came. Use it as
/// showDialog.
Future<T?> showAppDialog<T>({required BuildContext context, required WidgetBuilder builder, bool barrierDismissible = true}) {
  final navigator = Navigator.of(context, rootNavigator: true);
  // The page's themes (a service's type, say) carried into the dialog, as
  // showDialog does.
  final themes = InheritedTheme.capture(from: context, to: navigator.context);
  return navigator.push<T>(_DropDialogRoute<T>(
    still: reduceMotion(context),
    barrierDismissible: barrierDismissible,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    pageBuilder: (context, _, __) => themes.wrap(SafeArea(child: Builder(builder: builder))),
  ));
}

class _DropDialogRoute<T> extends RawDialogRoute<T> {
  final bool still;

  _DropDialogRoute({required this.still, required super.pageBuilder, super.barrierDismissible, super.barrierLabel})
      : super(barrierColor: Colors.black54, transitionDuration: still ? Duration.zero : Motion.drop, transitionBuilder: _drop);

  @override
  Duration get reverseTransitionDuration => still ? Duration.zero : Motion.modalOut;

  static Widget _drop(BuildContext context, Animation<double> animation, Animation<double> _, Widget child) {
    final fade = CurvedAnimation(parent: animation, curve: const Interval(0, 0.6, curve: Curves.easeOut), reverseCurve: Motion.easeIn);
    // Past its place and back a touch as it lands (Motion.pop).
    final land = CurvedAnimation(parent: animation, curve: Motion.pop, reverseCurve: Motion.easeIn);
    return FadeTransition(
      opacity: fade,
      child: AnimatedBuilder(
        animation: land,
        child: child,
        builder: (context, child) => Transform.translate(
          offset: Offset(0, -18 * (1 - land.value)),
          child: Transform.scale(scale: 0.97 + 0.03 * land.value, child: child),
        ),
      ),
    );
  }
}

/// Shows [feedbackBar] on [context]'s page.
void showFeedback(BuildContext context, String message, {bool problem = false}) =>
    ScaffoldMessenger.of(context).showSnackBar(feedbackBar(message, problem: problem, color: problem ? context.brand.danger : feedbackDone(context)));

/// Asks before doing something; true when they confirm. A [destructive] one
/// shows its [icon] (a warning unless given) on red.
Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  String? message,
  String confirmLabel = 'Yes',
  String cancelLabel = 'Cancel',
  bool destructive = false,
  IconData? icon,
}) async {
  final result = await showAppDialog<bool>(
    context: context,
    builder: (context) => AppDialog(
      icon: icon ?? (destructive ? Icons.warning_amber_rounded : Icons.help_outline_rounded),
      danger: destructive,
      width: 440,
      title: Text(title),
      content: message == null ? null : Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: ShortcutLabel(cancelLabel, WindowKeys.close)),
        SubmitButton(
          confirmLabel,
          style: destructive ? FilledButton.styleFrom(backgroundColor: context.brand.danger) : null,
          onPressed: () => Navigator.pop(context, true),
        ),
      ],
    ),
  );
  return result ?? false;
}

/// Asks for a line of text (e.g. why a venue is sent back); null if cancelled.
Future<String?> askText(BuildContext context,
    {required String title, String? hint, String confirmLabel = 'Send', bool required = false, IconData? icon}) {
  final controller = TextEditingController();
  return showAppDialog<String>(
    context: context,
    builder: (context) => AppDialog(
      icon: icon ?? Icons.edit_note_rounded,
      width: 440,
      title: Text(title),
      content: TextField(
        controller: controller,
        autofocus: true,
        maxLines: 3,
        minLines: 1,
        decoration: InputDecoration(hintText: hint),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const ShortcutLabel('Cancel', WindowKeys.close)),
        SubmitButton(
          confirmLabel,
          onPressed: () {
            final text = controller.text.trim();
            if (required && text.isEmpty) return;
            Navigator.pop(context, text);
          },
        ),
      ],
    ),
  );
}
