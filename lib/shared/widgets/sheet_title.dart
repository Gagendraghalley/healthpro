import 'package:flutter/material.dart';

import '../../core/strings/app_strings.dart';
import 'app_sheet.dart';

/// A bottom sheet's title with a close button beside it: the way back when
/// the sheet fills the screen. In a wide browser window the sheet is a
/// dialog with its own ✕, so the title keeps only the room for it.
class SheetTitle extends StatelessWidget {
  final String title;

  const SheetTitle(this.title, {super.key});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(title, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          ),
        ),
        if (isInSheetDialog(context))
          const SizedBox(width: 48)
        else
          IconButton(
            tooltip: AppStrings.close,
            icon: const Icon(Icons.close_rounded),
            onPressed: () => Navigator.of(context).pop(),
          ),
      ],
    );
  }
}
