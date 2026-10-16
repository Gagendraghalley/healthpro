import 'package:flutter/material.dart';

import '../../core/strings/app_strings.dart';
import '../../core/theme/app_tokens.dart';
import 'app_sheet.dart';

/// Bottom sheet listing [options], with a tick by [selected]. Returns the
/// option tapped, or null if dismissed (dzongkhag and sort pickers).
/// With [searchHint], a box at the top narrows the list as you type: to
/// options whose label, or one of [searchTermsOf] (other spellings, towns),
/// contains what's typed; a match on one of those is shown under the label.
/// An option [unavailableOf] gives a note for (e.g. 'Coming soon') is greyed
/// out with that note beside it, and can't be tapped.
Future<T?> showChoiceSheet<T>(
  BuildContext context, {
  required String title,
  required List<T> options,
  required T? selected,
  required String Function(T option) labelOf,
  String? searchHint,
  List<String> Function(T option)? searchTermsOf,
  String? Function(T option)? unavailableOf,
}) {
  return showAppSheet<T>(
    context: context,
    showDragHandle: true,
    // Tall enough to show most of the 20 dzongkhags at once.
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => _ChoiceSheet<T>(
      title: title,
      options: options,
      selected: selected,
      labelOf: labelOf,
      searchHint: searchHint,
      searchTermsOf: searchTermsOf,
      unavailableOf: unavailableOf,
    ),
  );
}

class _ChoiceSheet<T> extends StatefulWidget {
  final String title;
  final List<T> options;
  final T? selected;
  final String Function(T option) labelOf;
  final String? searchHint;
  final List<String> Function(T option)? searchTermsOf;
  final String? Function(T option)? unavailableOf;

  const _ChoiceSheet({
    required this.title,
    required this.options,
    required this.selected,
    required this.labelOf,
    required this.searchHint,
    required this.searchTermsOf,
    required this.unavailableOf,
  });

  @override
  State<_ChoiceSheet<T>> createState() => _ChoiceSheetState<T>();
}

class _ChoiceSheetState<T> extends State<_ChoiceSheet<T>> {
  String _query = '';

  /// Lower case, without spaces or dashes: 'wangdue' finds 'Wangdue Phodrang',
  /// 'trashi yangtse' finds 'Trashiyangtse'.
  static String _plain(String text) => text.toLowerCase().replaceAll(RegExp(r'[\s\-]'), '');

  /// The options left, each with what else it matched by (null: its label, or nothing typed).
  List<(T, String?)> get _shown {
    final query = _plain(_query);
    if (query.isEmpty) return [for (final o in widget.options) (o, null)];
    return [
      for (final option in widget.options)
        if (_plain(widget.labelOf(option)).contains(query))
          (option, null)
        else if ((widget.searchTermsOf?.call(option) ?? const <String>[])
                .where((term) => _plain(term).contains(query))
                .firstOrNull
            case final term?)
          (option, term),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final searchHint = widget.searchHint;
    final shown = _shown;
    // Keeps the list above the keyboard while typing.
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: keyboard),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
                child: Text(
                  widget.title,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              if (searchHint != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: TextField(
                    textInputAction: TextInputAction.search,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(
                      hintText: searchHint,
                      isDense: true,
                      prefixIcon: const Icon(Icons.search_rounded),
                    ),
                    onChanged: (text) => setState(() => _query = text),
                    // Enter picks the only one left, if it can be picked.
                    onSubmitted: (_) {
                      if (shown.length == 1 && widget.unavailableOf?.call(shown.single.$1) == null) {
                        Navigator.pop(context, shown.single.$1);
                      }
                    },
                  ),
                ),
              Flexible(
                child: shown.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(AppStrings.nothingMatches(_query.trim()),
                            textAlign: TextAlign.center, style: TextStyle(color: context.palette.muted)),
                      )
                    : ListView(
                        shrinkWrap: true,
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                        children: [
                          for (final (option, matchedBy) in shown)
                            if (widget.unavailableOf?.call(option) case final note?)
                              ListTile(
                                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                enabled: false,
                                title: Text(widget.labelOf(option)),
                                subtitle: matchedBy == null ? null : Text(matchedBy),
                                trailing: _UnavailableBadge(note),
                              )
                            else
                              ListTile(
                                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                selectedTileColor: context.palette.brandTint,
                                title: Text(widget.labelOf(option)),
                                subtitle: matchedBy == null ? null : Text(matchedBy),
                                selected: option == widget.selected,
                                trailing: option == widget.selected ? const Icon(Icons.check_rounded) : null,
                                onTap: () => Navigator.pop(context, option),
                              ),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 'Coming soon' beside an option that can't be picked yet: dark ink on gold
/// in both modes, like the 'Soon' badge on Customer Home.
class _UnavailableBadge extends StatelessWidget {
  final String note;

  const _UnavailableBadge(this.note);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: context.palette.gold, borderRadius: BorderRadius.circular(Radii.sm)),
      child: Text(
        note,
        style: TextStyle(color: AppPalette.light.ink, fontWeight: FontWeight.w700, fontSize: 12),
      ),
    );
  }
}

/// Rounded button showing the current choice, e.g. the dzongkhag (C1, C2).
/// [onBrand] for a BrandPanel: white on a darker see-through fill, which
/// keeps white text above 4.5:1 on every part of the panel.
class PillButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final bool onBrand;

  const PillButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.onBrand = false,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final ink = onBrand ? Colors.white : p.ink;
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        shape: const StadiumBorder(),
        minimumSize: const Size(0, 46),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        backgroundColor: onBrand ? Colors.black.withValues(alpha: 0.2) : p.surface,
        side: BorderSide(color: onBrand ? Colors.white.withValues(alpha: 0.3) : p.outline, width: 1.2),
        foregroundColor: ink,
        disabledForegroundColor: ink.withValues(alpha: 0.6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 19, color: onBrand ? Colors.white : p.brand),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(width: 4),
          Icon(
            Icons.keyboard_arrow_down_rounded,
            size: 20,
            color: onBrand ? Colors.white.withValues(alpha: 0.85) : p.muted,
          ),
        ],
      ),
    );
  }
}
