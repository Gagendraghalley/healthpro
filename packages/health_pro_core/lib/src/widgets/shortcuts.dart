import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../search/global_search.dart';
import '../theme/brand.dart';
import 'app_dialog.dart';
import 'feedback.dart';
import 'pos_list.dart';
import 'side_panel.dart';

/// Whether the keyboard is Apple's: ⌘ and ⌥ for Ctrl and Alt.
bool get _apple => defaultTargetPlatform == TargetPlatform.macOS || defaultTargetPlatform == TargetPlatform.iOS;

/// A key, or keys together, that [PageShortcuts] listens for.
class ShortcutKeys {
  /// As its key cap shows it: 'F2', 'Ctrl Enter' ('⌘ Enter' on a Mac).
  final String label;

  /// Works in a text field too. A plain character never does: there it's typed.
  final bool whileTyping;

  /// Held down, it goes on (one more, one more...).
  final bool repeats;
  final bool Function(KeyEvent event) _matches;

  const ShortcutKeys._(this.label, this._matches, {this.whileTyping = true, this.repeats = false});

  /// A plain character ('/', 'N', '+'), wherever the keyboard has it.
  factory ShortcutKeys.character(String character, {bool repeats = false}) {
    final c = character.toLowerCase();
    return ShortcutKeys._(
      character,
      (e) => !_modified && (e.character ?? (HardwareKeyboard.instance.isShiftPressed ? '' : e.logicalKey.keyLabel)).toLowerCase() == c,
      whileTyping: false,
      repeats: repeats,
    );
  }

  /// A key of its own: F2, Esc.
  factory ShortcutKeys.key(LogicalKeyboardKey key, String label) =>
      ShortcutKeys._(label, (e) => !_modified && !HardwareKeyboard.instance.isShiftPressed && e.logicalKey == key);

  /// Esc: close.
  factory ShortcutKeys.escape({bool whileTyping = true}) => ShortcutKeys._(
        'Esc',
        (e) => !_modified && !HardwareKeyboard.instance.isShiftPressed && e.logicalKey == LogicalKeyboardKey.escape,
        whileTyping: whileTyping,
      );

  /// Ctrl (or ⌘) with Enter: save, complete.
  factory ShortcutKeys.submit() => ShortcutKeys._(
        _apple ? '⌘ Enter' : 'Ctrl Enter',
        (e) =>
            (HardwareKeyboard.instance.isControlPressed || HardwareKeyboard.instance.isMetaPressed) &&
            (e.logicalKey == LogicalKeyboardKey.enter || e.logicalKey == LogicalKeyboardKey.numpadEnter),
      );

  /// Ctrl (or ⌘) with a letter, in a text field too. Never one a browser keeps
  /// for itself (N, T, W).
  factory ShortcutKeys.ctrl(String letter) => ShortcutKeys._(
        '${_apple ? '⌘' : 'Ctrl'} $letter',
        (e) {
          final keys = HardwareKeyboard.instance;
          return (_apple ? keys.isMetaPressed : keys.isControlPressed) &&
              !keys.isAltPressed &&
              !keys.isShiftPressed &&
              e.logicalKey.keyLabel.toUpperCase() == letter;
        },
      );

  /// Del: remove. A Mac's is where Backspace is, and a laptop's has no other.
  factory ShortcutKeys.delete() => ShortcutKeys._(
        _apple ? 'Delete' : 'Del',
        (e) => !_modified && (e.logicalKey == LogicalKeyboardKey.delete || (_apple && e.logicalKey == LogicalKeyboardKey.backspace)),
        whileTyping: false,
      );

  /// Alt (or ⌥) with a digit from 1 to 9: by where the key is, as a Mac types
  /// another character with ⌥ held.
  factory ShortcutKeys.altDigit(int digit, {bool whileTyping = true}) => ShortcutKeys._(
        '${_apple ? '⌥' : 'Alt'} $digit',
        (e) {
          final keys = HardwareKeyboard.instance;
          return keys.isAltPressed && !keys.isControlPressed && !keys.isMetaPressed && e.physicalKey == _digits[digit - 1];
        },
        whileTyping: whileTyping,
      );

