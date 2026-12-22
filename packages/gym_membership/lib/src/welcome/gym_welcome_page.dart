import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:health_pro_core/health_pro_core.dart';

import '../data/gym_repository.dart';
import '../gym_routes.dart';
import '../screens/public_screens.dart';
import '../widgets/gym_art.dart';
import '../widgets/gym_type.dart';
import 'town_map.dart';
import 'welcome_flair.dart';

/// The landing page for visitors, in the user's design (docs/reference/
/// system_design.png), in all the logo's colours: its navy for the frame, its
/// blue cross for what can be pressed and its gold "Pro" for highlights, on
/// its cream; bold sans headings, their last words in gold. The top with Where
/// are you looking, six kinds of service (View all services opens the rest),
/// the town's map, why Health Pro, how it works, plans, questions, the last
/// call and the footer.
///
/// Everything it claims is what the app does today: no member counts,
/// ratings or quotes until there are real ones.
class GymWelcomePage extends ConsumerStatefulWidget {
  const GymWelcomePage({super.key});

  @override
  ConsumerState<GymWelcomePage> createState() => _GymWelcomePageState();
}

class _GymWelcomePageState extends ConsumerState<GymWelcomePage> {
  final _scroll = ScrollController();
  final _servicesKey = GlobalKey();
  final _placesKey = GlobalKey();
  final _aboutKey = GlobalKey();
  final _stepsKey = GlobalKey();
  final _faqKey = GlobalKey();
  bool _scrolled = false;

  /// The page's beat (_Beat), counted by [_beat].
  final _beats = ValueNotifier<int>(0);
  Timer? _beat;

  void _restartBeat() {
    _beat?.cancel();
    _beat = Timer.periodic(_Beat.interval, (_) => _beats.value++);
  }

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _beat?.cancel();
    _beats.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// The bar turns solid once the page has scrolled under it.
  void _onScroll() {
    final scrolled = _scroll.offset > 8;
    if (scrolled != _scrolled) setState(() => _scrolled = scrolled);
  }

  /// Scrolls [key]'s section up to just under the bar. A section not yet
  /// seen still waits a little low (_Reveal), so it lands a little high once
  /// it rises; the room left above it covers that.
  void _scrollTo(GlobalKey key) {
    // The section's own context: it sees the page's sizes (_FitWide).
    final section = key.currentContext;
    final box = section?.findRenderObject();
    if (section == null || box is! RenderBox || !_scroll.hasClients) return;
    // Down the page the bar is its lower self.
    final barBottom = MediaQuery.paddingOf(section).top + _NavBar.heightFor(_Layout(MediaQuery.sizeOf(section).width), scrolled: true);
    final target = _topOnScreen(section, box) + _scroll.offset - barBottom - _RevealState.rise - 8;
    _scroll.animateTo(
      target.clamp(0.0, _scroll.position.maxScrollExtent),
      duration: Motion.of(context, const Duration(milliseconds: 650)),
      curve: Curves.easeInOutCubic,
    );
  }

  void _toTop() => _scroll.animateTo(0, duration: Motion.of(context, const Duration(milliseconds: 650)), curve: Curves.easeInOutCubic);
  void _signUp() => context.push(CoreRoutes.signUp);
  void _logIn() => context.push(CoreRoutes.signIn);
  void _findGym() => context.push(GymRoutes.gyms);
  void _registerGym() => context.push(CoreRoutes.registerVenue);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    precacheImage(GymPhoto.provider(_HeroPhoto.name), context);
    if (reduceMotion(context)) {
      _beat?.cancel();
      _beat = null;
    } else if (_beat == null) {
      _restartBeat();
    }
  }

  /// Health Pro's own themes, whatever colours a signed-in person picked.
  static final _light = AppTheme.light;
  static final _dark = AppTheme.dark;

  /// Every part of the page builds again, the const ones too, so each takes
  /// the palette's colours now (_C reads [_C.night]).
  static void _rebuildAll(Element page) {
    void mark(Element element) {
      element.markNeedsBuild();
      element.visitChildren(mark);
    }

    page.visitChildren(mark);
  }

  @override
  Widget build(BuildContext context) {
    // Light or dark as the visitor picked (the switch at the side), gliding
    // with the app's theme: the page's own colours follow it.
    final night = context.brand.darkness;
    if (night != _C.night) {
      _C.night = night;
      _rebuildAll(context as Element);
    }
    return Theme(
      data: night <= 0 ? _light : (night >= 1 ? _dark : ThemeData.lerp(_light, _dark, night)),
      child: _FitWide(
        child: Builder(
          builder: (context) => GymType(
            child: _Beat(
              beats: _beats,
              restart: () => _beat == null ? null : _restartBeat(),
              child: _page(context, _Layout(MediaQuery.sizeOf(context).width)),
            ),
          ),
        ),
      ),
    );
  }

  /// [context] is under the page's light or dark theme.
  Widget _page(BuildContext context, _Layout layout) {
    final modules = ref.watch(enabledModulesProvider).valueOrNull ?? const <HealthProModule>[];
    final appModules = ref.watch(appModulesProvider).valueOrNull ?? const <AppModuleRow>[];
    final enabledKeys = appModules.where((module) => module.isEnabled).map((module) => module.key).toSet();
    final serviceLinks = modules
        .where((module) => enabledKeys.contains(module.key))
        .expand((module) => module.playerMenuItems())
        .where((item) => item.isExternal)
        .toList();

    return Scaffold(
      backgroundColor: _C.cream,
      body: Stack(
        children: [
          Positioned.fill(
            child: SingleChildScrollView(
              controller: _scroll,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Hero(layout: layout, onExplore: () => _scrollTo(_servicesKey), onToMap: () => _scrollTo(_placesKey)),
                  _Reveal(
                    child: _Services(key: _servicesKey, layout: layout, serviceLinks: serviceLinks, onFindGym: _findGym),
                  ),
                  _Reveal(child: _TownBand(key: _placesKey, layout: layout, onFindGym: _findGym)),
                  _Reveal(child: _WhyUs(key: _aboutKey, layout: layout, onLearnMore: () => _scrollTo(_stepsKey))),
                  _Reveal(child: _Steps(key: _stepsKey, layout: layout)),
                  if (_showMemberPlans) _Reveal(child: _Plans(layout: layout, onFindGym: _findGym)),
                  _Reveal(child: _OrgPlans(layout: layout, onRegister: _registerGym)),
                  _Reveal(child: _Faq(key: _faqKey, layout: layout, onFindGym: _findGym)),
                  _LastCall(layout: layout, onJoin: _signUp, onRegisterGym: _registerGym),
                  _Footer(
                    layout: layout,
                    columns: [
                      (
                        'Quick links',
                        [
                          ('Home', _toTop),
                          ('About us', () => _scrollTo(_aboutKey)),
                          ('Services', () => _scrollTo(_servicesKey)),
                          ('Organisations', () => _scrollTo(_placesKey)),
                          ('How it works', () => _scrollTo(_stepsKey)),
                        ]
                      ),
                      (
                        'Support',
                        [
                          ('FAQs', () => _scrollTo(_faqKey)),
                          ('Find services', _findGym),
                          ('Privacy Policy', () => showLegal(context, LegalDoc.privacy)),
                          ('Terms of Service', () => showLegal(context, LegalDoc.terms)),
                        ]
                      ),
                      (
                        'Get started',
                        [
                          ('Log in', _logIn),
                          ('Sign up', _signUp),
                          ('Register as a professional', _registerGym),
                        ]
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            // Slides down into place as the page opens.
            child: FadeSlideIn(offset: -16, child: _NavBar(layout: layout, scrolled: _scrolled, onHome: _toTop, onLogIn: _logIn)),
          ),
          // Back to the top, once the top is out of sight; its ring shows how far down the page is.
          Positioned(
            right: layout.gutter,
            bottom: MediaQuery.paddingOf(context).bottom + (layout.medium ? 28 : 20),
            child: BackToTopButton(scroll: _scroll, showAfter: MediaQuery.sizeOf(context).height * 0.8, onPressed: _toTop),
          ),
          // Light or dark, half way down the right edge.
          Positioned(
            right: ThemeSideSwitch.edgeGap(context),
            top: 0,
            bottom: 0,
            child: const Center(child: ThemeSideSwitch()),
          ),
        ],
      ),
    );
  }
}

// ─── Layout, colours and type ──────────────────────────────────────────────

/// Sizes for the window's [width]: wide (a computer), medium (a tablet or a
/// small window) or narrow (a phone).
class _Layout {
  final double width;

  const _Layout(this.width);

  static const maxContent = 1240.0;

  /// The width the design is drawn at. A wider screen shows it a little
  /// bigger (_FitWide: by [grow] of the extra width, up to [mostScale] times;
  /// the user's call: never big type) and wider ([content]), so it fills.
  static const design = 1440.0;
  static const grow = 0.4;
  static const mostScale = 1.5;

  /// How wide the content runs: 1240 up to the design's width, then the same
  /// share of a wider page, up to 1680.
  double get content => (width * maxContent / design).clamp(maxContent, 1680.0);

  bool get wide => width >= 1024;
  bool get medium => width >= 680;

  /// The top's words and photo side by side, from a tablet's width (one
  /// over the other below this, the services out of sight on a tablet).
  bool get heroBeside => width >= 768;

  /// The five steps side by side (one under the other below this).
  bool get stepsInRow => width >= 860;

  double get gutter => wide ? 48 : (medium ? 32 : 20);
  double get section => wide ? 88 : 60;
  double get titleSize => wide ? 44 : (medium ? 36 : 30);
}

/// The design's colours: the logo's navy, blue and gold on its cream paper.
/// Navy is the frame, the cross's blue what can be pressed (arrows, focus,
/// the lit step), gold the highlights (a heading's last words, ticks, rings).
/// Shared with sign in, sign up and Find services (WelcomeColors).
///
/// In the dark (the switch at the side, ThemeSideSwitch) the paper is a deep
/// green night, the cards a step lighter and the words light; the deep greens
/// that fill the bands, the main buttons and the chosen plan stay as they are.
/// The page sets [night] as it builds, and every colour that changes is read
/// from it, gliding with the app's own while the theme changes.
abstract final class _C {
  /// How far toward the dark: 0 in the light, 1 in the dark (Brand.darkness).
  static double night = 0;

  static Color _pick(Color light, Color dark) => night <= 0 ? light : (night >= 1 ? dark : Color.lerp(light, dark, night)!);

  static Color get cream => _pick(WelcomeColors.cream, const Color(0xFF09130F));

  /// The logo's deep green as words and icons: a soft light green in the dark.
  static Color get navy => _pick(WelcomeColors.navy, const Color(0xFF8BD9A6));
  static Color get goldText => _pick(WelcomeColors.goldText, const Color(0xFF6CCF8C));
  static Color get blueText => _pick(WelcomeColors.blueText, const Color(0xFF6FD39A));
  static Color get blueSoft => _pick(WelcomeColors.blueSoft, const Color(0xFF173A2B));
  static Color get goldDeep => _pick(WelcomeColors.goldDeep, const Color(0xFF5BD08A));
  static Color get goldSoft => _pick(WelcomeColors.goldSoft, const Color(0xFF183326));
  static Color get sand => _pick(WelcomeColors.sand, const Color(0xFF0F1D17));
  static Color get paper => _pick(WelcomeColors.paper, const Color(0xFF12211B));
  static Color get pale => _pick(WelcomeColors.pale, const Color(0xFF172A22));
  static Color get ink => _pick(WelcomeColors.ink, const Color(0xFFEAF3EE));
  static Color get body => _pick(WelcomeColors.body, const Color(0xFFAFC0B6));
  static Color get muted => _pick(WelcomeColors.muted, const Color(0xFF8A9C92));
  static Color get line => _pick(WelcomeColors.line, const Color(0xFF223A2F));

  /// The white cards, chips and fields on the paper.
  static Color get card => _pick(Colors.white, const Color(0xFF13241D));

  /// Where Where are you looking is typed: a warm white.
  static Color get field => _pick(const Color(0xFFFFFEFB), const Color(0xFF13241D));

  /// Its edge: white on the white paper; a fine glass hairline in the dark,
  /// so the bar stands out from the night.
  static Color get fieldEdge => _pick(Colors.white, const Color(0x1FFFFFFF));

  /// The top's badge's edge: none in the light, a faint green one in the dark.
  static Color get badgeEdge => _pick(const Color(0x00FFFFFF), const Color(0x406CCF8C));

  /// Hairlines on the Why choose us band.
  static Color get rule => _pick(const Color(0x2E145A37), const Color(0x1FFFFFFF));

  /// The Why choose us band, and its sage side.
  static Color get bandEnd => _pick(const Color(0xFFF1F8F2), const Color(0xFF0D1A15));
  static List<Color> get sageSide => [_pick(const Color(0xFFD5E6D9), const Color(0xFF163026)), _pick(const Color(0xFFDDEBE0), const Color(0xFF12271F))];

  /// The sky above the top's photo (pale cloud), a little deeper at the page's
  /// top; clear in the dark, where the page's own night and glow (_HeroGlow)
  /// show through, with no edge round the photo's side of the page.
  static LinearGradient get sky => LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [_pick(const Color(0xFFE2ECF5), const Color(0x000B1813)), _pick(const Color(0xFFEDF4FA), const Color(0x000E1E18))],
      );

  /// The deepest green, where "Stronger body." starts; near white in the dark.
  static Color get headline => _pick(const Color(0xFF0B3A29), const Color(0xFFE6F4EA));

  /// Contact a service's pale mint, a little deeper under the mouse.
  static Color get mint => _pick(const Color(0xFFCDEFD8), const Color(0xFF173A2B));
  static Color get mintLit => _pick(const Color(0xFFBDE8CB), const Color(0xFF1D4734));
  static Color get mintText => _pick(const Color(0xFF124B2B), const Color(0xFFA8E3B9));

  // The same in both themes.

  /// The logo's deep green as a fill (a chosen chip, a card behind its photo, shadows).
  static const forest = WelcomeColors.navy;
  static const navyDeep = WelcomeColors.navyDeep;
  static const gold = WelcomeColors.gold;
  static const blue = WelcomeColors.blue;
  static const navyBlue = WelcomeColors.navyBlue;
  static const brand = WelcomeColors.brand;
  static const brandLit = WelcomeColors.brandLit;
  static const metal = WelcomeColors.metal;
  static const goldLight = WelcomeColors.goldLight;

  /// The forest-green design's own touches: the plan most take (a deep green
  /// card), its button (lime into soft gold, deep green words) and its gold
  /// Recommended badge.
  static const planDeep = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF0E7246), Color(0xFF075233), Color(0xFF023A26)],
  );
  static const lime = LinearGradient(colors: [Color(0xFFDDF2B0), Color(0xFFF5E792)]);
  static const limeLit = LinearGradient(colors: [Color(0xFFE6F7C0), Color(0xFFFAEDA2)]);
  static const limeText = Color(0xFF10531E);
  static const badge = LinearGradient(colors: [Color(0xFFFFDA70), Color(0xFFEFBC46)]);
  static const badgeText = Color(0xFF4A3000);

  /// A soft green shadow on the paper; a deeper black one in the dark.
  static List<BoxShadow> shadow({double alpha = 0.08, double blur = 26, double dy = 12}) => [
        BoxShadow(
          color: _pick(forest.withValues(alpha: alpha), Colors.black.withValues(alpha: math.min(alpha * 4, 0.5))),
          blurRadius: blur,
          spreadRadius: -4,
          offset: Offset(0, dy),
        ),
      ];
}

/// A section's heading, as the user's green design has them: a semibold
/// serif (serifFont), set a little tight, as display type is. The top's
/// headline stays in the app's own sans.
TextStyle _titleStyle(double size, {Color? color}) => TextStyle(
      fontFamily: serifFont,
      fontSize: size,
      fontWeight: FontWeight.w600,
      height: 1.16,
      letterSpacing: -size * 0.012,
      color: color ?? _C.ink,
    );

/// Body text on the cream.
TextStyle _bodyText(_Layout layout, {Color? color}) =>
    TextStyle(fontSize: layout.wide ? 16 : 15, height: 1.6, fontWeight: FontWeight.w500, color: color ?? _C.body);

/// [text] with its last two words held together, so no line ends on one word alone.
String _noWidow(String text) {
  final at = text.lastIndexOf(' ');
  return at < 0 ? text : '${text.substring(0, at)} ${text.substring(at + 1)}';
}

/// On a screen wider than the design, the whole page scaled up a little and
/// evenly (_Layout.grow), its content running wider to fill the rest (the
/// user's calls: a big screen shows the page full, not small in the middle,
/// and its type not too big). Text stays sharp, and photos are fetched for
/// the bigger size. Narrower screens get the page as it is.
class _FitWide extends StatelessWidget {
  final Widget child;

  const _FitWide({required this.child});

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    // Always the same widgets (at scale 1 below the design), so a window
    // resized across it keeps the page as it was: scroll, area, beat.
    final scale = (1 + (media.size.width / _Layout.design - 1) * _Layout.grow).clamp(1.0, _Layout.mostScale);
    final size = media.size / scale;
    return SizedBox.expand(
      child: FittedBox(
        fit: BoxFit.fitWidth,
        alignment: Alignment.topCenter,
        child: SizedBox.fromSize(
          size: size,
          child: MediaQuery(
            data: media.copyWith(
              size: size,
              devicePixelRatio: media.devicePixelRatio * scale,
              padding: media.padding / scale,
              viewPadding: media.viewPadding / scale,
              viewInsets: media.viewInsets / scale,
            ),
            child: _Scaled(scale: scale, child: child),
          ),
        ),
      ),
    );
  }
}

/// How much _FitWide scaled the page up.
class _Scaled extends InheritedWidget {
  final double scale;

  const _Scaled({required this.scale, required super.child});

  @override
  bool updateShouldNotify(_Scaled oldWidget) => scale != oldWidget.scale;
}

/// The top on the screen of [box] (drawn by [context]) in the page's own
/// sizes, as the page may be scaled up to fill a big screen (_FitWide).
double _topOnScreen(BuildContext context, RenderBox box) =>
    box.localToGlobal(Offset.zero).dy / (context.getInheritedWidgetOfExactType<_Scaled>()?.scale ?? 1);

/// [child] centred, no wider than the content, with room at the sides.
class _Frame extends StatelessWidget {
  final _Layout layout;
  final Widget child;

  /// How far past the content it may run on each side (the bar's: its logo and
  /// Log in / Sign up sit a little wider than the page).
  final double spread;

  const _Frame({required this.layout, required this.child, this.spread = 0});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: layout.content + (layout.gutter + spread) * 2),
        child: Padding(padding: EdgeInsets.symmetric(horizontal: layout.gutter), child: child),
      ),
    );
  }
}

/// A section's label over its heading: — HOW IT WORKS —, in small capitals
/// between two short gold rules, as the design has it.
class _Eyebrow extends StatelessWidget {
  final String text;

  /// Its words' and rules' colour (lime on a deep green panel); the logo's deep green when null.
  final Color? color;

  const _Eyebrow(this.text, {this.color});

  @override
  Widget build(BuildContext context) {
    final color = this.color ?? _C.navy;
    // The rules draw out from the words as the section comes into view.
    final shown = _Revealed.of(context);
    Widget rule(Alignment from) => TweenAnimationBuilder<double>(
          tween: Tween(end: shown ? 1 : 0),
          duration: Motion.of(context, const Duration(milliseconds: 700)),
          curve: Curves.easeOutCubic,
          child: Container(width: 18, height: 1.6, color: color),
          builder: (context, t, rule) => Transform.scale(scaleX: t, alignment: from, child: rule),
        );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        rule(Alignment.centerRight),
        const SizedBox(width: 10),
        Flexible(
          child: Text(
            text,
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, letterSpacing: 1.3, color: color),
          ),
        ),
        const SizedBox(width: 10),
        rule(Alignment.centerLeft),
      ],
    );
  }
}

/// [title] in the headings' serif, its last words ([accent], how it ends) in
/// [gold] when given; in the green design they are all one ink, so none is by
/// default. Polished, as light on metal (_Sheen).
Widget _heading(String title, {String? accent, required double size, Color? color, Color? gold, TextAlign? align}) {
  color ??= _C.ink;
  gold ??= color;
  final style = _titleStyle(size, color: color);
  final line = size * style.height!;
  // Its last two words held together: no heading ends on one word alone
  // ("5 Simple / Steps", "your town's / map."). Not a two-word heading: held
  // together it could not wrap, and a narrow column would break it inside a
  // word ("Have questions" / "?").
  final join = ' '.allMatches(title).length > 1;
  final words = join ? _noWidow(title) : title;
  final tail = accent == null ? null : (join ? _noWidow(accent) : accent);
  if (tail == null || !words.endsWith(tail)) return _Sheen(line: line, child: Text(words, textAlign: align, style: style));
  return _Sheen(
    line: line,
    child: Text.rich(
      TextSpan(children: [
        TextSpan(text: words.substring(0, words.length - tail.length)),
        TextSpan(text: tail, style: TextStyle(color: gold)),
      ]),
      textAlign: align,
      style: style,
    ),
  );
}

/// [child]'s words polished, as light on metal: each line ([line] high; the
/// whole height when not given) lit at the top and deeper at its foot, over
/// whatever colour the words are (ink, gold, white), and nothing round them.
class _Sheen extends StatelessWidget {
  final double? line;
  final Widget child;

