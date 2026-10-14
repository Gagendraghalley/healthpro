import 'package:flutter/material.dart';

import '../../core/strings/app_strings.dart';
import '../../core/theme/app_tokens.dart';
import '../../web/web_layout.dart';

/// A sheet over the screen: a bottom sheet, as showModalBottomSheet with
/// the same settings; in a wide browser window, the same content in a
/// dialog in the middle of the window, with a close button, as web pages do.
/// Returns what the sheet pops with.
Future<T?> showAppSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool? showDragHandle,
  bool isScrollControlled = false,
  bool useSafeArea = false,
}) {
  if (WebLayout.isWide(context)) {
    return showDialog<T>(context: context, builder: (context) => _SheetDialog(child: builder(context)));
  }
  return showModalBottomSheet<T>(
    context: context,
    builder: builder,
    showDragHandle: showDragHandle,
    isScrollControlled: isScrollControlled,
    useSafeArea: useSafeArea,
  );
}

/// Whether [context] is in a sheet shown as a dialog, which has its own ✕
/// (so SheetTitle doesn't add a second one).
bool isInSheetDialog(BuildContext context) => context.getInheritedWidgetOfExactType<_SheetDialogScope>() != null;

class _SheetDialogScope extends InheritedWidget {
  const _SheetDialogScope({required super.child});

  @override
  bool updateShouldNotify(_SheetDialogScope oldWidget) => false;
}

/// A sheet's content in a dialog: no wider than a form, no taller than most
/// of the window (it scrolls inside), with ✕ at the top right.
class _SheetDialog extends StatelessWidget {
  final Widget child;

  const _SheetDialog({required this.child});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final height = MediaQuery.sizeOf(context).height;
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: Space.xl, vertical: Space.xxl),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 560, maxHeight: height * 0.86),
        child: Stack(
          children: [
            // Room at the top, where the sheet's handle would be.
            Padding(padding: const EdgeInsets.only(top: Space.xl), child: _SheetDialogScope(child: child)),
            Positioned(
              top: 8,
              right: 8,
              child: IconButton(
                tooltip: AppStrings.close,
                icon: Icon(Icons.close_rounded, size: 20, color: p.muted),
                onPressed: () => Navigator.maybePop(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
