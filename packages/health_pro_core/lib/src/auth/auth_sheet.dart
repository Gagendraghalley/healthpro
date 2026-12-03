import 'package:flutter/material.dart';

import '../theme/welcome_theme.dart';
import '../widgets/motion.dart';
import 'auth_layout.dart';

/// The page of signing in, signing up and the emailed code. Opened over
/// another page on a computer (Sign in on the Welcome page), it slides in
/// from the right as a panel with that page dimmed behind it: a tap on the
/// shade, Close or Esc goes back to it. Opened on its own (a link, or sent
/// to sign in first) or on a phone, it is the whole page.
class AuthSheetPage<T> extends Page<T> {
  final Widget child;

  const AuthSheetPage({super.key, super.name, super.restorationId, required this.child});

  @override
  Route<T> createRoute(BuildContext context) => AuthSheetRoute<T>(this);
}

class AuthSheetRoute<T> extends PageRoute<T> {
  AuthSheetRoute(AuthSheetPage<T> page) : super(settings: page);

  /// The shade over the page behind the panel.
  static const shade = Color(0x8C050B1C);

  /// The route under this one; the Navigator says before the page is built.
  Route<dynamic>? _below;

  /// A page of the app under it, not only other sign-in pages.
  bool get overPage {
    final below = _below;
    return below != null && (below is! AuthSheetRoute || below.overPage);
  }

  /// Over another sign-in panel (the code over Sign in): that one's shade
  /// already dims the page.
  bool get _overSheet {
    final below = _below;
    return below is AuthSheetRoute && below.overPage;
  }

  static AuthSheetRoute<dynamic>? _of(BuildContext context) {
    final route = ModalRoute.of(context);
    return route is AuthSheetRoute ? route : null;
  }

  /// Whether the page at [context] shows as the panel.
  static bool isSheet(BuildContext context) =>
      (_of(context)?.overPage ?? false) && MediaQuery.sizeOf(context).width >= AuthLayout.wideFrom;

  /// Whether another sign-in panel is under this one, for Back to go to.
  static bool hasStepBehind(BuildContext context) => _of(context)?._overSheet ?? false;

  /// Closes every sign-in panel, back to the page they opened over.
  static void close(BuildContext context) => Navigator.of(context).popUntil((route) => route is! AuthSheetRoute);

  bool get _still => MediaQuery.maybeDisableAnimationsOf(navigator!.context) ?? false;

  @override
  bool get opaque => false;

  @override
  bool get maintainState => true;

  @override
  Color? get barrierColor => null;

  @override
  String? get barrierLabel => null;

  @override
  Duration get transitionDuration => _still ? Duration.zero : Motion.modal;

  @override
  Duration get reverseTransitionDuration => _still ? Duration.zero : Motion.modalOut;

  @override
  void didChangePrevious(Route<dynamic>? previousRoute) {
    _below = previousRoute;
    super.didChangePrevious(previousRoute);
  }

  /// In the Welcome page's look, as the page they came from.
  @override
  Widget buildPage(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation) =>
      WelcomeTheme(child: (settings as AuthSheetPage<T>).child);

  @override
  Widget buildTransitions(
      BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) {
    if (!isSheet(context)) {
      return Theme.of(context).pageTransitionsTheme.buildTransitions<T>(this, context, animation, secondaryAnimation, child);
    }
    return Actions(
      actions: {DismissIntent: CallbackAction<DismissIntent>(onInvoke: (_) => close(context))},
      child: Stack(
        children: [
          // The page behind, dimmed (once, under the first panel); a tap
          // on it closes the panel.
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => close(context),
              child: _overSheet ? const SizedBox.expand() : FadeTransition(opacity: animation, child: const ColoredBox(color: shade)),
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: SlideTransition(
              position: animation.drive(Tween(begin: const Offset(1, 0), end: Offset.zero).chain(CurveTween(curve: Motion.ease))),
              child: child,
            ),
          ),
        ],
      ),
    );
  }
}