  const _Sheen({this.line, required this.child});

  @override
  Widget build(BuildContext context) {
    return ShaderMask(
      // Only where the words are: their colour, lit or deepened.
      blendMode: BlendMode.srcATop,
      shaderCallback: (bounds) => LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Colors.white.withValues(alpha: 0.32),
          Colors.white.withValues(alpha: 0),
          Colors.black.withValues(alpha: 0),
          Colors.black.withValues(alpha: 0.14),
        ],
        stops: const [0.22, 0.5, 0.6, 0.86],
        // Each line the same, however many the words take.
        tileMode: TileMode.repeated,
      ).createShader(Rect.fromLTWH(0, 0, bounds.width, line ?? bounds.height)),
      child: child,
    );
  }
}

/// [text] in [style], its closing full stop drawn in close: big, the type
/// leaves it a little apart ("mind ." rather than "mind.").
Widget _closeStop(String text, TextStyle style) {
  if (text.length < 2 || !text.endsWith('.')) return Text(text, style: style);
  final before = text.length - 2;
  return Text.rich(
    TextSpan(children: [
      TextSpan(text: text.substring(0, before)),
      TextSpan(text: text[before], style: TextStyle(letterSpacing: (style.letterSpacing ?? 0) - style.fontSize! * 0.05)),
      const TextSpan(text: '.'),
    ]),
    style: style,
  );
}

/// A section's eyebrow, heading and words, left-aligned.
class _Intro extends StatelessWidget {
  final _Layout layout;
  final String eyebrow;
  final String title;

  /// How [title] ends, in gold.
  final String? accent;
  final String? text;
  final Widget? action;

  /// The heading's size, when not the page's.
  final double? titleSize;

  const _Intro({
    required this.layout,
    required this.eyebrow,
    required this.title,
    this.accent,
    this.text,
    this.action,
    this.titleSize,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Eyebrow(eyebrow),
        const SizedBox(height: 16),
        Semantics(header: true, child: _heading(title, accent: accent, size: titleSize ?? layout.titleSize)),
        if (text != null) ...[
          const SizedBox(height: 14),
          Text(_noWidow(text!), style: _bodyText(layout)),
        ],
        if (action != null) ...[
          const SizedBox(height: 26),
          action!,
        ],
      ],
    );
  }
}

/// How a button looks, as the forest-green design has them: forest green (the
/// main action; still named navy; forest and deep are its darker cousins),
/// lime into soft gold (the plan most take; still named gold), pale mint,
/// white (on the deep green), a green outline, or a white outline on the
/// deep green.
enum _Look { navy, forest, deep, gold, mint, white, outline, ghost }

/// A rounded button with an arrow that steps forward under the mouse, as it
/// rises a little and (navy, gold) glows.
class _Button extends StatefulWidget {
  final String label;
  final VoidCallback onPressed;
  final _Look look;
  final bool compact;
  final IconData icon;

  const _Button({
    required this.label,
    required this.onPressed,
    this.look = _Look.navy,
    this.compact = false,
    this.icon = Icons.arrow_forward_rounded,
  });

  @override
  State<_Button> createState() => _ButtonState();
}

class _ButtonState extends State<_Button> {
  bool _hover = false;
  bool _focus = false;

  @override
  Widget build(BuildContext context) {
    // The keyboard's focus lifts it as the mouse does.
    final hover = _hover || _focus;
    final (Gradient? fill, Color back, Color fore, Color? edge, Color? glow) = switch (widget.look) {
      _Look.navy => (hover ? _C.brandLit : _C.brand, _C.blue, Colors.white, null, _C.blue),
      _Look.forest => (
          LinearGradient(colors: hover ? const [Color(0xFF12904F), Color(0xFF0A6A3C)] : const [Color(0xFF0B8048), Color(0xFF055A34)]),
          _C.forest,
          Colors.white,
          null,
          _C.forest
        ),
      _Look.deep => (
          LinearGradient(colors: hover ? const [Color(0xFF0E7746), Color(0xFF075034)] : const [Color(0xFF096A3E), Color(0xFF02432A)]),
          _C.navyDeep,
          Colors.white,
          null,
          _C.navyDeep
        ),
      _Look.gold => (hover ? _C.limeLit : _C.lime, _C.gold, _C.limeText, null, const Color(0xFFE6D36A)),
      _Look.mint => (null, hover ? _C.mintLit : _C.mint, _C.mintText, null, _C.gold),
      _Look.white => (null, hover ? WelcomeColors.pale : Colors.white, _C.navyDeep, null, null),
      _Look.outline => (null, hover ? _C.blue.withValues(alpha: 0.08) : Colors.transparent, _C.blueText, _C.blue.withValues(alpha: 0.75), null),
      // On navy: a white outline, filling a little under the mouse.
      _Look.ghost => (
          null,
          hover ? Colors.white.withValues(alpha: 0.1) : Colors.transparent,
          Colors.white,
          Colors.white.withValues(alpha: hover ? 0.85 : 0.45),
          null
        ),
    };
    final duration = Motion.of(context, Motion.hover);
    final height = widget.compact ? 42.0 : 50.0;
    return Pressable(
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: widget.onPressed,
          onHover: (on) => setState(() => _hover = on),
          onFocusChange: (on) => setState(() => _focus = on),
          customBorder: const StadiumBorder(),
          splashFactory: NoSplash.splashFactory,
          overlayColor: const WidgetStatePropertyAll(Colors.transparent),
          child: AnimatedContainer(
            duration: duration,
            curve: Motion.ease,
            height: height,
            padding: EdgeInsets.symmetric(horizontal: widget.compact ? 18 : 26),
            transform: Matrix4.translationValues(0, hover && !reduceMotion(context) ? -2 : 0, 0),
            decoration: BoxDecoration(
              color: fill == null ? back : null,
              gradient: fill,
              borderRadius: BorderRadius.circular(height / 2),
              border: edge == null ? null : Border.all(color: edge, width: 1.4),
              boxShadow: [
                if (glow != null)
                  BoxShadow(
                    color: glow.withValues(alpha: hover ? 0.34 : 0.16),
                    blurRadius: hover ? 22 : 14,
                    spreadRadius: -4,
                    offset: Offset(0, hover ? 10 : 6),
                  ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(
                  child: Text(
                    widget.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: widget.compact ? 13.5 : 14.5, fontWeight: FontWeight.w700, color: fore),
                  ),
                ),
                const SizedBox(width: 8),
                AnimatedSlide(
                  offset: Offset(hover && !reduceMotion(context) ? 0.2 : 0, 0),
                  duration: duration,
                  child: Icon(widget.icon, size: 17, color: fore),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─── The bar ───────────────────────────────────────────────────────────────

/// Just the logo on the left and Log in / Sign up on the right (the user's
/// call: no links to the page's sections up here; they are in the footer):
/// clear over the top's glow, solid cream once the page scrolls under it
/// (the user's call: never see-through while scrolling). No search, Ask AI or theme switch (the user's calls either):
/// searching is on Find services, registering as a professional in the
/// footer and the last call.
class _NavBar extends StatelessWidget {
  /// Its height: a little lower once the page has [scrolled] under it, so it
  /// keeps out of the way while reading.
  static double heightFor(_Layout layout, {bool scrolled = false}) => layout.wide ? (scrolled ? 66 : 80) : (scrolled ? 60 : 70);

  final _Layout layout;
  final bool scrolled;

  /// The logo's tap: back to the top.
  final VoidCallback onHome;

  /// Log in, which offers Sign up.
  final VoidCallback onLogIn;

  const _NavBar({required this.layout, required this.scrolled, required this.onHome, required this.onLogIn});

  @override
  Widget build(BuildContext context) {
    final duration = Motion.of(context, Motion.card);
    final bar = AnimatedContainer(
      duration: duration,
      curve: Motion.ease,
      decoration: BoxDecoration(
        color: scrolled ? _C.cream : _C.cream.withValues(alpha: 0),
        border: Border(bottom: BorderSide(color: scrolled ? _C.line.withValues(alpha: 0.8) : Colors.transparent)),
        boxShadow: [
          BoxShadow(color: _C.forest.withValues(alpha: scrolled ? 0.06 : 0), blurRadius: 18, offset: const Offset(0, 4)),
          BoxShadow(color: _C.forest.withValues(alpha: scrolled ? 0.04 : 0), blurRadius: 2, offset: const Offset(0, 1)),
        ],
      ),
      padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top),
      child: AnimatedContainer(
        duration: duration,
        curve: Motion.ease,
        height: heightFor(layout, scrolled: scrolled),
        child: _Frame(
          layout: layout,
          // The user's call: the logo a little further left, Log in / Sign up
          // a little further right.
          spread: 40,
          child: Row(
            children: [
              // The whole logo, so a phone's first screen names Health Pro too:
              // the bar's own (made at the size it shows, so it is sharp), a
              // little smaller on a phone; short of room it shrinks rather than
              // crowd Log in / Sign up.
              Flexible(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Semantics(
                    button: true,
                    label: 'Back to the top',
                    child: GestureDetector(
                      onTap: onHome,
                      child: MouseRegion(
                        cursor: SystemMouseCursors.click,
                        // A touch smaller in the lower bar.
                        child: AnimatedScale(
                          scale: scrolled ? 0.9 : 1,
                          alignment: Alignment.centerLeft,
                          duration: duration,
                          curve: Motion.ease,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: layout.medium ? HealthProBarLogo(onDark: _C.night >= 0.5) : const HealthProLogo(height: 34),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              // At its size; with large text it shrinks to fit rather than
              // run off the edge.
              Flexible(
                flex: 0,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: _Button(label: 'Log in / Sign up', compact: true, onPressed: onLogIn),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return bar;
  }
}

// ─── The top ───────────────────────────────────────────────────────────────

/// The user's green design: on the left the badge, Better mind. Stronger
/// body., the line under it, Where are you looking and what Health Pro has;
/// on the right the photo, full bleed from the page's top (under the bar) to
/// the edge, melting into the mint-white towards the words and at its foot
/// (_HeroPhoto). Side by side from a tablet's width (_Layout.heroBeside); on
/// a phone the photo runs edge to edge under the words. Behind the words, a
/// soft glow of the logo's teal and leaf green.
class _Hero extends StatelessWidget {
  final _Layout layout;
  final VoidCallback onExplore;
  final VoidCallback onToMap;

  const _Hero({required this.layout, required this.onExplore, required this.onToMap});

  /// How wide the words run beside the photo, at most.
  static const wordsWidth = 560.0;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top + _NavBar.heightFor(layout);
    final words = _HeroWords(layout: layout, onExplore: onExplore, onToMap: onToMap);
    final beside = layout.heroBeside;
    final glow = Positioned.fill(
      child: IgnorePointer(
        child: RepaintBoundary(
          child: _Drift(builder: (context, drift, _) => CustomPaint(painter: _HeroGlow(wide: beside, top: top, drift: drift))),
        ),
      ),
    );
    if (!beside) {
      return Stack(
        clipBehavior: Clip.none,
        children: [
          glow,
          Padding(
            padding: EdgeInsets.only(top: top + 24, bottom: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Frame(layout: layout, child: words),
                const SizedBox(height: 20),
                SizedBox(height: 240, child: _HeroPhoto(beside: false)),
              ],
            ),
          ),
        ],
      );
    }
    return LayoutBuilder(
      builder: (context, box) {
        // Where the words end: the photo starts there, its faded edge under
        // the room beside them, so nothing is written on the photo itself.
        final frame = math.min(box.maxWidth, layout.content + layout.gutter * 2);
        final frameLeft = (box.maxWidth - frame) / 2 + layout.gutter;
        final room = frame - layout.gutter * 2;
        final wordsWidth = math.min(_Hero.wordsWidth, room * (layout.wide ? 0.56 : 0.62));
        return Stack(
          clipBehavior: Clip.none,
          children: [
            glow,
            Positioned(top: 0, right: 0, bottom: 0, left: frameLeft + wordsWidth, child: _HeroPhoto(beside: true)),
            Padding(
              padding: EdgeInsets.only(top: top + (layout.wide ? 44 : 28), bottom: layout.wide ? 64 : 40),
              child: _Frame(
                layout: layout,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: SizedBox(width: wordsWidth, child: words),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// The top's photo, as the user's forest-green design has it: no frame, the
/// left side ([beside] the words; the top on a phone) and the foot melting
/// into the paper, so the page opens out into them. Only the design's own
/// photo, with nothing over it (the user's call: the slider of kinds and its
/// kind's name were removed). It fades in as the page opens, and drifts a
/// little slower than the page as it scrolls (not with Reduce motion).
class _HeroPhoto extends StatelessWidget {
  /// The user's photo: meditating before a dzong in the hills. It is wide
  /// and the room beside the words tall, so it stands at the foot, her and
  /// the dzong whole, and its sky runs on above it to the page's top.
  static const name = 'hero_bhutan';

  /// Its width over its height.
  static const aspect = 1376 / 768;

  final bool beside;

  const _HeroPhoto({required this.beside});

  @override
  Widget build(BuildContext context) {
    // Eased in and out (smoothstep), so no edge shows where the melt starts
    // or ends: a straight fade leaves a faint line there, the eye sharpening it.
    Shader fade(Rect bounds, Alignment from, Alignment to, List<double> stops) {
      const steps = 8;
      final ts = [for (var i = 0; i <= steps; i++) i / steps];
      return LinearGradient(
        begin: from,
        end: to,
        colors: [for (final t in ts) Colors.black.withValues(alpha: t * t * (3 - 2 * t))],
        stops: [for (final t in ts) stops[0] + (stops[1] - stops[0]) * t],
      ).createShader(bounds);
    }
    // Cut at the sides beside the words, the dzong kept (the left fades out
    // anyway); cut top and bottom under the words, her face kept.
    // In the dark, graded to dusk: its pale sky deep in the night, so the
    // peaks stand against it, and she and the dzong only a little dimmed.
    final night = _C.night;
    final photoOnly = GymPhoto(name, alignment: beside ? const Alignment(0.6, 1) : const Alignment(0.2, 0));
    final picture = night == 0
        ? photoOnly
        : Stack(
            fit: StackFit.expand,
            children: [
              photoOnly,
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [for (final a in const [0.86, 0.5, 0.14, 0.12, 0.3]) _C.cream.withValues(alpha: a * night)],
                    stops: const [0, 0.3, 0.52, 0.8, 1],
                  ),
                ),
              ),
            ],
          );
    // At its own shape when there is room, else at least most of the height
    // (cut at the sides, her kept); the sky above, its top melting into it.
    // In the dark a little bigger where the side is wide enough to keep her
    // and the dzong whole, so less of the night shows above it.
    Widget photo = ExcludeSemantics(
      child: LayoutBuilder(
        builder: (context, box) {
          final natural = box.maxWidth / aspect;
          final bigger = math.max(natural, math.min(box.maxHeight * 0.72, natural * 1.25));
          final height = math.min(box.maxHeight, math.max(box.maxHeight * 0.62, ui.lerpDouble(natural, bigger, night)!));
          return Stack(
            fit: StackFit.expand,
            children: [
              DecoratedBox(decoration: BoxDecoration(gradient: _C.sky)),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: height,
                child: height < box.maxHeight
                    ? ShaderMask(
                        blendMode: BlendMode.dstIn,
                        // In the dark its dusky sky melts a little further down into the night.
                        shaderCallback: (bounds) => fade(bounds, Alignment.topCenter, Alignment.bottomCenter, [0, 0.14 + 0.16 * night]),
                        child: picture,
                      )
                    : picture,
              ),
            ],
          );
        },
      ),
    );
    final scroll = reduceMotion(context) ? null : Scrollable.maybeOf(context)?.position;
    if (scroll != null) {
      photo = AnimatedBuilder(
        animation: scroll,
        child: photo,
        builder: (context, photo) {
          final pixels = scroll.hasPixels ? scroll.pixels : 0.0;
          return Transform.translate(offset: Offset(0, (pixels * 0.12).clamp(0.0, 60.0)), child: photo);
        },
      );
    }
    // The photo stays a little inside its faded sides, clipped there: a
    // browser leaves a mask's edge pixel half done, a hairline of the photo
    // (the user saw it down the photo's left side).
    const inset = 2.0;
    final masked = ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (bounds) => fade(bounds, Alignment.bottomCenter, Alignment.topCenter, const [0, 0.16]),
      child: ShaderMask(
        blendMode: BlendMode.dstIn,
        // A softer, longer melt in the dark.
        shaderCallback: (bounds) => beside
            ? fade(bounds, Alignment.centerLeft, Alignment.centerRight, [0, 0.24 + 0.06 * night])
            : fade(bounds, Alignment.topCenter, Alignment.bottomCenter, const [0, 0.3]),
        child: Padding(
          padding: beside ? const EdgeInsets.only(left: inset, bottom: inset) : const EdgeInsets.symmetric(vertical: inset),
          child: ClipRect(child: SizedBox.expand(child: photo)),
        ),
      ),
    );
    return FadeSlideIn(
      delay: const Duration(milliseconds: 150),
      offset: 0,
      duration: const Duration(milliseconds: 900),
      child: masked,
    );
  }
}

/// The top's light: the logo's blue glowing round the photo (behind it on a
/// computer, under the words on a phone), its gold low on the left, and a
/// fine grid of dots fading out from the top left, under the bar ([top]).
/// The lights wander slowly and breathe with the page's beat ([drift]).
class _HeroGlow extends CustomPainter {
  final bool wide;
  final double top;
  final double drift;

  /// The palette's (_C.night) when made: it paints again when that changes.
  final double night = _C.night;

  _HeroGlow({required this.wide, required this.top, this.drift = 0});

  @override
  void paint(Canvas canvas, Size size) {
    void glow(Offset centre, double radius, Color color) {
      canvas.drawCircle(
        centre,
        radius,
        Paint()
          ..shader = RadialGradient(colors: [color, color.withValues(alpha: 0)]).createShader(
            Rect.fromCircle(center: centre, radius: radius),
          ),
      );
    }

    final w = size.width, h = size.height;
    // Each light wanders on its own slow loop, about twenty seconds round.
    Offset wander(double phase, double x, double y) => Offset(math.sin(drift * 0.55 + phase) * w * x, math.cos(drift * 0.4 + phase) * h * y);
    final breathe = 1 + 0.06 * math.sin(drift * 0.7);
    glow(
      Offset(wide ? w * 0.3 : w * 0.6, wide ? h * 0.3 : h * 0.4) + wander(0, 0.035, 0.05),
      math.max(w * (wide ? 0.34 : 0.9), 320) * breathe,
      _C.blue.withValues(alpha: 0.07),
    );
    glow(Offset(w * 0.04, h * 0.9) + wander(2, 0.04, 0.05), math.max(w * 0.3, 240) * (2 - breathe), _C.gold.withValues(alpha: 0.1));
    if (night > 0) _nightSky(canvas, size, wander, breathe);
    // The dots: fainter the farther from the top left (and in the dark).
    final dot = Paint();
    const gap = 26.0;
    final reach = math.min(w * 0.42, 560.0);
    for (var x = gap; x < reach; x += gap) {
      for (var y = gap; y < reach * 0.8; y += gap) {
        final fade = 1 - math.sqrt(x * x + y * y) / reach;
        if (fade <= 0) continue;
        canvas.drawCircle(Offset(x, top + y), 1.1, dot..color = _C.navy.withValues(alpha: (0.1 - 0.05 * night) * fade));
      }
    }
  }

  /// The dark's night over the photo's side: a dawn glow of the logo's greens
  /// where its peaks meet the sky, deeper teal high in the corner, a soft
  /// spotlight behind the headline, and a few fine stars that twinkle with
  /// the page's beat, fading out towards the peaks. All by [night], so they
  /// rise and fall with the theme.
  void _nightSky(Canvas canvas, Size size, Offset Function(double, double, double) wander, double breathe) {
    final w = size.width, h = size.height;
    void glow(Offset centre, double radius, Color color, double alpha) {
      final rect = Rect.fromCircle(center: centre, radius: radius);
      canvas.drawRect(
        rect,
        Paint()..shader = RadialGradient(colors: [color.withValues(alpha: alpha * night), color.withValues(alpha: 0)]).createShader(rect),
      );
    }

    // On a phone the photo is under the words, so the lights keep to the top.
    glow(Offset(w * 0.7, wide ? h * 0.36 : h * 0.12) + wander(1, 0.03, 0.03), math.max(w * (wide ? 0.34 : 0.8), 280) * breathe, const Color(0xFF2EAE52), 0.16);
    glow(Offset(w * 0.92, h * 0.06) + wander(3, 0.02, 0.03), math.max(w * (wide ? 0.26 : 0.6), 220), const Color(0xFF1C9C8C), 0.12);
    glow(Offset(w * (wide ? 0.2 : 0.3), h * 0.34), math.max(w * (wide ? 0.26 : 0.7), 260), const Color(0xFF8BD9A6), 0.05);

    // The stars: the same every time (a fixed seed), over the photo's side
    // above it (all the top on a phone), fewer and fainter lower down.
    final random = math.Random(7);
    final star = Paint();
    final left = wide ? w * 0.46 : 0.0, bottom = wide ? h * 0.5 : top + 80;
    for (var i = 0; i < (wide ? 46 : 18); i++) {
      final p = Offset(left + random.nextDouble() * (w - left), top + random.nextDouble() * (bottom - top));
      final radius = 0.5 + random.nextDouble() * random.nextDouble() * 1.1;
      final phase = random.nextDouble() * math.pi * 2;
      final low = ((p.dy - top) / (bottom - top)).clamp(0.0, 1.0);
      final twinkle = 0.65 + 0.35 * math.sin(drift * 1.3 + phase);
      final alpha = (0.18 + 0.42 * random.nextDouble()) * (1 - low * low) * twinkle * night;
      canvas.drawCircle(p, radius, star..color = const Color(0xFFDDF5E6).withValues(alpha: alpha));
    }
  }

  @override
  bool shouldRepaint(_HeroGlow old) => old.wide != wide || old.top != top || old.drift != drift || old.night != night;
}

/// Whether [venue] is in [area].
bool _inArea(ServicesArea area, Venue venue) =>
    venue.dzongkhag == area.dzongkhag && (area.town == null || venueArea(venue) == area.town);

/// What a kind's card says of its places, short enough for a phone's card
/// and never "none": how many are in [area], else in its dzongkhag, else in
/// Bhutan (the card's paler count shows that none are in the area itself);
/// all of them while no area is known; Coming soon when it has none yet.
/// (Find services says it its own way: serviceCountText.)
String _placesText({required ServicesArea? area, required int inArea, required int inDzongkhag, required int total}) {
  String places(int n, [String? where]) => '$n ${n == 1 ? 'place' : 'places'}${where == null ? '' : ' in $where'}';
  if (total == 0) return 'Coming soon';
  if (area == null) return places(total);
  if (inArea > 0) return places(inArea, area.town ?? area.dzongkhag);
  if (area.town != null && inDzongkhag > 0) return places(inDzongkhag, area.dzongkhag);
  return places(total, 'Bhutan');
}

/// The area the welcome page shows: the one the visitor chose, else where
/// they are (once their location is known): their dzongkhag, from where
/// they stand (dzongkhagAt), and in it the area of the place nearest them,
/// when one is within [nearbyKm]. Null for everywhere (not known yet, or
/// outside Bhutan).
final _shownAreaProvider = Provider<ServicesArea?>((ref) {
  final chosen = ref.watch(servicesAreaProvider);
  if (chosen != null) return chosen;
  final here = ref.watch(myLocationProvider);
  if (here == null) return null;
  final dzongkhag = dzongkhagAt(here.latitude, here.longitude);
  if (dzongkhag == null) return null;
  String? town;
  var best = nearbyKm.toDouble();
  for (final v in ref.watch(moduleVenuesProvider(gymModuleKey)).valueOrNull ?? const <Venue>[]) {
    if (v.dzongkhag != dzongkhag || !v.hasLocation) continue;
    final km = distanceKm(here.latitude, here.longitude, v.latitude!, v.longitude!);
    if (km <= best) {
      best = km;
      town = venueArea(v);
    }
  }
  return (dzongkhag: dzongkhag, town: town);
});

/// The top's words. Where in Paro are you looking: the dzongkhag they are
/// in, from their location, which the page asks for each time it opens, or
/// the one they chose (just Where are you looking until then, or if they say
/// no: no place named that may not be theirs), and one drop-down of its
/// areas (Thimphu's until one is known), the one nearest them chosen. The
/// areas are its first ones ([startingAreas]) and every town a place is
/// registered in, so a new area joins the list by itself; under them the
/// other dzongkhags with places, and over them Use my location while it is
/// not known. Every kind of service counts its places in the area shown,
/// and Find services starts there. Under it, what Health Pro has: real
/// counts only.
class _HeroWords extends ConsumerStatefulWidget {
  final _Layout layout;
  final VoidCallback onExplore;

  /// Down to the map (Organisations near you), once an area is chosen.
  final VoidCallback onToMap;

  const _HeroWords({required this.layout, required this.onExplore, required this.onToMap});

  @override
  ConsumerState<_HeroWords> createState() => _HeroWordsState();
}

class _HeroWordsState extends ConsumerState<_HeroWords> {
  /// Where the page looks until it knows where they are.
  static const home = 'Thimphu';

  /// Areas listed before any place is registered in them (the client's
  /// list); every town with a place joins them.
  static const startingAreas = {
    'Thimphu': ['Babesa', 'Changzamtog', 'Motithang'],
  };

  bool _locating = false;

  /// The area drop-down, which the Dzongkhags count opens too.
  final _areas = MenuController();

  /// Asks for their location as the page opens: the browser's (or phone's)
  /// own question, unless they have already answered; nothing said on a no.
  @override
  void initState() {
    super.initState();
    if (ref.read(myLocationProvider) != null) return;
    _locating = true;
    locationIfAllowed().then((here) {
      if (!mounted) return;
      setState(() => _locating = false);
      // Find services needn't ask again this visit.
      ref.read(locationLookedUpProvider.notifier).state = true;
      if (here != null && ref.read(myLocationProvider) == null) ref.read(myLocationProvider.notifier).state = here;
    });
  }

  Future<void> _useMyLocation() async {
    setState(() => _locating = true);
    final ok = await runAction(context, () async {
      ref.read(myLocationProvider.notifier).state = await currentLocation();
    });
    if (!mounted) return;
    setState(() => _locating = false);
    // Where they are, rather than an area picked before; then down to its map.
    if (ok) {
      ref.read(servicesAreaProvider.notifier).state = null;
      _toMap();
    }
  }

  /// An area chosen (the drop-down or Jump to): down to its map.
  void _choose(ServicesArea area) {
    ref.read(servicesAreaProvider.notifier).state = area;
    _toMap();
  }

  /// After the frame that shows the area, so the map is already its town.
  void _toMap() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onToMap();
      });

  @override
  Widget build(BuildContext context) {
    final layout = widget.layout;
    final venues = ref.watch(moduleVenuesProvider(gymModuleKey)).valueOrNull ?? const <Venue>[];
    final here = ref.watch(myLocationProvider);
    final shown = ref.watch(_shownAreaProvider);
    final fromLocation = ref.watch(servicesAreaProvider) == null;

    // Their dzongkhag (from where they are, or chosen), Thimphu until known;
    // its areas A to Z, the one shown always among them; then the other
    // dzongkhags with places.
    final dzongkhag = shown?.dzongkhag ?? home;
    final areas = {
      ...?startingAreas[dzongkhag],
      for (final v in venues)
        if (v.dzongkhag == dzongkhag)
          if (venueArea(v) case final town?) town,
      if (shown?.town case final town?) town,
    }.toList()
      ..sort();
    final others = {
      for (final v in venues)
        if (v.dzongkhag != dzongkhag) v.dzongkhag,
    }.toList()
      ..sort();
    // Under the search, a tap away: the three dzongkhags with the most
    // places (real counts), the most first.
    final perDzongkhag = <String, int>{};
    for (final v in venues) {
      perDzongkhag[v.dzongkhag] = (perDzongkhag[v.dzongkhag] ?? 0) + 1;
    }
    final busiest = (perDzongkhag.entries.toList()..sort((a, b) => a.value != b.value ? b.value.compareTo(a.value) : a.key.compareTo(b.key)))
        .take(3)
        .toList();

    Widget entry(String label, ServicesArea area) {
      final on = shown == area;
      return MenuItemButton(
        onPressed: () => _choose(area),
        trailingIcon: on ? Icon(Icons.check_rounded, size: 18, color: _C.goldText) : null,
        child: Text(label, style: TextStyle(fontWeight: on ? FontWeight.w700 : FontWeight.w500, color: _C.ink)),
      );
    }

    final entries = <Widget>[
      if (here == null) ...[
        MenuItemButton(
          onPressed: _locating ? null : _useMyLocation,
          leadingIcon: Icon(Icons.my_location_rounded, size: 18, color: _C.navy),
          child: Text(_locating ? 'Finding you…' : 'Use my location'),
        ),
        const Divider(height: 9),
      ],
      entry('All of $dzongkhag', (dzongkhag: dzongkhag, town: null)),
      for (final a in areas) entry(a, (dzongkhag: dzongkhag, town: a)),
      if (others.isNotEmpty) ...[
        const Divider(height: 9),
        Padding(
          padding: EdgeInsets.fromLTRB(12, 6, 12, 4),
          child: Text(
            'OTHER DZONGKHAGS',
            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: 1.2, color: _C.body),
          ),
        ),
        for (final d in others) entry(d, (dzongkhag: d, town: null)),
      ],
    ];

    // Every place, in Find services, in the area shown (kept for the list there).
    void everyPlace() {
      if (shown != null) ref.read(servicesAreaProvider.notifier).state = shown;
      context.push('${GymRoutes.gyms}?type=$anyServiceType');
    }

    // The area: its drop-down opens under its part of the bar.
    final area = MenuAnchor(
      controller: _areas,
      crossAxisUnconstrained: false,
      alignmentOffset: const Offset(0, 14),
      style: MenuStyle(
        minimumSize: const WidgetStatePropertyAll(Size(280, 0)),
        maximumSize: const WidgetStatePropertyAll(Size(340, 380)),
        backgroundColor: WidgetStatePropertyAll(_C.paper),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(18))),
        padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(vertical: 8)),
      ),
      menuChildren: entries,
      builder: (context, menu, _) => _AreaField(
        // Their place only once it's known (where they are, or chosen);
        // never a place they might not be in.
        label: shown == null ? null : (shown.town ?? 'All of ${shown.dzongkhag}'),
        // The one nearest them, marked.
        nearMe: shown != null && fromLocation,
        // The anchor rebuilds this as it opens and closes.
        open: menu.isOpen,
        onTap: () => menu.isOpen ? menu.close() : menu.open(),
      ),
    );

    // The question (their dzongkhag once known) over the search bar.
    final search = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.travel_explore_rounded, size: 19, color: _C.blueText),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                shown == null ? 'Where are you looking?' : 'Where in ${shown.dzongkhag} are you looking?',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: _C.ink),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _AreaBar(
          area: area,
          locate: _LocateButton(located: here != null, locating: _locating, word: widget.layout.medium, onPressed: _useMyLocation),
          onGo: widget.onExplore,
        ),
        if (busiest.isNotEmpty) ...[
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Padding(
                padding: EdgeInsets.only(left: 4, right: 2),
                child: Text('Jump to', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: _C.body)),
              ),
              for (final MapEntry(key: name, value: n) in busiest)
                _AreaChip(
                  label: name,
                  count: n,
                  on: shown == (dzongkhag: name, town: null),
                  onTap: () => _choose((dzongkhag: name, town: null)),
                ),
            ],
          ),
        ],
      ],
    );

    // What Health Pro has: real counts only (nothing counted before places
    // exist). Each one leads somewhere: every place, the areas, the services.
    final dzongkhags = {for (final v in venues) v.dzongkhag}.length;
    final kinds = {for (final v in venues) v.type}.length;
    String counted(int n, String one, String many) => n == 1 ? one : many;
    final stats = <Widget>[
      const _Stat(
        icon: Icons.verified_user_rounded,
        top: 'Verified',
        bottom: 'places only',
        blue: true,
        tip: 'Every place is checked by the Health Pro team before it shows',
      ),
      if (venues.isEmpty)
        _Stat(icon: Icons.place_rounded, top: 'Across', bottom: 'Bhutan', tip: 'Choose your area', onTap: _areas.open)
      else ...[
        _Stat(
          icon: Icons.groups_rounded,
          count: venues.length,
          bottom: counted(venues.length, 'Organisation', 'Organisations'),
          tip: 'See every one',
          onTap: everyPlace,
        ),
        _Stat(
          icon: Icons.place_rounded,
          count: dzongkhags,
          bottom: counted(dzongkhags, 'Dzongkhag', 'Dzongkhags'),
          blue: true,
          tip: 'Choose a dzongkhag or area',
          onTap: _areas.open,
        ),
        _Stat(
          icon: Icons.spa_rounded,
          count: kinds,
          bottom: counted(kinds, 'Kind of service', 'Kinds of service'),
          tip: 'Explore the services',
          onTap: widget.onExplore,
        ),
      ],
    ];

    final size = layout.wide ? 66.0 : (layout.medium ? 56.0 : 44.0);
    final headline = TextStyle(
      fontSize: size,
      fontWeight: FontWeight.w800,
      height: 1.08,
      letterSpacing: -size * 0.02,
      color: _C.ink,
      shadows: [Shadow(color: _C.forest.withValues(alpha: 0.08), offset: const Offset(0, 6), blurRadius: 18)],
    );
    // Each line rises out of a fold as the page opens, polished (_Sheen); the
    // second in the teal of the logo's "Pro", a light gleam crossing it now
    // and then.
    Widget line(String text, {bool blue = false, required int delay}) {
      final words = FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: _closeStop(text, headline));
      return _RiseLine(delay: Duration(milliseconds: delay), child: _Sheen(child: blue ? _GleamText(child: words) : words));
    }
    const step = Duration(milliseconds: 100);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, part) in <Widget>[
          const _Badge('Your wellness, our priority'),
          Padding(
            padding: const EdgeInsets.only(top: 22),
            child: Semantics(
              header: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [line('Better mind.', delay: 120), line('Stronger body.', blue: true, delay: 260)],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 470),
              child: Text(
                'Hand-picked services, meditation centres, spas and active communities, right in your neighbourhood.',
                style: TextStyle(fontSize: layout.wide ? 18 : 16, height: 1.55, fontWeight: FontWeight.w500, color: _C.body),
              ),
            ),
          ),
          // The search and the counts under it as wide as each other, so their
          // edges line up (540: four counts side by side at their full size).
          Padding(
            padding: const EdgeInsets.only(top: 28),
            child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 540), child: search),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 22),
            child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 540), child: _StatRow(stats: stats)),
          ),
        ].indexed)
          // The headline (the second) rises line by line by itself.
          if (i == 1) part else FadeSlideIn(delay: step * i, offset: 18, child: part),
      ],
    );
  }
}

