import 'package:flutter/material.dart';

import 'brand.dart';
import 'theme_colors.dart';

/// Light mode: the Welcome page's look across the whole app (LightColors,
/// WelcomeColors): white cards with warm sand edges on the new logo's cream,
/// its navy for buttons, its cross's blue for the main action, focus and
/// what's active, its gold for highlights; buttons and chips as the Welcome
/// page's pills. Dark mode: frosted glass on navy, with orange. Both are the
/// colours they pick in Account -> Appearance ([ThemeColors]); Health Pro's
/// own until then.
abstract final class AppTheme {
  static ThemeData get light => lightWith(ThemeColors.standard);

  static ThemeData get dark => darkWith(ThemeColors.standard);

  static ThemeData lightWith(ThemeColors picked) {
    final main = picked.primary;
    final accent = picked.accent;
    // Health Pro's own blue keeps the Welcome page's gold highlights and gold light.
    final own = main == ThemePalette.brand;
    return _build(
        Brand.light.copyWith(
          accent: main.light,
          accentText: main.text,
          highlight: own ? WelcomeColors.gold : (main == ThemePalette.orange ? BrandColors.orange : main.light),
          glowB: own ? null : main.light.withAlpha(0x08),
        ),
        // Every role set by hand: a scheme from the seed alone tints the
        // surfaces lilac, which fights the cream and navy.
        ColorScheme.fromSeed(
          seedColor: WelcomeColors.navy,
          primary: accent.light,
          onPrimary: Colors.white,
          primaryContainer: accent.tint,
          onPrimaryContainer: accent.onTint,
          secondary: main.light,
          onSecondary: Colors.white,
          secondaryContainer: main.tint,
          onSecondaryContainer: main.onTint,
          tertiary: WelcomeColors.blue,
          onTertiary: Colors.white,
          tertiaryContainer: WelcomeColors.blueSoft,
          onTertiaryContainer: const Color(0xFF17467F),
          error: LightColors.danger,
          onError: Colors.white,
          errorContainer: const Color(0xFFFDECEC),
          onErrorContainer: const Color(0xFF8E1F1F),
          surface: LightColors.card,
          onSurface: LightColors.ink,
          onSurfaceVariant: LightColors.muted,
          // Cool mint greys, as the pages are (the old cream theme's sand is gone).
          surfaceDim: const Color(0xFFE2EBE4),
          surfaceBright: LightColors.card,
          surfaceContainerLowest: LightColors.card,
          surfaceContainerLow: WelcomeColors.paper,
          surfaceContainer: WelcomeColors.pale,
          surfaceContainerHigh: LightColors.backgroundAlt,
          surfaceContainerHighest: const Color(0xFFE2EBE4),
          outline: const Color(0xFFAEC2B4),
          outlineVariant: LightColors.border,
          inverseSurface: LightColors.ink,
          onInverseSurface: LightColors.background,
          inversePrimary: main == ThemePalette.orange ? const Color(0xFFFFB27A) : Color.lerp(main.light, Colors.white, 0.45),
          surfaceTint: Colors.transparent,
        ),
      );
  }

  static ThemeData darkWith(ThemeColors picked) {
    final main = picked.primary;
    final accent = picked.accent;
    // Navy and Health Pro's blue keep the seed's own containers, as the dark
    // theme always had.
    final ownAccent = accent != ThemePalette.navy && accent != ThemePalette.brandBlue;
    return _build(
        Brand.dark.copyWith(
          accent: main.dark,
          accentText: main.dark,
          highlight: main.dark,
          glowB: main.dark.withAlpha(0x1F),
        ),
        ColorScheme.fromSeed(
          seedColor: BrandColors.navy,
          brightness: Brightness.dark,
          primary: main.dark,
          onPrimary: BrandColors.navy,
          secondary: accent.dark,
          onSecondary: BrandColors.navy,
          secondaryContainer: ownAccent ? Color.lerp(BrandColors.slateNavy, accent.dark, 0.3) : null,
          onSecondaryContainer: ownAccent ? Color.lerp(accent.dark, Colors.white, 0.6) : null,
          tertiary: const Color(0xFF7FB0F5),
          surface: BrandColors.slateNavy,
        ),
      );
  }

  /// Health Pro's own light theme, whatever colours they picked (WelcomeTheme):
  /// the Welcome page and the pages a visitor meets after it always show it.
  static final ThemeData welcome = lightWith(ThemeColors.standard);

