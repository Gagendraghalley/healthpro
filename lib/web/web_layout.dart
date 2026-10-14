import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// When the web's own layouts show: a sidebar, a split log in, cards in
/// grids. Only in a browser at least [minWidth] wide; phones, and
/// phone-sized browser windows, keep the app's layouts as they are.
/// kIsWeb is a constant, so on Android and iOS every branch behind
/// [isWide] is left out of the build.
abstract final class WebLayout {
  /// Below this, a browser gets the phone layouts.
  static const minWidth = 900.0;

  /// From this up, the sidebar shows its labels; below, icons only.
  static const fullSidebarWidth = 1200.0;

  static bool isWide(BuildContext context) => kIsWeb && MediaQuery.sizeOf(context).width >= minWidth;

  /// The website is Kuzu Help's sports side alone, for now: grounds,
  /// bookings and tournaments. Home services (finding and being a worker,
  /// job requests) stay in the phone apps; on the web their pages lead
  /// home, and nothing links to them. False on Android and iOS.
  static const sportsOnly = kIsWeb;

  static bool hasFullSidebar(BuildContext context) => MediaQuery.sizeOf(context).width >= fullSidebarWidth;

  /// [phone], a colour for the phone's maroon bars (white); null, the
  /// theme's own, under a wide window's light page header.
  static Color? onBar(BuildContext context, Color phone) => isWide(context) ? null : phone;

  /// How wide a page's content may grow: forms read best narrow, lists of
  /// cards wide enough for a grid.
  static const formWidth = 720.0;
  static const pageWidth = 1120.0;
  static const gridWidth = 1240.0;

  /// The space either side of a page, inside the frame.
  static const pageGutter = 20.0;
}