/// A line of the top's headline rising out of a fold just under it, [delay]
/// after the page opens (in place at once with Reduce motion).
class _RiseLine extends StatefulWidget {
  final Duration delay;
  final Widget child;

  const _RiseLine({required this.delay, required this.child});

  @override
  State<_RiseLine> createState() => _RiseLineState();
}

class _RiseLineState extends State<_RiseLine> with SingleTickerProviderStateMixin {
  static const _length = Duration(milliseconds: 950);
  late final AnimationController _c = AnimationController(vsync: this, duration: widget.delay + _length);
  late final Animation<double> _t = CurvedAnimation(
    parent: _c,
    curve: Interval(widget.delay.inMilliseconds / (widget.delay + _length).inMilliseconds, 1, curve: Curves.easeOutQuart),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotion(context)) {
      _c.value = 1;
    } else if (!_c.isAnimating && !_c.isCompleted) {
      _c.forward();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _t,
      child: widget.child,
      builder: (context, child) {
        final t = _t.value;
        return ClipRect(
          clipper: const _Fold(),
          // Nothing cut once it has risen.
          clipBehavior: t < 1 ? Clip.hardEdge : Clip.none,
          child: FractionalTranslation(
            translation: Offset(0, 1.2 * (1 - t)),
            child: Opacity(opacity: t, child: child),
          ),
        );
      },
    );
  }
}

/// The fold a headline line rises out of: just under the line, leaving room
/// for the tails of its g and y, and open everywhere else.
class _Fold extends CustomClipper<Rect> {
  const _Fold();

  @override
  Rect getClip(Size size) => Rect.fromLTRB(-size.width, -size.height, size.width * 2, size.height * 1.18);

  @override
  bool shouldReclip(_Fold old) => false;
}

/// [child], the headline's second line, in the logo's navy running into its
/// blue cross. On every fourth beat of the page, from the first (just after
/// the headline lands), a band of the logo's gold sweeps across it.
class _GleamText extends StatefulWidget {
  final Widget child;

  const _GleamText({required this.child});

  @override
  State<_GleamText> createState() => _GleamTextState();
}

class _GleamTextState extends State<_GleamText> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1300));
  int? _beat;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final beat = _Beat.of(context);
    if (_beat != null && beat != _beat && beat % 4 == 1 && !reduceMotion(context) && _inView(context)) _c.forward(from: 0);
    _beat = beat;
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  /// The line's colour [x] of the way across: the deepest green into the
  /// bright one, as the design's "Stronger body."
  static Color _base(double x) => Color.lerp(_C.headline, _C.goldDeep, ((x - 0.25) / 0.5).clamp(0.0, 1.0))!;

  @override
  Widget build(BuildContext context) {
    const band = 0.16;
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (context, child) {
        // Where the gleam is, from just off the left to just off the right; none while still.
        final at = _c.isAnimating ? -band + (1 + 2 * band) * Curves.easeInOutCubic.transform(_c.value) : null;
        return ShaderMask(
          blendMode: BlendMode.srcIn,
          shaderCallback: (bounds) {
            if (at == null) {
              return LinearGradient(colors: [_C.headline, _C.goldDeep], stops: [0.25, 0.75]).createShader(bounds);
            }
            const n = 48;
            final stops = [for (var i = 0; i <= n; i++) i / n];
            final colors = [
              for (final x in stops)
                Color.lerp(_base(x), const Color(0xFFBDF0CF), 0.9 * math.pow(math.max(0.0, 1 - (x - at).abs() / band), 2))!,
            ];
            return LinearGradient(colors: colors, stops: stops).createShader(bounds);
          },
          child: child,
        );
      },
    );
  }
}

/// The badge over the headline, as the green design has it: a soft sage
/// pill, the forest-green heart and its words.
class _Badge extends StatelessWidget {
  final String text;

  const _Badge(this.text);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 8, 18, 8),
      decoration: BoxDecoration(color: _C.goldSoft, borderRadius: BorderRadius.circular(999), border: Border.all(color: _C.badgeEdge)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.favorite_rounded, size: 16, color: _C.navy),
          const SizedBox(width: 9),
          Flexible(
            child: Text(
              text,
              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, letterSpacing: 0.1, color: _C.ink),
            ),
          ),
        ],
      ),
    );
  }
}

/// The small gold capitals over the area: AREA, or NEAR YOU.
TextStyle get _segmentLabel => TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: 1.2, color: _C.goldText);

/// The top's search, under its question: a white pill with the [area] (its
/// drop-down opens under it), Use my location ([locate]) and the round arrow
/// down to the services ([onGo]). Its edge turns the logo's blue under the
/// mouse.
class _AreaBar extends StatefulWidget {
  final Widget area;
  final Widget locate;
  final VoidCallback onGo;

  const _AreaBar({required this.area, required this.locate, required this.onGo});

  @override
  State<_AreaBar> createState() => _AreaBarState();
}

class _AreaBarState extends State<_AreaBar> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: Motion.of(context, Motion.hover),
        curve: Motion.ease,
        height: 72,
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: _C.night == 0 ? _C.field : null,
          // In the dark, glass: lit a little at its top, a hairline round it.
          gradient: _C.night == 0
              ? null
              : LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color.lerp(_C.field, Colors.white, 0.05 * _C.night)!, _C.field],
                ),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: _hover ? _C.blue.withValues(alpha: 0.75) : _C.fieldEdge, width: 1.4),
          boxShadow: [
            ..._C.shadow(alpha: _hover ? 0.12 : 0.09, blur: 30, dy: 14),
            // And a soft green glow round it under the mouse.
            if (_C.night > 0) BoxShadow(color: _C.goldDeep.withValues(alpha: (_hover ? 0.16 : 0.06) * _C.night), blurRadius: 28, spreadRadius: -6),
          ],
        ),
        child: Row(
          children: [
            Expanded(child: widget.area),
            const SizedBox(width: 6),
            widget.locate,
            const SizedBox(width: 8),
            _RoundArrow(tooltip: 'Explore services', onPressed: widget.onGo),
          ],
        ),
      ),
    );
  }
}

/// The search bar's area part: a quiet outline pin in a fine gold ring (an
/// arrow when it is where they are; the round arrow is the bar's one strong
/// button), AREA (NEAR YOU) over the area chosen, or Choose your area, and at
/// its end a chevron on a pale blue disc that turns up while its drop-down is
/// open; pale blue under the mouse, with the keyboard's focus and while open.
class _AreaField extends StatefulWidget {
  /// Null until an area is chosen or known.
  final String? label;
  final bool nearMe;
  final bool open;
  final VoidCallback onTap;

  const _AreaField({required this.label, required this.nearMe, required this.open, required this.onTap});

  @override
  State<_AreaField> createState() => _AreaFieldState();
}

class _AreaFieldState extends State<_AreaField> {
  bool _hover = false;
  bool _focus = false;

