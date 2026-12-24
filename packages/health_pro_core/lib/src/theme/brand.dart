import 'package:flutter/material.dart';

/// The platform's typeface, Inter (this package's pubspec): every service's
/// pages, through the theme. Bold (700) is its heaviest; 800 draws as Bold.
const brandFont = 'packages/health_pro_core/Inter';

/// Headings and big figures, 18 px and up: Inter Display, Inter drawn for large
/// sizes (SemiBold and Bold; 800 draws as Bold). It is set tighter by design, so
/// it takes half the negative letter spacing Inter would.
const displayFont = 'packages/health_pro_core/InterDisplay';

/// The serif of the welcome page's section headings, as the green theme's
/// design has them: Source Serif 4 Semibold (this package's pubspec).
const serifFont = 'packages/health_pro_core/SourceSerif4';

/// The welcome page's accent words (a few words of a heading, in italic):
/// Instrument Serif Italic (this package's pubspec). Set it with
/// FontStyle.italic, at about 1.12 times the words around it.
const accentSerifFont = 'packages/health_pro_core/InstrumentSerif';

/// Health Pro's brand colours.
abstract final class BrandColors {
  static const navy = Color(0xFF0B1530);
  static const slateNavy = Color(0xFF151F35);
  static const orange = Color(0xFFFF790F);
  static const orangeText = Color(0xFFB54708);
  static const blue = Color(0xFF1F6FD6);
  static const green = Color(0xFF1B8A4B);
  static const amber = Color(0xFFB7791F);
  static const red = Color(0xFFC62828);
  static const mutedSlate = Color(0xFF94A3B8);

  /// The deep navy of the side menu and the splash screen, top to bottom.
  static const midnight = navy;
  static const night = Color(0xFF080F20);
}

/// The light theme's own palette, the Welcome page's look across the whole
/// app (WelcomeColors): white cards on the green logo's mint-white, a green
/// ink, soft green edges. The dark theme keeps [BrandColors].
abstract final class LightColors {
  /// Behind every page, and a step deeper for bands and wells.
  static const background = cream;
  static const backgroundAlt = Color(0xFFE4EDDF);

  /// Cards, fields, dialogs.
  static const card = Color(0xFFFFFFFF);

  /// Headings and most text; quieter text.
  static const ink = WelcomeColors.ink;
  static const body = WelcomeColors.body;
  static const muted = WelcomeColors.muted;

  /// The brand's navy (filled buttons) and orange (main actions, what's
  /// active).
  static const navy = Color(0xFF142B52);
  static const orange = Color(0xFFF97316);

  /// Orange that reads as text on white (a focused field's label).
  static const orangeText = Color(0xFFC2410C);

  /// The old logo's green (its heart and "Pro") and blue (its heart and
  /// "Health"): Health Pro's own colours before the new logo's (ThemePalette).
  static const logoGreen = Color(0xFF2BA84A);
  static const logoBlue = Color(0xFF0B4F7E);

  /// The logo's green, deep enough to read as text on white.
  static const logoGreenText = Color(0xFF137A43);

  /// The green theme's colours, from the user's forest-green design (4 Dec
  /// 2026, second version): a deep forest green for the frame (icons, dark
  /// buttons; the names are the navy logo's) and its deepest shade (the
  /// footer), a fresh leaf green for the highlights (ticks), the forest green
  /// of the main buttons for what can be pressed, and a near-white paper with
  /// a breath of mint: the welcome page's look.
  static const logoNavy = Color(0xFF145A37);
  static const logoNavyDeep = Color(0xFF013527);
  static const logoGold = Color(0xFF2EAE52);
  static const logoCrossBlue = Color(0xFF0A7A43);
  static const cream = Color(0xFFF7FAF8);

  /// The leaf green, deep enough to read as text on the mint-white.
  static const logoGoldText = Color(0xFF1F7A3C);

  /// The teal of the green logo's 'Pro' (the flat logo, HealthProLogo).
  static const logoTeal = Color(0xFF2196A2);

