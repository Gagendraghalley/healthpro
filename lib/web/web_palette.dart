import 'package:flutter/material.dart';

import '../core/theme/app_tokens.dart';

/// The app's colours as the website wears them: the same orange and maroon,
/// lighter, on airy warm whites with hairline edges, so the brand's orange
/// is kept for what to press and what is chosen. Every role keeps its
/// meaning (AppPalette), so the app's screens read the same here.
abstract final class WebPalette {
  static const light = AppPalette(
    brightness: Brightness.light,
    canvas: Color(0xFFFCFAF7),
    surface: Color(0xFFFFFFFF),
    surfaceSunken: Color(0xFFF6F2ED),
    highlight: Color(0xFFFFF7EF),
    line: Color(0xFFF0EAE2),
    outline: Color(0xFFE3DCD2),
    ink: Color(0xFF221C17),
    inkSoft: Color(0xFF4C453E),
    muted: Color(0xFF7B746B),
    brand: Color(0xFFC2550E),
    onBrand: Color(0xFFFFFFFF),
    brandTint: Color(0xFFFFF1E5),
    onBrandTint: Color(0xFF9A4209),
    accent: Color(0xFFF08A24),
    heading: Color(0xFF8A2E14),
    gold: Color(0xFFF5B82E),
    hero: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFFF29438), Color(0xFFDD6A1C), Color(0xFFBF4A17)],
      stops: [0, 0.55, 1],
    ),
    bar: Color(0xFF8A2E14),
    success: Color(0xFF237A3B),
    disabled: Color(0xFFA39C93),
    danger: Color(0xFFC62828),
    onDanger: Color(0xFFFFFFFF),
    whatsapp: Color(0xFF0E7C6E),
    heart: Color(0xFFD64545),
    statuses: {
      StatusTone.available: StatusColors(Color(0xFF17663A), Color(0xFFE9F6EE)),
      StatusTone.unavailable: StatusColors(Color(0xFF5E5850), Color(0xFFF3F0EC)),
      StatusTone.verified: StatusColors(Color(0xFF1558B0), Color(0xFFECF3FD)),
      StatusTone.pending: StatusColors(Color(0xFF8A5300), Color(0xFFFFF5DE)),
      StatusTone.approved: StatusColors(Color(0xFF17663A), Color(0xFFE9F6EE)),
      StatusTone.rejected: StatusColors(Color(0xFFB42318), Color(0xFFFDEEEC)),
      StatusTone.booked: StatusColors(Color(0xFF4F4A43), Color(0xFFF3F0EC)),
      StatusTone.free: StatusColors(Color(0xFF17663A), Color(0xFFE9F6EE)),
      StatusTone.expiring: StatusColors(Color(0xFFA34700), Color(0xFFFFEFE0)),
      StatusTone.ended: StatusColors(Color(0xFFB42318), Color(0xFFFDEEEC)),
    },
  );

  static const dark = AppPalette(
    brightness: Brightness.dark,
    canvas: Color(0xFF0F0E0D),
    surface: Color(0xFF181715),
    surfaceSunken: Color(0xFF211F1D),
    highlight: Color(0xFF2A1F16),
    line: Color(0xFF2A2825),
    outline: Color(0xFF3D3A36),
    ink: Color(0xFFF3F1EE),
    inkSoft: Color(0xFFCBC6BF),
    muted: Color(0xFF9A948B),
    brand: Color(0xFFF2924B),
    onBrand: Color(0xFF2A1305),
    brandTint: Color(0xFF34231A),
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
    disabled: Color(0xFF6E6A64),
    danger: Color(0xFFFF8A80),
    onDanger: Color(0xFF2A0A08),
    whatsapp: Color(0xFF0E7C6E),
    heart: Color(0xFFFF7A7A),
    statuses: {
      StatusTone.available: StatusColors(Color(0xFF74D69E), Color(0xFF15291D)),
      StatusTone.unavailable: StatusColors(Color(0xFFB5AFA6), Color(0xFF24221F)),
      StatusTone.verified: StatusColors(Color(0xFF8DBBFF), Color(0xFF16243A)),
      StatusTone.pending: StatusColors(Color(0xFFF3C553), Color(0xFF302408)),
      StatusTone.approved: StatusColors(Color(0xFF74D69E), Color(0xFF15291D)),
      StatusTone.rejected: StatusColors(Color(0xFFFF9187), Color(0xFF381614)),
      StatusTone.booked: StatusColors(Color(0xFFBDB6AC), Color(0xFF272522)),
      StatusTone.free: StatusColors(Color(0xFF74D69E), Color(0xFF15291D)),
      StatusTone.expiring: StatusColors(Color(0xFFFFAB6B), Color(0xFF36210F)),
      StatusTone.ended: StatusColors(Color(0xFFFF9187), Color(0xFF381614)),
    },
  );
}

/// The website's night: the deep maroon-black, lit by the logo's orange and
/// the hero's gold, behind its boldest panels (WebNightPanel): the landing
/// page's top, its tournaments and last call, log in's brand side and the
/// home's greeting. The same in light and dark mode, so white is always the
/// text on it.
abstract final class WebNight {
  static const top = Color(0xFF2C0F08);
  static const middle = Color(0xFF1C0A06);
  static const bottom = Color(0xFF110604);

  static const background = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [top, middle, bottom],
    stops: [0, 0.5, 1],
  );

  static const ink = Color(0xFFFFFFFF);
  static const inkSoft = Color(0xE6FFF7F1); // body text
  static const muted = Color(0xB3F2DDD0); // quieter text
  static const line = Color(0x1FFFFFFF); // hairlines and glass edges
  static const glass = Color(0x0FFFFFFF); // frosted panels on the night

  static const ember = Color(0xFFF08A24); // the orange glow
  static const flame = Color(0xFFE2581C); // the red end of the glow
  static const gold = Color(0xFFF5B82E);
  static const goldLight = Color(0xFFFFD98A);

  /// Headlines' second line, gold catching into the brand's orange.
  static const headline = [goldLight, Color(0xFFF7A443), Color(0xFFEB6B2A)];
}