  /// Shift with a digit from 1 to 9, by where the key is: it types '!' or '@'.
  factory ShortcutKeys.shiftDigit(int digit) => ShortcutKeys._(
        'Shift $digit',
        (e) => !_modified && HardwareKeyboard.instance.isShiftPressed && e.physicalKey == _digits[digit - 1],
        whileTyping: false,
      );

  static const _digits = [
    PhysicalKeyboardKey.digit1, PhysicalKeyboardKey.digit2, PhysicalKeyboardKey.digit3,
    PhysicalKeyboardKey.digit4, PhysicalKeyboardKey.digit5, PhysicalKeyboardKey.digit6,
    PhysicalKeyboardKey.digit7, PhysicalKeyboardKey.digit8, PhysicalKeyboardKey.digit9,
  ];

  static bool get _modified {
    final keys = HardwareKeyboard.instance;
    return keys.isControlPressed || keys.isMetaPressed || keys.isAltPressed;
  }
}

/// A shortcut of a page: its keys, what it does in a few words, and the doing
/// of it: null while its button is off, when the key does nothing either.
class PageShortcut {
  final ShortcutKeys keys;
  final String label;
  final VoidCallback? onPressed;

  const PageShortcut(this.keys, this.label, this.onPressed);
}

/// More to read in a page's list of shortcuts: those of a window it opens.
typedef ShortcutGuide = ({String title, List<(String keys, String label)> keys});

/// The keyboard shortcuts of the page (or window) in [child]. They work only
/// while nothing is open over it, and a plain character only outside a text
/// field. On a page ([title] given) ? opens the list of them, and Esc leaves
/// the text field, so that the plain keys work again. Every [AppPage] has one;
/// a page with keys of its own puts another round its content, whose list it
/// then is. The list has those of the parts of the page too ([group]: its tabs).
///
/// Say what the keys are on the buttons: [ShortcutHint], [shortcutTip].
class PageShortcuts extends StatefulWidget {
  final String? title;

  /// The [group] of a button whose key is listed with the page's own.
  static const ownPage = '';

  /// For a part of a page: what its keys go under in the page's list.
  final String? group;
  final List<PageShortcut> shortcuts;
  final List<ShortcutGuide> guides;
  final Widget child;

  const PageShortcuts({super.key, this.title, this.group, required this.shortcuts, this.guides = const [], required this.child});

  @override
  State<PageShortcuts> createState() => _PageShortcutsState();
}

class _PageShortcutsState extends State<PageShortcuts> {
  static final _help = ShortcutKeys.character('?');
  static final _leave = ShortcutKeys.escape();

  /// The ones round this one and inside it: a page's list has them all.
  _PageShortcutsState? _parent;
  final _inside = <_PageShortcutsState>[];

  /// In a [SidePanel]: a key both it and the page have is the panel's.
  late final bool _inPanel;
  static final _panels = <_PageShortcutsState>{};

  Iterable<_PageShortcutsState> get _all => [this, for (final s in _inside) ...s._all];

  /// Whose list ? opens: the innermost with a title.
  bool get _ownsList => widget.title != null && !_all.skip(1).any((s) => s.widget.title != null);