  static ThemeData _build(Brand brand, ColorScheme colors) {
    // What follows `light ?` is the light theme's own; the other side is what
    // the dark theme has always had, so it stays as it is.
    final light = colors.brightness == Brightness.light;
    final radius = BorderRadius.circular(16);
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: colors,
      fontFamily: brandFont,
      scaffoldBackgroundColor: brand.background,
      extensions: [brand],
      // Pages fade in and rise a little, on every platform: moving between
      // services and pages feels like one app.
      pageTransitionsTheme: const PageTransitionsTheme(builders: {
        TargetPlatform.android: SoftRiseTransitionsBuilder(),
        TargetPlatform.iOS: SoftRiseTransitionsBuilder(),
        TargetPlatform.macOS: SoftRiseTransitionsBuilder(),
        TargetPlatform.windows: SoftRiseTransitionsBuilder(),
        TargetPlatform.linux: SoftRiseTransitionsBuilder(),
        TargetPlatform.fuchsia: SoftRiseTransitionsBuilder(),
      }),
    );
    OutlineInputBorder field(Color color, [double width = 1]) =>
        OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: color, width: width));
    bool on(Set<WidgetState> states) => states.contains(WidgetState.selected);
    // Bar icons a little quieter than the title, in the light.
    const barIcons = IconThemeData(color: Color(0xFF4F5566));
    // Fewer, calmer weights read as finished: headings bold (700) in Inter
    // Display and drawn a little tighter as they grow, body text a touch
    // tighter as Inter's own guide sets it (Material's +0.25 to +0.5 reads
    // airy), labels semibold.
    TextStyle? heading(TextStyle? style, double tracking) =>
        style?.copyWith(fontFamily: displayFont, fontWeight: FontWeight.w700, letterSpacing: tracking, height: 1.2);
    final type = base.textTheme;
    const buttonText = TextStyle(fontFamily: brandFont, fontWeight: FontWeight.w600, fontSize: 15, letterSpacing: 0.1);
    // The Welcome page's pills for buttons and chips, in the light.
    final OutlinedBorder buttonShape = light ? const StadiumBorder() : RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
    return base.copyWith(
      textTheme: type.copyWith(
        displayLarge: heading(type.displayLarge, -0.6),
        displayMedium: heading(type.displayMedium, -0.5),
        displaySmall: heading(type.displaySmall, -0.4),
        headlineLarge: heading(type.headlineLarge, -0.3),
        headlineMedium: heading(type.headlineMedium, -0.25),
        headlineSmall: heading(type.headlineSmall, -0.2),
        titleLarge: heading(type.titleLarge, -0.15),
        titleMedium: type.titleMedium?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.1),
        titleSmall: type.titleSmall?.copyWith(fontWeight: FontWeight.w600, letterSpacing: 0),
        bodyLarge: type.bodyLarge?.copyWith(letterSpacing: -0.15),
        bodyMedium: type.bodyMedium?.copyWith(letterSpacing: -0.08),
        bodySmall: type.bodySmall?.copyWith(letterSpacing: 0),
        labelLarge: type.labelLarge?.copyWith(fontWeight: FontWeight.w600, letterSpacing: 0.1),
        labelMedium: type.labelMedium?.copyWith(fontWeight: FontWeight.w600, letterSpacing: 0.2),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        foregroundColor: colors.onSurface,
        iconTheme: light ? barIcons : null,
        actionsIconTheme: light ? barIcons : null,
        titleTextStyle: heading(type.titleLarge, -0.15)?.copyWith(color: colors.onSurface),
      ),
      cardTheme: CardThemeData(
        color: brand.card,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: radius, side: BorderSide(color: brand.glassBorder)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 48),
          padding: const EdgeInsets.symmetric(horizontal: 22),
          shape: buttonShape,
          textStyle: buttonText,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 48),
          padding: const EdgeInsets.symmetric(horizontal: 22),
          shape: buttonShape,
          // White on the grey page, so it reads as a button and not a hole.
          backgroundColor: light ? LightColors.card : null,
          side: BorderSide(color: brand.fieldBorder),
          textStyle: buttonText,
        ),
      ),
      textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(textStyle: buttonText)),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: brand.card,
        border: field(brand.fieldBorder),
        enabledBorder: field(brand.fieldBorder),
        // Light: orange where they're typing, as on the sign-in card.
        focusedBorder: light ? field(brand.accent, 1.6) : field(colors.primary, 2),
        hintStyle: light ? const TextStyle(color: Color(0xFF98A2B3)) : null,
        prefixIconColor: light ? brand.muted : null,
        suffixIconColor: light ? brand.muted : null,
        floatingLabelStyle: light
            ? WidgetStateTextStyle.resolveWith((states) => TextStyle(
                  color: states.contains(WidgetState.error)
                      ? colors.error
                      : states.contains(WidgetState.focused)
                          ? brand.accentText
                          : brand.muted,
                ))
            : null,
        // 48 tall, as the buttons are, so a field and the buttons beside it line up.
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      ),
      chipTheme: base.chipTheme.copyWith(
        shape: light ? const StadiumBorder() : RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        side: light
            ? WidgetStateBorderSide.resolveWith((states) =>
                BorderSide(color: on(states) ? brand.accent.withValues(alpha: 0.45) : brand.fieldBorder))
            : BorderSide(color: brand.glassBorder),
        backgroundColor: light ? LightColors.card : null,
        checkmarkColor: light ? colors.onSecondaryContainer : null,
      ),
      segmentedButtonTheme: light
          ? SegmentedButtonThemeData(
              style: SegmentedButton.styleFrom(
                backgroundColor: LightColors.card,
                foregroundColor: brand.body,
                selectedBackgroundColor: colors.secondaryContainer,
                selectedForegroundColor: colors.onSecondaryContainer,
                side: BorderSide(color: brand.fieldBorder),
              ),
            )
          : base.segmentedButtonTheme,
      switchTheme: light
          ? SwitchThemeData(
              trackColor: WidgetStateProperty.resolveWith((s) => on(s) ? brand.accent : colors.surfaceContainerHighest),
              thumbColor: WidgetStateProperty.resolveWith((s) => on(s) ? Colors.white : const Color(0xFF98AA9E)),
              trackOutlineColor: WidgetStateProperty.resolveWith((s) => on(s) ? Colors.transparent : brand.fieldBorder),
            )
          : base.switchTheme,
      checkboxTheme: light
          ? CheckboxThemeData(
              fillColor: WidgetStateProperty.resolveWith((s) => on(s) ? brand.accent : null),
              checkColor: const WidgetStatePropertyAll(Colors.white),
              side: const BorderSide(color: Color(0xFFAEC2B4), width: 1.6),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
            )
          : base.checkboxTheme,
      progressIndicatorTheme: light
          ? ProgressIndicatorThemeData(color: brand.accent, linearTrackColor: brand.surfaceAlt)
          : base.progressIndicatorTheme,
      listTileTheme: const ListTileThemeData(contentPadding: EdgeInsets.symmetric(horizontal: 16)),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: light ? const Color(0xFFCFDDD3) : null,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        shadowColor: light ? LightColors.navy.withValues(alpha: 0.35) : null,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: light ? BorderSide(color: brand.glassBorder) : BorderSide.none,
        ),
      ),
      datePickerTheme: light
          ? DatePickerThemeData(
              backgroundColor: LightColors.card,
              surfaceTintColor: Colors.transparent,
              headerForegroundColor: brand.ink,
              dividerColor: brand.glassBorder,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            )
          : base.datePickerTheme,
      drawerTheme: light
          ? const DrawerThemeData(backgroundColor: LightColors.card, surfaceTintColor: Colors.transparent)
          : base.drawerTheme,
      menuTheme: light
          ? MenuThemeData(
              style: MenuStyle(
                backgroundColor: const WidgetStatePropertyAll(LightColors.card),
                surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
                elevation: const WidgetStatePropertyAll(8),
                shadowColor: WidgetStatePropertyAll(LightColors.navy.withValues(alpha: 0.3)),
                side: WidgetStatePropertyAll(BorderSide(color: brand.glassBorder)),
              ),
            )
          : base.menuTheme,
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        elevation: 6,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        contentTextStyle: const TextStyle(fontFamily: brandFont, fontWeight: FontWeight.w600, color: Colors.white),
      ),
      tooltipTheme: TooltipThemeData(
        waitDuration: const Duration(milliseconds: 350),
        decoration: BoxDecoration(color: BrandColors.night.withValues(alpha: 0.92), borderRadius: BorderRadius.circular(8)),
        textStyle: const TextStyle(fontFamily: brandFont, color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: colors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 8,
        shadowColor: light ? LightColors.navy.withValues(alpha: 0.3) : null,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: brand.glassBorder)),
      ),
      dividerTheme: DividerThemeData(color: brand.glassBorder, space: 1),
      // Thin and quiet in the light, a little firmer under the mouse.
      scrollbarTheme: light
          ? ScrollbarThemeData(
              thickness: const WidgetStatePropertyAll(6),
              radius: const Radius.circular(6),
              thumbColor: WidgetStateProperty.resolveWith((s) => LightColors.muted
                  .withValues(alpha: s.contains(WidgetState.hovered) || s.contains(WidgetState.dragged) ? 0.45 : 0.28)),
            )
          : base.scrollbarTheme,
    );
  }
}

/// A page comes in by fading and rising 12 pixels; the page under it stays
/// put. Short (260 ms), so it reads as smooth rather than slow.
class SoftRiseTransitionsBuilder extends PageTransitionsBuilder {
  const SoftRiseTransitionsBuilder();

  @override
  Duration get transitionDuration => const Duration(milliseconds: 260);

  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context, Animation<double> animation,
      Animation<double> secondaryAnimation, Widget child) {
    final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween<Offset>(begin: const Offset(0, 0.015), end: Offset.zero).animate(curved),
        child: child,
      ),
    );
  }
}