  @override
  Widget build(BuildContext context) {
    final label = widget.label;
    final lit = _hover || _focus || widget.open;
    final duration = Motion.of(context, Motion.hover);
    final radius = BorderRadius.circular(999);
    return Semantics(
      button: true,
      hint: 'Choose your area',
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: widget.onTap,
          onHover: (on) => setState(() => _hover = on),
          onFocusChange: (on) => setState(() => _focus = on),
          borderRadius: radius,
          splashFactory: NoSplash.splashFactory,
          overlayColor: const WidgetStatePropertyAll(Colors.transparent),
          child: AnimatedContainer(
            duration: duration,
            curve: Motion.ease,
            padding: const EdgeInsets.fromLTRB(0, 6, 8, 6),
            decoration: BoxDecoration(color: lit ? _C.blueSoft.withValues(alpha: 0.5) : _C.blueSoft.withValues(alpha: 0), borderRadius: radius),
            child: Row(
              children: [
                AnimatedContainer(
                  duration: duration,
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: lit ? _C.card : _C.card.withValues(alpha: 0)),
                  child: Icon(widget.nearMe ? Icons.near_me_rounded : Icons.location_on_rounded, size: 24, color: _C.navy),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(widget.nearMe ? 'NEAR YOU' : 'AREA', maxLines: 1, overflow: TextOverflow.ellipsis, style: _segmentLabel),
                      const SizedBox(height: 3),
                      Text(
                        label ?? 'Choose your area',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: label == null ? FontWeight.w500 : FontWeight.w700,
                          color: label == null ? _C.body : _C.navy,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                // The drop-down's chevron, plain to see at the field's end.
                AnimatedContainer(
                  duration: duration,
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: lit ? _C.card : _C.blueSoft),
                  child: AnimatedRotation(
                    turns: widget.open ? 0.5 : 0,
                    duration: duration,
                    curve: Motion.ease,
                    child: Icon(Icons.expand_more_rounded, size: 20, color: _C.blueText),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Use my location, beside the area: the browser (or phone) is asked where
/// they are. A crosshair in a fine blue ring, with Near me beside it from a
/// tablet's width ([word]); it turns with the page's beat while they are
/// being found, and turns pale blue once they are (never solid: the round
/// arrow is the bar's one strong button). Pressed again, it looks again, as
/// when they have moved.
class _LocateButton extends StatefulWidget {
  final bool located;
  final bool locating;
  final bool word;
  final VoidCallback onPressed;

  const _LocateButton({required this.located, required this.locating, required this.onPressed, this.word = false});

  @override
  State<_LocateButton> createState() => _LocateButtonState();
}

class _LocateButtonState extends State<_LocateButton> {
  bool _hover = false;
  bool _focus = false;

  @override
  Widget build(BuildContext context) {
    final on = widget.located;
    final lit = _hover || _focus;
    final what = widget.locating ? 'Finding you…' : (on ? 'Find me again' : 'Use my location');
    final icon = Icon(on ? Icons.my_location_rounded : Icons.location_searching_rounded, size: 20, color: _C.blueText);
    final turning = widget.locating
        ? _Drift(child: icon, builder: (context, drift, icon) => Transform.rotate(angle: drift * math.pi / 2, child: icon))
        : icon;
    return Tooltip(
      message: what,
      child: Semantics(
        button: true,
        label: what,
        excludeSemantics: true,
        onTap: widget.locating ? null : widget.onPressed,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: widget.locating ? null : widget.onPressed,
            onHover: (h) => setState(() => _hover = h),
            onFocusChange: (f) => setState(() => _focus = f),
            child: AnimatedContainer(
              duration: Motion.of(context, Motion.hover),
              curve: Motion.ease,
              width: widget.word ? null : 44,
              height: 44,
              padding: widget.word ? const EdgeInsets.fromLTRB(12, 0, 16, 0) : null,
              decoration: BoxDecoration(
                color: on ? _C.blueSoft : (lit ? _C.blueSoft.withValues(alpha: 0.6) : _C.card),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: _C.blue.withValues(alpha: on || lit ? 0.6 : 0.35), width: 1.4),
              ),
              child: widget.word
                  ? Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        turning,
                        const SizedBox(width: 6),
                        Text('Near me', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: _C.blueText)),
                      ],
                    )
                  : Center(child: turning),
            ),
          ),
        ),
      ),
    );
  }
}

/// A round button with an arrow, navy running into the logo's blue; lighter
/// and glowing blue under the mouse, its arrow stepping forward. Every other
/// beat of the page a soft blue ring ripples out from it, asking to be
/// pressed (not under the mouse, nor with Reduce motion).
/// One of the dzongkhags under the search: a pin, its name and how many
/// places it has, on a pale pill that lights the logo's blue under the mouse
/// or the keyboard's focus; navy once it is the area shown.
class _AreaChip extends StatefulWidget {
  final String label;
  final int count;
  final bool on;
  final VoidCallback onTap;

  const _AreaChip({required this.label, required this.count, required this.on, required this.onTap});

  @override
  State<_AreaChip> createState() => _AreaChipState();
}

class _AreaChipState extends State<_AreaChip> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final on = widget.on;
    final lit = _hover && !on;
    return Semantics(
      button: true,
      selected: on,
      label: '${widget.label}, ${widget.count} ${widget.count == 1 ? 'place' : 'places'}',
      excludeSemantics: true,
      child: Pressable(
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: widget.onTap,
            onHover: (h) => setState(() => _hover = h),
            onFocusChange: (h) => setState(() => _hover = h),
            customBorder: const StadiumBorder(),
            splashFactory: NoSplash.splashFactory,
            overlayColor: const WidgetStatePropertyAll(Colors.transparent),
            child: AnimatedContainer(
              duration: Motion.of(context, Motion.hover),
              curve: Motion.ease,
              padding: const EdgeInsets.fromLTRB(9, 6, 12, 6),
              decoration: BoxDecoration(
                color: on ? _C.forest : (lit ? _C.card : _C.card.withValues(alpha: 0.62)),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: on ? _C.forest : (lit ? _C.blue.withValues(alpha: 0.55) : _C.line)),
                boxShadow: [if (lit) BoxShadow(color: _C.blue.withValues(alpha: 0.14), blurRadius: 12, offset: const Offset(0, 4))],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.place_outlined, size: 15, color: on ? _C.goldLight : (lit ? _C.blueText : _C.goldText)),
                  const SizedBox(width: 5),
                  Text(widget.label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: on ? Colors.white : _C.ink)),
                  const SizedBox(width: 7),
                  Text(
                    '${widget.count}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: on ? _C.goldLight : _C.goldText,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RoundArrow extends StatefulWidget {
  final String tooltip;
  final VoidCallback onPressed;

  const _RoundArrow({required this.tooltip, required this.onPressed});

  @override
  State<_RoundArrow> createState() => _RoundArrowState();
}

class _RoundArrowState extends State<_RoundArrow> with SingleTickerProviderStateMixin {
  bool _hover = false;
  bool _focus = false;
  late final AnimationController _ripple = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500));
  int? _beat;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final beat = _Beat.of(context);
    if (_beat != null && beat != _beat && beat.isOdd && !_hover && !reduceMotion(context) && _inView(context)) {
      _ripple.forward(from: 0);
    }
    _beat = beat;
  }

  @override
  void dispose() {
    _ripple.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: _ripple,
              builder: (context, _) {
                if (!_ripple.isAnimating) return const SizedBox.shrink();
                final t = Curves.easeOutCubic.transform(_ripple.value);
                return Transform.scale(
                  scale: 1 + 0.6 * t,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: _C.blue.withValues(alpha: 0.16 * (1 - t)),
                      border: Border.all(color: _C.blue.withValues(alpha: 0.5 * (1 - t)), width: 1.6),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        _button(context),
      ],
    );
  }

  Widget _button(BuildContext context) {
    return Tooltip(
      message: widget.tooltip,
      child: Pressable(
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: widget.onPressed,
            onHover: (on) => setState(() => _hover = on),
            onFocusChange: (on) => setState(() => _focus = on),
            customBorder: const CircleBorder(),
            child: AnimatedContainer(
              duration: Motion.of(context, Motion.hover),
              curve: Motion.ease,
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: _hover || _focus ? _C.brandLit : _C.brand,
                boxShadow: [
                  BoxShadow(
                    color: _C.blue.withValues(alpha: _hover || _focus ? 0.42 : 0.22),
                    blurRadius: _hover || _focus ? 22 : 14,
                    spreadRadius: -3,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: AnimatedSlide(
                offset: Offset((_hover || _focus) && !reduceMotion(context) ? 0.12 : 0, 0),
                duration: Motion.of(context, Motion.hover),
                child: const Icon(Icons.arrow_forward_rounded, size: 22, color: Colors.white),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One of what Health Pro has, under the search: an icon on a pale blue or
/// gold disc ([blue]) over a real count (counting up from nought) or a
/// fact, and its label. Under the mouse [tip] says more; one that leads
/// somewhere ([onTap]) lifts onto a white tile, its disc popping.
class _Stat extends StatefulWidget {
  final IconData icon;
  final String? top;
  final int? count;
  final String bottom;
  final bool blue;
  final String? tip;
  final VoidCallback? onTap;

  const _Stat({required this.icon, this.top, this.count, required this.bottom, this.blue = false, this.tip, this.onTap});

  @override
  State<_Stat> createState() => _StatState();
}

class _StatState extends State<_Stat> {
  bool _hover = false;
  bool _focus = false;

  @override
  Widget build(BuildContext context) {
    final w = widget;
    // The counts big, in even-width figures that don't jiggle as they count
    // up; the fact (Verified) a step smaller.
    final strong = TextStyle(
      fontSize: w.count == null ? 17 : 26,
      fontWeight: FontWeight.w800,
      height: 1.15,
      letterSpacing: w.count == null ? 0 : -0.5,
      fontFeatures: const [FontFeature.tabularFigures()],
      color: _C.ink,
    );
    Widget fit(Widget child) => FittedBox(fit: BoxFit.scaleDown, child: child);
    final first = w.count == null
        ? Text(w.top!, style: strong)
        : TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: w.count!.toDouble()),
            duration: Motion.of(context, const Duration(milliseconds: 1400)),
            curve: Curves.easeOutCubic,
            builder: (context, value, _) => Text('${value.round()}', style: strong),
          );
    final motion = !reduceMotion(context);
    final lit = (_hover || _focus) && w.onTap != null;
    final duration = Motion.of(context, Motion.hover);
    // A count that leads somewhere takes the keyboard's focus too, and lights
    // up with it as under the mouse.
    Widget stat = Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: w.onTap,
        onHover: (on) => setState(() => _hover = on),
        onFocusChange: (on) => setState(() => _focus = on),
        borderRadius: BorderRadius.circular(16),
        splashFactory: NoSplash.splashFactory,
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
        child: AnimatedContainer(
          duration: duration,
          curve: Motion.ease,
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
          transform: Matrix4.translationValues(0, lit && motion ? -2 : 0, 0),
          decoration: BoxDecoration(
            color: _C.card.withValues(alpha: lit ? 1 : 0),
            borderRadius: BorderRadius.circular(16),
            boxShadow: [BoxShadow(color: _C.forest.withValues(alpha: lit ? 0.08 : 0), blurRadius: 16, offset: const Offset(0, 6))],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedScale(
                scale: lit && motion ? 1.12 : 1,
                duration: duration,
                curve: Motion.pop,
                // The design's icon, forest green, standing on its own.
                child: SizedBox(width: 30, height: 30, child: Icon(w.icon, size: 24, color: _C.navy)),
              ),
              const SizedBox(height: 8),
              fit(first),
              fit(Text(
                w.bottom,
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, height: 1.3, color: lit ? _C.navy : _C.body),
              )),
            ],
          ),
        ),
      ),
    );
    if (w.tip case final tip?) stat = Tooltip(message: tip, child: stat);
    return Semantics(
      label: '${w.count ?? w.top} ${w.bottom}',
      button: w.onTap != null,
      onTap: w.onTap,
      excludeSemantics: true,
      child: stat,
    );
  }
}

/// [stats] side by side with fine rules between them, on a pane of frosted
/// white; two by two where four in a row would shrink their words (a phone).
class _StatRow extends StatelessWidget {
  final List<Widget> stats;

  const _StatRow({required this.stats});

  /// The room four need side by side, each at its full size.
  static const fourAcross = 520.0;

  @override
  Widget build(BuildContext context) {
    Widget row(List<Widget> stats) => IntrinsicHeight(
          child: Row(
            children: [
              for (final (i, stat) in stats.indexed) ...[
                if (i > 0) VerticalDivider(width: 13, thickness: 1, indent: 6, endIndent: 6, color: _C.line),
                Expanded(child: stat),
              ],
            ],
          ),
        );
    // Straight on the page, as the green design has them: no pane behind.
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: LayoutBuilder(
        builder: (context, box) {
          final across = box.maxWidth < fourAcross ? 2 : stats.length;
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var at = 0; at < stats.length; at += across) ...[
                if (at > 0) Divider(height: 13, thickness: 1, indent: 12, endIndent: 12, color: _C.line),
                row(stats.sublist(at, math.min(at + across, stats.length))),
              ],
            ],
          );
        },
      ),
    );
  }
}

// ─── Sections coming into view ─────────────────────────────────────────────

/// A section that rises into place the first time it scrolls into view
/// (at once with Reduce motion).
class _Reveal extends StatefulWidget {
  final Widget child;

  const _Reveal({required this.child});

  @override
  State<_Reveal> createState() => _RevealState();
}

class _RevealState extends State<_Reveal> {
  bool _shown = false;
  ScrollPosition? _position;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _shown = true;
      return;
    }
    _position?.removeListener(_check);
    _position = Scrollable.maybeOf(context)?.position;
    _position?.addListener(_check);
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  void _check() {
    if (_shown || !mounted) return;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    if (_topOnScreen(context, box) < MediaQuery.sizeOf(context).height * 0.92) {
      _position?.removeListener(_check);
      setState(() => _shown = true);
    }
  }

  @override
  void dispose() {
    _position?.removeListener(_check);
    super.dispose();
  }

  /// How far below its place a section waits to rise.
  static const rise = 28.0;

  @override
  Widget build(BuildContext context) {
    const duration = Duration(milliseconds: 750);
    return _Revealed(
      shown: _shown,
      child: AnimatedOpacity(
        opacity: _shown ? 1 : 0,
        duration: duration,
        curve: Curves.easeOut,
        child: AnimatedContainer(
          duration: duration,
          curve: Curves.easeOutCubic,
          transform: Matrix4.translationValues(0, _shown ? 0 : rise, 0),
          child: widget.child,
        ),
      ),
    );
  }
}

/// Whether the section around has scrolled into view, for what's in it.
class _Revealed extends InheritedWidget {
  final bool shown;

  const _Revealed({required this.shown, required super.child});

  /// Shown, or not in a section that waits (it shows at once).
  static bool of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<_Revealed>()?.shown ?? true;

  @override
  bool updateShouldNotify(_Revealed old) => old.shown != shown;
}

/// The page's beat: the light along How it works moves on with each one,
/// and the map's pins pulse on it. It counts nothing with Reduce motion on.
class _Beat extends InheritedNotifier<ValueNotifier<int>> {
  /// Starts the beat again from now.
  final VoidCallback restart;

  const _Beat({required ValueNotifier<int> beats, required this.restart, required super.child}) : super(notifier: beats);

  static const interval = Duration(seconds: 2);

  /// The beats so far, from 0.
  static int of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<_Beat>()?.notifier?.value ?? 0;

  /// The beats so far, without listening for more (in a tap, say).
  static int peek(BuildContext context) => context.getInheritedWidgetOfExactType<_Beat>()?.notifier?.value ?? 0;

  /// Starts the page's beat again from now, as when someone picks a step.
  static void restartOf(BuildContext context) => context.getInheritedWidgetOfExactType<_Beat>()?.restart();
}

/// Whether any of [context]'s box is on the screen (true before it is laid
/// out), so what moves with the beat rests while scrolled away.
bool _inView(BuildContext context) {
  final box = context.findRenderObject();
  if (box is! RenderBox || !box.hasSize || !box.attached) return true;
  final top = _topOnScreen(context, box);
  return top < MediaQuery.sizeOf(context).height && top + box.size.height > 0;
}

/// The page's beat as smooth motion, for what drifts and breathes: [builder]
/// gets the beats so far, each one glided in over most of its two seconds,
/// so the page rests a moment between beats. Still with Reduce motion (no
/// beat), and while scrolled away.
class _Drift extends StatefulWidget {
  final Widget Function(BuildContext context, double drift, Widget? child) builder;
  final Widget? child;

  const _Drift({required this.builder, this.child});

  @override
  State<_Drift> createState() => _DriftState();
}

class _DriftState extends State<_Drift> with SingleTickerProviderStateMixin {
  /// Each beat's glide: shorter than the beat, so the page settles in between.
  static const glide = Duration(milliseconds: 1700);

  late final AnimationController _c = AnimationController(vsync: this, duration: glide, value: 1);
  int? _beat;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final beat = _Beat.of(context);
    if (reduceMotion(context)) {
      _c.value = 1;
    } else if (_beat != null && beat != _beat) {
      if (_inView(context)) {
        _c.forward(from: 0);
      } else {
        _c.value = 1;
      }
    }
    _beat = beat;
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (context, child) => widget.builder(context, (_beat ?? 0) - 1 + Curves.easeInOutSine.transform(_c.value), child),
    );
  }
}

/// One of a section's cards: it rises into place [order] fifths of a second
/// after the section comes into view, so a row of cards arrives one after
/// another.
class _RevealItem extends StatefulWidget {
  final int order;
  final Widget child;

  const _RevealItem({required this.order, required this.child});

  @override
  State<_RevealItem> createState() => _RevealItemState();
}

class _RevealItemState extends State<_RevealItem> with SingleTickerProviderStateMixin {
  static const _step = Duration(milliseconds: 200);
  late final Duration _delay = _step * widget.order.clamp(0, 8) + const Duration(milliseconds: 150);
  late final AnimationController _c = AnimationController(vsync: this, duration: _delay + Motion.card);
  late final Animation<double> _t = CurvedAnimation(
    parent: _c,
    curve: Interval(_delay.inMilliseconds / (_delay + Motion.card).inMilliseconds, 1, curve: Motion.ease),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotion(context)) {
      _c.value = 1;
    } else if (_Revealed.of(context) && !_c.isAnimating && !_c.isCompleted) {
      _c.forward();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _t,
      child: widget.child,
      builder: (context, child) => Opacity(
        opacity: _t.value,
        child: Transform.translate(offset: Offset(0, 36 * (1 - _t.value)), child: child),
      ),
    );
  }
}

// ─── Services ──────────────────────────────────────────────────────────────

/// Explore our services, as the design has it: six of the kinds of service
/// the team has set up in Service types (Gym, Swimming, Massage...), those
/// with places first, each lot in the team's order, as the design's leaning
/// photo cards, each with how many places there are in the area the top
/// shows (all told when none). Each opens its places in Find services, in
/// that area; View all services opens Find services, which has every kind.
class _Services extends ConsumerWidget {
  final _Layout layout;
  final List<ModuleMenuItem> serviceLinks;
  final VoidCallback onFindGym;

  const _Services({super.key, required this.layout, required this.serviceLinks, required this.onFindGym});

  /// How many kinds the page shows (the design's six); View all services
  /// has them all.
  static const shown = 6;

  /// The six kinds of the user's forest-green design, in its order (read
  /// across: Fitness & Gym, Swimming, Cycling, then Yoga & Meditation, Spa &
  /// Wellness, Outdoor); each the first of its keys the team shows.
  static const designKinds = [
    ['gym', 'fitness_centre'],
    ['swimming'],
    ['cycling'],
    ['yoga_meditation'],
    ['wellness_centre', 'hot_stone_bath'],
    ['trekking'],
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final placesNow = ref.watch(moduleVenuesProvider(gymModuleKey));
    final kindsNow = ref.watch(venueTypesProvider);
    final venues = placesNow.valueOrNull ?? const <Venue>[];
    final master = kindsNow.valueOrNull ?? const <VenueType>[];
    // Until both have come, the cards wait as soft shapes: chosen from the
    // kinds alone they would be others a moment later (and fetch their
    // photos for nothing).
    final waiting = (placesNow.isLoading && !placesNow.hasValue) || (kindsNow.isLoading && !kindsNow.hasValue);
    final area = ref.watch(_shownAreaProvider);
    final count = <String, int>{};
    final inDzongkhag = <String, int>{};
    final total = <String, int>{};
    for (final v in venues) {
      total[v.type] = (total[v.type] ?? 0) + 1;
      if (area == null || _inArea(area, v)) count[v.type] = (count[v.type] ?? 0) + 1;
      if (area != null && v.dzongkhag == area.dzongkhag) inDzongkhag[v.type] = (inDzongkhag[v.type] ?? 0) + 1;
    }
    // In the team's order; one with none yet only when they show it (Coming
    // soon), after every kind with places.
    final offered = [
      for (final t in findableTypes(master, venues))
        if (t.showWhenEmpty || (total[t.key] ?? 0) > 0) t,
    ];
    // The forest-green design's six kinds first, in its order, each with its
    // photo (the user's call; their counts are still real), then those with
    // places, then the rest.
    final design = [
      for (final keys in designKinds)
        for (final t in offered.where((t) => keys.contains(t.key)).take(1)) t,
    ];
    final types = {
      ...design,
      ...offered.where((t) => (total[t.key] ?? 0) > 0),
      ...offered.where((t) => (total[t.key] ?? 0) == 0),
    }.take(shown).toList();
    void open(VenueType type) {
      // The area they were shown, kept for the list.
      if (area != null) ref.read(servicesAreaProvider.notifier).state = area;
      context.push('${GymRoutes.gyms}?type=${Uri.encodeQueryComponent(type.key)}');
    }

    final intro = _Intro(
      layout: layout,
      eyebrow: 'EXPLORE OUR SERVICES',
      title: 'Find the services that suit your needs',
      accent: 'your needs',
      // Two lines beside the cards, as the design has it.
      titleSize: layout.wide ? layout.titleSize * 0.92 : null,
      text: 'From fitness to wellness: the kinds of service on Health Pro, and how many places offer each near you.',
      action: Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          _Button(label: 'View all services', onPressed: onFindGym),
          for (final link in serviceLinks)
            _Button(label: link.title, icon: link.icon, look: _Look.outline, onPressed: () => link.open(context)),
        ],
      ),
    );
    final cards = waiting
        ? Semantics(
            container: true,
            label: 'Loading the services',
            child: _Collage(
              layout: layout,
              count: shown,
              card: (i, _, lean) => _RevealItem(order: i, child: _TypeCardWaiting(lean: lean)),
            ),
          )
        : types.isEmpty
            ? Text('Services open soon.', style: _bodyText(layout))
            : _Collage(
                layout: layout,
                count: types.length,
                card: (i, featured, lean) {
                  final t = types[i];
                  return _RevealItem(
                    order: i,
                    child: _TypeCard(
                      compact: !layout.medium,
                      featured: featured,
                      lean: lean,
                      type: t,
                      none: (count[t.key] ?? 0) == 0,
                      countText: _placesText(
                        area: area,
                        inArea: count[t.key] ?? 0,
                        inDzongkhag: inDzongkhag[t.key] ?? 0,
                        total: total[t.key] ?? 0,
                      ),
                      onTap: () => open(t),
                    ),
                  );
                },
              );
    return Padding(
      padding: EdgeInsets.symmetric(vertical: layout.section * 0.6),
      child: _Frame(
        layout: layout,
        child: layout.wide
            ? Row(
                children: [
                  SizedBox(width: 400, child: intro),
                  const SizedBox(width: 44),
                  Expanded(child: cards),
                ],
              )
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [intro, const SizedBox(height: 32), cards]),
      ),
    );
  }
}