  @override
  void initState() {
    super.initState();
    _parent = context.findAncestorStateOfType<_PageShortcutsState>();
    _parent?._inside.add(this);
    _inPanel = context.getInheritedWidgetOfExactType<SidePanel>() != null;
    if (_inPanel) _panels.add(this);
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void dispose() {
    _parent?._inside.remove(this);
    _panels.remove(this);
    HardwareKeyboard.instance.removeHandler(_onKey);
    super.dispose();
  }

  /// Nothing is open over it: neither in its own navigator nor in those around it.
  bool get _onTop {
    BuildContext? at = context;
    while (at != null) {
      final route = ModalRoute.of(at);
      if (route == null) return true;
      if (!route.isCurrent) return false;
      at = route.navigator?.context;
    }
    return true;
  }

  static bool get _typing {
    final focused = FocusManager.instance.primaryFocus?.context;
    return focused != null && (focused.widget is EditableText || focused.findAncestorWidgetOfExactType<EditableText>() != null);
  }

  /// The last key answered: what it closed leaves the one under on top, which
  /// must not answer it too.
  static KeyEvent? _answered;

  bool _onKey(KeyEvent event) {
    if (event is KeyUpEvent || !mounted || identical(event, _answered)) return false;
    final typing = _typing;
    bool pressed(ShortcutKeys keys) =>
        (event is KeyDownEvent || keys.repeats) && (keys.whileTyping || !typing) && keys._matches(event);
    final page = _ownsList;
    VoidCallback? action;
    if (page && pressed(_help)) {
      action = showList;
    } else if (page && typing && pressed(_leave)) {
      action = () => FocusManager.instance.primaryFocus?.unfocus();
    } else {
      action = widget.shortcuts.where((s) => s.onPressed != null && pressed(s.keys)).firstOrNull?.onPressed;
    }
    if (action == null || !_onTop) return false;
    if (!_inPanel && _panels.any((p) => p._onTop && p.widget.shortcuts.any((s) => s.onPressed != null && pressed(s.keys)))) return false;
    _answered = event;
    action();
    return true;
  }

  void showList() {
    // Asked from a part of the page (the button beside its tabs): the page's.
    if (widget.title == null && _parent != null) return _parent!.showList();
    var root = this;
    while (root._parent != null) {
      root = root._parent!;
    }
    final parts = <String, List<(String, String)>>{};
    for (final s in root._all) {
      if (s.widget.group case final group?) {
        (parts[group] ??= []).addAll([for (final k in s.widget.shortcuts) (k.keys.label, k.label)]);
      }
    }
    final own = [for (final s in widget.shortcuts) (s.keys.label, s.label), ...?parts.remove(PageShortcuts.ownPage)];
    showAppDialog<void>(
      context: context,
      builder: (_) => _ShortcutList(guides: [
        if (own.isNotEmpty) (title: widget.title ?? '', keys: own),
        for (final e in parts.entries) (title: e.key, keys: e.value),
        ...widget.guides,
        (
          title: 'Everywhere',
          keys: [
            (searchShortcutKeys.join(' '), 'Search Health Pro'),
            (_leave.label, 'Leave a text field, so the keys work'),
            (_help.label, 'This list'),
          ],
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _ShortcutList extends StatelessWidget {
  final List<ShortcutGuide> guides;

  const _ShortcutList({required this.guides});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    return AppDialog(
      scrollable: true,
      icon: Icons.keyboard_outlined,
      title: const Text('Keyboard shortcuts'),
      width: 460,
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final (i, g) in guides.indexed) ...[
          if (i > 0) const SizedBox(height: 16),
          Text(g.title, style: TextStyle(fontWeight: FontWeight.w800, color: brand.ink)),
          const SizedBox(height: 4),
          for (final (keys, label) in g.keys)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(children: [
                Expanded(child: Text(label, style: TextStyle(color: brand.ink))),
                const SizedBox(width: 12),
                Keycaps(keys),
              ]),
            ),
        ],
      ]),
    );
  }
}

/// Opens the list of the page's shortcuts (so does ?). Only at a computer.
class ShortcutsButton extends StatelessWidget {
  const ShortcutsButton({super.key});

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: 'Keyboard shortcuts (?)',
        icon: const Icon(Icons.keyboard_outlined),
        onPressed: () => context.findAncestorStateOfType<_PageShortcutsState>()?.showList(),
      );
}

/// A button's shortcut after its label, drawn as the keys to press.
/// Nothing on a phone or a small window.
class ShortcutHint extends StatelessWidget {
  final String keys;

  const ShortcutHint(this.keys, {super.key});

  /// Whether the window is a computer's, where the keys are worth showing.
  static bool shows(BuildContext context) => MediaQuery.sizeOf(context).width >= 1000;

  /// At the end of an empty search field; null where hints don't show.
  static Widget? inField(BuildContext context, String keys) => shows(context)
      ? Padding(padding: const EdgeInsets.only(right: 12), child: Row(mainAxisSize: MainAxisSize.min, children: [Keycaps(keys)]))
      : null;

  @override
  Widget build(BuildContext context) {
    if (!shows(context)) return const SizedBox.shrink();
    return Padding(padding: const EdgeInsets.only(left: 10), child: Keycaps(keys));
  }
}

/// [child] with its [keys] said on hover instead of on it, for a window that
/// must stay clean (Take payment); null says nothing.
class KeyOnHover extends StatefulWidget {
  final String? keys;
  final Widget child;

