import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../shell/side_menu_fold.dart';
import '../theme/brand.dart';
import '../theme/theme_mode.dart';
import 'app_page.dart';
import 'motion.dart';
import 'shortcuts.dart';

/// A list with the details of one of its rows beside it, in place of a window
/// over it, where there is room ([from]). [builder] makes the list; it is told
/// whether there is room, to open a window where there isn't. [panel] is an
/// [AppDialog] (or what makes one), which fills the panel by itself; give it
/// the row's key, so each opens from its top. [onClose] closes it: its own
/// Close, or Esc.
///
/// The list lays itself out for the width it is left with. While the panel is
/// open its keys go before the page's, and only they are shown, and the side
/// menu is folded to its rail ([SideMenuFold]).
class SidePanelLayout extends StatelessWidget {
  static const from = 960.0;

  final Widget Function(BuildContext context, bool roomy) builder;
  final Widget? panel;
  final VoidCallback onClose;

  const SidePanelLayout({super.key, required this.builder, required this.panel, required this.onClose});

  /// Makes [change] (opening or closing the panel) with [row] staying where it
  /// is on the screen, though the list round it is laid out anew, and goes on
  /// being while the side menu folds or opens out.
  static void keepInPlace(GlobalKey? row, VoidCallback change) => _keep(() => row?.currentContext, change);

  /// The same, for a row known by where it is built ([DataGrid.onRowOpen]).
  static void keepRowInPlace(BuildContext? row, VoidCallback change) => _keep(() => row != null && row.mounted ? row : null, change);

  static void _keep(BuildContext? Function() row, VoidCallback change) {
    double? top() {
      final box = row()?.findRenderObject();
      return box is RenderBox && box.attached && box.hasSize ? box.localToGlobal(Offset.zero).dy : null;
    }

    final before = top();
    change();
    if (before == null) return;
    final turn = ++_turn;
    Duration? start;
    double? left;
    void keep(Duration now) {
      start ??= now;
      if (turn != _turn || now - start! > const Duration(milliseconds: 400)) return;
      final after = top();
      if (after == null) return;
      final list = Scrollable.maybeOf(row()!, axis: Axis.vertical)?.position;
      // Scrolled by hand meanwhile: it is theirs.
      if (list == null || (left != null && (list.pixels - left!).abs() > 1)) return;
      if ((after - before).abs() >= 1) list.jumpTo((list.pixels + after - before).clamp(list.minScrollExtent, list.maxScrollExtent));
      left = list.pixels;
      WidgetsBinding.instance.addPostFrameCallback(keep);
    }

    WidgetsBinding.instance.addPostFrameCallback(keep);
  }

  /// The last [keepInPlace]; one before it stops.
  static int _turn = 0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final media = MediaQuery.of(context);
        final roomy = c.maxWidth >= from;
        final open = roomy && panel != null;
        final width = (c.maxWidth * 0.42).clamp(420.0, 560.0);
        final gutter = pageGutter(context);
        // Clear of the light and dark button, which stands at the window's edge.
        final edge = math.max(gutter, ThemeSideSwitch.edgeGap(context) + ThemeSideSwitch.width + 10);
        // The same tree open or closed, so the list stays where it was scrolled to.
        return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
            child: MediaQuery(
              // Under 1000, where the page's keys don't show.
              data: open ? media.copyWith(size: Size(math.min(c.maxWidth - width - edge, 999), media.size.height)) : media,
              child: Builder(builder: (context) => builder(context, roomy)),
            ),
          ),
          if (open)
            Padding(
              padding: EdgeInsets.only(top: media.padding.top + 16, right: edge, bottom: math.max(media.padding.bottom, 16)),
              child: SizedBox(
                width: width,
                // Its scrolling isn't the page's: the top bar stays as it is.
                child: NotificationListener<ScrollNotification>(
                  onNotification: (_) => true,
                  child: _FoldsMenu(
                    child: SidePanel(
                      onClose: onClose,
                      child: PageShortcuts(
                        shortcuts: [PageShortcut(SidePanel.closeKey, 'Close', onClose)],
                        child: FadeSlideIn(key: panel!.key, offset: 10, duration: Motion.page, child: panel!),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ]);
      });
}

/// Folds the side menu while it is there.
class _FoldsMenu extends ConsumerStatefulWidget {
  final Widget child;

  const _FoldsMenu({required this.child});

  @override
  ConsumerState<_FoldsMenu> createState() => _FoldsMenuState();
}

class _FoldsMenuState extends ConsumerState<_FoldsMenu> {
  late final SideMenuFold _menu = ref.read(sideMenuFoldProvider.notifier);

  // Not while the page is being built, when nothing may change.
  @override
  void initState() {
    super.initState();
    final menu = _menu;
    WidgetsBinding.instance.addPostFrameCallback((_) => menu.panelOpened(this));
  }

  @override
  void dispose() {
    final menu = _menu;
    WidgetsBinding.instance.addPostFrameCallback((_) => menu.panelClosed(this));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// A key for each row of a list by its id, for [SidePanelLayout.keepInPlace].
class RowKeys {
  final _keys = <String, GlobalKey>{};

  GlobalKey of(String id) => _keys.putIfAbsent(id, GlobalKey.new);
}

/// Tells an [AppDialog] that it is in a [SidePanelLayout], not a window.
class SidePanel extends InheritedWidget {
  /// Not while typing, when Esc leaves the field.
  static final closeKey = ShortcutKeys.escape(whileTyping: false);

  final VoidCallback onClose;

  const SidePanel({super.key, required this.onClose, required super.child});

  static SidePanel? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<SidePanel>();

  /// Its header: the main buttons' deep green (navy in the dark), which is what
  /// gets it noticed. What is on it is white.
  static Gradient header(BuildContext context) => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [context.brand.pick(const Color(0xFF1D7048), const Color(0xFF30466F)), context.brand.pick(const Color(0xFF0B4029), const Color(0xFF1E2E50))],
      );

  /// Under its cards, which are raised a little from it ([cardShadow]).
  static Color ground(BuildContext context) => context.brand.pick(const Color(0xFFF2F7F4), const Color(0xFF1B2843));
  static List<BoxShadow> cardShadow(BuildContext context) =>
      [BoxShadow(color: context.brand.pick(const Color(0x14103D28), const Color(0x33000000)), blurRadius: 12, offset: const Offset(0, 4))];

  /// Its outline, plain to see against the list and the page, and what lifts it off them.
  static BorderSide outline(BuildContext context) =>
      BorderSide(color: context.brand.pick(const Color(0xFF2F7D55), const Color(0xFF5B729F)), width: 1.5);
  static List<BoxShadow> shadow(BuildContext context) => [
        BoxShadow(color: context.brand.pick(const Color(0x2E0F3D28), const Color(0x73000000)), blurRadius: 36, spreadRadius: -6, offset: const Offset(0, 16)),
        BoxShadow(color: context.brand.pick(const Color(0x140F3D28), const Color(0x40000000)), blurRadius: 6, offset: const Offset(0, 2)),
      ];

  /// Closes the panel [context] is in, else its window.
  static void close(BuildContext context) {
    final panel = context.getInheritedWidgetOfExactType<SidePanel>();
    panel == null ? Navigator.maybePop(context) : panel.onClose();
  }

  @override
  bool updateShouldNotify(SidePanel oldWidget) => false;
}
