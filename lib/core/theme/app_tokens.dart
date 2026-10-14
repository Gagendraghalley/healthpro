import 'package:flutter/material.dart';

/// Spacing on a 4-point scale. Screens use these rather than loose numbers,
/// so gaps read the same everywhere.
abstract final class Space {
  static const xxs = 4.0;
  static const xs = 8.0;
  static const sm = 12.0;
  static const md = 16.0;
  static const lg = 20.0; // the screen's side margin
  static const xl = 24.0;
  static const xxl = 32.0;
  static const xxxl = 40.0;

  /// Between one section of a screen and the next.
  static const section = 28.0;
}

/// Corner radii: tight, like a scoreboard's panels, not soft bubbles. Bigger
/// things are a little rounder: tags < photos < buttons and fields < cards <
/// sheets and the hero.
abstract final class Radii {
  static const sm = 6.0; // tags and price pills inside cards
  static const md = 8.0; // photos, notes
  static const lg = 10.0; // buttons, fields, search box
  static const xl = 12.0; // cards
  static const xxl = 18.0; // bottom sheets, dialogs, the brand panel
  static const pill = 999.0;
}

/// Every status the app shows as a coloured tag, across workers, jobs and
/// grounds. Each has its own colours in [AppPalette.status].
enum StatusTone {
  /// A worker taking work now.
  available,

  /// A worker not taking work now.
  unavailable,

  /// Checked by Kuzu Help (the customer-facing trust seal). Blue, like the
  /// verified tick people know from Facebook and WhatsApp.
  verified,

  /// Waiting on someone: awaiting approval, a booking request, on hold.
  pending,

  /// Done and good: approved, accepted, confirmed, paid.
  approved,

  /// Rejected, not approved, deactivated, cancelled.
  rejected,

  /// A ground's time someone has taken.
  booked,

  /// A ground's time anyone can book.
  free,

  /// A subscription in its last 7 days.
  expiring,

  /// A subscription that has ended.
  ended,
}

/// The colours of one [StatusTone]: [foreground] for its icon and text,
/// [background] behind them, and a soft [border]. Text passes WCAG AA (4.5:1)
/// on [background] and on the card surface, in both modes.
@immutable
class StatusColors {
  final Color foreground;
  final Color background;

  const StatusColors(this.foreground, this.background);

  Color get border => foreground.withValues(alpha: 0.22);
}