  const KeyOnHover(this.keys, {super.key, required this.child});

  @override
  State<KeyOnHover> createState() => _KeyOnHoverState();
}

class _KeyOnHoverState extends State<KeyOnHover> {
  // An empty tooltip isn't in the tree: with its own key the child keeps its
  // state (a field its cursor) when the tooltip comes and goes.
  final _child = GlobalKey();

  @override
  Widget build(BuildContext context) =>
      Tooltip(message: ShortcutHint.shows(context) ? widget.keys ?? '' : '', child: KeyedSubtree(key: _child, child: widget.child));
}

/// A button's [label] with its shortcut after it.
class ShortcutLabel extends StatelessWidget {
  final String label;
  final String keys;

  const ShortcutLabel(this.label, this.keys, {super.key});

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis)),
        ShortcutHint(keys),
      ]);
}

/// [child], a button, pressed by [keys] too: for a window's buttons.
class WithShortcut extends StatelessWidget {
  final ShortcutKeys keys;
  final String label;
  final VoidCallback? onPressed;
  final Widget child;

  const WithShortcut({super.key, required this.keys, required this.label, required this.onPressed, required this.child});

  @override
  Widget build(BuildContext context) => PageShortcuts(shortcuts: [PageShortcut(keys, label, onPressed)], child: child);
}

/// [child], a button ([ButtonStyleButton], [FloatingActionButton]), pressed by
/// its key too, and off when it is. Its own action, in a page's list as well:
/// say the key on it ([ShortcutLabel]).
class ButtonShortcut extends StatelessWidget {
  final ShortcutKeys keys;
  final String label;
  final Widget child;

  ButtonShortcut(String character, {super.key, required this.label, required this.child}) : keys = ShortcutKeys.character(character);

  /// By Del: only for a button that asks first.
  ButtonShortcut.remove({super.key, required this.label, required this.child}) : keys = WindowKeys.remove;

  @override
  Widget build(BuildContext context) {
    final onPressed = switch (child) {
      final ButtonStyleButton b => b.onPressed,
      final FloatingActionButton b => b.onPressed,
      _ => throw FlutterError('ButtonShortcut is for a button, not ${child.runtimeType}'),
    };
    return PageShortcuts(group: PageShortcuts.ownPage, shortcuts: [PageShortcut(keys, label, onPressed)], child: child);
  }
}

/// A page's search, gone to by /. [builder] puts the focus node on its field,
/// and the key at its end while it is empty ([ShortcutHint.inField]).
class FindShortcut extends StatefulWidget {
  static final keys = ShortcutKeys.character('/');

  /// The page's own, when it has one.
  final FocusNode? focus;
  final Widget Function(BuildContext context, FocusNode focus) builder;

  const FindShortcut({super.key, this.focus, required this.builder});

  /// What the field shows at its end.
  static Widget? hint(BuildContext context) => ShortcutHint.inField(context, keys.label);

  @override
  State<FindShortcut> createState() => _FindShortcutState();
}

class _FindShortcutState extends State<FindShortcut> {
  final _own = FocusNode();

  @override
  void dispose() {
    _own.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final focus = widget.focus ?? _own;
    return PageShortcuts(
      group: PageShortcuts.ownPage,
      shortcuts: [PageShortcut(FindShortcut.keys, 'Search the page', focus.requestFocus)],
      child: widget.builder(context, focus),
    );
  }
}

/// The keys every window has: Esc closes it (the route's own), Del removes
/// what it shows, Ctrl Enter does what it's for.
abstract final class WindowKeys {
  static const close = 'Esc';
  static final remove = ShortcutKeys.delete();
  static final submit = ShortcutKeys.submit();

  /// Prints what it shows.
  static final print = ShortcutKeys.character('P');

  /// Sends what it shows on WhatsApp.
  static final whatsApp = ShortcutKeys.character('W');
}

/// A window's main button: what it's for, by Ctrl Enter too.
class SubmitButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final ButtonStyle? style;

  /// Before the name: an icon, or that it is being saved.
  final Widget? icon;

  const SubmitButton(this.label, {super.key, required this.onPressed, this.style, this.icon});

  @override
  Widget build(BuildContext context) => WithShortcut(
        keys: WindowKeys.submit,
        label: label,
        onPressed: onPressed,
        child: FilledButton.icon(style: style, onPressed: onPressed, icon: icon, label: ShortcutLabel(label, WindowKeys.submit.label)),
      );
}