  /// Card edges and rules; a field's edge, a little firmer (soft green, as
  /// the Welcome page's lines).
  static const border = Color(0xFFD8E4D9);
  static const fieldBorder = WelcomeColors.fieldLine;

  static const success = Color(0xFF159B72);
  static const warning = Color(0xFFD99019);
  static const danger = Color(0xFFDC4545);
}

/// The welcome page's look, from the user's forest-green design: deep forest
/// green is the frame (still named navy) and what can be pressed (main
/// buttons, arrows, focus; still named blue), "Stronger body." running from
/// the deepest green into it, a fresh leaf green the highlights (ticks; still
/// named gold), all on a near-white paper (still named cream). The Welcome page, sign in and sign up, and Find services
/// (WelcomeTheme).
abstract final class WelcomeColors {
  static const cream = LightColors.cream;
  static const navy = LightColors.logoNavy;
  static const navyDeep = LightColors.logoNavyDeep;
  static const gold = LightColors.logoGold;
  static const goldText = LightColors.logoGoldText;

  /// The forest green of the main buttons: what can be pressed.
  static const blue = LightColors.logoCrossBlue;

  /// The forest green deep enough to read as text on the paper.
  static const blueText = Color(0xFF0B6B3B);

  /// Behind green icons, and what's chosen.
  static const blueSoft = Color(0xFFDDF2E4);

  /// The forest green's deeper shade: where the main buttons and the green
  /// cards run to.
  static const navyBlue = Color(0xFF04512F);

  /// A heading's last words: the bright end of "Stronger body."
  static const goldDeep = Color(0xFF0E7A43);

  /// Forest green, a little lighter at the top left: the main buttons.
  static const brand = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF0E8A4E), navyBlue]);

  /// The same, lighter: under the mouse.
  static const brandLit = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF14985A), Color(0xFF0A6238)]);

  /// Polished leaf green (under the mouse on a service's icon).
  static const metal = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF45C06A), gold, Color(0xFF17803C)],
  );

  /// Soft green that reads on the deep green (the footer's touches, the map's town).
  static const goldLight = Color(0xFFA8E3B9);

  /// Behind icons and number chips: the design's soft mint.
  static const goldSoft = Color(0xFFE2F3E7);

  /// The stars of a review.
  static const star = Color(0xFFF2B81B);

  /// The Why choose us band, and its deeper side: soft greens.
  static const sand = Color(0xFFE8F3EA);
  static const tan = Color(0xFFD6E7DA);

  /// Cards on the paper.
  static const paper = Color(0xFFFBFDFC);
  static const pale = Color(0xFFEBF6EE);

  static const ink = Color(0xFF0C1C18);
  static const body = Color(0xFF4A5568);
  static const muted = Color(0xFF667085);
  static const line = Color(0xFFDCE8DF);

  /// A field's edge on white: the line, a little firmer.
  static const fieldLine = Color(0xFFC7D9CC);

  /// A soft green shadow under a card.
  static List<BoxShadow> shadow({double alpha = 0.08, double blur = 26, double dy = 12}) => [
        BoxShadow(color: navy.withValues(alpha: alpha), blurRadius: blur, spreadRadius: -4, offset: Offset(0, dy)),
      ];
}

/// The frosted-glass look: translucent bars and cards over a soft
/// background. Read with `context.brand`.
@immutable
class Brand extends ThemeExtension<Brand> {
  /// Behind every page.
  final Color background;

  /// A step deeper than [background]: bands across a page, wells in a card.
  final Color surfaceAlt;

  /// Behind a table's header row, or nothing.
  final Color subtle;

  /// The soft glows on the background.
  final Color glowA;
  final Color glowB;

  /// App bars and the bottom bar: translucent, with the page blurred behind.
  final Color glass;
  final Color glassBorder;

  /// A field's or an outlined button's edge.
  final Color fieldBorder;

  /// Cards: nearly opaque, so text stays easy to read.
  final Color card;