/// The app's colours by role, in light and dark. Read them with
/// `context.palette`; widgets that do work in both modes. (AppColors keeps the
/// light values for screens not moved over yet.)
@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  final Brightness brightness;

  // Surfaces, from the screen behind everything to the cards on it.
  final Color canvas; // screen background
  final Color surface; // cards, sheets, fields
  final Color surfaceSunken; // tracks, inset panels, disabled fields
  final Color highlight; // warm wash behind what's waiting: unread, a request to answer
  final Color line; // card edges and dividers
  final Color outline; // field and button edges

  // Text and icons.
  final Color ink; // titles and body text
  final Color inkSoft; // body text under a title
  final Color muted; // secondary text and icons

  // Brand.
  final Color brand; // the one main action on a screen
  final Color onBrand; // text and icons on [brand]
  final Color brandTint; // selected chips, icon tiles, price pills
  final Color onBrandTint; // text on [brandTint]
  final Color accent; // the logo's orange: highlights, never text on white
  final Color heading; // maroon accents for headings (light peach in dark)
  final Color gold; // rating stars and the hero's trim
  final Gradient hero; // the orange-to-maroon roof behind white text
  final Color bar; // the top bars: deep maroon, under white text and icons

  // Fixed meanings.
  final Color success; // accept, paid, confirmed: text, icons, and buttons with onBrand text
  final Color disabled; // unavailable things: greyed icons and dots
  final Color danger;
  final Color onDanger;
  final Color whatsapp; // white text passes AA on it
  final Color heart; // saved workers

  final Map<StatusTone, StatusColors> statuses;

  const AppPalette({
    required this.brightness,
    required this.canvas,
    required this.surface,
    required this.surfaceSunken,
    required this.highlight,
    required this.line,
    required this.outline,
    required this.ink,
    required this.inkSoft,
    required this.muted,
    required this.brand,
    required this.onBrand,
    required this.brandTint,
    required this.onBrandTint,
    required this.accent,
    required this.heading,
    required this.gold,
    required this.hero,
    required this.bar,
    required this.success,
    required this.disabled,
    required this.danger,
    required this.onDanger,
    required this.whatsapp,
    required this.heart,
    required this.statuses,
  });

  StatusColors status(StatusTone tone) => statuses[tone]!;

  bool get isDark => brightness == Brightness.dark;

  /// Scoreboard: white panels on a cool stadium grey, near-black type, deep
  /// maroon bars; the logo's orange only for what to press, gold for winners.
  static const light = AppPalette(
    brightness: Brightness.light,
    canvas: Color(0xFFF2F3F5),
    surface: Color(0xFFFFFFFF),
    surfaceSunken: Color(0xFFE8EAED),
    highlight: Color(0xFFFFF6EC),
    line: Color(0xFFE2E4E8),
    outline: Color(0xFFCBCFD6),
    ink: Color(0xFF15171C),
    inkSoft: Color(0xFF3A3F48),
    muted: Color(0xFF656B76),
    brand: Color(0xFFB8540F),
    onBrand: Color(0xFFFFFFFF),
    brandTint: Color(0xFFFDEBDB),
    onBrandTint: Color(0xFF9A440B),
    accent: Color(0xFFE8761C),
    heading: Color(0xFF6E1F12),
    gold: Color(0xFFF5B82E),
    hero: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFFB8540F), Color(0xFF93391A), Color(0xFF6E1F12)],
      stops: [0, 0.6, 1],
    ),
    bar: Color(0xFF5E1A0F),
    success: Color(0xFF2E7D32),
    disabled: Color(0xFF9E9E9E),
    danger: Color(0xFFC62828),
    onDanger: Color(0xFFFFFFFF),
    whatsapp: Color(0xFF0E7C6E),
    heart: Color(0xFFD64545),
    statuses: {
      StatusTone.available: StatusColors(Color(0xFF17663A), Color(0xFFE6F4EC)),
      StatusTone.unavailable: StatusColors(Color(0xFF5B616B), Color(0xFFEEF0F3)),
      StatusTone.verified: StatusColors(Color(0xFF1558B0), Color(0xFFE8F1FC)),
      StatusTone.pending: StatusColors(Color(0xFF8A5300), Color(0xFFFFF3D6)),
      StatusTone.approved: StatusColors(Color(0xFF17663A), Color(0xFFE6F4EC)),
      StatusTone.rejected: StatusColors(Color(0xFFB42318), Color(0xFFFDECEA)),
      StatusTone.booked: StatusColors(Color(0xFF4A5361), Color(0xFFEEF0F3)),
      StatusTone.free: StatusColors(Color(0xFF17663A), Color(0xFFE6F4EC)),
      StatusTone.expiring: StatusColors(Color(0xFFA34700), Color(0xFFFFEBD9)),
      StatusTone.ended: StatusColors(Color(0xFFB42318), Color(0xFFFDECEA)),
    },
  );

  /// Floodlit night: graphite panels on near-black, maroon-black bars. The
  /// action orange gets lighter and carries dark text.
  static const dark = AppPalette(
    brightness: Brightness.dark,
    canvas: Color(0xFF0E0F12),
    surface: Color(0xFF17191E),
    surfaceSunken: Color(0xFF21242A),
    highlight: Color(0xFF2A1F16),
    line: Color(0xFF2A2D34),
    outline: Color(0xFF41454E),
    ink: Color(0xFFF1F2F4),
    inkSoft: Color(0xFFC8CCD3),
    muted: Color(0xFF969CA7),
    brand: Color(0xFFF2924B),
    onBrand: Color(0xFF2A1305),
    brandTint: Color(0xFF3B2517),
    onBrandTint: Color(0xFFF6B48C),
    accent: Color(0xFFF2924B),
    heading: Color(0xFFF6B48C),
    gold: Color(0xFFF5B82E),
    hero: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFF8E3F0C), Color(0xFF6B2914), Color(0xFF4A140B)],
      stops: [0, 0.6, 1],
    ),
    bar: Color(0xFF2A1410),
    success: Color(0xFF6CCB91),
    disabled: Color(0xFF6E737D),
    danger: Color(0xFFFF8A80),
    onDanger: Color(0xFF2A0A08),
    whatsapp: Color(0xFF0E7C6E),
    heart: Color(0xFFFF7A7A),
    statuses: {
      StatusTone.available: StatusColors(Color(0xFF74D69E), Color(0xFF14301F)),
      StatusTone.unavailable: StatusColors(Color(0xFFB0B6C0), Color(0xFF23262C)),
      StatusTone.verified: StatusColors(Color(0xFF8DBBFF), Color(0xFF15263E)),
      StatusTone.pending: StatusColors(Color(0xFFF3C553), Color(0xFF332606)),
      StatusTone.approved: StatusColors(Color(0xFF74D69E), Color(0xFF14301F)),
      StatusTone.rejected: StatusColors(Color(0xFFFF9187), Color(0xFF3D1613)),
      StatusTone.booked: StatusColors(Color(0xFFB7C0CC), Color(0xFF272C34)),
      StatusTone.free: StatusColors(Color(0xFF74D69E), Color(0xFF14301F)),
      StatusTone.expiring: StatusColors(Color(0xFFFFAB6B), Color(0xFF3A220E)),
      StatusTone.ended: StatusColors(Color(0xFFFF9187), Color(0xFF3D1613)),
    },
  );

  @override
  AppPalette copyWith() => this;

  /// Switches at the halfway point rather than blending every colour: a
  /// theme change is rare, and a blend of the two maps would be meaningless.
  @override
  AppPalette lerp(AppPalette? other, double t) => other == null || t < 0.5 ? this : other;
}

extension AppPaletteOf on BuildContext {
  /// The colours of the current theme, light or dark.
  AppPalette get palette => Theme.of(this).extension<AppPalette>() ?? AppPalette.light;
}
