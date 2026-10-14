import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_tokens.dart';

/// Large text and big tap targets for users less comfortable with apps.
/// A scoreboard look: deep maroon bars with a gold rule, white panels with
/// tight corners on a stadium grey, set in Plus Jakarta Sans with Jomolhari's
/// letters for Dzongkha (assets/fonts/).
/// Both modes are built from an [AppPalette]; widgets read it with
/// `context.palette`.
class AppTheme {
  static const fontFamily = 'PlusJakartaSans';

  /// Dzongkha (Tibetan script), which Plus Jakarta Sans doesn't have: the
  /// Bhutanese-style letters of Jomolhari, bundled. Every style falls back to
  /// it, so Dzongkha looks the same on every phone, old Androids included.
  /// It has one weight; bold Dzongkha is drawn by the phone from it.
  static const dzongkhaFont = 'KuzuDzongkha';

  static ThemeData get light => _build(AppPalette.light);
  static ThemeData get dark => _build(AppPalette.dark);

  /// The same theme on other colours, and in another typeface [font] that
  /// falls back to [fallback] (the web's, lib/web/web_theme.dart).
  static ThemeData fromPalette(AppPalette palette,
          {String font = fontFamily, List<String> fallback = const [dzongkhaFont]}) =>
      _build(palette, font: font, fallback: fallback);

  /// For text that may be in Dzongkha: its stacked letters reach well above
  /// and below Latin ones, so lines need more room or they touch.
  static TextStyle dzongkha(TextStyle? base) => (base ?? const TextStyle()).copyWith(height: 1.75);