  /// Under a card: a hairline in the light, a deep shadow in the dark.
  final List<BoxShadow> cardShadow;

  /// Headings, and body text a little quieter.
  final Color ink;
  final Color body;

  /// The primary colour they picked (Account -> Appearance), orange until
  /// then, tuned for this theme: what's active, the main action, focus.
  final Color accent;

  /// [accent] as text: on white, a shade deeper so it reads.
  final Color accentText;

  /// The brand's own bright orange (BrandColors.orange) as art, badges and
  /// avatars use it, or the colour they picked instead. See [themed].
  final Color highlight;

  final Color success;
  final Color warning;
  final Color danger;
  final Color muted;

  const Brand({
    required this.background,
    required this.surfaceAlt,
    required this.subtle,
    required this.glowA,
    required this.glowB,
    required this.glass,
    required this.glassBorder,
    required this.fieldBorder,
    required this.card,
    required this.cardShadow,
    required this.ink,
    required this.body,
    required this.accent,
    required this.accentText,
    required this.highlight,
    required this.success,
    required this.warning,
    required this.danger,
    required this.muted,
  });

  static const light = Brand(
    background: LightColors.background,
    surfaceAlt: LightColors.backgroundAlt,
    subtle: WelcomeColors.paper,
    // The Welcome page's soft light: the cross's green at the top, the logo's
    // teal at the foot (the old theme's gold read as a stain on the mint).
    glowA: Color(0x172F9150),
    glowB: Color(0x142196A2),
    // Solid mint-white once a page scrolls under the bar, as the Welcome page's.
    glass: Color(0xF0F2F6EF),
    glassBorder: LightColors.border,
    fieldBorder: LightColors.fieldBorder,
    card: LightColors.card,
    // The Welcome page's soft green shadow: a hairline of contact and a wide,
    // faint lift (a tighter, darker one showed as a grey lip under each card).
    cardShadow: [
      BoxShadow(color: Color(0x0A17502F), blurRadius: 2, offset: Offset(0, 1)),
      BoxShadow(color: Color(0x0C17502F), blurRadius: 32, spreadRadius: -10, offset: Offset(0, 14)),
    ],
    ink: LightColors.ink,
    body: LightColors.body,
    accent: WelcomeColors.blue,
    accentText: WelcomeColors.blueText,
    highlight: WelcomeColors.gold,
    success: LightColors.success,
    warning: LightColors.warning,
    danger: LightColors.danger,
    muted: LightColors.muted,
  );

  static const dark = Brand(
    background: BrandColors.navy,
    surfaceAlt: Color(0x0FFFFFFF),
    subtle: Color(0x00000000),
    glowA: Color(0x332F7BE0),
    glowB: Color(0x1FFF790F),
    glass: Color(0xB3151F35),
    glassBorder: Color(0x24FFFFFF),
    fieldBorder: Color(0x24FFFFFF),
    card: Color(0xE6151F35),
    cardShadow: [BoxShadow(color: Color(0x40000000), blurRadius: 24, offset: Offset(0, 8))],
    ink: Colors.white,
    body: Color(0xFFC5CCDA),
    accent: BrandColors.orange,
    accentText: BrandColors.orange,
    highlight: BrandColors.orange,
    success: Color(0xFF4CC983),
    warning: Color(0xFFE8B04B),
    danger: Color(0xFFFF6B6B),
    muted: BrandColors.mutedSlate,
  );

  /// How far toward dark: 0 in the light theme (its grey page or the welcome
  /// look's cream, a shade deeper), 1 in the dark, in between while the theme
  /// switches (the page's colour is lerped, so this is too).
  double get darkness {
    const from = WelcomeColors.cream;
    const to = BrandColors.navy;
    return ((from.r - background.r) / (from.r - to.r)).clamp(0.0, 1.0);
  }

  /// [light] or [dark], or the mix between them mid-switch: colours chosen
  /// for each theme glide rather than snap when it changes.
  Color pick(Color light, Color dark) => Color.lerp(light, dark, darkness)!;