/// The kinds' cards. Six three across: one leaning block of three columns
/// whose two cards each interlock in height (the featured first card the
/// largest, at the top left), the block leaning as one so its gaps run
/// straight. Otherwise rows of three (two on a phone), of uneven widths and
/// heights, every other row stepped across, as the design lays them; three
/// across, the first card is the featured one, as in the user's design: much
/// wider, and standing taller than the two beside it.
class _Collage extends StatelessWidget {
  final _Layout layout;
  final int count;

  /// The [i]th card; [featured] for the large first one; [lean] when the
  /// card leans by itself (not inside the leaning block).
  final Widget Function(int i, bool featured, bool lean) card;

  const _Collage({required this.layout, required this.count, required this.card});

  /// The block's columns: each one's width, and its two cards' shares of
  /// its height (top, bottom), so no two neighbours line up.
  static const _columns = [
    (13, [0.6, 0.4]),
    (10, [0.42, 0.58]),
    (10, [0.53, 0.47]),
  ];

  Widget _mosaic(double tall) {
    const gap = 16.0;
    final height = tall * 2.3;
    return Padding(
      // Room at the sides for the lean.
      padding: const EdgeInsets.symmetric(horizontal: 22),
      child: Transform(
        alignment: Alignment.center,
        transform: _TypeCard.leaning,
        child: SizedBox(
          height: height,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (c, (flex, shares)) in _columns.indexed) ...[
                if (c > 0) const SizedBox(width: gap),
                Expanded(
                  flex: flex,
                  child: Column(
                    children: [
                      for (final (r, share) in shares.indexed) ...[
                        if (r > 0) const SizedBox(height: gap),
                        // Read across: the top row first, then the one under it.
                        SizedBox(height: (height - gap) * share, child: card(c + r * 3, c == 0 && r == 0, false)),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  static const _widths3 = [
    [15, 9, 9],
    [11, 10, 11],
  ];

  /// Even on a phone, so each name has room.
  static const _widths2 = [
    [1, 1],
  ];

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final across = box.maxWidth >= 560 ? 3 : 2;
        final tall = layout.wide ? 176.0 : (layout.medium ? 150.0 : 124.0);
        if (across == 3 && count == _columns.length * 2) return _mosaic(tall);
        final rows = <Widget>[];
        for (var start = 0, r = 0; start < count; start += across, r++) {
          final size = math.min(across, count - start);
          final pattern = across == 3 ? _widths3 : _widths2;
          final widths = pattern[r % pattern.length];
          final full = size == across;
          final feature = across == 3 && r == 0 && full;
          final height = tall * (r.isEven ? 1 : 0.86) * (feature ? 1.16 : 1);
          rows.add(Padding(
            padding: EdgeInsets.only(
              top: r == 0 ? 0 : 18,
              left: layout.medium && r.isEven ? 22 : 0,
              right: layout.medium && r.isOdd ? 22 : 0,
            ),
            child: SizedBox(
              height: height,
              child: Row(
                // The featured card stands taller than the two beside it.
                crossAxisAlignment: feature ? CrossAxisAlignment.end : CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < size; i++) ...[
                    if (i > 0) const SizedBox(width: 16),
                    Expanded(
                      flex: full ? widths[i] : 1,
                      child: feature && i > 0
                          ? SizedBox(height: height * 0.82, child: card(start + i, false, true))
                          : card(start + i, feature && i == 0, true),
                    ),
                  ],
                  // An unfinished row keeps the others' card sizes.
                  if (!full) Spacer(flex: across - size),
                ],
              ),
            ),
          ));
        }
        // Room at the sides for the cards' lean.
        return Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Column(children: rows));
      },
    );
  }
}

/// One kind of service: its photo (the one the team set, else the gym's
/// own, else its 3D picture on its colour), leaning as the design's cards
/// do, under a navy shade; its icon (in its colour) on a white disc, its
/// name and arrow along the foot, and how many places there are at the top.
/// Under the mouse it lifts on a glow of the logo's blue, the photo draws
/// closer, and its edge and arrow light gold.
class _TypeCard extends StatefulWidget {
  final VenueType type;
  final String countText;

  /// None in the area shown (the count is quieter).
  final bool none;
  final VoidCallback onTap;

  /// On a phone's narrow card: a smaller icon and name, no arrow.
  final bool compact;

  /// The large first card: a bigger name.
  final bool featured;

  /// Leaning by itself (false inside the leaning block, which leans for it).
  final bool lean;

  const _TypeCard({
    required this.type,
    required this.countText,
    required this.none,
    required this.onTap,
    this.compact = false,
    this.featured = false,
    this.lean = true,
  });

  /// Leaning forward and rising to the right.
  static Matrix4 get leaning => Matrix4.skew(-0.1, -0.035);

  @override
  State<_TypeCard> createState() => _TypeCardState();
}

/// Where a kind's card will be while the kinds and their places load: its
/// leaning shape in the page's sand, a light passing over it (still with
/// Reduce motion).
class _TypeCardWaiting extends StatelessWidget {
  final bool lean;

  const _TypeCardWaiting({this.lean = true});

  @override
  Widget build(BuildContext context) {
    return Transform(
      alignment: Alignment.center,
      transform: lean ? _TypeCard.leaning : Matrix4.identity(),
      child: Shimmer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [_C.pale, _C.sand]),
            border: Border.all(color: _C.card.withValues(alpha: 0.7)),
          ),
        ),
      ),
    );
  }
}

/// [style] made small enough (down to [least]) that [text]'s longest word
/// fits [width], so a name never breaks inside a word on a narrow card.
TextStyle _wordsFit(BuildContext context, String text, TextStyle style, double width, {double least = 11}) {
  final full = DefaultTextStyle.of(context).style.merge(style);
  final painter = TextPainter(textDirection: Directionality.of(context), textScaler: MediaQuery.textScalerOf(context), maxLines: 1);
  var widest = 0.0;
  for (final word in text.split(' ')) {
    painter
      ..text = TextSpan(text: word, style: full)
      ..layout();
    widest = math.max(widest, painter.width);
  }
  painter.dispose();
  if (widest <= width || full.fontSize == null) return style;
  return style.copyWith(fontSize: math.max(least, full.fontSize! * width / widest * 0.98));
}

class _TypeCardState extends State<_TypeCard> {
  bool _hover = false;
  bool _focus = false;

  @override
  Widget build(BuildContext context) {
    final type = widget.type;
    final compact = widget.compact;
    final accent = type.colorOr(_C.forest);
    // The keyboard's focus lifts it as the mouse does.
    final hover = (_hover || _focus) && !reduceMotion(context);
    final duration = Motion.of(context, Motion.card);
    final radius = BorderRadius.circular(20);
    Widget art() => DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color.lerp(accent, Colors.white, 0.45)!, Color.lerp(accent, _C.forest, 0.35)!],
            ),
          ),
          child: Align(
            alignment: const Alignment(0.7, -0.35),
            child: Image.asset(
              type.artAsset,
              package: 'health_pro_core',
              width: 76,
              height: 76,
              filterQuality: FilterQuality.medium,
              excludeFromSemantics: true,
              errorBuilder: (_, __, ___) => Icon(type.iconData, size: 46, color: Colors.white),
            ),
          ),
        );
    final photo = type.photo;
    // The photo comes in over the kind's own colour and 3D picture: never an
    // empty card while it loads (or if it can't).
    final background = photo != null
        ? Stack(
            fit: StackFit.expand,
            children: [
              art(),
              Image.network(
                photo,
                fit: BoxFit.cover,
                frameBuilder: (context, image, frame, synchronous) => synchronous
                    ? image
                    : AnimatedOpacity(
                        opacity: frame == null ? 0 : 1,
                        duration: Motion.of(context, Motion.card),
                        curve: Motion.ease,
                        child: image,
                      ),
                errorBuilder: (_, __, ___) => const SizedBox.shrink(),
              ),
            ],
          )
        : type.key == gymVenueType
            ? const GymPhoto('gym')
            : art();
    final name = TextStyle(
      fontSize: compact ? 13.5 : (widget.featured ? 19 : 15),
      fontWeight: FontWeight.w800,
      height: 1.2,
      color: Colors.white,
      shadows: const [Shadow(color: Color(0x66000000), blurRadius: 8)],
    );
    return Transform(
      alignment: Alignment.center,
      transform: widget.lean ? _TypeCard.leaning : Matrix4.identity(),
      child: AnimatedContainer(
        duration: duration,
        curve: Motion.ease,
        transform: Matrix4.translationValues(0, hover ? -8 : 0, 0),
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: [
            BoxShadow(
              color: _C.forest.withValues(alpha: hover ? 0.32 : 0.18),
              blurRadius: hover ? 34 : 20,
              spreadRadius: -4,
              offset: Offset(0, hover ? 20 : 10),
            ),
            if (hover) BoxShadow(color: _C.blue.withValues(alpha: 0.2), blurRadius: 28, spreadRadius: -6, offset: const Offset(0, 12)),
          ],
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: Material(
            color: _C.forest,
            child: InkWell(
              onTap: widget.onTap,
              onHover: (on) => setState(() => _hover = on),
              onFocusChange: (on) => setState(() => _focus = on),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  AnimatedScale(scale: hover ? 1.07 : 1, duration: duration, curve: Motion.ease, child: background),
                  // The photo as it is, as the green design shows them: only a
                  // soft shade of deep green along the foot, under the name's
                  // glass. Under the mouse it lifts a little more.
                  AnimatedOpacity(
                    opacity: hover ? 0.75 : 1,
                    duration: duration,
                    curve: Motion.ease,
                    child: const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.bottomCenter,
                          end: Alignment.topCenter,
                          colors: [Color(0x99102A1E), Color(0x33102A1E), Color(0x00102A1E), Color(0x14102A1E)],
                          stops: [0, 0.32, 0.62, 1],
                        ),
                      ),
                    ),
                  ),
                  // Its edge: a fine white light, brighter under the mouse.
                  AnimatedContainer(
                    duration: duration,
                    curve: Motion.ease,
                    decoration: BoxDecoration(
                      borderRadius: radius,
                      border: Border.all(color: Colors.white.withValues(alpha: hover ? 0.7 : 0.22), width: hover ? 1.6 : 1),
                    ),
                  ),
                  Positioned(
                    top: 10,
                    left: 12,
                    right: 12,
                    child: _Upright(
                      child: Align(
                        alignment: Alignment.centerRight,
                        // Short of room the count gets a little smaller, never cut off.
                        // On navy glass with a gold light, as the map's count is;
                        // quieter when there are none in the area shown.
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Container(
                            padding: const EdgeInsets.fromLTRB(8, 5, 10, 5),
                            decoration: BoxDecoration(
                              color: _C.navyDeep.withValues(alpha: widget.none ? 0.42 : 0.6),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: Colors.white.withValues(alpha: 0.24)),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 6,
                                  height: 6,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: widget.none ? Colors.white.withValues(alpha: 0.6) : _C.goldLight,
                                    boxShadow: [if (!widget.none) const BoxShadow(color: _C.goldLight, blurRadius: 6)],
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  widget.countText,
                                  maxLines: 1,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.1,
                                    color: Colors.white.withValues(alpha: widget.none ? 0.82 : 1),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: compact ? 8 : 12,
                    bottom: compact ? 8 : 12,
                    right: compact ? 8 : 12,
                    child: _Upright(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        // The name on a pill of frosted glass, as the green design has it.
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: BackdropFilter(
                            filter: ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                            child: AnimatedContainer(
                              duration: duration,
                              curve: Motion.ease,
                              padding: EdgeInsets.fromLTRB(compact ? 4 : 5, compact ? 4 : 5, compact ? 10 : 14, compact ? 4 : 5),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: hover ? 0.3 : 0.2),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(color: Colors.white.withValues(alpha: 0.4)),
                              ),
                              child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // Its icon on a soft sage disc; polished leaf green under the mouse.
                          AnimatedContainer(
                            duration: duration,
                            curve: Motion.ease,
                            width: compact ? 24 : (widget.featured ? 32 : 28),
                            height: compact ? 24 : (widget.featured ? 32 : 28),
                            decoration: BoxDecoration(
                              color: hover ? null : _C.goldSoft,
                              gradient: hover ? _C.metal : null,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              type.iconData,
                              size: compact ? 13 : (widget.featured ? 17 : 15),
                              color: hover ? Colors.white : Color.lerp(accent, _C.forest, 0.4),
                            ),
                          ),
                          SizedBox(width: compact ? 7 : 9),
                          // Each word whole: on a narrow card the name gets a little
                          // smaller rather than break inside a word ("Physiotherap / y").
                          Flexible(
                            child: LayoutBuilder(
                              builder: (context, box) => Text(
                                type.name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: _wordsFit(context, type.name, name, box.maxWidth),
                              ),
                            ),
                          ),
                          if (!compact) ...[
                            const SizedBox(width: 4),
                            AnimatedSlide(
                              offset: Offset(hover ? 0.3 : 0, 0),
                              duration: duration,
                              child: const Icon(Icons.chevron_right_rounded, size: 18, color: Colors.white),
                            ),
                          ],
                        ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// [child] in a leaning card, its words set upright again (the card's lean
/// undone across, its rise kept), as the design's labels are.
class _Upright extends StatelessWidget {
  final Widget child;

  const _Upright({required this.child});

  @override
  Widget build(BuildContext context) => Transform(alignment: Alignment.center, transform: Matrix4.skewX(0.1), child: child);
}

// ─── Your town ─────────────────────────────────────────────────────────────

/// Under the town's name on the map: a gold light, how many places are on
/// Health Pro there ([text]), then Explore ([explore]; on a phone the arrow
/// alone) to Find services, on frosted glass that brightens under the mouse
/// and with the keyboard's focus. Short of room it gets a little smaller,
/// never cut off.
class _PlacesPill extends StatefulWidget {
  final String text;
  final bool explore;
  final VoidCallback onTap;

  const _PlacesPill({required this.text, required this.explore, required this.onTap});

  @override
  State<_PlacesPill> createState() => _PlacesPillState();
}

class _PlacesPillState extends State<_PlacesPill> {
  bool _hover = false;
  bool _focus = false;

  @override
  Widget build(BuildContext context) {
    const gold = _C.goldLight;
    final lit = _hover || _focus;
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: widget.onTap,
          onHover: (on) => setState(() => _hover = on),
          onFocusChange: (on) => setState(() => _focus = on),
          customBorder: const StadiumBorder(),
          splashFactory: NoSplash.splashFactory,
          overlayColor: const WidgetStatePropertyAll(Colors.transparent),
          child: Pressable(
            child: AnimatedContainer(
              duration: Motion.of(context, Motion.hover),
              curve: Motion.ease,
              padding: const EdgeInsets.fromLTRB(14, 9, 16, 9),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: lit ? 0.14 : 0.08),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: gold.withValues(alpha: lit ? 0.6 : 0.3)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      color: gold,
                      shape: BoxShape.circle,
                      boxShadow: [BoxShadow(color: gold, blurRadius: 8)],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text.rich(
                    TextSpan(children: [
                      TextSpan(text: widget.text),
                      if (widget.explore) ...[
                        TextSpan(text: '  ·  ', style: TextStyle(color: Colors.white.withValues(alpha: 0.4))),
                        const TextSpan(text: 'Explore', style: TextStyle(color: gold, fontWeight: FontWeight.w700)),
                      ],
                    ]),
                    maxLines: 1,
                    style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: Colors.white),
                  ),
                  const SizedBox(width: 6),
                  AnimatedSlide(
                    offset: Offset(lit ? 0.25 : 0, 0),
                    duration: Motion.of(context, Motion.hover),
                    child: const Icon(Icons.arrow_forward_rounded, size: 16, color: gold),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The middle of [places] (they have locations); null for none.
LatLng? _middleOf(List<Venue> places) {
  if (places.isEmpty) return null;
  var lat = 0.0, lng = 0.0;
  for (final v in places) {
    lat += v.latitude!;
    lng += v.longitude!;
  }
  return LatLng(lat / places.length, lng / places.length);
}
class _TownBand extends ConsumerWidget {
  final _Layout layout;
  final VoidCallback onFindGym;

  const _TownBand({super.key, required this.layout, required this.onFindGym});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Every place registered on Health Pro (verified), each pinned where it
    // was registered: a new one shows by itself.
    final venues = ref.watch(moduleVenuesProvider(gymModuleKey)).valueOrNull ?? const <Venue>[];
    final area = ref.watch(_shownAreaProvider);
    // The places of the area chosen (or where they are); the map's town is
    // the one in among them, and the map takes in every one of them.
    final inArea = [for (final v in venues) if (area != null && v.hasLocation && _inArea(area, v)) v];
    final town = MapTown.pick(dzongkhag: area?.dzongkhag, here: _middleOf(inArea) ?? ref.watch(myLocationProvider));
    final focus = area != null ? inArea : [for (final v in venues) if (v.hasLocation && v.dzongkhag == town.dzongkhag) v];
    // Every place there, pinned or not yet (no spot on the map given).
    final counted = area == null ? venues : [for (final v in venues) if (_inArea(area, v)) v];
    // No town named that may not be theirs (the user's call): Bhutan's, over
    // the capital's streets, until their location (in Bhutan) or chosen area
    // is known.
    final place = area == null ? 'Bhutan' : town.name;
    // "1 place in Chang Lam · 10 in Thimphu": the area's places, then its
    // dzongkhag's when it has more; never "none".
    String places(int n) => n == 1 ? '1 place' : '$n places';
    final inDzongkhag = area == null ? 0 : venues.where((v) => v.dzongkhag == area.dzongkhag).length;
    final counts = [
      if (area == null) ...[if (venues.isNotEmpty) '${places(venues.length)} across Bhutan']
      else ...[
        if (counted.isNotEmpty) '${places(counted.length)} in ${area.town ?? area.dzongkhag}',
        if (area.town != null && inDzongkhag > counted.length)
          counted.isEmpty ? '${places(inDzongkhag)} in ${area.dzongkhag}' : '$inDzongkhag in ${area.dzongkhag}',
      ],
    ].join(' · ');
    // On a computer the words stand at the left of the map, the town to
    // their right; narrower, under it.
    final aside = layout.wide;
    final size = layout.wide ? 38.0 : (layout.medium ? 32.0 : 25.0);
    final corners = BorderRadius.circular(layout.wide ? 28 : 22);
    final eyebrow = Text(
      area == null ? 'HEALTH PRO ACROSS' : 'HEALTH PRO IN',
      style: TextStyle(
        fontSize: layout.medium ? 12.5 : 11.5,
        fontWeight: FontWeight.w700,
        letterSpacing: 3,
        color: Colors.white.withValues(alpha: 0.8),
      ),
    );
    // The kinds of service, to name those on the map; each opens its places
    // in Find services, in the area shown.
    final kinds = {for (final t in ref.watch(venueTypesProvider).valueOrNull ?? const <VenueType>[]) t.key: t};
    void openKind(VenueType type) {
      if (area != null) ref.read(servicesAreaProvider.notifier).state = area;
      context.push('${GymRoutes.gyms}?type=${Uri.encodeQueryComponent(type.key)}');
    }

    // The words, given the places the map pinned: how many the map itself
    // shows when that isn't what the pill counts ("22 pinned on this map":
    // the pill counts Bhutan until their area is known, the map shows one
    // town, still unnamed; and a place with no spot given has no pin), and on
    // a computer its kinds of service, the most first, each opening its
    // places.
    Widget caption(List<Venue> pinned) {
      final note = pinned.isEmpty || pinned.length == counted.length ? null : '${pinned.length} pinned on this map';
      final perKind = <String, int>{};
      for (final v in pinned) {
        if (kinds.containsKey(v.type)) perKind[v.type] = (perKind[v.type] ?? 0) + 1;
      }
      final onMap = perKind.entries.toList()
        ..sort((a, b) => a.value != b.value ? b.value.compareTo(a.value) : kinds[a.key]!.name.compareTo(kinds[b.key]!.name));
      return Padding(
        padding: aside ? const EdgeInsets.fromLTRB(56, 0, 24, 0) : EdgeInsets.fromLTRB(24, 0, 24, layout.medium ? 32 : 30),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: aside ? CrossAxisAlignment.start : CrossAxisAlignment.center,
          children: [
            // A short gold rule leads the words in from the left.
            if (aside)
              Row(mainAxisSize: MainAxisSize.min, children: [
                Container(width: 28, height: 1.5, color: _C.goldLight),
                const SizedBox(width: 12),
                eyebrow,
              ])
            else
              eyebrow,
            SizedBox(height: aside ? 12 : 8),
            // The map's title: the town's name in gold (the section's heading
            // says the rest), fading over to their town once it's known.
            AnimatedSwitcher(
              duration: Motion.of(context, Motion.card),
              layoutBuilder: (current, previous) => Stack(
                alignment: aside ? Alignment.centerLeft : Alignment.center,
                children: [...previous, if (current != null) current],
              ),
              child: Text(
                place,
                key: ValueKey(place),
                textAlign: aside ? TextAlign.start : TextAlign.center,
                style: _titleStyle(size * 1.25, color: _C.goldLight).copyWith(shadows: const [Shadow(color: Color(0x99000000), blurRadius: 24)]),
              ),
            ),
            // How many places there are: in the area, and in its dzongkhag
            // when that has more (across Bhutan until the area is known).
            if (counts.isNotEmpty) ...[
              SizedBox(height: aside ? 20 : (layout.medium ? 14 : 10)),
              _PlacesPill(text: counts, explore: layout.medium, onTap: onFindGym),
            ],
            if (note != null) ...[
              const SizedBox(height: 10),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.push_pin_outlined, size: 13, color: Colors.white.withValues(alpha: 0.55)),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      note,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Colors.white.withValues(alpha: 0.66)),
                    ),
                  ),
                ],
              ),
            ],
            if (aside && onMap.isNotEmpty) ...[
              const SizedBox(height: 18),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final e in onMap.take(3))
                    _KindChip(icon: kinds[e.key]!.iconData, label: kinds[e.key]!.name, count: e.value, onTap: () => openKind(kinds[e.key]!)),
                  if (onMap.length > 3) _KindChip(label: '+${onMap.length - 3} more', onTap: onFindGym),
                ],
              ),
            ],
          ],
        ),
      );
    }

    // A fine frame of the logo's gold running into its blue.
    const edge = 1.6;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: layout.section * 0.4),
      child: _Frame(
        layout: layout,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Intro(
              layout: layout,
              eyebrow: 'ORGANISATIONS NEAR YOU',
              title: 'Every place on Health Pro, on your town’s map',
              accent: 'your town’s map',
              text: 'Every verified place, pinned where it is. Tap a pin to open its page.',
            ),
            const SizedBox(height: 30),
            DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: corners,
                boxShadow: [
                  BoxShadow(color: _C.navyBlue.withValues(alpha: 0.28), blurRadius: 56, spreadRadius: -12, offset: const Offset(0, 28)),
                  BoxShadow(color: _C.forest.withValues(alpha: 0.12), blurRadius: 16, offset: const Offset(0, 6)),
                ],
              ),
              // The frame's gold light travels slowly round it, a step each beat.
              child: _Drift(
                builder: (context, drift, child) => DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: corners,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: const [_C.goldLight, _C.gold, _C.navyBlue, _C.blue],
                      stops: const [0, 0.3, 0.7, 1],
                      transform: GradientRotation(drift * math.pi / 8),
                    ),
                  ),
                  child: child,
                ),
                child: Padding(
                  padding: const EdgeInsets.all(edge),
                  child: RepaintBoundary(
                    child: ClipRRect(
                      borderRadius: corners - const BorderRadius.all(Radius.circular(edge)),
                      child: SizedBox(
                        // A low band beside the words on a computer (the user's call); under them, room for the words.
                        height: aside ? 360 : (layout.medium ? 400 : 420),
                        child: TownMap(
                          town: town,
                          places: venues,
                          focus: focus,
                          shown: _Revealed.of(context),
                          beat: _Beat.of(context),
                          // Big enough to read each place's icon in its pin.
                          pinSize: layout.wide ? 28 : 24,
                          aside: aside,
                          onPlace: (place) => context.push(GymRoutes.gymFor(place.id)),
                          onCentre: onFindGym,
                          caption: caption,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One of the kinds of service on the map, beside it: its icon, its name
/// and how many of its places are pinned, on dark glass edged in gold that
/// brightens under the mouse and with the keyboard's focus.
class _KindChip extends StatefulWidget {
  final IconData? icon;
  final String label;
  final int? count;
  final VoidCallback onTap;

  const _KindChip({this.icon, required this.label, this.count, required this.onTap});

  @override
  State<_KindChip> createState() => _KindChipState();
}

class _KindChipState extends State<_KindChip> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    const gold = _C.goldLight;
    final count = widget.count;
    return Semantics(
      button: true,
      label: count == null ? widget.label : '${widget.label}, $count on the map',
      excludeSemantics: true,
      child: Pressable(
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: widget.onTap,
            onHover: (on) => setState(() => _hover = on),
            onFocusChange: (on) => setState(() => _hover = on),
            customBorder: const StadiumBorder(),
            splashFactory: NoSplash.splashFactory,
            overlayColor: const WidgetStatePropertyAll(Colors.transparent),
            child: AnimatedContainer(
              duration: Motion.of(context, Motion.hover),
              curve: Motion.ease,
              padding: EdgeInsets.fromLTRB(widget.icon == null ? 12 : 9, 6, 12, 6),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: _hover ? 0.14 : 0.06),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: gold.withValues(alpha: _hover ? 0.6 : 0.22)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (widget.icon != null) ...[Icon(widget.icon, size: 14, color: gold), const SizedBox(width: 6)],
                  Text(
                    widget.label,
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Colors.white.withValues(alpha: _hover ? 1 : 0.88)),
                  ),
                  if (count != null) ...[
                    const SizedBox(width: 7),
                    Text(
                      '$count',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: gold, fontFeatures: [FontFeature.tabularFigures()]),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Why choose us ─────────────────────────────────────────────────────────

/// Why choose us, as the green design has it: a soft green band, deeper sage
/// on the left behind what Health Pro is (its edge a gentle curve), and on
/// the right four points of what it does for you side by side, fine rules
/// between them (two by two below a computer's width), each its icon on a
/// sage disc, its words and a line on what it means.
class _WhyUs extends StatelessWidget {
  final _Layout layout;
  final VoidCallback onLearnMore;

  const _WhyUs({super.key, required this.layout, required this.onLearnMore});

  /// Each point's icon (the page's one icon look, _IconBadge), its words and
  /// a line on what it means.
  static const points = [
    (Icons.verified_user_rounded, 'Find trusted organisations', 'Every place is checked by our team before it shows.'),
    (Icons.event_available_rounded, 'Join services easily', 'Ask to join online, or sign up at the place itself.'),
    (Icons.groups_rounded, 'Be part of a healthy community', 'Classes, trainers and people who share your goals.'),
    (Icons.emoji_events_rounded, 'Track your wellness journey', 'Your packages, visits and progress in one place.'),
  ];

  @override
  Widget build(BuildContext context) {
    final intro = _Intro(
      layout: layout,
      eyebrow: 'WHY CHOOSE US',
      title: 'Your complete health and wellness platform',
      accent: 'wellness platform',
      // Two lines beside the cards, as the design has it.
      titleSize: layout.titleSize * 0.8,
      text: 'Health Pro brings members, trainers and services together on one platform built for Bhutan. '
          'Packages, visits and payments live in one place, so you can focus on staying healthy.',
      action: _Button(label: 'Learn more', look: _Look.forest, onPressed: onLearnMore),
    );
    final cards = [
      for (final (i, (icon, label, about)) in points.indexed)
        _RevealItem(order: i, child: _WhyCard(icon: icon, label: label, about: about, compact: !layout.medium)),
    ];
    final rule = VerticalDivider(width: 1, thickness: 1, indent: 8, endIndent: 8, color: _C.rule);
    Widget grid() => Column(
          children: [
            for (var r = 0; r < 2; r++) ...[
              if (r > 0) Divider(height: 17, thickness: 1, color: _C.rule),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [Expanded(child: cards[r * 2]), rule, Expanded(child: cards[r * 2 + 1])],
                ),
              ),
            ],
          ],
        );
    final padding = layout.wide ? 44.0 : (layout.medium ? 34.0 : 22.0);
    final corner = layout.wide ? 36.0 : 26.0;
    // The sage side's width, beside the points on a computer.
    const side = 400.0;
    final band = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(corner),
        gradient: LinearGradient(colors: [_C.sand, _C.bandEnd]),
        border: Border.all(color: _C.card.withValues(alpha: 0.7)),
        boxShadow: _C.shadow(alpha: 0.05, blur: 30, dy: 12),
      ),
      child: CustomPaint(
        painter: _SageSide(corner: corner, width: layout.wide ? side + padding + 14 : null),
        child: Padding(
          padding: EdgeInsets.all(padding),
          child: layout.wide
              ? Row(
                  children: [
                    SizedBox(width: side - 14, child: intro),
                    const SizedBox(width: 44),
                    Expanded(
                      child: IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final (i, card) in cards.indexed) ...[if (i > 0) rule, Expanded(child: card)],
                          ],
                        ),
                      ),
                    ),
                  ],
                )
              : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [intro, const SizedBox(height: 28), grid()]),
        ),
      ),
    );
    return Padding(
      padding: EdgeInsets.symmetric(vertical: layout.section * 0.5),
      child: _Frame(layout: layout, child: band),
    );
  }
}