/// Takes away what the window shows, by Del too, or one of several things in
/// it by [keys] of its own. [onPressed] asks first, always.
class RemoveButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;

  final ShortcutKeys? keys;

  const RemoveButton({super.key, this.label = 'Remove', this.icon = Icons.delete_outline_rounded, this.keys, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final keys = this.keys ?? WindowKeys.remove;
    return WithShortcut(
      keys: keys,
      label: label,
      onPressed: onPressed,
      child: TextButton.icon(
        onPressed: onPressed,
        style: TextButton.styleFrom(foregroundColor: context.brand.danger),
        icon: icon == null ? null : Icon(icon, size: 19),
        label: ShortcutLabel(label, keys.label),
      ),
    );
  }
}

/// A button's tooltip with its shortcut: 'Reports (R)'.
String shortcutTip(BuildContext context, String tip, String keys) => ShortcutHint.shows(context) ? '$tip ($keys)' : tip;

/// The keys of a row of tabs ([PosCategoryTab]): 1 to 9 in their order, or
/// with Shift for the [second] row of a page whose first has the plain digits.
/// Each shows its key unless it's the open one. One row that scrolls sideways,
/// unless [builder] lays them out.
class TabKeys extends StatelessWidget {
  final List<Widget> tabs;
  final bool second;
  final ScrollController? controller;
  final Widget Function(List<Widget> tabs)? builder;

  const TabKeys({super.key, required this.tabs, this.second = false, this.controller, this.builder});

  /// The key of the tab at [index]; none after the ninth.
  static ShortcutKeys? keysAt(int index, {bool second = false}) =>
      index >= 9 ? null : (second ? _shifted : _plain)[index];

  static final _plain = [for (var n = 1; n <= 9; n++) ShortcutKeys.character('$n')];
  static final _shifted = [for (var n = 1; n <= 9; n++) ShortcutKeys.shiftDigit(n)];

  /// The key of the tab at [context], for it to show.
  static String? of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<_TabKey>()?.keys;

  // Not a ListView: a tab out of sight must be there for its key to bring it in.
  Widget _row(List<Widget> tabs) => SizedBox(
        height: 42,
        child: SingleChildScrollView(
          controller: controller,
          clipBehavior: Clip.none,
          scrollDirection: Axis.horizontal,
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: tabs),
        ),
      );

  @override
  Widget build(BuildContext context) => PageShortcuts(
        group: 'Tabs on the page',
        shortcuts: [
          for (final (i, t) in tabs.indexed)
            if (t is PosCategoryTab && i < 9) PageShortcut(keysAt(i, second: second)!, t.label, t.selected ? null : t.onTap),
        ],
        child: (builder ?? _row)([
          for (final (i, t) in tabs.indexed)
            _InSight(
              open: t is PosCategoryTab && t.selected,
              child: _TabKey(keys: tabs.length < 2 ? null : keysAt(i, second: second)?.label, child: t),
            ),
        ]),
      );
}

class _TabKey extends InheritedWidget {
  final String? keys;

  const _TabKey({required this.keys, required super.child});

  @override
  bool updateShouldNotify(_TabKey old) => old.keys != keys;
}

/// Brings a tab opened by its key into sight, where the row scrolls sideways.
class _InSight extends StatefulWidget {
  final bool open;
  final Widget child;

  const _InSight({required this.open, required this.child});

  @override
  State<_InSight> createState() => _InSightState();
}

class _InSightState extends State<_InSight> {
  @override
  void didUpdateWidget(_InSight old) {
    super.didUpdateWidget(old);
    if (!widget.open || old.open) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final row = Scrollable.maybeOf(context);
      final tab = context.findRenderObject();
      if (row == null || tab == null || axisDirectionToAxis(row.axisDirection) != Axis.horizontal) return;
      for (final edge in const [ScrollPositionAlignmentPolicy.keepVisibleAtEnd, ScrollPositionAlignmentPolicy.keepVisibleAtStart]) {
        row.position.ensureVisible(tab, alignmentPolicy: edge);
      }
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
