import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../widgets/shortcuts.dart';
import 'app_shell.dart';

/// The key that folds the side menu, or opens it out.
final sideMenuKey = ShortcutKeys.character('[');

/// Whether the side menu is folded to its rail now: as it was left
/// ([sideMenuCollapsedProvider]), but folded while a details panel is open
/// beside a list, to give them its room. Opened out then, it stays so until
/// the panel closes.
final sideMenuFoldProvider = NotifierProvider<SideMenuFold, bool>(SideMenuFold.new);

class SideMenuFold extends Notifier<bool> {
  /// The panel open now.
  Object? _panel;
  bool _openedOut = false;
  bool _gone = false;

  @override
  bool build() {
    _gone = false;
    ref.onDispose(() => _gone = true);
    ref.listen(sideMenuCollapsedProvider, (_, __) => _tell());
    return _folded;
  }

  bool get _folded => _panel != null ? !_openedOut : ref.read(sideMenuCollapsedProvider);

  void _tell() {
    if (!_gone) state = _folded;
  }

  void panelOpened(Object panel) {
    _panel = panel;
    _openedOut = false;
    _tell();
  }

  void panelClosed(Object panel) {
    if (_panel != panel) return; // Another page's has opened since.
    _panel = null;
    _tell();
  }

  void toggle() {
    final saved = ref.read(sideMenuCollapsedProvider.notifier);
    if (_panel == null) {
      saved.toggle();
      return;
    }
    _openedOut = !_openedOut;
    // Kept folded, and opened out now: the panel may have no room left, and
    // closing it must not fold the menu again.
    if (_openedOut && ref.read(sideMenuCollapsedProvider)) saved.toggle();
    _tell();
  }
}