/// The band's deeper sage side behind what Health Pro is ([width] across,
/// none when the band stacks), its edge a gentle curve, as in the design.
class _SageSide extends CustomPainter {
  /// The band's corners.
  final double corner;
  final double? width;

  /// The palette's (_C.night) when made: it paints again when that changes.
  final double night = _C.night;

  _SageSide({required this.corner, this.width});

  @override
  void paint(Canvas canvas, Size size) {
    final s = width;
    if (s == null) return;
    final h = size.height;
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(s, 0)
      ..cubicTo(s - 26, h * 0.35, s + 18, h * 0.62, s - 34, h)
      ..lineTo(0, h)
      ..close();
    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(corner)));
    canvas.drawPath(
      path,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: _C.sageSide,
        ).createShader(Offset.zero & size),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SageSide old) => old.corner != corner || old.width != width || old.night != night;
}

/// The page's one icon look, as the green design has it: a filled icon in
/// the sage forest green on a soft sage disc; [lit], teal, the icon white.
class _IconBadge extends StatelessWidget {
  final IconData icon;
  final double size;
  final bool lit;

  const _IconBadge(this.icon, {this.size = 58, this.lit = false});

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: Motion.of(context, Motion.card),
      curve: Motion.ease,
      width: size,
      height: size,
      decoration: lit
          ? BoxDecoration(
              shape: BoxShape.circle,
              gradient: _C.brandLit,
              border: Border.all(color: _C.blue),
              boxShadow: [BoxShadow(color: _C.blue.withValues(alpha: 0.32), blurRadius: 20, spreadRadius: -2, offset: const Offset(0, 8))],
            )
          : BoxDecoration(shape: BoxShape.circle, color: _C.goldSoft),
      child: Icon(icon, size: size * 0.46, color: lit ? Colors.white : _C.navy),
    );
  }
}

/// One of Why choose us' points, straight on the band as the green design
/// has them: its icon (_IconBadge, lit under the mouse, when the point lifts
/// onto a pale pane), over its words and a line on what it means; a little
/// smaller type on a phone ([compact]), so long words never break.
class _WhyCard extends StatefulWidget {
  final IconData icon;
  final String label;
  final String about;
  final bool compact;

  const _WhyCard({required this.icon, required this.label, required this.about, this.compact = false});

  @override
  State<_WhyCard> createState() => _WhyCardState();
}

class _WhyCardState extends State<_WhyCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final compact = widget.compact;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: Motion.of(context, Motion.card),
        curve: Motion.ease,
        margin: const EdgeInsets.symmetric(horizontal: 6),
        padding: const EdgeInsets.fromLTRB(10, 18, 10, 16),
        transform: Matrix4.translationValues(0, _hover && !reduceMotion(context) ? -4 : 0, 0),
        decoration: BoxDecoration(
          color: _C.card.withValues(alpha: _hover ? 0.6 : 0),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.start,
          children: [
            _IconBadge(widget.icon, size: compact ? 52 : 60, lit: _hover),
            const SizedBox(height: 16),
            Text(
              widget.label,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: compact ? 14.5 : 15.5, fontWeight: FontWeight.w700, height: 1.3, color: _C.ink),
            ),
            const SizedBox(height: 6),
            Text(
              _noWidow(widget.about),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: compact ? 12.5 : 13, height: 1.5, color: _C.muted),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── How it works ──────────────────────────────────────────────────────────

class _Step {
  final IconData icon;
  final String title;
  final String text;

  const _Step(this.icon, this.title, this.text);
}

/// How it works: one deep green panel, the heading on the left, the three
/// steps down a line on the right (all down it on a phone).
/// A light walks through the steps, one every beat; tapping one moves it
/// there, and it walks on from it.
class _Steps extends StatefulWidget {
  final _Layout layout;

  const _Steps({super.key, required this.layout});

  // For every kind of service (fitness, wellness, sport, care), not only
  // gym memberships: what each place offers is its own.
  static const steps = [
    _Step(Icons.person_rounded, 'Sign up', 'Create your account in minutes'),
    _Step(Icons.travel_explore_rounded, 'Find a service', 'Fitness, wellness, sport or care, near you'),
    _Step(Icons.emoji_events_rounded, 'Reach your goals', 'Visit, join classes and track your progress'),
  ];

  @override
  State<_Steps> createState() => _StepsState();
}

class _StepsState extends State<_Steps> {
  /// The step chosen last, and the beat it was chosen on.
  int _from = 0;
  int _since = 0;

  /// The number with the keyboard's focus, if one has it.
  int? _focused;


  void _choose(int i) {
    setState(() {
      _from = i;
      _since = _Beat.peek(context);
    });
    _Beat.restartOf(context);
  }

  @override
  Widget build(BuildContext context) {
    final layout = widget.layout;
    const steps = _Steps.steps;
    final lit = (_from + _Beat.of(context) - _since) % steps.length;
    final duration = Motion.of(context, Motion.card);
    final across = layout.stepsInRow;
    // The Recommended plan's lime, light on the deep green.
    const lime = Color(0xFFDDF2B0);

    /// Step [i]'s place on the line: its icon in a fine glass ring; lit, lime
    /// fills it and glows; once the light has passed it, its ring turns lime.
    Widget node(int i, double t) {
      final passed = i < lit;
      return SizedBox.square(
        dimension: 52,
        child: Stack(
          fit: StackFit.expand,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: passed ? 0.12 : 0.07),
                border: Border.all(
                  color: _focused == i ? lime : (passed ? lime.withValues(alpha: 0.6) : Colors.white.withValues(alpha: 0.22)),
                  width: _focused == i ? 2 : 1,
                ),
              ),
              child: Icon(steps[i].icon, size: 22, color: passed ? lime : Colors.white.withValues(alpha: 0.85)),
            ),
            if (t > 0)
              Opacity(
                opacity: t,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: _C.lime,
                    border: _focused == i ? Border.all(color: Colors.white, width: 2) : null,
                    boxShadow: [BoxShadow(color: lime.withValues(alpha: 0.4), blurRadius: 22, spreadRadius: -2)],
                  ),
                  child: Icon(steps[i].icon, size: 22, color: _C.limeText),
                ),
              ),
          ],
        ),
      );
    }

    /// Step [i] on the line: its node, the line down to the next (lime once
    /// the light has passed it), and its words beside, brighter while lit.
    /// The whole row is one button (the keyboard reaches it too: Enter moves
    /// the light there; with its focus its ring turns lime).
    Widget step(int i) {
      final last = i == steps.length - 1;
      return Semantics(
        button: true,
        selected: i == lit,
        label: 'Step ${i + 1}: ${steps[i].title}',
        excludeSemantics: true,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: () => _choose(i),
            onFocusChange: (on) => setState(() => _focused = on ? i : (_focused == i ? null : _focused)),
            borderRadius: BorderRadius.circular(16),
            splashFactory: NoSplash.splashFactory,
            overlayColor: const WidgetStatePropertyAll(Colors.transparent),
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: i == lit ? 1 : 0),
              duration: duration,
              curve: Motion.ease,
              builder: (context, t, _) => IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      width: 52,
                      child: Column(
                        children: [
                          node(i, t),
                          if (!last)
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(vertical: 8),
                                child: AnimatedContainer(
                                  duration: duration,
                                  width: 2,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(1),
                                    color: i < lit ? lime.withValues(alpha: 0.7) : Colors.white.withValues(alpha: 0.16),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 20),
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(top: 3, bottom: last ? 0 : (across ? 34 : 28)),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'STEP 0${i + 1}',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.6,
                                color: lime.withValues(alpha: 0.6 + 0.4 * t),
                              ),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              steps[i].title,
                              style: TextStyle(
                                fontSize: across ? 19 : 17.5,
                                fontWeight: FontWeight.w700,
                                height: 1.3,
                                color: Colors.white.withValues(alpha: 0.8 + 0.2 * t),
                              ),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              _noWidow(steps[i].text),
                              style: TextStyle(
                                fontSize: across ? 14.5 : 14,
                                height: 1.55,
                                color: Colors.white.withValues(alpha: 0.58 + 0.24 * t),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    final intro = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _Eyebrow('HOW IT WORKS', color: lime),
        const SizedBox(height: 16),
        Semantics(
          header: true,
          child: _heading('Get started in 3 simple steps', accent: '3 simple steps', size: layout.titleSize, color: Colors.white, gold: lime),
        ),
        const SizedBox(height: 16),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Text(
            _noWidow('From signing up to reaching your goals, everything stays in one place.'),
            style: _bodyText(layout, color: Colors.white.withValues(alpha: 0.78)),
          ),
        ),
      ],
    );
    final timeline = Column(children: [for (var i = 0; i < steps.length; i++) step(i)]);

    /// A soft round glow of [color], fading out to its edge.
    Widget glow(Color color, double size) => IgnorePointer(
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [color, color.withValues(alpha: 0)])),
          ),
        );
    final pad = layout.wide ? 56.0 : (layout.medium ? 40.0 : 24.0);
    // The Recommended plan's deep green, lit by soft glows in two corners;
    // the words on the left, the steps down the right (all down it on a
    // phone).
    final panel = Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(layout.wide ? 32 : 26),
        gradient: _C.planDeep,
        boxShadow: _C.shadow(alpha: 0.16, blur: 44, dy: 22),
      ),
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          Positioned(right: -140, top: -180, child: glow(lime.withValues(alpha: 0.16), 480)),
          Positioned(left: -160, bottom: -200, child: glow(const Color(0xFF2FA14F).withValues(alpha: 0.24), 460)),
          Padding(
            padding: EdgeInsets.all(pad),
            child: across
                ? Row(
                    children: [
                      Expanded(flex: 5, child: intro),
                      SizedBox(width: layout.wide ? 64 : 40),
                      Expanded(flex: 6, child: timeline),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [intro, const SizedBox(height: 32), timeline],
                  ),
          ),
        ],
      ),
    );
    return Padding(
      padding: EdgeInsets.symmetric(vertical: layout.section * 0.6),
      child: _Frame(layout: layout, child: panel),
    );
  }
}

/// The members' plans section (_Plans), hidden for now while the page
/// offers organisations their plans (the user's call, 2026-12-08). Kept, not
/// removed: set true to bring it back.
const _showMemberPlans = false;

// ─── Plans ─────────────────────────────────────────────────────────────────

class _PlanKind {
  final IconData icon;
  final String name;
  final String about;
  final String lengths;
  final List<String> points;
  final bool featured;

  const _PlanKind(this.icon, this.name, this.about, this.lengths, this.points, {this.featured = false});
}

/// Membership plans: the kinds of package places sell, as each place sets
/// them (its own packages and prices, so none are shown here), the everyday
/// one in teal; only what places can offer today (a free trial where a place
/// gives one, packages of 1 to 24 months). Under them, what every place's
/// page shows, to compare before joining.
class _Plans extends StatelessWidget {
  final _Layout layout;
  final VoidCallback onFindGym;

  const _Plans({required this.layout, required this.onFindGym});

  static const kinds = [
    _PlanKind(Icons.bolt_rounded, 'Try it first', 'Where a place offers one', 'Free trial · up to 30 days',
        ['Ask the place about a trial', 'No long commitment']),
    _PlanKind(
      Icons.calendar_month_rounded,
      'Monthly',
      'The everyday choice',
      '1 – 3 months',
      ['A reminder 3 days before the end', 'Renew without losing days'],
      featured: true,
    ),
    _PlanKind(Icons.event_repeat_rounded, 'Long term', 'For the committed', '6 – 24 months',
        ['Pause for travel or illness', 'Fewer renewals to think of']),
  ];

  /// What every place's page shows.
  static const facts = [
    (Icons.sell_outlined, 'Packages and prices'),
    (Icons.schedule_rounded, 'Opening hours'),
    (Icons.event_available_outlined, 'Classes'),
    (Icons.badge_outlined, 'Trainers'),
  ];

