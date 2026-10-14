import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/theme/app_tokens.dart';
import 'web_strings.dart';

/// One thing the search can open: a page, or an action.
class WebCommand {
  final IconData icon;
  final String label;
  final String? hint; // a quieter word on the right, e.g. the section
  final VoidCallback run;

  const WebCommand({required this.icon, required this.label, required this.run, this.hint});
}

/// ⌘K on a Mac, Ctrl K elsewhere.
String get webSearchShortcutLabel => defaultTargetPlatform == TargetPlatform.macOS ? '⌘K' : 'Ctrl K';

/// The search across the app: type to narrow [commands], arrows to move,
/// Enter to open, Esc to close.
Future<void> showWebCommandPalette(BuildContext context, List<WebCommand> commands) {
  return showDialog<void>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.32),
    builder: (_) => _CommandPalette(commands: commands),
  );
}

class _CommandPalette extends StatefulWidget {
  final List<WebCommand> commands;

  const _CommandPalette({required this.commands});

  @override
  State<_CommandPalette> createState() => _CommandPaletteState();
}

class _CommandPaletteState extends State<_CommandPalette> {
  final _query = TextEditingController();
  int _selected = 0;

  List<WebCommand> get _matches {
    final words = _query.text.trim().toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    return [
      for (final command in widget.commands)
        if (words.every((w) => '${command.label} ${command.hint ?? ''}'.toLowerCase().contains(w))) command,
    ];
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _open(WebCommand command) {
    Navigator.pop(context);
    command.run();
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return KeyEventResult.ignored;
    final count = _matches.length;
    if (event.logicalKey == LogicalKeyboardKey.arrowDown && count > 0) {
      setState(() => _selected = (_selected + 1) % count);
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowUp && count > 0) {
      setState(() => _selected = (_selected - 1 + count) % count);
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.enter && count > 0) {
      _open(_matches[_selected.clamp(0, count - 1)]);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final text = Theme.of(context).textTheme;
    final matches = _matches;
    final selected = matches.isEmpty ? -1 : _selected.clamp(0, matches.length - 1);

    return Dialog(
      alignment: Alignment.topCenter,
      insetPadding: const EdgeInsets.only(top: 96, left: 24, right: 24, bottom: 24),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.xxl), side: BorderSide(color: p.line)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620, minWidth: 620, maxHeight: 520),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Focus(
              onKeyEvent: _onKey,
              child: TextField(
                controller: _query,
                autofocus: true,
                onChanged: (_) => setState(() => _selected = 0),
                style: text.titleMedium?.copyWith(fontWeight: FontWeight.w500),
                decoration: InputDecoration(
                  hintText: WebStrings.searchHint,
                  prefixIcon: Padding(
                    padding: const EdgeInsets.only(left: 18, right: 10),
                    child: Icon(Icons.search_rounded, color: p.muted),
                  ),
                  prefixIconConstraints: const BoxConstraints(minWidth: 0),
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 20),
                ),
              ),
            ),
            Divider(height: 1, color: p.line),
            Flexible(
              child: matches.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(Space.xl),
                      child: Text(WebStrings.noMatches, textAlign: TextAlign.center, style: TextStyle(color: p.muted)),
                    )
                  : ListView.builder(
                      shrinkWrap: true,
                      padding: const EdgeInsets.all(Space.xs),
                      itemCount: matches.length,
                      itemBuilder: (context, i) => _Row(
                        command: matches[i],
                        selected: i == selected,
                        onHover: () => setState(() => _selected = i),
                        onTap: () => _open(matches[i]),
                      ),
                    ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: 10),
              decoration: BoxDecoration(color: p.canvas, border: Border(top: BorderSide(color: p.line))),
              child: Row(
                children: [
                  const _Key('↑↓'),
                  const SizedBox(width: 6),
                  Text(WebStrings.toMove, style: TextStyle(color: p.muted, fontSize: 12.5)),
                  const SizedBox(width: Space.md),
                  const _Key('↵'),
                  const SizedBox(width: 6),
                  Text(WebStrings.toOpen, style: TextStyle(color: p.muted, fontSize: 12.5)),
                  const Spacer(),
                  const _Key('esc'),
                  const SizedBox(width: 6),
                  Text(WebStrings.toClose, style: TextStyle(color: p.muted, fontSize: 12.5)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  final WebCommand command;
  final bool selected;
  final VoidCallback onHover;
  final VoidCallback onTap;

  const _Row({required this.command, required this.selected, required this.onHover, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final hint = command.hint;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onHover: (_) {
        if (!selected) onHover();
      },
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 90),
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: Space.sm),
          decoration: BoxDecoration(
            color: selected ? p.brandTint : Colors.transparent,
            borderRadius: BorderRadius.circular(Radii.lg),
          ),
          child: Row(
            children: [
              Icon(command.icon, size: 19, color: selected ? p.brand : p.muted),
              const SizedBox(width: Space.sm),
              Expanded(
                child: Text(
                  command.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: selected ? p.onBrandTint : p.ink,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    fontSize: 14.5,
                  ),
                ),
              ),
              if (hint != null) Text(hint, style: TextStyle(color: p.muted, fontSize: 12.5)),
              if (selected) ...[
                const SizedBox(width: Space.xs),
                Icon(Icons.keyboard_return_rounded, size: 16, color: p.brand),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// A key on the keyboard, as in the hints.
class _Key extends StatelessWidget {
  final String label;

  const _Key(this.label);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: p.outline),
      ),
      child: Text(label, style: TextStyle(color: p.inkSoft, fontSize: 11.5, fontWeight: FontWeight.w600)),
    );
  }
}
