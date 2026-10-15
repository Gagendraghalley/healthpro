import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import '../core/theme/app_tokens.dart';
import 'web_fonts.dart';
import 'web_layout.dart';
import 'web_palette.dart';

/// The app's theme (AppTheme) made for a wide browser window: the web's
/// quieter colours (WebPalette); type set for reading at a desk; pages that
/// open under a header of their own instead of a coloured bar (the frame
/// carries the brand); controls sized for a mouse, with hover and focus that
/// show; thin scrollbars; pages that fade in rather than slide. Shapes stay
/// the app's, so both read as one product; the type is the website's own
/// (WebFonts), a quieter face for long pages on a large screen.
abstract final class WebTheme {
  static final light = refine(_base(WebPalette.light));
  static final dark = refine(_base(WebPalette.dark));

  static ThemeData _base(AppPalette palette) =>
      AppTheme.fromPalette(palette, font: WebFonts.text, fallback: WebFonts.fallback);

  /// [child] under the web theme, light or dark as chosen, when the window
  /// is wide; as it is otherwise.
  static Widget scope(BuildContext context, Widget child) {
    if (!WebLayout.isWide(context)) return child;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Theme(data: dark ? WebTheme.dark : WebTheme.light, child: child);
  }

  static ThemeData refine(ThemeData base) {
    final p = base.extension<AppPalette>() ?? WebPalette.light;
    final text = _textTheme(base.textTheme);
    final radius = BorderRadius.circular(Radii.lg + 2);
    final shape = RoundedRectangleBorder(borderRadius: radius);
    final button = text.labelLarge!.copyWith(fontSize: 14.5, fontWeight: FontWeight.w600, letterSpacing: 0);

    OutlineInputBorder field(Color color, [double width = 1]) =>
        OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: color, width: width));

    // A button rises a little under the pointer, on a soft warm shadow, and
    // settles back when pressed. Warm rather than the brand's orange, so it
    // sits as well under a green or red button as an orange one.
    final lift = WidgetStateProperty.resolveWith<double>((states) {
      if (states.contains(WidgetState.disabled) || states.contains(WidgetState.pressed)) return 0;
      return states.contains(WidgetState.hovered) || states.contains(WidgetState.focused) ? 3 : 0;
    });
    final liftShadow =
        WidgetStatePropertyAll((p.isDark ? Colors.black : const Color(0xFF5E2A10)).withValues(alpha: p.isDark ? 0.6 : 0.32));
    const liftDuration = Duration(milliseconds: 180);

    return base.copyWith(
      textTheme: text,
      hoverColor: p.ink.withValues(alpha: p.isDark ? 0.06 : 0.035),
      focusColor: p.brand.withValues(alpha: 0.12),
      highlightColor: Colors.transparent,
      splashColor: p.brand.withValues(alpha: 0.05),
      splashFactory: InkRipple.splashFactory,
      pageTransitionsTheme: PageTransitionsTheme(
        builders: {for (final platform in TargetPlatform.values) platform: const _FadeInTransitions()},
      ),
      // A page's own header: its title on the page's background, its
      // buttons beside it. No bar, no rule.
      appBarTheme: base.appBarTheme.copyWith(
        backgroundColor: p.canvas,
        foregroundColor: p.ink,
        toolbarHeight: 80,
        titleSpacing: Space.lg,
        shape: const Border(),
        titleTextStyle: text.headlineMedium?.copyWith(color: p.ink),
        iconTheme: IconThemeData(color: p.inkSoft, size: 22),
        actionsIconTheme: IconThemeData(color: p.inkSoft, size: 22),
        actionsPadding: const EdgeInsets.only(right: Space.sm),
      ),
      // White panels with a hairline edge and the faintest, widest lift.
      cardTheme: base.cardTheme.copyWith(
        elevation: 0.4,
        shadowColor: Colors.black.withValues(alpha: p.isDark ? 0.45 : 0.10),
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.xl + 6), side: BorderSide(color: p.line)),
      ),
      dividerTheme: DividerThemeData(color: p.line, space: 1, thickness: 1),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(46),
          padding: const EdgeInsets.symmetric(horizontal: Space.lg),
          shape: shape,
          textStyle: button,
          disabledBackgroundColor: p.surfaceSunken,
          disabledForegroundColor: p.muted,
          animationDuration: liftDuration,
        ).copyWith(elevation: lift, shadowColor: liftShadow),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 42),
          padding: const EdgeInsets.symmetric(horizontal: Space.md),
          shape: shape,
          textStyle: button,
          backgroundColor: p.surface,
          foregroundColor: p.ink,
          side: BorderSide(color: p.outline),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(40, 38),
          padding: const EdgeInsets.symmetric(horizontal: Space.sm),
          shape: shape,
          foregroundColor: p.brand,
          textStyle: button,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          minimumSize: const Size.fromHeight(42),
          shape: shape,
          textStyle: button,
          backgroundColor: p.brandTint,
          foregroundColor: p.onBrandTint,
          animationDuration: liftDuration,
        ).copyWith(elevation: lift, shadowColor: liftShadow),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(shape: shape, foregroundColor: p.inkSoft),
      ),
      inputDecorationTheme: base.inputDecorationTheme.copyWith(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
        border: field(p.outline),
        enabledBorder: field(p.outline),
        disabledBorder: field(p.line),
        focusedBorder: field(p.brand, 1.6),
        errorBorder: field(p.danger),
        focusedErrorBorder: field(p.danger, 1.6),
        // A field warms a shade under the pointer, before it's clicked.
        hoverColor: p.brand.withValues(alpha: p.isDark ? 0.05 : 0.025),
        labelStyle: text.bodyLarge!.copyWith(color: p.muted),
        hintStyle: text.bodyLarge!.copyWith(color: p.muted.withValues(alpha: 0.85)),
      ),
      listTileTheme: base.listTileTheme.copyWith(
        titleTextStyle: text.bodyLarge!.copyWith(fontWeight: FontWeight.w600, height: 1.3),
        subtitleTextStyle: text.bodyMedium!.copyWith(fontSize: 14, color: p.muted, height: 1.4),
        minVerticalPadding: 10,
      ),
      chipTheme: base.chipTheme.copyWith(
        labelStyle: text.labelLarge!.copyWith(
          fontSize: 14,
          color: WidgetStateColor.resolveWith(
              (states) => states.contains(WidgetState.selected) ? p.onBrandTint : p.inkSoft),
        ),
        side: WidgetStateBorderSide.resolveWith(
          (states) =>
              BorderSide(color: states.contains(WidgetState.selected) ? p.brand.withValues(alpha: 0.5) : p.outline),
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.pill)),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      ),
      // Tabs as on the web: each as wide as its label (WebTabs), the chosen
      // one tinted like a chosen chip rather than filled.
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: base.segmentedButtonTheme.style?.copyWith(
          minimumSize: const WidgetStatePropertyAll(Size(112, 40)),
          padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: Space.md)),
          textStyle: WidgetStatePropertyAll(button),
          side: WidgetStatePropertyAll(BorderSide(color: p.outline)),
          backgroundColor: WidgetStateColor.resolveWith(
            (states) => states.contains(WidgetState.selected) ? p.brandTint : p.surface,
          ),
          foregroundColor: WidgetStateColor.resolveWith(
            (states) => states.contains(WidgetState.selected) ? p.onBrandTint : p.inkSoft,
          ),
        ),
      ),
      scrollbarTheme: ScrollbarThemeData(
        thickness: const WidgetStatePropertyAll(8),
        radius: const Radius.circular(8),
        crossAxisMargin: 2,
        mainAxisMargin: 4,
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => p.muted.withValues(alpha: states.contains(WidgetState.hovered) ? 0.55 : 0.3),
        ),
      ),
      tooltipTheme: base.tooltipTheme.copyWith(
        waitDuration: const Duration(milliseconds: 400),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: p.isDark ? p.surfaceSunken : p.ink,
          borderRadius: BorderRadius.circular(Radii.md),
          border: p.isDark ? Border.all(color: p.outline) : null,
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.18), blurRadius: 14, offset: const Offset(0, 6))],
        ),
        textStyle: text.bodySmall?.copyWith(color: p.isDark ? p.ink : Colors.white, fontWeight: FontWeight.w600),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: p.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 8,
        shadowColor: Colors.black.withValues(alpha: 0.25),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.xl), side: BorderSide(color: p.line)),
        textStyle: text.bodyMedium,
      ),
      // Centred in the window at a readable width, not stretched across it.
      dialogTheme: base.dialogTheme.copyWith(
        elevation: 12,
        shadowColor: Colors.black.withValues(alpha: 0.35),
        constraints: const BoxConstraints(minWidth: 380, maxWidth: 560),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.xxl)),
        titleTextStyle: text.titleLarge,
        contentTextStyle: text.bodyLarge?.copyWith(color: p.inkSoft),
      ),
      bottomSheetTheme: base.bottomSheetTheme.copyWith(constraints: const BoxConstraints(maxWidth: 640)),
      snackBarTheme: base.snackBarTheme.copyWith(
        width: 480,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.lg)),
      ),
    );
  }

  /// Sizes for reading at a desk: a little smaller than the phone's, which
  /// are set for arm's length. Headings in the Display cut, a step lighter
  /// than the phone's; each size set as close as Inter likes it, closer the
  /// larger it is.
  static TextTheme _textTheme(TextTheme base) {
    TextStyle? size(TextStyle? style, double fontSize,
            {double? spacing, double? height, FontWeight? weight, bool display = false}) =>
        style?.copyWith(
          fontFamily: display ? WebFonts.display : null,
          fontSize: fontSize,
          letterSpacing: spacing,
          height: height,
          fontWeight: weight,
        );
    return base.copyWith(
      displaySmall: size(base.displaySmall, 36, spacing: -0.7, height: 1.12, weight: FontWeight.w700, display: true),
      headlineMedium: size(base.headlineMedium, 28, spacing: -0.5, height: 1.2, weight: FontWeight.w700, display: true),
      headlineSmall: size(base.headlineSmall, 23, spacing: -0.45, height: 1.25, weight: FontWeight.w700),
      titleLarge: size(base.titleLarge, 19, spacing: -0.3, height: 1.3, weight: FontWeight.w600),
      titleMedium: size(base.titleMedium, 16, spacing: -0.2, height: 1.35, weight: FontWeight.w600),
      titleSmall: size(base.titleSmall, 14.5, spacing: -0.1, height: 1.35),
      bodyLarge: size(base.bodyLarge, 15, spacing: -0.1, height: 1.55),
      bodyMedium: size(base.bodyMedium, 14.5, spacing: -0.1, height: 1.5),
      bodySmall: size(base.bodySmall, 13, height: 1.45),
      labelLarge: size(base.labelLarge, 14),
      labelMedium: size(base.labelMedium, 12.5, spacing: 0),
      labelSmall: size(base.labelSmall, 11.5, spacing: 0.1),
    );
  }
}

/// Pages fade in over the one before, rising the last few pixels into
/// place as they settle; going back, they fade away a little faster.
class _FadeInTransitions extends PageTransitionsBuilder {
  const _FadeInTransitions();

  static final _rise = Tween<Offset>(begin: const Offset(0, 0.012), end: Offset.zero);

  @override
  Duration get transitionDuration => const Duration(milliseconds: 300);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 200);

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(position: _rise.animate(curved), child: child),
    );
  }
}