  @override
  Widget build(BuildContext context) {
    final intro = _Intro(
      layout: layout,
      eyebrow: 'PACKAGES AND PLANS',
      title: 'Choose your perfect plan',
      accent: 'perfect plan',
      text: 'Every place sets its own packages and prices in Ngultrum, from a trial to two years. '
          'Compare them on each place’s page before you join.',
      action: _Button(label: 'Compare places', look: _Look.deep, onPressed: onFindGym),
    );
    final cards = [
      for (final (i, kind) in kinds.indexed)
        _RevealItem(order: i, child: HoverLift(radius: 24, child: _PlanCard(kind: kind, stretch: layout.medium, onFindGym: onFindGym))),
    ];
    final row = IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [for (final (i, card) in cards.indexed) ...[if (i > 0) const SizedBox(width: 18), Expanded(child: card)]],
      ),
    );
    final onEachPage = _RevealItem(
      order: kinds.length,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        decoration: BoxDecoration(
          color: _C.card.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: _C.line),
        ),
        child: Wrap(
          spacing: 22,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text('ON EACH PLACE’S PAGE', style: _segmentLabel),
            for (final (icon, label) in facts)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 17, color: _C.navy),
                  const SizedBox(width: 7),
                  Text(label, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: _C.ink)),
                ],
              ),
          ],
        ),
      ),
    );
    return Padding(
      padding: EdgeInsets.symmetric(vertical: layout.section * 0.5),
      child: _Frame(
        layout: layout,
        child: layout.wide
            ? Row(
                children: [
                  SizedBox(width: 330, child: intro),
                  const SizedBox(width: 44),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [row, const SizedBox(height: 22), onEachPage])),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  intro,
                  const SizedBox(height: 28),
                  if (layout.medium)
                    row
                  else
                    for (final (i, card) in cards.indexed) ...[if (i > 0) const SizedBox(height: 18), card],
                  const SizedBox(height: 20),
                  onEachPage,
                ],
              ),
      ),
    );
  }
}

/// One kind of plan: its icon, name and what it's for, its lengths, two
/// ticks, and Find a service (Find services); white with a teal outlined
/// button, or for the everyday one teal, as the green design has it, with a
/// leaf-green tab and a leaf-green button.
class _PlanCard extends StatelessWidget {
  final _PlanKind kind;

  /// In a row, every card as tall as the tallest (the button at the foot).
  final bool stretch;
  final VoidCallback onFindGym;

  const _PlanCard({required this.kind, required this.stretch, required this.onFindGym});

  @override
  Widget build(BuildContext context) {
    final featured = kind.featured;
    final fore = featured ? Colors.white : _C.ink;
    final soft = featured ? Colors.white.withValues(alpha: 0.72) : _C.body;
    return Stack(
      fit: StackFit.passthrough,
      clipBehavior: Clip.none,
      children: [
        Container(
          margin: const EdgeInsets.only(top: 14),
          padding: const EdgeInsets.fromLTRB(24, 26, 24, 24),
          decoration: BoxDecoration(
            color: featured ? null : _C.card.withValues(alpha: 0.85),
            gradient: featured ? _C.planDeep : null,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: featured ? Colors.white.withValues(alpha: 0.3) : _C.card, width: featured ? 1.4 : 1),
            boxShadow: featured
                ? [
                    BoxShadow(color: _C.navyBlue.withValues(alpha: 0.34), blurRadius: 40, spreadRadius: -8, offset: const Offset(0, 22)),
                    BoxShadow(color: _C.navyBlue.withValues(alpha: 0.14), blurRadius: 12, offset: const Offset(0, 4)),
                  ]
                : _C.shadow(alpha: 0.08, blur: 26, dy: 10),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: featured ? Colors.white.withValues(alpha: 0.2) : _C.goldSoft),
                    child: Icon(kind.icon, size: 22, color: featured ? Colors.white : _C.navy),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(kind.name, style: TextStyle(fontSize: 17.5, fontWeight: FontWeight.w800, color: fore)),
                        Text(kind.about, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: soft)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Container(height: 1, color: featured ? Colors.white.withValues(alpha: 0.16) : _C.line),
              const SizedBox(height: 16),
              Text(kind.lengths, style: TextStyle(fontFamily: displayFont, fontSize: 18, fontWeight: FontWeight.w800, color: fore)),
              const SizedBox(height: 12),
              for (final point in kind.points)
                Padding(
                  padding: const EdgeInsets.only(bottom: 9),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 18,
                        height: 18,
                        margin: const EdgeInsets.only(top: 1),
                        // The design's bright leaf-green ticks, on the deep green card too.
                        decoration: BoxDecoration(shape: BoxShape.circle, color: featured ? const Color(0xFF4CCB7E) : _C.gold),
                        child: const Icon(Icons.check_rounded, size: 12, color: Colors.white),
                      ),
                      const SizedBox(width: 10),
                      Expanded(child: Text(_noWidow(point), style: TextStyle(fontSize: 13.5, height: 1.4, color: soft))),
                    ],
                  ),
                ),
              const SizedBox(height: 4),
              Text('Each place sets its own prices', style: TextStyle(fontSize: 12, color: soft)),
              if (stretch) const Spacer() else const SizedBox(height: 18),
              if (stretch) const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: _Button(label: 'Find a service', look: featured ? _Look.gold : _Look.outline, compact: true, onPressed: onFindGym),
              ),
            ],
          ),
        ),
        if (featured)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                // Gold, a spark either side, as the design's badge.
                decoration: BoxDecoration(
                  gradient: _C.badge,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.6)),
                  boxShadow: [BoxShadow(color: const Color(0xFFEFBC46).withValues(alpha: 0.45), blurRadius: 12, offset: const Offset(0, 4))],
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.auto_awesome_rounded, size: 11, color: _C.badgeText),
                    SizedBox(width: 5),
                    Text(
                      'Recommended',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 0.3, color: _C.badgeText),
                    ),
                    SizedBox(width: 5),
                    Icon(Icons.auto_awesome_rounded, size: 11, color: _C.badgeText),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

// ─── Plans for organisations ───────────────────────────────────────────────

/// Plans for organisations: what Health Pro offers a gym, pool, studio or
/// centre that joins it, all as the team sets it (Admin -> Organisation
/// plans): the section's eyebrow, heading (its end in colour), line and
/// button (to Register your organisation), and up to 4 plans in their order,
/// each a card in the members' plans' look (_PlanCard): its icon, name and
/// who it's for, a badge, its price (Ngultrum and how often, Free, or Ask
/// us; a price it was struck through; a note), what it includes (ticks) and
/// doesn't (crossed out), and its button (Register your organisation, or the
/// team's link); the one that stands out deep green. Left out when the team
/// hides it or has no plan showing (and while they load, or can't).
class _OrgPlans extends ConsumerWidget {
  final _Layout layout;
  final VoidCallback onRegister;

  const _OrgPlans({required this.layout, required this.onRegister});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final page = ref.watch(organisationPlansPageProvider).valueOrNull ?? const OrganisationPlansPage();
    final plans = ref.watch(shownOrganisationPlansProvider).valueOrNull ?? const <OrganisationPlan>[];
    if (!page.visible || plans.isEmpty) return const SizedBox.shrink();
    final beside = layout.wide && plans.length <= 3;
    final inRow = layout.medium && plans.length > 1;
    final intro = _Intro(
      layout: layout,
      eyebrow: page.eyebrow,
      title: page.title,
      accent: page.titleAccent,
      // A little smaller beside the cards, so its last words keep to one line there.
      titleSize: beside ? layout.titleSize * 0.82 : null,
      text: page.intro,
      action: page.buttonLabel == null ? null : _Button(label: page.buttonLabel!, look: _Look.deep, onPressed: onRegister),
    );
    final cards = [
      for (final (i, plan) in plans.indexed)
        _RevealItem(
          order: i,
          child: HoverLift(
            radius: 24,
            child: _OrgPlanCard(
              plan: plan,
              icon: OrganisationPlanIcons.of(plan.icon, i),
              stretch: inRow,
              onPressed: () {
                final link = plan.buttonUri;
                // Register your organisation with this plan chosen already.
                link == null ? context.push(CoreRoutes.registerVenueWithPlan(plan.id)) : openExternal(context, link);
              },
            ),
          ),
        ),
    ];
    // One plan alone keeps a card's width, not the whole row's.
    final Widget row = plans.length == 1
        ? Align(alignment: Alignment.centerLeft, child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 400), child: cards.single))
        : inRow
            ? IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [for (final (i, card) in cards.indexed) ...[if (i > 0) const SizedBox(width: 18), Expanded(child: card)]],
                ),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [for (final (i, card) in cards.indexed) ...[if (i > 0) const SizedBox(height: 18), card]],
              );
    return Padding(
      padding: EdgeInsets.symmetric(vertical: layout.section * 0.5),
      child: _Frame(
        layout: layout,
        child: beside
            ? Row(children: [SizedBox(width: 330, child: intro), const SizedBox(width: 44), Expanded(child: row)])
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [intro, const SizedBox(height: 28), row]),
      ),
    );
  }
}

/// One plan for organisations, as _PlanCard: its icon, name and who it's
/// for, its price (and what it was, and a note), what it includes and
/// doesn't, and its button; white with an outlined button, or the one that
/// stands out deep green with a lime button. Its badge sits on its top
/// edge: gold on the deep green one, mint on a white one.
class _OrgPlanCard extends StatelessWidget {
  final OrganisationPlan plan;
  final IconData icon;

  /// In a row, every card as tall as the tallest (the button at the foot).
  final bool stretch;
  final VoidCallback onPressed;

  const _OrgPlanCard({required this.plan, required this.icon, required this.stretch, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final featured = plan.featured;
    final fore = featured ? Colors.white : _C.ink;
    final soft = featured ? Colors.white.withValues(alpha: 0.72) : _C.body;
    final faint = featured ? Colors.white.withValues(alpha: 0.45) : _C.body.withValues(alpha: 0.6);
    Widget point(String text, {required bool included}) => Padding(
          padding: const EdgeInsets.only(bottom: 9),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 18,
                height: 18,
                margin: const EdgeInsets.only(top: 1),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: included
                      ? (featured ? const Color(0xFF4CCB7E) : _C.gold)
                      : (featured ? Colors.white.withValues(alpha: 0.14) : _C.line),
                ),
                child: Icon(included ? Icons.check_rounded : Icons.close_rounded, size: 12, color: included ? Colors.white : faint),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _noWidow(text),
                  style: TextStyle(
                    fontSize: 13.5,
                    height: 1.4,
                    color: included ? soft : faint,
                    decoration: included ? null : TextDecoration.lineThrough,
                    decorationColor: faint,
                  ),
                ),
              ),
            ],
          ),
        );
    return Stack(
      fit: StackFit.passthrough,
      clipBehavior: Clip.none,
      children: [
        Container(
          margin: const EdgeInsets.only(top: 14),
          padding: const EdgeInsets.fromLTRB(24, 26, 24, 24),
          decoration: BoxDecoration(
            color: featured ? null : _C.card.withValues(alpha: 0.85),
            gradient: featured ? _C.planDeep : null,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: featured ? Colors.white.withValues(alpha: 0.3) : _C.card, width: featured ? 1.4 : 1),
            boxShadow: featured
                ? [
                    BoxShadow(color: _C.navyBlue.withValues(alpha: 0.34), blurRadius: 40, spreadRadius: -8, offset: const Offset(0, 22)),
                    BoxShadow(color: _C.navyBlue.withValues(alpha: 0.14), blurRadius: 12, offset: const Offset(0, 4)),
                  ]
                : _C.shadow(alpha: 0.08, blur: 26, dy: 10),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: featured ? Colors.white.withValues(alpha: 0.2) : _C.goldSoft),
                    child: Icon(icon, size: 22, color: featured ? Colors.white : _C.navy),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(plan.name, style: TextStyle(fontSize: 17.5, fontWeight: FontWeight.w800, color: fore)),
                        if (plan.tagline != null)
                          Text(plan.tagline!, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: soft)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Container(height: 1, color: featured ? Colors.white.withValues(alpha: 0.16) : _C.line),
              const SizedBox(height: 16),
              // What it was, struck through, and how much less it is now.
              if (plan.comparePriceLabel != null) ...[
                Row(
                  children: [
                    Text(
                      plan.comparePriceLabel!.replaceAll(' ', '\u00A0'),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: faint,
                        decoration: TextDecoration.lineThrough,
                        decorationColor: faint,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: featured ? Colors.white.withValues(alpha: 0.16) : _C.mint,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        'Save ${((1 - plan.price! / plan.comparePrice!) * 100).round()}%',
                        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: featured ? Colors.white : _C.mintText),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
              ],
              // The price large and how often after it, kept on one line.
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: plan.priceLabel.replaceAll(' ', '\u00A0'),
                      style: TextStyle(fontFamily: displayFont, fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: -0.2, color: fore),
                    ),
                    if (plan.periodLabel != null)
                      TextSpan(
                        text: '\u00A0${plan.periodLabel!.replaceAll(' ', '\u00A0')}',
                        style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: soft),
                      ),
                  ],
                ),
              ),
              if (plan.priceNote != null) ...[
                const SizedBox(height: 4),
                Text(plan.priceNote!, style: TextStyle(fontSize: 12.5, color: soft)),
              ],
              const SizedBox(height: 14),
              for (final text in plan.features) point(text, included: true),
              for (final text in plan.excluded) point(text, included: false),
              if (stretch) const Spacer() else const SizedBox(height: 14),
              if (stretch) const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: _Button(
                  label: plan.buttonText,
                  look: featured ? _Look.gold : _Look.outline,
                  compact: true,
                  icon: switch (plan.buttonUri?.scheme) {
                    'mailto' => Icons.mail_outline_rounded,
                    'tel' => Icons.call_outlined,
                    _ => Icons.arrow_forward_rounded,
                  },
                  onPressed: onPressed,
                ),
              ),
            ],
          ),
        ),
        if (plan.badge != null)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                // Gold, a spark either side, as the design's badge; mint on a white card.
                decoration: BoxDecoration(
                  gradient: featured ? _C.badge : null,
                  color: featured ? null : _C.mint,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: featured ? Colors.white.withValues(alpha: 0.6) : _C.card),
                  boxShadow: featured
                      ? [BoxShadow(color: const Color(0xFFEFBC46).withValues(alpha: 0.45), blurRadius: 12, offset: const Offset(0, 4))]
                      : _C.shadow(alpha: 0.08, blur: 10, dy: 3),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.auto_awesome_rounded, size: 11, color: featured ? _C.badgeText : _C.mintText),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        plan.badge!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.3,
                          color: featured ? _C.badgeText : _C.mintText,
                        ),
                      ),
                    ),
                    const SizedBox(width: 5),
                    Icon(Icons.auto_awesome_rounded, size: 11, color: featured ? _C.badgeText : _C.mintText),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

// ─── Questions ─────────────────────────────────────────────────────────────

/// Frequently asked questions: the heading on the left, the numbered
/// questions (each opening to its answer, one at a time) in a card in the
/// middle, and where else to ask on the right.
class _Faq extends StatefulWidget {
  final _Layout layout;
  final VoidCallback onFindGym;

  const _Faq({super.key, required this.layout, required this.onFindGym});

  // As the gyms work today: ask to join in the app, or at the front desk
  // (no account needed there). Health Pro's assistant answers from the same
  // facts (supabase/functions/ask-health-pro/reply.ts): change both together.
  static const questions = [
    (
      'How do I join a service?',
      "Scan the service's QR code (or open its page) and tap Ask to join: the front desk gets your details and "
          'lets you know. Or go to the service: the front desk registers you, sells you a package for 1 to 24 months '
          'and takes your payment. Either way you get one Health Pro QR code that works at every service.',
    ),
    (
      'What payment methods are accepted?',
      'You pay the service: cash at the front desk, or online. To pay online, open your dashboard, tap Pay online, scan '
          "the service's payment QR code in your bank app and enter the journal number (JRN). The service checks it "
          'with the bank and confirms it; your package starts then.',
    ),
    (
      'When does my membership start and end?',
      'It starts on the day you join and ends on the same date that many months later: join on 8 November '
          'for 3 months and it ends on 8 February, and you can still come that day. Renew early and the new '
          'package starts the day the current one ends, so you never lose days.',
    ),
    (
      'How do I check in?',
      'Show your QR card at the counter. The staff scan it, or type your 6-character member code or your '
          'phone number. It works while your package covers that day.',
    ),
    (
      'What if I lose my card?',
      'Ask the front desk for a new card. Your old one stops working, so nobody else can use it.',
    ),
    (
      'Can I cancel my membership?',
      'Talk to your service: changes and refunds are up to them.',
    ),
    (
      'How do I put my service on Health Pro?',
      'Sign up, then Register your organisation, choose your kind of service and add your packages and prices. Once the '
          'Health Pro team has verified your service, add your staff and start registering members at the front desk.',
    ),
  ];

  @override
  State<_Faq> createState() => _FaqState();
}

class _FaqState extends State<_Faq> {
  /// The question open: the first to begin with, so an answer shows.
  int? _open = 0;

  @override
  Widget build(BuildContext context) {
    final layout = widget.layout;
    final intro = _Intro(
      layout: layout,
      eyebrow: 'FREQUENTLY ASKED QUESTIONS',
      title: 'Have questions?',
      accent: 'questions?',
      text: 'Answers about joining, paying and checking in.',
      action: _Button(label: 'Contact a service', look: _Look.mint, onPressed: widget.onFindGym),
    );
    final list = Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: _C.card.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: _C.card),
        boxShadow: _C.shadow(alpha: 0.08, blur: 30, dy: 12),
      ),
      child: Column(
        children: [
          for (final (i, (question, answer)) in _Faq.questions.indexed) ...[
            if (i > 0) Divider(height: 1, thickness: 1, color: _C.line),
            _Question(
              number: i + 1,
              question: question,
              answer: answer,
              open: _open == i,
              onTap: () => setState(() => _open = _open == i ? null : i),
            ),
          ],
        ],
      ),
    );
    final help = _FaqSide(onFindGym: widget.onFindGym);
    // The card beside the questions as tall as they are, opened or not: the
    // questions set the height and the card, pinned at their side, fills it
    // (so an answer opening or closing never squeezes them, as IntrinsicHeight
    // did mid-animation; and no table for a screen reader to announce).
    Widget beside(double gap, double width) => Stack(
          children: [
            Padding(padding: EdgeInsets.only(right: gap + width), child: list),
            Positioned(top: 0, bottom: 0, right: 0, width: width, child: help),
          ],
        );
    return Padding(
      padding: EdgeInsets.only(top: layout.section * 0.5, bottom: layout.section),
      child: _Frame(
        layout: layout,
        child: layout.wide
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(width: 340, child: intro),
                  const SizedBox(width: 32),
                  Expanded(child: beside(24, 280)),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  intro,
                  const SizedBox(height: 28),
                  if (layout.medium)
                    beside(20, 250)
                  else ...[
                    list,
                    const SizedBox(height: 20),
                    help,
                  ],
                ],
              ),
      ),
    );
  }
}

/// One question, as the green design has them: its number on a soft sage
/// chip (forest green once open or under the mouse), the question, and a
/// chevron that turns up once open; its answer opens under it.
class _Question extends StatefulWidget {
  final int number;
  final String question;
  final String answer;
  final bool open;
  final VoidCallback onTap;

  const _Question({required this.number, required this.question, required this.answer, required this.open, required this.onTap});

  @override
  State<_Question> createState() => _QuestionState();
}

class _QuestionState extends State<_Question> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final duration = Motion.of(context, Motion.card);
    return Semantics(
      expanded: widget.open,
      child: InkWell(
        onTap: widget.onTap,
        // The keyboard's focus lights it as the mouse does.
        onHover: (on) => setState(() => _hover = on),
        onFocusChange: (on) => setState(() => _hover = on),
        hoverColor: Colors.transparent,
        focusColor: Colors.transparent,
        splashFactory: NoSplash.splashFactory,
        borderRadius: BorderRadius.circular(16),
        // Open, it stands on a soft cream panel.
        child: AnimatedContainer(
          duration: duration,
          curve: Motion.ease,
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 13),
          decoration: BoxDecoration(
            color: widget.open ? _C.cream.withValues(alpha: 0.75) : Colors.transparent,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  AnimatedContainer(
                    duration: Motion.of(context, Motion.hover),
                    width: 36,
                    height: 28,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: widget.open || _hover ? _C.forest : _C.goldSoft,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Text(
                      widget.number.toString().padLeft(2, '0'),
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: widget.open || _hover ? Colors.white : _C.navy),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      widget.question,
                      style: TextStyle(fontSize: 15.5, height: 1.35, fontWeight: FontWeight.w700, color: widget.open || _hover ? _C.navy : _C.ink),
                    ),
                  ),
                  const SizedBox(width: 10),
                  AnimatedContainer(
                    duration: Motion.of(context, Motion.hover),
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: _hover || widget.open ? _C.goldSoft : Colors.transparent),
                    // The design's plus, turning to a cross once open.
                    child: AnimatedRotation(
                      turns: widget.open ? 0.125 : 0,
                      duration: duration,
                      curve: Motion.ease,
                      child: Icon(Icons.add_rounded, size: 20, color: widget.open ? _C.blueText : _C.navy),
                    ),
                  ),
                ],
              ),
              AnimatedSize(
                duration: duration,
                curve: Motion.ease,
                alignment: Alignment.topCenter,
                // The answer opens as it fades in and settles down into place.
                child: widget.open
                    ? TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0, end: 1),
                        duration: duration,
                        curve: Motion.ease,
                        builder: (context, t, answer) =>
                            Opacity(opacity: t, child: Transform.translate(offset: Offset(0, -6 * (1 - t)), child: answer)),
                        // Under the question's words; on a phone, nearly to the edge.
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(50, 12, MediaQuery.sizeOf(context).width < 680 ? 4 : 40, 2),
                          child: Text(widget.answer, style: TextStyle(fontSize: 14.5, height: 1.7, color: _C.body)),
                        ),
                      )
                    : const SizedBox(width: double.infinity),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Beside the questions, in the design's quote card (fine green rings in its