  static ThemeData _build(AppPalette p, {String font = fontFamily, List<String> fallback = const [dzongkhaFont]}) {
    final isDark = p.isDark;
    final colors = ColorScheme.fromSeed(
      seedColor: p.accent,
      brightness: p.brightness,
      primary: p.brand,
      onPrimary: p.onBrand,
      primaryContainer: p.brandTint,
      onPrimaryContainer: p.onBrandTint,
      secondary: p.heading,
      secondaryContainer: p.brandTint,
      onSecondaryContainer: p.onBrandTint,
      tertiary: p.gold,
      surface: p.surface,
      onSurface: p.ink,
      onSurfaceVariant: p.muted,
      surfaceContainerLowest: p.surface,
      surfaceContainerLow: Color.alphaBlend(p.canvas.withValues(alpha: 0.35), p.surface),
      surfaceContainer: Color.alphaBlend(p.canvas.withValues(alpha: 0.6), p.surface),
      surfaceContainerHigh: p.canvas,
      surfaceContainerHighest: p.surfaceSunken,
      outline: p.outline,
      outlineVariant: p.line,
      error: p.danger,
      onError: p.onDanger,
    );

    final base = ThemeData(
      useMaterial3: true,
      colorScheme: colors,
      fontFamily: font,
      fontFamilyFallback: fallback,
      extensions: [p],
    );
    final text = _textTheme(base.textTheme, p);
    final button = text.labelLarge!.copyWith(fontSize: 16, fontWeight: FontWeight.w700, letterSpacing: 0.1);
    final shapeLg = RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.lg));

    return base.copyWith(
      textTheme: text,
      scaffoldBackgroundColor: p.canvas,
      canvasColor: p.surface,
      dividerColor: p.line,
      iconTheme: IconThemeData(color: p.ink),
      // Deep maroon bars, bold titles to the left, and a gold
      // rule under them like the trim under a dzong's roof. White on them,
      // and white status bar icons.
      appBarTheme: AppBarTheme(
        centerTitle: false,
        backgroundColor: p.bar,
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        shape: Border(bottom: BorderSide(color: p.gold.withValues(alpha: 0.9), width: 2)),
        titleTextStyle: text.titleMedium!.copyWith(
          fontSize: 19,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.3,
          color: Colors.white,
        ),
        iconTheme: const IconThemeData(color: Colors.white),
        actionsIconTheme: const IconThemeData(color: Colors.white),
        actionsPadding: const EdgeInsets.only(right: 8),
        systemOverlayStyle: SystemUiOverlayStyle.light.copyWith(statusBarColor: Colors.transparent),
      ),
      // Flat panels with a hairline edge and tight corners, clipped so
      // ripples stay inside them.
      cardTheme: CardThemeData(
        elevation: 0,
        margin: EdgeInsets.zero,
        color: p.surface,
        surfaceTintColor: Colors.transparent,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.xl),
          side: BorderSide(color: p.line),
        ),
      ),
      dividerTheme: DividerThemeData(color: p.line, space: 1, thickness: 1),
      // One filled button per screen: the action that matters most.
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(54),
          padding: const EdgeInsets.symmetric(horizontal: Space.lg),
          shape: shapeLg,
          textStyle: button,
          elevation: 0,
          disabledBackgroundColor: p.surfaceSunken,
          disabledForegroundColor: p.muted,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 48),
          padding: const EdgeInsets.symmetric(horizontal: 18),
          shape: shapeLg,
          textStyle: button,
          backgroundColor: p.surface,
          foregroundColor: p.brand,
          side: BorderSide(color: p.outline, width: 1.2),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 44),
          shape: shapeLg,
          foregroundColor: p.brand,
          textStyle: button.copyWith(fontSize: 15.5),
        ),
      ),
      // The soft, tinted button: Retry, and second actions beside a filled one.
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          minimumSize: const Size.fromHeight(52),
          shape: shapeLg,
          textStyle: button,
          elevation: 0,
          backgroundColor: p.brandTint,
          foregroundColor: p.onBrandTint,
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: p.brand,
        foregroundColor: p.onBrand,
        elevation: 2,
        highlightElevation: 4,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.lg)),
        extendedTextStyle: button,
      ),
      // Filled fields with a soft edge that turns orange while typing.
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: WidgetStateColor.resolveWith(
          (states) => states.contains(WidgetState.disabled) ? p.surfaceSunken : p.surface,
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: 18),
        border: _inputBorder(p.outline),
        enabledBorder: _inputBorder(p.outline),
        disabledBorder: _inputBorder(p.line),
        focusedBorder: _inputBorder(p.brand, width: 1.8),
        errorBorder: _inputBorder(p.danger),
        focusedErrorBorder: _inputBorder(p.danger, width: 1.8),
        labelStyle: text.bodyLarge!.copyWith(color: p.muted),
        floatingLabelStyle: WidgetStateTextStyle.resolveWith(
          (states) => text.bodyLarge!.copyWith(
            fontWeight: FontWeight.w600,
            color: states.contains(WidgetState.error)
                ? p.danger
                : states.contains(WidgetState.focused)
                    ? p.brand
                    : p.muted,
          ),
        ),
        hintStyle: text.bodyLarge!.copyWith(color: p.muted.withValues(alpha: 0.8)),
        helperStyle: text.bodySmall!.copyWith(color: p.muted),
        errorStyle: text.bodySmall!.copyWith(color: p.danger, fontWeight: FontWeight.w600),
        prefixIconColor: p.muted,
        suffixIconColor: p.muted,
        prefixStyle: text.bodyLarge!.copyWith(color: p.inkSoft, fontWeight: FontWeight.w600),
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: p.brand,
        selectionColor: p.accent.withValues(alpha: 0.3),
        selectionHandleColor: p.brand,
      ),
      // Grey for chevrons and menus; leading icons bring their own colour
      // (IconTile, CategoryIcon).
      listTileTheme: ListTileThemeData(
        iconColor: p.muted,
        textColor: p.ink,
        titleTextStyle: text.bodyLarge!.copyWith(fontWeight: FontWeight.w600, height: 1.3),
        subtitleTextStyle: text.bodyMedium!.copyWith(fontSize: 14.5, color: p.muted, height: 1.4),
        leadingAndTrailingTextStyle: text.bodyMedium!.copyWith(fontSize: 14, color: p.muted),
        contentPadding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: 2),
        minVerticalPadding: 12,
        horizontalTitleGap: 14,
        selectedColor: p.brand,
      ),
      // Filters: white tabs with tight corners that turn the brand tint, with
      // a checkmark, when on.
      chipTheme: ChipThemeData(
        backgroundColor: p.surface,
        selectedColor: p.brandTint,
        checkmarkColor: p.onBrandTint,
        // Chips resolve only the label's colour by state, not a whole
        // state-dependent style (that one draws no text at all).
        labelStyle: text.labelLarge!.copyWith(
          color: WidgetStateColor.resolveWith(
            (states) => states.contains(WidgetState.selected) ? p.onBrandTint : p.ink,
          ),
        ),
        side: WidgetStateBorderSide.resolveWith(
          (states) => BorderSide(
            color: states.contains(WidgetState.selected) ? p.brand : p.outline,
            width: 1.2,
          ),
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.md)),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(Size(0, 48)),
          textStyle: WidgetStatePropertyAll(text.labelLarge!.copyWith(fontWeight: FontWeight.w700)),
          shape: WidgetStatePropertyAll(shapeLg),
          side: WidgetStatePropertyAll(BorderSide(color: p.outline, width: 1.2)),
          backgroundColor: WidgetStateColor.resolveWith(
            (states) => states.contains(WidgetState.selected) ? p.brand : p.surface,
          ),
          foregroundColor: WidgetStateColor.resolveWith(
            (states) => states.contains(WidgetState.selected) ? p.onBrand : p.inkSoft,
          ),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateColor.resolveWith(
          (states) => states.contains(WidgetState.selected) ? p.onBrand : p.muted,
        ),
        trackOutlineColor: WidgetStateColor.resolveWith(
          (states) => states.contains(WidgetState.selected) ? Colors.transparent : p.outline,
        ),
      ),
      checkboxTheme: CheckboxThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
        side: BorderSide(color: p.outline, width: 1.6),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: p.brand,
        linearTrackColor: p.surfaceSunken,
      ),
      badgeTheme: BadgeThemeData(
        backgroundColor: p.danger,
        textColor: p.onDanger,
        textStyle: text.labelSmall!.copyWith(fontWeight: FontWeight.w800),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: p.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.xxl)),
        titleTextStyle: text.titleLarge!.copyWith(fontWeight: FontWeight.w800),
        contentTextStyle: text.bodyLarge!.copyWith(color: p.inkSoft),
        actionsPadding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.lg),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: p.surface,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: p.surface,
        modalBarrierColor: Colors.black.withValues(alpha: isDark ? 0.6 : 0.45),
        dragHandleColor: p.outline,
        dragHandleSize: const Size(44, 5),
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.xxl))),
      ),
      // Dark ink in light mode, a raised warm surface in dark mode.
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isDark ? p.surfaceSunken : p.ink,
        contentTextStyle: text.bodyMedium!.copyWith(color: isDark ? p.ink : Colors.white, fontWeight: FontWeight.w500),
        actionTextColor: p.gold,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.md)),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: isDark ? p.surfaceSunken : p.ink,
          borderRadius: BorderRadius.circular(8),
        ),
        textStyle: text.bodySmall!.copyWith(color: isDark ? p.ink : Colors.white),
      ),
    );
  }

  /// Tighter, heavier headings and roomy body text, in the palette's ink.
  /// Body sizes stay at 16: many users read at arm's length on mid-range phones.
  static TextTheme _textTheme(TextTheme base, AppPalette p) {
    TextStyle style(TextStyle? from, double size, FontWeight weight, {double spacing = 0, double? height}) =>
        from!.copyWith(
          fontSize: size,
          fontWeight: weight,
          letterSpacing: spacing,
          height: height,
          // Extra line room splits evenly above and below, so mixed English
          // and Dzongkha lines stay centred.
          leadingDistribution: TextLeadingDistribution.even,
        );

    return base
        .copyWith(
          displaySmall: style(base.displaySmall, 34, FontWeight.w800, spacing: -0.8, height: 1.15),
          headlineMedium: style(base.headlineMedium, 28, FontWeight.w800, spacing: -0.6, height: 1.2),
          headlineSmall: style(base.headlineSmall, 24, FontWeight.w800, spacing: -0.5, height: 1.25),
          titleLarge: style(base.titleLarge, 20, FontWeight.w700, spacing: -0.3, height: 1.3),
          titleMedium: style(base.titleMedium, 17, FontWeight.w700, spacing: -0.2, height: 1.35),
          titleSmall: style(base.titleSmall, 15, FontWeight.w600, spacing: -0.1, height: 1.35),
          bodyLarge: style(base.bodyLarge, 16, FontWeight.w400, height: 1.5),
          bodyMedium: style(base.bodyMedium, 16, FontWeight.w400, height: 1.45),
          bodySmall: style(base.bodySmall, 13.5, FontWeight.w500, height: 1.4),
          labelLarge: style(base.labelLarge, 15, FontWeight.w600),
          labelMedium: style(base.labelMedium, 13, FontWeight.w600, spacing: 0.1),
          labelSmall: style(base.labelSmall, 12, FontWeight.w600, spacing: 0.2),
        )
        .apply(bodyColor: p.ink, displayColor: p.ink);
  }

  static OutlineInputBorder _inputBorder(Color color, {double width = 1.2}) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(Radii.lg),
        borderSide: BorderSide(color: color, width: width),
      );
}
