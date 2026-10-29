import 'dart:math';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/constants/app_images.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../web/web_layout.dart';
import 'dzong_hero.dart';

/// The frame of the log in and password screens (A3–A5): the brand's roof
/// (DzongHero) with a badge, an optional [pill] line, [title] and [subtitle],
/// then [child], the form. The badge shows the logo, or [icon] when given.
/// The top of the roof holds what an app bar would: Back and [actions].
/// Everything scrolls together, so small phones and large text still fit.
/// The roof is lower than on Welcome, so the form and its button come up
/// before the keyboard on small phones.
class AuthScaffold extends StatelessWidget {
  final IconData? icon;
  final String? pill;
  final String? title;
  final String subtitle;
  final bool showBack;
  final List<Widget> actions;
  final Widget child;

  const AuthScaffold({
    super.key,
    required this.subtitle,
    required this.child,
    this.icon,
    this.pill,
    this.title,
    this.showBack = true,
    this.actions = const [],
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final pill = this.pill;
    final title = this.title;
    final canGoBack = showBack && (ModalRoute.of(context)?.impliesAppBarDismissal ?? false);

    // A wide browser window: the brand is beside the form (WebAuthFrame), so
    // the form opens under a plain heading instead of the roof.
    if (WebLayout.isWide(context)) {
      return _WideAuthPage(
        icon: icon,
        pill: pill,
        title: title,
        subtitle: subtitle,
        canGoBack: canGoBack,
        actions: actions,
        child: child,
      );
    }

    return AnnotatedRegion<SystemUiOverlayStyle>(
      // White status bar icons on the roof.
      value: SystemUiOverlayStyle.light.copyWith(statusBarColor: Colors.transparent),
      child: Scaffold(
        body: SingleChildScrollView(
          physics: const ClampingScrollPhysics(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DzongHero(
                lift: 30,
                child: SafeArea(
                  bottom: false,
                  child: Column(
                    children: [
                      IconTheme(
                        data: const IconThemeData(color: Colors.white),
                        child: SizedBox(
                          height: kToolbarHeight,
                          child: Row(
                            children: [
                              const SizedBox(width: 4),
                              if (canGoBack) const BackButton(color: Colors.white),
                              const Spacer(),
                              ...actions,
                              const SizedBox(width: 8),
                            ],
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: Column(
                          children: [
                            _Badge(icon: icon),
                            const SizedBox(height: 14),
                            if (pill != null) ...[
                              _Pill(label: pill),
                              const SizedBox(height: 10),
                            ],
                            if (title != null) ...[
                              Semantics(
                                header: true,
                                child: Text(
                                  title,
                                  textAlign: TextAlign.center,
                                  style: text.headlineSmall?.copyWith(color: Colors.white, fontSize: 26),
                                ),
                              ),
                              const SizedBox(height: 6),
                            ],
                            Text(
                              subtitle,
                              textAlign: TextAlign.center,
                              style: text.bodyLarge?.copyWith(color: Colors.white, fontWeight: FontWeight.w500),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SafeArea(
                top: false,
                child: Padding(padding: const EdgeInsets.fromLTRB(Space.xl, Space.xs, Space.xl, Space.xl), child: child),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// [AuthScaffold] in a wide browser window: the badge, [pill], [title] and
/// [subtitle] in the page's own colours, then the form, all in the middle
/// of the window when it fits; Back as a quiet link under the form, as web
/// sign-in pages have it, and the [actions] in the top corner.
class _WideAuthPage extends StatelessWidget {
  final IconData? icon;
  final String? pill;
  final String? title;
  final String subtitle;
  final bool canGoBack;
  final List<Widget> actions;
  final Widget child;

  const _WideAuthPage({
    required this.icon,
    required this.pill,
    required this.title,
    required this.subtitle,
    required this.canGoBack,
    required this.actions,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final text = Theme.of(context).textTheme;
    final icon = this.icon;
    final pill = this.pill;
    final title = this.title;

    return Scaffold(
      body: Stack(
        children: [
          LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(Space.xs, Space.xxxl, Space.xs, Space.xxxl),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: max(0.0, constraints.maxHeight - 2 * Space.xxxl)),
                child: Column(
                  // In the middle of the window, beside the brand's panel.
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      // The website's mark is a tile of its own.
                      child: icon == null
                          ? Image.asset(AppImages.mark, width: 60, height: 60, excludeFromSemantics: true)
                          : Container(
                              width: 60,
                              height: 60,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: p.brandTint,
                                borderRadius: BorderRadius.circular(Radii.xl + 6),
                                border: Border.all(color: p.brand.withValues(alpha: 0.18)),
                              ),
                              child: Icon(icon, size: 28, color: p.brand),
                            ),
                    ),
                    const SizedBox(height: Space.lg),
                    if (pill != null) ...[
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                          decoration:
                              BoxDecoration(color: p.brandTint, borderRadius: BorderRadius.circular(Radii.pill)),
                          child: Text(
                            pill,
                            style: text.labelLarge
                                ?.copyWith(color: p.onBrandTint, fontSize: 13.5, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                      const SizedBox(height: Space.sm),
                    ],
                    if (title != null) ...[
                      Semantics(
                        header: true,
                        child: Text(
                          title,
                          style: text.headlineMedium?.copyWith(fontSize: 32, letterSpacing: -1, height: 1.15),
                        ),
                      ),
                      const SizedBox(height: Space.xs),
                    ],
                    Text(subtitle, style: text.bodyLarge?.copyWith(color: p.muted, fontSize: 16.5)),
                    const SizedBox(height: Space.xxl),
                    child,
                    if (canGoBack) ...[
                      const SizedBox(height: Space.xl),
                      const Center(child: _BackLink()),
                    ],
                  ],
                ),
              ),
            ),
          ),
          if (actions.isNotEmpty)
            Positioned(
              top: Space.lg,
              right: 0,
              child: Row(mainAxisSize: MainAxisSize.min, children: actions),
            ),
        ],
      ),
    );
  }
}

/// Back, under a form in a wide browser window: quiet, in the page's muted
/// grey, darkening under the pointer.
class _BackLink extends StatelessWidget {
  const _BackLink();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return TextButton.icon(
      style: TextButton.styleFrom(
        foregroundColor: p.muted,
        overlayColor: Colors.transparent,
        textStyle: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
      ).copyWith(
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.hovered) ? p.ink : p.muted,
        ),
      ),
      onPressed: () => Navigator.maybePop(context),
      icon: const Icon(Icons.chevron_left_rounded, size: 20),
      label: Text(MaterialLocalizations.of(context).backButtonTooltip),
    );
  }
}

/// The logo mark, or an icon, on a white tile with a soft halo. The tile is
/// white in dark mode too, so the icon keeps the light brand orange. On the
/// website the mark is an orange tile of its own, so it takes the white
/// tile's place.
class _Badge extends StatelessWidget {
  final IconData? icon;

  const _Badge({required this.icon});

  @override
  Widget build(BuildContext context) {
    final icon = this.icon;
    final ownTile = kIsWeb && icon == null;
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(26),
      ),
      child: Container(
        width: 62,
        height: 62,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: ownTile ? null : Colors.white,
          borderRadius: BorderRadius.circular(ownTile ? 15.5 : 20), // the mark's own corners: a quarter
          boxShadow: [
            BoxShadow(color: Colors.black.withValues(alpha: 0.18), blurRadius: 24, offset: const Offset(0, 10)),
          ],
        ),
        child: icon == null
            ? Image.asset(AppImages.mark, height: ownTile ? 62 : 40, excludeFromSemantics: true)
            : Icon(icon, size: 30, color: AppPalette.light.brand),
      ),
    );
  }
}

/// A short line in a see-through white pill, e.g. who they're signing up as.
class _Pill extends StatelessWidget {
  final String label;

  const _Pill({required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.28)),
      ),
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: Colors.white,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
      ),
    );
  }
}