  /// Whether these are the light theme's colours.
  bool get isLight => darkness < 0.5;

  /// [color] as text on a soft tint of itself (a status chip): a shade
  /// deeper in the light, so amber and green stay readable on white.
  Color readable(Color color) => isLight ? Color.lerp(color, ink, 0.34)! : color;

  /// [color] as it shows: the brand's orange (a service's colour, a default)
  /// becomes the colour they picked; in the light the dark palette's green,
  /// amber and red become this theme's [success], [warning] and [danger], so
  /// figures, chips, badges and charts read as one family (the dark theme
  /// keeps them as they are); any other stays itself.
  Color themed(Color color) {
    if (color == BrandColors.orange) return highlight;
    if (color == BrandColors.green) return pick(success, color);
    if (color == BrandColors.amber) return pick(warning, color);
    if (color == BrandColors.red) return pick(danger, color);
    return color;
  }

  /// [ofOrange], a lighter or deeper orange (a gradient's far end), as the
  /// same step from the colour they picked.
  Color themedShade(Color ofOrange) {
    if (highlight == BrandColors.orange) return ofOrange;
    final step = HSLColor.fromColor(ofOrange).lightness - HSLColor.fromColor(BrandColors.orange).lightness;
    final mine = HSLColor.fromColor(highlight);
    return mine.withLightness((mine.lightness + step).clamp(0.0, 1.0)).toColor();
  }

  @override
  Brand copyWith(
          {Color? background,
          Color? glass,
          Color? card,
          Color? accent,
          Color? accentText,
          Color? highlight,
          Color? glowB}) =>
      Brand(
        background: background ?? this.background,
        surfaceAlt: surfaceAlt,
        subtle: subtle,
        glowA: glowA,
        glowB: glowB ?? this.glowB,
        glass: glass ?? this.glass,
        glassBorder: glassBorder,
        fieldBorder: fieldBorder,
        card: card ?? this.card,
        cardShadow: cardShadow,
        ink: ink,
        body: body,
        accent: accent ?? this.accent,
        accentText: accentText ?? this.accentText,
        highlight: highlight ?? this.highlight,
        success: success,
        warning: warning,
        danger: danger,
        muted: muted,
      );

  @override
  Brand lerp(Brand? other, double t) {
    if (other == null) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return Brand(
      background: mix(background, other.background),
      surfaceAlt: mix(surfaceAlt, other.surfaceAlt),
      subtle: mix(subtle, other.subtle),
      glowA: mix(glowA, other.glowA),
      glowB: mix(glowB, other.glowB),
      glass: mix(glass, other.glass),
      glassBorder: mix(glassBorder, other.glassBorder),
      fieldBorder: mix(fieldBorder, other.fieldBorder),
      card: mix(card, other.card),
      cardShadow: BoxShadow.lerpList(cardShadow, other.cardShadow, t) ?? other.cardShadow,
      ink: mix(ink, other.ink),
      body: mix(body, other.body),
      accent: mix(accent, other.accent),
      accentText: mix(accentText, other.accentText),
      highlight: mix(highlight, other.highlight),
      success: mix(success, other.success),
      warning: mix(warning, other.warning),
      danger: mix(danger, other.danger),
      muted: mix(muted, other.muted),
    );
  }
}

extension BrandContext on BuildContext {
  Brand get brand => Theme.of(this).extension<Brand>() ?? Brand.light;
  ColorScheme get colors => Theme.of(this).colorScheme;
  TextTheme get text => Theme.of(this).textTheme;
}

/// [color] as the theme shows it: the brand's orange becomes their main
/// colour, and the brand's blue the light theme's own deep colour (navy, or
/// the one picked under Account -> Appearance); green, amber and red the
/// light theme's own status colours (see [Brand.themed]).
Color themeTone(BuildContext context, Color color) {
  final brand = context.brand;
  if (color == BrandColors.blue) return brand.pick(Theme.of(context).colorScheme.primary, BrandColors.blue);
  return brand.themed(color);
}
