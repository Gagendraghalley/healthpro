import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../theme/welcome_theme.dart';
import '../widgets/motion.dart';
import 'auth_layout.dart';

/// The page of signing in, signing up and the emailed code. Opened over
/// another page on a computer (Sign in on the Welcome page), it slides in
/// from the right as a panel with that page blurred and dimmed behind it: a tap on the
/// shade, Close or Esc goes back to it. On a phone it is the whole page.
/// Opened on its own on a computer (the page reloaded, a link, or sent to
/// sign in first), [under] opens first and [location] slides in over it, as
/// from the Welcome page; without [under], it is the whole page.
class AuthSheetPage<T> extends Page<T> {
  final Widget child;

  /// The page to open under it when there is none (the Welcome page).
  final String? under;

  /// Its own address, with what follows the '?', to open again over [under].
  final String? location;

  const AuthSheetPage({super.key, super.name, super.restorationId, required this.child, this.under, this.location});

  @override
  Route<T> createRoute(BuildContext context) => AuthSheetRoute<T>(this);
}

class AuthSheetRoute<T> extends PageRoute<T> {
  AuthSheetRoute(AuthSheetPage<T> page) : super(settings: page);

  AuthSheetPage<T> get _page => settings as AuthSheetPage<T>;

  /// Alone on a computer, with a page to open under it: until it has, the
  /// page stays blank rather than showing the whole-page form for a moment.
  bool get _needsPage {
    final nav = navigator;
    return nav != null &&
        _below == null &&
        _page.under != null &&
        _page.location != null &&
        MediaQuery.sizeOf(nav.context).width >= AuthLayout.wideFrom;
  }

  var _openingUnder = false;

  /// Once it shows: [AuthSheetPage.under], then itself again over it.
  void _openUnderSoon() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_openingUnder || !isActive || !isCurrent || !_needsPage) return;
      _openingUnder = true;
      final router = GoRouter.of(navigator!.context);
      final location = _page.location!;
      router.go(_page.under!);
      // Pushed once the page under it is in place, so it stacks over it.
      WidgetsBinding.instance.addPostFrameCallback((_) => router.push(location));
    });
  }

  @override
  void didAdd() {
    super.didAdd();
    _openUnderSoon();
  }

  @override
  TickerFuture didPush() {
    _openUnderSoon();
    return super.didPush();
  }

  @override
  void didPopNext(Route<dynamic> nextRoute) {
    super.didPopNext(nextRoute);
    _openUnderSoon();
  }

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
    if (_needsPage) return ColoredBox(color: Theme.of(context).scaffoldBackgroundColor);
    if (!isSheet(context)) {
      return Theme.of(context).pageTransitionsTheme.buildTransitions<T>(this, context, animation, secondaryAnimation, child);
    }
    return Actions(
      actions: {DismissIntent: CallbackAction<DismissIntent>(onInvoke: (_) => close(context))},
      child: Stack(
        children: [
          // The page behind, blurred and dimmed (once, under the first panel); a tap
          // on it closes the panel.
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => close(context),
              child: _overSheet ? const SizedBox.expand() : _Shade(animation: animation),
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

/// The page behind the panel: blurred and dimmed, both coming in with the panel.
class _Shade extends StatelessWidget {
  final Animation<double> animation;

  const _Shade({required this.animation});

  /// How far the page behind is blurred once the panel is in.
  static const blur = 10.0;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: animation,
        builder: (context, _) {
          final t = animation.value;
          final shade = ColoredBox(color: AuthSheetRoute.shade.withValues(alpha: AuthSheetRoute.shade.a * t));
          if (t <= 0) return shade;
          return BackdropFilter(filter: ImageFilter.blur(sigmaX: blur * t, sigmaY: blur * t), child: shade);
        },
      );
}