/// corner): where else to ask (the front desk), and the services. No quotes
/// until there are real ones.
class _FaqHelp extends StatelessWidget {
  final VoidCallback onFindGym;

  const _FaqHelp({required this.onFindGym});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: _C.card.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: _C.card),
        boxShadow: _C.shadow(alpha: 0.08, blur: 30, dy: 12),
      ),
      child: CustomPaint(
        painter: _RingsPainter(_C.navy.withValues(alpha: 0.12)),
        // Beside the questions, as tall as they are: the button at its foot,
        // and should every question be closed, its words scroll rather than
        // spill out. Under them (a phone), as tall as its words.
        child: LayoutBuilder(
          builder: (context, box) {
            final top = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 54,
                  height: 54,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: _C.goldSoft),
                  child: Icon(Icons.support_agent_rounded, size: 26, color: _C.navy),
                ),
                const SizedBox(height: 16),
                Text('Still have a question?', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: _C.ink)),
                const SizedBox(height: 8),
                Text(
                  _noWidow('The front desk at your service can help with packages, payments and your card.'),
                  style: TextStyle(fontSize: 14, height: 1.55, color: _C.body),
                ),
                const SizedBox(height: 20),
                // Where to find them: on each place's page.
                Text('ON EACH PLACE’S PAGE', style: _segmentLabel),
                const SizedBox(height: 12),
                for (final (icon, words) in const [
                  (Icons.call_outlined, 'How to contact it'),
                  (Icons.directions_outlined, 'Directions on the map'),
                  (Icons.schedule_rounded, 'Its opening hours'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(
                      children: [
                        Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: _C.card,
                            border: Border.all(color: _C.line),
                          ),
                          child: Icon(icon, size: 15, color: _C.navy),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(words, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: _C.ink)),
                        ),
                      ],
                    ),
                  ),
              ],
            );
            final button = Padding(
              padding: const EdgeInsets.only(top: 18),
              child: _Button(label: 'Find services', compact: true, onPressed: onFindGym),
            );
            if (!box.hasBoundedHeight) return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [top, button]);
            return Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [Flexible(child: SingleChildScrollView(child: top)), button],
            );
          },
        ),
      ),
    );
  }
}

/// Beside the questions: members' reviews of Health Pro itself, in the
/// design's quote card, once the Health Pro team has shown some (Admin ->
/// Health Pro reviews); until then, where else to ask.
///
/// For now the three "(Test)" samples of migration 20261202000002 show too
/// (the user's demo, 7 Dec 2026), named without "(Test)";
/// supabase/remove_sample_reviews.sql takes them away before launch.
class _FaqSide extends ConsumerWidget {
  final VoidCallback onFindGym;

  const _FaqSide({required this.onFindGym});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reviews = ref.watch(shownAppReviewsProvider).valueOrNull ?? const <AppReview>[];
    return reviews.isEmpty ? _FaqHelp(onFindGym: onFindGym) : _Quotes(reviews: reviews.take(_Quotes.most).toList());
  }
}

/// The quote card, a slider of the reviews shown (the newest first): each
/// slides in from the side it comes from, by ‹ ›, a dot, a swipe, or by
/// itself every [every] (paused under the mouse or the keyboard's focus; never
/// when the device asks for less motion, which also switches without sliding).
class _Quotes extends StatefulWidget {
  /// How many reviews the card pages through.
  static const most = 6;

  /// How long a review stays before the next slides in.
  static const every = Duration(seconds: 7);

  final List<AppReview> reviews;

  const _Quotes({required this.reviews});

  @override
  State<_Quotes> createState() => _QuotesState();
}

class _QuotesState extends State<_Quotes> {
  int _at = 0;

  /// Which way the last one slid: 1 in from the right (next), -1 from the left.
  int _dir = 1;
  bool _held = false;
  Timer? _timer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _restart();
  }

  @override
  void didUpdateWidget(_Quotes old) {
    super.didUpdateWidget(old);
    if (old.reviews.length != widget.reviews.length) _restart();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  /// The next one in [_Quotes.every], unless held, alone, or motion is off.
  void _restart() {
    _timer?.cancel();
    if (_held || widget.reviews.length < 2 || reduceMotion(context)) return;
    _timer = Timer(_Quotes.every, () {
      if (mounted) _go(_at + 1, 1);
    });
  }

  void _go(int to, int dir) {
    setState(() {
      _dir = dir;
      _at = to % widget.reviews.length;
    });
    _restart();
  }

  void _step(int by) => _go(_at + by, by.sign);

  void _hold(bool on) {
    _held = on;
    _restart();
  }

  @override
  Widget build(BuildContext context) {
    final reviews = widget.reviews;
    final at = _at % reviews.length;
    final review = reviews[at];
    final duration = Motion.of(context, Motion.card);
    // The review: its stars, what they wrote, then a hairline and who wrote
    // it (their initials, name, and when).
    final quote = Column(
      key: ValueKey(review.id),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ReviewStars(rating: review.rating, size: 16, color: WelcomeColors.star),
        const SizedBox(height: 12),
        Text(
          '“${review.comment}”',
          maxLines: 6,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 15, height: 1.55, fontWeight: FontWeight.w500, color: _C.ink),
        ),
        const SizedBox(height: 16),
        Divider(height: 1, thickness: 1, color: _C.line),
        const SizedBox(height: 14),
        Row(
          children: [
            Container(
              width: 38,
              height: 38,
              alignment: Alignment.center,
              decoration: const BoxDecoration(shape: BoxShape.circle, gradient: _C.brand),
              child: Text(review.initials, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Colors.white)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    review.shortName.replaceAll('(Test)', '').trim(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: _C.ink),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Member · ${_monthYear(review.createdAt)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: _C.body),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
    final card = Container(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
      decoration: BoxDecoration(
        color: _C.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _C.line),
        boxShadow: _C.shadow(alpha: 0.06, blur: 24, dy: 10),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(shape: BoxShape.circle, color: _C.goldSoft),
                child: Icon(Icons.format_quote_rounded, size: 20, color: _C.navy),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'WHAT MEMBERS SAY',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.2, color: _C.goldText),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          // The review slides: the new one in from the side it comes from,
          // the old one out the other side, both fading; a swipe pages too
          // (screen readers keep the review's own words and use ‹ ›).
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onHorizontalDragEnd: reviews.length < 2
                ? null
                : (d) {
                    final v = d.primaryVelocity ?? 0;
                    if (v.abs() > 150) _step(v < 0 ? 1 : -1);
                  },
            child: ClipRect(
              child: AnimatedSize(
                duration: duration,
                curve: Motion.ease,
                alignment: Alignment.topCenter,
                child: AnimatedSwitcher(
                  duration: duration,
                  switchInCurve: Motion.ease,
                  switchOutCurve: Motion.ease,
                  layoutBuilder: (current, previous) => Stack(
                    alignment: Alignment.topLeft,
                    children: [...previous, if (current != null) current],
                  ),
                  transitionBuilder: (child, animation) {
                    final incoming = child.key == ValueKey(review.id);
                    final from = Offset(incoming ? _dir.toDouble() : -_dir.toDouble(), 0);
                    return SlideTransition(
                      position: Tween(begin: from, end: Offset.zero).animate(animation),
                      child: FadeTransition(opacity: animation, child: child),
                    );
                  },
                  child: quote,
                ),
              ),
            ),
          ),
          // Which review this is (a dot opens its own), and ‹ › through them.
          if (reviews.length > 1) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                for (var i = 0; i < reviews.length; i++)
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    excludeFromSemantics: true,
                    onTap: i == at ? null : () => _go(i, i > at ? 1 : -1),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: AnimatedContainer(
                        duration: duration,
                        curve: Motion.ease,
                        width: i == at ? 18 : 6,
                        height: 6,
                        margin: const EdgeInsets.only(right: 4),
                        decoration: BoxDecoration(color: i == at ? _C.blue : _C.line, borderRadius: BorderRadius.circular(3)),
                      ),
                    ),
                  ),
                const Spacer(),
                _QuoteArrow(icon: Icons.chevron_left_rounded, tooltip: 'Previous review', onTap: () => _step(-1)),
                const SizedBox(width: 6),
                _QuoteArrow(icon: Icons.chevron_right_rounded, tooltip: 'Next review', onTap: () => _step(1)),
              ],
            ),
          ],
        ],
      ),
    );
    // Only as tall as the review, at the top beside the questions (not
    // stretched to their height with an empty middle). It holds still under
    // the mouse or the keyboard's focus, so it isn't read mid-slide.
    return Align(
      alignment: Alignment.topCenter,
      child: MouseRegion(
        onEnter: (_) => _hold(true),
        onExit: (_) => _hold(false),
        child: Focus(
          canRequestFocus: false,
          skipTraversal: true,
          includeSemantics: false,
          onFocusChange: _hold,
          child: SizedBox(width: double.infinity, child: card),
        ),
      ),
    );
  }
}

/// When a review was written: "Nov 2026".
String _monthYear(DateTime when) {
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  final local = when.toLocal();
  return '${months[local.month - 1]} ${local.year}';
}

/// One of the quote card's round arrows: white with a fine edge, the logo's
/// blue under the mouse.
class _QuoteArrow extends StatefulWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  const _QuoteArrow({required this.icon, required this.tooltip, required this.onTap});

  @override
  State<_QuoteArrow> createState() => _QuoteArrowState();
}

class _QuoteArrowState extends State<_QuoteArrow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: widget.tooltip,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: widget.onTap,
          // The keyboard's focus lights it as the mouse does.
          onHover: (on) => setState(() => _hover = on),
          onFocusChange: (on) => setState(() => _hover = on),
          customBorder: const CircleBorder(),
          child: AnimatedContainer(
            duration: Motion.of(context, Motion.hover),
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _hover ? _C.blue : _C.card,
              border: Border.all(color: _hover ? _C.blue : _C.line),
            ),
            child: Icon(widget.icon, size: 18, color: _hover ? Colors.white : _C.navy),
          ),
        ),
      ),
    );
  }
}

/// Rings spreading from a card's top right corner, as ripples.
class _RingsPainter extends CustomPainter {
  final Color color;

  const _RingsPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = color;
    final centre = Offset(size.width + 12, -12);
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    for (var k = 1; k <= 4; k++) {
      canvas.drawCircle(centre, 34.0 * k, paint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RingsPainter old) => old.color != color;
}

// ─── The last call and the footer ──────────────────────────────────────────

/// Ready to start your wellness journey?, as the forest-green design has it:
/// white words on a band edge to edge, over the user's photo of the hills
/// ([photo]) under deep forest green that clears towards the right: Join now,
/// or register a service.
class _LastCall extends StatelessWidget {
  /// The user's photo (5 Dec 2026): misty hills, Bhutanese clouds at both
  /// corners, a fine gold line at its foot. It stands at the band's foot, so
  /// the line meets the footer; a wide band shows only its lower hills.
  static const photo = 'last_call';

  final _Layout layout;
  final VoidCallback onJoin;
  final VoidCallback onRegisterGym;

  const _LastCall({required this.layout, required this.onJoin, required this.onRegisterGym});

  @override
  Widget build(BuildContext context) {
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: _heading('Ready to start your wellness journey?', size: layout.wide ? 36 : (layout.medium ? 30 : 26), color: Colors.white),
        ),
        const SizedBox(height: 12),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Text(
            _noWidow('Join Health Pro today and take the first step towards a healthier you.'),
            style: _bodyText(layout, color: Colors.white.withValues(alpha: 0.8)),
          ),
        ),
      ],
    );
    final actions = Wrap(
      spacing: 12,
      runSpacing: 12,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _Button(label: 'Join now', look: _Look.white, onPressed: onJoin),
        _Button(label: 'Register your organisation', look: _Look.ghost, icon: Icons.storefront_outlined, onPressed: onRegisterGym),
      ],
    );
    return Stack(
      children: [
        // The photo, as the design has it: its misty peaks melting into the
        // page at the top, a light veil of forest green behind the words, so
        // the hills and the clouds at both corners show. A phone's words run
        // over its pale sky, so there the veil deepens from the top down. The
        // photo starts 2 pixels down: a browser leaves the edge row of a band
        // that starts between pixels half drawn, a hairline over the fade.
        Positioned(
          top: 2,
          left: 0,
          right: 0,
          bottom: 0,
          child: Stack(
            fit: StackFit.expand,
            children: [
              const GymPhoto(photo, alignment: Alignment.bottomCenter),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: layout.medium
                      ? const LinearGradient(
                          begin: Alignment.centerLeft,
                          end: Alignment.centerRight,
                          colors: [Color(0xA6023A2A), Color(0x99045234), Color(0x400A5A3E), Color(0x140A5A3E)],
                          stops: [0, 0.42, 0.75, 1],
                        )
                      : const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0x00023A2A), Color(0xB3023A2A), Color(0xCC045234), Color(0x99045234)],
                          stops: [0.12, 0.34, 0.7, 1],
                        ),
                ),
              ),
            ],
          ),
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: layout.wide ? 140 : 100,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [_C.cream, _C.cream.withValues(alpha: 0.7), _C.cream.withValues(alpha: 0)],
                stops: const [0, 0.35, 1],
              ),
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.only(top: layout.wide ? 150 : 110, bottom: layout.wide ? 64 : 44),
          child: _Frame(
            layout: layout,
            child: layout.medium
                ? Row(children: [Expanded(child: words), const SizedBox(width: 28), actions])
                : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [words, const SizedBox(height: 24), actions]),
          ),
        ),
      ],
    );
  }
}

/// The footer, the deepest forest green as the green design has it: the
/// logo and its line, three columns of links under white headings, and the
/// small print.
class _Footer extends StatelessWidget {
  final _Layout layout;
  final List<(String, List<(String, VoidCallback)>)> columns;

  const _Footer({required this.layout, required this.columns});

  @override
  Widget build(BuildContext context) {
    final brand = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const HealthProBarLogo(onDark: true),
        const SizedBox(height: 14),
        Text(
          'All your well-being, all in one place.',
          style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: Colors.white.withValues(alpha: 0.9)),
        ),
        const SizedBox(height: 10),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 300),
          child: Text(
            _noWidow('Find and join fitness, wellness and sport services across Bhutan, all checked by our team.'),
            style: TextStyle(fontSize: 13, height: 1.6, color: Colors.white.withValues(alpha: 0.6)),
          ),
        ),
      ],
    );
    Widget column((String, List<(String, VoidCallback)>) c) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(c.$1, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: Colors.white)),
            const SizedBox(height: 16),
            for (final (label, onTap) in c.$2) Padding(padding: const EdgeInsets.only(bottom: 11), child: _FooterLink(label: label, onTap: onTap)),
          ],
        );
    final small = TextStyle(fontSize: 12.5, color: Colors.white.withValues(alpha: 0.62));
    // Bhutanese clouds in fine lines rising from both bottom corners, as the design has them.
    final clouds = layout.wide ? 300.0 : (layout.medium ? 220.0 : 150.0);
    return ColoredBox(
      color: _C.navyDeep,
      child: Stack(
        children: [
          Positioned(left: 0, bottom: 0, child: _Clouds(width: clouds)),
          Positioned(right: 0, bottom: 0, child: _Clouds(width: clouds, flip: true)),
          _footerBody(context, brand, column, small),
        ],
      ),
    );
  }

  Widget _footerBody(
    BuildContext context,
    Widget brand,
    Widget Function((String, List<(String, VoidCallback)>)) column,
    TextStyle small,
  ) {
    return Padding(
      padding: EdgeInsets.only(top: layout.wide ? 64 : 48, bottom: MediaQuery.paddingOf(context).bottom + 26),
      child: _Frame(
        layout: layout,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (layout.medium)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 4, child: brand),
                  for (final c in columns) Expanded(flex: 3, child: column(c)),
                ],
              )
            else ...[
              brand,
              const SizedBox(height: 30),
              Wrap(spacing: 36, runSpacing: 22, children: [for (final c in columns) SizedBox(width: 150, child: column(c))]),
            ],
            const SizedBox(height: 30),
            Container(height: 1, color: Colors.white.withValues(alpha: 0.12)),
            const SizedBox(height: 18),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              runSpacing: 8,
              spacing: 24,
              children: [
                Text('© ${DateTime.now().year} Health Pro. All rights reserved.', style: small),
                Text.rich(
                  TextSpan(children: [
                    const TextSpan(text: 'Made with '),
                    const WidgetSpan(
                      alignment: PlaceholderAlignment.middle,
                      child: Icon(Icons.favorite_rounded, size: 13, color: Color(0xFFE0645C)),
                    ),
                    const TextSpan(text: ' for a healthier Bhutan'),
                  ]),
                  style: small,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Bhutanese clouds, as the design has in the footer's bottom corners: soft
/// lobes drawn in fine pale lines, each curling in on itself, rising from the
/// bottom left ([flip]: the bottom right).
class _Clouds extends StatelessWidget {
  final double width;
  final bool flip;

  const _Clouds({required this.width, this.flip = false});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: ExcludeSemantics(
        child: Transform.flip(
          flipX: flip,
          child: CustomPaint(size: Size(width, width * 0.62), painter: const _CloudPainter()),
        ),
      ),
    );
  }
}

class _CloudPainter extends CustomPainter {
  const _CloudPainter();

  /// A curl round [centre] from the angle [start], [turns] times, closing in
  /// from [radius] to a fifth of it; [back] turns it the other way.
  static Path _curl(Offset centre, double radius, double start, double turns, {bool back = false}) {
    final path = Path();
    const steps = 72;
    for (var i = 0; i <= steps; i++) {
      final t = i / steps;
      final angle = start + (back ? -1 : 1) * t * turns * 2 * math.pi;
      final point = centre + Offset(math.cos(angle), math.sin(angle)) * radius * (1 - 0.8 * t);
      i == 0 ? path.moveTo(point.dx, point.dy) : path.lineTo(point.dx, point.dy);
    }
    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    canvas.clipRect(Offset.zero & size);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.2, w * 0.005)
      ..strokeCap = StrokeCap.round
      ..color = _C.goldLight.withValues(alpha: 0.16);
    // Each lobe: its centre (shares of the width and height) and radius (of the height).
    const lobes = [(0.16, 0.86, 0.34), (0.42, 0.7, 0.26), (0.66, 0.9, 0.22), (0.06, 0.44, 0.17), (0.3, 0.36, 0.13)];
    final body = Path();
    for (final (x, y, r) in lobes) {
      body.addOval(Rect.fromCircle(center: Offset(w * x, h * y), radius: h * r));
    }
    canvas.drawPath(body, Paint()..color = _C.goldLight.withValues(alpha: 0.035));
    for (final (x, y, r) in lobes) {
      final centre = Offset(w * x, h * y);
      final radius = h * r;
      // Its top edge twice over, and the curl inside.
      canvas.drawArc(Rect.fromCircle(center: centre, radius: radius), math.pi * 0.95, math.pi * 1.05, false, line);
      canvas.drawArc(Rect.fromCircle(center: centre, radius: radius * 0.84), math.pi * 1.05, math.pi * 0.85, false, line);
      canvas.drawPath(_curl(centre, radius * 0.62, math.pi * 1.9, 1.35), line);
    }
    // A tail streaming away, ending in a small curl.
    final end = Offset(w * 0.94, h * 0.62);
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.62, h * 0.7)
        ..cubicTo(w * 0.74, h * 0.52, w * 0.84, h * 0.8, end.dx, end.dy),
      line,
    );
    canvas.drawPath(_curl(end - Offset(h * 0.06, 0), h * 0.06, 0, 1.2, back: true), line);
  }

  @override
  bool shouldRepaint(_CloudPainter old) => false;
}

/// A footer link: pale, white and underlined under the mouse.
class _FooterLink extends StatefulWidget {
  final String label;
  final VoidCallback onTap;

  const _FooterLink({required this.label, required this.onTap});

  @override
  State<_FooterLink> createState() => _FooterLinkState();
}

class _FooterLinkState extends State<_FooterLink> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    // The keyboard reaches it too, and lights it as the mouse does.
    return Semantics(
      link: true,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: widget.onTap,
          onHover: (on) => setState(() => _hover = on),
          onFocusChange: (on) => setState(() => _hover = on),
          splashFactory: NoSplash.splashFactory,
          overlayColor: const WidgetStatePropertyAll(Colors.transparent),
          child: Text(
            widget.label,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w500,
              color: Colors.white.withValues(alpha: _hover ? 1 : 0.74),
              decoration: _hover ? TextDecoration.underline : TextDecoration.none,
              decorationColor: _C.goldLight,
              decorationThickness: 1.6,
            ),
          ),
        ),
      ),
    );
  }
}
