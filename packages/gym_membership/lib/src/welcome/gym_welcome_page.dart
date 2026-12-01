import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart' show ValueListenable;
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

/// The landing page for visitors, with a gym and health introduction and service
/// links supplied by the modules enabled for this installation.
///
/// Everything it claims is what the app does today: no member counts or
/// quotes until there are real ones.
class GymWelcomePage extends ConsumerStatefulWidget {
  const GymWelcomePage({super.key});

  @override
  ConsumerState<GymWelcomePage> createState() => _GymWelcomePageState();
}

class _GymWelcomePageState extends ConsumerState<GymWelcomePage> {
  final _scroll = ScrollController();
  final _servicesKey = GlobalKey();
  final _aboutKey = GlobalKey();
  final _stepsKey = GlobalKey();
  final _plansKey = GlobalKey();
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
    _scroll.addListener(() {
      final scrolled = _scroll.offset > 8;
      if (scrolled != _scrolled) setState(() => _scrolled = scrolled);
    });
  }

  @override
  void dispose() {
    _beat?.cancel();
    _beats.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// Scrolls [key]'s section up to just under the bar. A section not yet
  /// seen still waits a little low (_Reveal), so it lands a little high once
  /// it rises; the room left above it covers that.
  void _scrollTo(GlobalKey key) {
    final box = key.currentContext?.findRenderObject();
    if (box is! RenderBox || !_scroll.hasClients) return;
    final barBottom = MediaQuery.paddingOf(context).top + _NavBar.heightFor(_Layout(MediaQuery.sizeOf(context).width));
    final target = box.localToGlobal(Offset.zero).dy + _scroll.offset - barBottom - _RevealState.rise - 8;
    _scroll.animateTo(
      target.clamp(0.0, _scroll.position.maxScrollExtent),
      duration: const Duration(milliseconds: 650),
      curve: Curves.easeInOutCubic,
    );
  }

  void _toTop() => _scroll.animateTo(0, duration: const Duration(milliseconds: 650), curve: Curves.easeInOutCubic);
  void _signUp() => context.push(CoreRoutes.signUp);
  void _logIn() => context.push(CoreRoutes.signIn);
  void _findGym() => context.push(GymRoutes.gyms);
  void _registerGym() => context.push(CoreRoutes.registerVenue);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The slide photos, ready before the top's slides sweep them in.
    for (final slide in _slides) {
      precacheImage(GymPhoto.provider(slide.photo), context);
    }
    if (reduceMotion(context)) {
      _beat?.cancel();
      _beat = null;
    } else if (_beat == null) {
      _restartBeat();
    }
  }

  /// The light theme in Health Pro's own colours, as every visitor has.
  static final _white = AppTheme.light;

  @override
  Widget build(BuildContext context) {
    // Always white (the user's call): the page has no light or dark switch,
    // so a device left on dark still opens it in the light theme.
    return Theme(
      data: _white,
      child: Builder(
        builder: (context) => GymType(
          child: _Beat(
            beats: _beats,
            restart: () => _beat == null ? null : _restartBeat(),
            child: _page(context, _Layout(MediaQuery.sizeOf(context).width)),
          ),
        ),
      ),
    );
  }

  /// [context] is under the light theme.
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
      backgroundColor: context.brand.background,
      body: Stack(
        children: [
          Positioned.fill(
            child: SingleChildScrollView(
              controller: _scroll,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // The user's layout: the photo and Where are you based,
                  // then every kind of service, then the rest.
                  _Hero(layout: layout, scroll: _scroll, onExplore: () => _scrollTo(_servicesKey)),
                  _Reveal(child: _TownBand(layout: layout, onFindGym: _findGym)),
                  _Reveal(
                    child: _ServiceTypes(
                      key: _servicesKey,
                      layout: layout,
                      serviceLinks: serviceLinks,
                      onFindGym: _findGym,
                    ),
                  ),
                  _Reveal(child: _About(key: _aboutKey, layout: layout, onKnowMore: () => _scrollTo(_stepsKey))),
                  _Reveal(child: _Steps(key: _stepsKey, layout: layout)),
                  _Reveal(child: _Plans(key: _plansKey, layout: layout, onFindGym: _findGym)),
                  _Reveal(child: _Faq(key: _faqKey, layout: layout, onFindGym: _findGym)),
                  _Reveal(child: _LastCall(layout: layout, onJoin: _signUp, onRegisterGym: _registerGym)),
                  _Footer(
                    layout: layout,
                    links: [
                      ('Services', _findGym),
                      ('Register as a professional', _registerGym),
                      ('How it works', () => _scrollTo(_stepsKey)),
                      ('FAQs', () => _scrollTo(_faqKey)),
                      ('Log in', _logIn),
                      ('Sign up', _signUp),
                      ('Privacy', () => showLegal(context, LegalDoc.privacy)),
                      ('Terms', () => showLegal(context, LegalDoc.terms)),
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
            child: _NavBar(layout: layout, scrolled: _scrolled, onLogo: _toTop, onLogIn: _logIn),
          ),
          // Back to the top, once the top is out of sight; its ring shows how far down the page is.
          Positioned(
            right: layout.gutter,
            bottom: MediaQuery.paddingOf(context).bottom + (layout.medium ? 28 : 20),
            child: BackToTopButton(scroll: _scroll, showAfter: MediaQuery.sizeOf(context).height * 0.8, onPressed: _toTop),
          ),
        ],
      ),
    );
  }
}

// ─── Layout and colours ────────────────────────────────────────────────────

/// Sizes for the window's [width]: wide (a computer), medium (a tablet or a
/// small window) or narrow (a phone).
class _Layout {
  final double width;

  const _Layout(this.width);

  /// Wide, so big screens fill out rather than leave the page in a narrow
  /// column (the client's call).
  static const maxContent = 1440.0;

  bool get wide => width >= 1024;
  bool get medium => width >= 680;

  /// The five steps side by side (one under the other below this).
  bool get stepsInRow => width >= 860;

  double get gutter => wide ? 40 : (medium ? 28 : 20);
  double get section => wide ? 96 : 64;
  double get titleSize => wide ? 44 : (medium ? 38 : 30);
}

/// The page's colours, for light or dark; mixed while the theme switches,
/// so bands and cards glide rather than flash.
class _Ink {
  /// 0 light, 1 dark ([Brand.darkness]).
  final double t;

  const _Ink(this.t);

  factory _Ink.of(BuildContext context) => _Ink(context.brand.darkness);

  bool get dark => t >= 0.5;

  Color pick(Color light, Color dark) => Color.lerp(light, dark, t)!;

  Color get heading => pick(LightColors.ink, Colors.white);
  Color get body => pick(LightColors.body, const Color(0xFFC5CCDA));

  /// Behind icons: a cool pale grey-blue, or a faint white in the dark.
  Color get tint => pick(const Color(0xFFEAF0F8), Colors.white.withValues(alpha: 0.08));

  /// A card on the page.
  Color get card => pick(LightColors.card, BrandColors.slateNavy);

  /// Under a card: a soft navy haze in the light, a deep shadow in the dark.
  List<BoxShadow> shadow({double light = 0.07, double dark = 0.3, double blur = 24, double dy = 10}) => [
        BoxShadow(
          color: pick(LightColors.navy.withValues(alpha: light), Colors.black.withValues(alpha: dark)),
          blurRadius: blur,
          spreadRadius: this.dark ? 0 : -4,
          offset: Offset(0, dy),
        ),
      ];
}

/// [child] centred, no wider than the content, with room at the sides.
class _Frame extends StatelessWidget {
  final _Layout layout;
  final Widget child;

  const _Frame({required this.layout, required this.child});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: _Layout.maxContent + layout.gutter * 2),
        child: Padding(padding: EdgeInsets.symmetric(horizontal: layout.gutter), child: child),
      ),
    );
  }
}


// ─── The bar ───────────────────────────────────────────────────────────────

/// The logo at the window's left edge and Log in / Sign up at its right, on
/// solid white (the client's calls: nothing shows through). Nothing else
/// (the user's call): searching is on Find services, registering as a
/// professional in the footer and the last call.
class _NavBar extends StatelessWidget {
  /// A little taller on a computer, round the bar's logo.
  static double heightFor(_Layout layout) => layout.wide ? 80 : 72;

  final _Layout layout;
  final bool scrolled;
  final VoidCallback onLogo;

  /// Log in, which offers Sign up.
  final VoidCallback onLogIn;

  const _NavBar({required this.layout, required this.scrolled, required this.onLogo, required this.onLogIn});

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(
          child: IgnorePointer(
            // A soft shadow once the page scrolls under it.
            child: AnimatedContainer(
              duration: reduceMotion(context) ? Duration.zero : Motion.hover,
              decoration: BoxDecoration(
                color: LightColors.card,
                border: const Border(bottom: BorderSide(color: LightColors.border)),
                boxShadow: [
                  if (scrolled) BoxShadow(color: LightColors.navy.withValues(alpha: 0.08), blurRadius: 18, offset: const Offset(0, 4)),
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top),
          child: SizedBox(
            height: heightFor(layout),
            child: Padding(
              // The whole window, however big; the logo nearer its edge than
              // the page's margin (the client's call).
              padding: EdgeInsets.only(left: layout.wide ? 14 : 12, right: layout.gutter),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Semantics(
                    button: true,
                    label: 'Back to the top',
                    child: GestureDetector(
                      onTap: onLogo,
                      child: MouseRegion(
                        cursor: SystemMouseCursors.click,
                        // The bar's own logo, made at the size it shows so it
                        // is sharp (the user's call: the whole logo shrunk
                        // here was blurred); just the heart on a phone.
                        child: layout.medium ? const HealthProBarLogo() : const HealthProLogo(height: 38, markOnly: true),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  // At its size; with large text it shrinks to fit rather than
                  // run off the edge.
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: _PillButton(label: 'Log in / Sign up', compact: true, onPressed: onLogIn),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ─── The top ───────────────────────────────────────────────────────────────

/// The client's layout: Better mind, Stronger body, Right near you across the
/// top on white; under it the slide show filling the window's left edge to
/// edge (across the width, on top, on a phone), and the area to choose on
/// the logo's green beside it (_WhereAreYou). On the seam between them the
/// photos fade out through white into the green (_GreenSide); a wave runs
/// along the foot.
///
/// The slides move like 108.bt's opening scene: each photo sweeps in behind
/// the page's bands, drifts slowly closer while it shows, then gives way to
/// the next. Nothing covers them (the client's calls: clear photos, no sample
/// card or check-in over them).
class _Hero extends StatefulWidget {
  final _Layout layout;

  /// To every kind of service, under the top.
  final VoidCallback onExplore;

  /// The page's scroll: the photos lean in a little as it goes, and rest
  /// once the top is out of sight.
  final ScrollController scroll;

  const _Hero({required this.layout, required this.onExplore, required this.scroll});

  @override
  State<_Hero> createState() => _HeroState();
}

class _HeroState extends State<_Hero> with TickerProviderStateMixin {
  late final _SlideShow _show = _SlideShow(this);

  /// Whether the top is on screen: the lights on the green rest once it isn't.
  final _onScreen = ValueNotifier<bool>(true);

  _Layout get layout => widget.layout;

  @override
  void initState() {
    super.initState();
    widget.scroll.addListener(_onScroll);
  }

  @override
  void didUpdateWidget(_Hero old) {
    super.didUpdateWidget(old);
    if (old.scroll != widget.scroll) {
      old.scroll.removeListener(_onScroll);
      widget.scroll.addListener(_onScroll);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Starts the slides the first time; stills them, or sets them going,
    // when Reduce motion changes.
    _show.setStill(reduceMotion(context));
  }

  @override
  void dispose() {
    widget.scroll.removeListener(_onScroll);
    _show.dispose();
    _onScreen.dispose();
    super.dispose();
  }

  /// The slides and the lights on the green rest while the top is scrolled
  /// out of sight.
  void _onScroll() {
    if (!widget.scroll.hasClients) return;
    final box = context.findRenderObject();
    final height = box is RenderBox && box.hasSize ? box.size.height : 800.0;
    final visible = widget.scroll.offset < height - 40;
    _show.setVisible(visible);
    _onScreen.value = visible;
  }

  /// [child] leaning in a little as the page scrolls, while the top is on
  /// screen (only larger, so its card never shows an edge).
  Widget _lean(BuildContext context, Widget child) {
    if (reduceMotion(context)) return child;
    return AnimatedBuilder(
      animation: widget.scroll,
      child: child,
      builder: (context, child) {
        final offset = widget.scroll.hasClients ? widget.scroll.offset.clamp(0.0, 900.0) : 0.0;
        return Transform.scale(scale: 1 + 0.06 * offset / 900, child: child);
      },
    );
  }

  /// [child], swiped left for the next slide or right for the one before.
  Widget _swipe(Widget child) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragEnd: (details) {
          final velocity = details.primaryVelocity ?? 0;
          if (velocity < -150) _show.next();
          if (velocity > 150) _show.previous();
        },
        child: child,
      );

  @override
  Widget build(BuildContext context) {
    final words = _WhereAreYou(layout: layout, onExplore: widget.onExplore, headSize: _headSize);
    final top = MediaQuery.paddingOf(context).top + _NavBar.heightFor(layout);
    return ClipPath(
      clipper: _WaveClipper(),
      child: layout.wide ? _wide(context, words, top) : _narrow(context, words, top),
    );
  }

  /// Room at the stage's foot for the wave.
  static const _foot = 72.0;

  /// Where the photos give way to the green, from the window's left (the
  /// client's line, a little past the middle).
  double get _seam => layout.width * (layout.width >= 1280 ? 0.52 : 0.5);

  /// The photos fade into deep green over about twice this, either side of
  /// the seam, and the deep green lifts to the green over twice this past it.
  double get _feather => (layout.width * 0.09).clamp(100.0, 150.0);

  /// Where the words on the green start, from the window's left: clear of
  /// the seam, where the green is deep enough for white words.
  double get _greenLeft => _seam + _feather + 32;

  /// The client's words' size; on a computer no larger than Stronger body.
  /// fits on one line on the green.
  double get _headSize {
    if (!layout.wide) return layout.medium ? 46.0 : 34.0;
    final room = layout.width - _greenLeft - layout.gutter;
    return math.min((layout.width * 0.036).clamp(40.0, 62.0), room / 8.6);
  }

  /// The client's words' line height, as a share of their size.
  static const _headLine = 1.1;

  /// Under the bar, about three quarters of the window tall (the user's
  /// call: the map under it shows sooner): the slides filling its left edge
  /// to edge, up to the seam, clear of words (the user's call), and the area
  /// to choose on solid green beyond it, starting with Better mind. Stronger
  /// body. At the seam the photos fade straight into deep green (_GreenSide).
  Widget _wide(BuildContext context, Widget words, double top) {
    final screen = MediaQuery.sizeOf(context).height;
    final seam = _seam;
    final feather = _feather;
    final stage = ((screen - top) * 0.76).clamp(540.0, 720.0);
    // The words' first line, from the stage's top.
    final head = ((stage - _foot) * 0.09).clamp(36.0, 64.0);
    // Where the photos end, solid deep green, in whole pixels; the stage's
    // green starts there in the same deep green.
    final photosEnd = (seam + feather * 0.5).roundToDouble();
    return ColoredBox(
      color: Colors.white,
      child: Padding(
        padding: EdgeInsets.only(top: top),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: stage),
          child: _GreenStage(
            axis: Axis.horizontal,
            at: photosEnd,
            feather: feather,
            onScreen: _onScreen,
            child: Stack(
              children: [
                // Sinking into deep green over a wide band either side of the seam.
                Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  width: photosEnd,
                  child: _photos(
                    context,
                    Axis.horizontal,
                    feather * 2.4,
                    // Just a touch at the top, under the bar; no words on them.
                    shade: const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0x33081428), Color(0x00081428)],
                      stops: [0, 0.3],
                    ),
                  ),
                ),
                Positioned(
                  left: layout.gutter,
                  bottom: _foot + 28,
                  width: math.min(seam - feather - layout.gutter, 420),
                  child: FadeSlideIn(delay: const Duration(milliseconds: 900), child: _SlideControls(show: _show)),
                ),
                // On the green, from the top; the stage grows if the words
                // need more room.
                Padding(
                  padding: EdgeInsets.fromLTRB(_greenLeft, head, layout.gutter, _foot + 24),
                  child: Align(alignment: Alignment.topLeft, child: words),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// The slide show filling its space, swiped between, with [shade] over the
  /// photos for words on them, sinking over its last [feather] (rightwards,
  /// or down on a phone) into deep green, solid at its edge: the same green
  /// the stage starts with there (_GreenSide), so the two meet without a line.
  ///
  /// Deep green laid over the photos rather than the photos faded out: they
  /// are drawn a little larger than their space (they drift and lean in),
  /// and a fade left the bit past it showing as a hairline crack at the edge
  /// on the web (the user's catch).
  Widget _photos(BuildContext context, Axis axis, double feather, {required Gradient shade}) {
    final across = axis == Axis.horizontal;
    return ClipRect(
      child: Stack(
        fit: StackFit.expand,
        children: [
          _swipe(_lean(context, _SlideStage(show: _show))),
          IgnorePointer(
            child: Stack(
              fit: StackFit.expand,
              children: [
                DecoratedBox(decoration: BoxDecoration(gradient: shade)),
                LayoutBuilder(
                  builder: (context, box) {
                    final length = across ? box.maxWidth : box.maxHeight;
                    final from = length <= 0 ? 0.0 : ((length - feather) / length).clamp(0.0, 1.0);
                    // Eased at both ends (smoothstep), so neither shows an edge.
                    const deep = _GreenSide.deep;
                    return DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: across ? Alignment.centerLeft : Alignment.topCenter,
                          end: across ? Alignment.centerRight : Alignment.bottomCenter,
                          colors: [
                            deep.withValues(alpha: 0),
                            deep.withValues(alpha: 0),
                            deep.withValues(alpha: 0.043),
                            deep.withValues(alpha: 0.156),
                            deep.withValues(alpha: 0.316),
                            deep.withValues(alpha: 0.5),
                            deep.withValues(alpha: 0.684),
                            deep.withValues(alpha: 0.844),
                            deep.withValues(alpha: 0.957),
                            deep,
                            deep,
                          ],
                          stops: [0, from, for (var i = 1; i < 8; i++) from + (1 - from) * 0.97 * i / 8, from + (1 - from) * 0.97, 1],
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// On a phone or tablet: under the bar the slides across the whole width
  /// (the way between them over their top, where a swipe moves between them),
  /// clear of words and shorter than before (the user's calls), fading out at
  /// their foot straight into deep green, where Better mind. Stronger body.
  /// starts the area to choose.
  Widget _narrow(BuildContext context, Widget words, double top) {
    final card = layout.medium ? 420.0 : 320.0;
    final feather = card * 0.18;
    return ColoredBox(
      color: Colors.white,
      child: Padding(
        padding: EdgeInsets.only(top: top),
        child: _GreenStage(
          axis: Axis.vertical,
          // Where the photos end, solid deep green.
          at: card,
          feather: feather,
          onScreen: _onScreen,
          child: Padding(
            padding: const EdgeInsets.only(bottom: _foot + 40),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: card,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      _photos(
                        context,
                        Axis.vertical,
                        feather * 1.7,
                        // A light shade under the way between them at the top.
                        shade: const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0x66081428), Color(0x00081428)],
                          stops: [0, 0.3],
                        ),
                      ),
                      Positioned(top: 8, left: 14, right: 12, child: _SlideControls(show: _show, compact: true)),
                    ],
                  ),
                ),
                // Just past the photos, on the green.
                SizedBox(height: feather * 0.4 + 8),
                _Frame(layout: layout, child: words),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The top's green, under the whole stage: deep green up to [at] (across
/// the window, or down it on a phone), where the photos end, sunk into the
/// same deep green, so there's no white and no line between (the user's
/// call, after Urban Company's photo fading into black), lifting to the
/// green over twice [feather] past it, under the words, and deeper again
/// towards the far corner. Solid: nothing shows through it. Plain: no lines
/// over it (the user's call).
class _GreenSide extends CustomPainter {
  final Axis axis;
  final double at;
  final double feather;

  const _GreenSide({required this.axis, required this.at, required this.feather});

  /// Deep enough for white words on it (over 4.5 to 1).
  static const green = Color(0xFF17874A);
  static const deep = Color(0xFF0B5C33);

  /// The bright touch on the green (Right near you., the pin over the
  /// drop-down).
  static const lime = Color(0xFFD9F99D);

  @override
  void paint(Canvas canvas, Size size) {
    final across = axis == Axis.horizontal;
    // Deep green under the photos and at the seam, the green twice
    // [feather] past it, before the words.
    final to = at + feather * 2;
    final side = across ? Rect.fromLTRB(at, 0, size.width, size.height) : Rect.fromLTRB(0, at, size.width, size.height);
    final band = across ? Rect.fromLTRB(at, 0, to, size.height) : Rect.fromLTRB(0, at, size.width, to);
    final (start, end) = across ? (Alignment.centerLeft, Alignment.centerRight) : (Alignment.topCenter, Alignment.bottomCenter);
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = LinearGradient(
          begin: start,
          end: end,
          colors: const [deep, Color(0xFF117045), green],
          stops: const [0, 0.5, 1],
        ).createShader(band),
    );
    // Deeper towards the far corner, gone before the seam (no edge).
    final corner = Offset(size.width, size.height);
    final depth = across ? size.width - to : size.height - to;
    canvas.drawRect(
      side,
      Paint()
        ..shader = RadialGradient(colors: [deep.withValues(alpha: 0.8), deep.withValues(alpha: 0)])
            .createShader(Rect.fromCircle(center: corner, radius: math.max(depth, 1))),
    );
  }

  @override
  bool shouldRepaint(_GreenSide oldDelegate) =>
      oldDelegate.axis != axis || oldDelegate.at != at || oldDelegate.feather != feather;
}

/// The top's [child] over its green side (_GreenSide), painted on a layer of
/// its own: the lines are drawn once, not with every frame of the words and
/// slides over them.
class _GreenStage extends StatelessWidget {
  final Axis axis;
  final double at;
  final double feather;

  /// Whether the top is on screen, for the lights drifting over the green.
  final ValueListenable<bool> onScreen;
  final Widget child;

  const _GreenStage({required this.axis, required this.at, required this.feather, required this.onScreen, required this.child});

  @override
  Widget build(BuildContext context) {
    final across = axis == Axis.horizontal;
    return Stack(
      fit: StackFit.passthrough,
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(child: CustomPaint(painter: _GreenSide(axis: axis, at: at, feather: feather))),
          ),
        ),
        // Soft lights drifting over the green, behind the words.
        Positioned(
          left: across ? at : 0,
          top: across ? 0 : at,
          right: 0,
          bottom: 0,
          child: HeroAurora(running: onScreen, lead: axis, fade: feather * 2),
        ),
        child,
      ],
    );
  }
}

/// The client's words, Better mind. Stronger body., at the top of the green
/// where Right near you. was (the user's call: no words on the photos, and no
/// Right near you.): the first phrase in [color], the last in [lastColor].
/// Upright and evenly spaced (the brand font has no italic, and slanted,
/// tightly set words ran into each other); each phrase held on one line
/// (non-breaking spaces).
///
/// On arrival, [delay] after they first show, each phrase rises out of its
/// own line, tilting upright as it lands, one after another; its full stop
/// lights up with a brief glow, in [accent] (the last phrase's in [color]).
/// With [flourish] a stroke is drawn in under the last phrase, and a glint
/// crosses them every so often while they're on screen. Still with Reduce
/// motion.
class _Headline extends StatefulWidget {
  static const words = 'Better mind.\nStronger body.';

  final String text;
  final double size;
  final Color color;
  final Color? lastColor;
  final Color accent;
  final Duration delay;
  final bool flourish;

  const _Headline(this.text,
      {required this.size,
      required this.color,
      this.lastColor,
      required this.accent,
      this.delay = Duration.zero,
      this.flourish = false});

  @override
  State<_Headline> createState() => _HeadlineState();
}

class _HeadlineState extends State<_Headline> with TickerProviderStateMixin {
  /// From one phrase rising to the next.
  static const _step = Duration(milliseconds: 140);

  /// A phrase rising into place.
  static const _rise = Motion.count;

  /// The stroke under the green's words being drawn.
  static const _draw = Duration(milliseconds: 700);

  /// From one glint across the green's words to the next.
  static const _every = Duration(seconds: 6);

  late final List<String> _lines = widget.text.split('\n');
  late final Duration _length =
      widget.delay + _step * (_lines.length - 1) + _rise + (widget.flourish ? _draw : Duration.zero);
  late final AnimationController _in = AnimationController(vsync: this, duration: _length);
  late final AnimationController _glint = AnimationController(vsync: this, duration: const Duration(milliseconds: 1300));
  Timer? _next;
  bool? _still;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Arrives the first time; stills them, or sets the glint going, when
    // Reduce motion changes.
    final still = reduceMotion(context);
    if (still == _still) return;
    _still = still;
    if (still) {
      _next?.cancel();
      _glint.reset();
      _in.value = 1;
    } else {
      _in.forward().then((_) => _glintIn(const Duration(milliseconds: 500)));
    }
  }

  @override
  void dispose() {
    _next?.cancel();
    _in.dispose();
    _glint.dispose();
    super.dispose();
  }

  /// A glint across the green's words [wait] from now, then every [_every];
  /// none while they're scrolled out of sight.
  void _glintIn(Duration wait) {
    if (!widget.flourish) return;
    _next?.cancel();
    _next = Timer(wait, () {
      if (!mounted || (_still ?? true)) return;
      if (_onScreen()) _glint.forward(from: 0);
      _glintIn(_every);
    });
  }

  bool _onScreen() {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return false;
    final top = box.localToGlobal(Offset.zero).dy;
    return top < MediaQuery.sizeOf(context).height && top + box.size.height > 0;
  }

  /// How far through [length], starting [from] after they first show, the
  /// arrival is: 0 to 1.
  double _at(Duration from, Duration length) =>
      ((_in.value * _length.inMicroseconds - from.inMicroseconds) / length.inMicroseconds).clamp(0.0, 1.0);

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    final style = TextStyle(
      fontSize: size,
      fontWeight: FontWeight.w800,
      height: _HeroState._headLine,
      letterSpacing: -size * 0.01,
      wordSpacing: size * 0.04,
      color: widget.color,
    );
    return AnimatedBuilder(
      animation: Listenable.merge([_in, _glint]),
      builder: (context, _) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [for (var i = 0; i < _lines.length; i++) _line(i, style)],
      ),
    );
  }

  /// Phrase [i]: rising out of its line, its full stop lit as it lands.
  Widget _line(int i, TextStyle base) {
    final line = _lines[i];
    final size = widget.size;
    // The last phrase in its own colour, its stop in the first's.
    final last = i == _lines.length - 1 && widget.lastColor != null;
    final ink = last ? widget.lastColor! : widget.color;
    final accent = last ? widget.color : widget.accent;
    final style = base.copyWith(color: ink);
    final from = widget.delay + _step * i;
    final rise = Motion.ease.transform(_at(from, _rise));
    // The stop takes [accent] over the last half of the rise, glowing on the way.
    final lit = Motion.easeInOut.transform(_at(from + _rise * 0.5, _rise * 0.5));
    final glow = math.sin(lit * math.pi);
    final stop = line.endsWith('.');
    Widget text = Text.rich(
      TextSpan(
        text: stop ? line.substring(0, line.length - 1) : line,
        children: [
          if (stop)
            TextSpan(
              text: '.',
              style: TextStyle(
                color: Color.lerp(ink, accent, lit),
                shadows: [
                  if (glow > 0.01) Shadow(color: accent.withValues(alpha: 0.8 * glow), blurRadius: size * 0.35 * glow),
                ],
              ),
            ),
        ],
      ),
      style: style,
    );
    // A light passing across, left to right.
    if (_glint.isAnimating) {
      final at = -1.8 + 3.6 * Motion.easeInOut.transform(_glint.value);
      text = ShaderMask(
        blendMode: BlendMode.srcATop,
        shaderCallback: (rect) => LinearGradient(
          begin: Alignment(at - 0.45, -0.5),
          end: Alignment(at + 0.45, 0.5),
          colors: const [Color(0x00FFFFFF), Color(0xD9FFFFFF), Color(0x00FFFFFF)],
        ).createShader(rect),
        child: text,
      );
    }
    // Out of the line under it, tilted back at first.
    if (rise < 1) {
      text = ClipRect(
        clipper: _Below(size * 0.14),
        child: Opacity(
          opacity: (rise * 1.6).clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, size * _HeroState._headLine * 1.15 * (1 - rise)),
            child: Transform.rotate(angle: 0.08 * (1 - rise), alignment: Alignment.bottomLeft, child: text),
          ),
        ),
      );
    }
    // The stroke under the last phrase only.
    if (!widget.flourish || i != _lines.length - 1) return text;
    final drawn = Motion.ease.transform(_at(from + _rise * 0.75, _draw));
    return Stack(
      clipBehavior: Clip.none,
      children: [
        text,
        if (drawn > 0)
          Positioned(
            left: 0,
            // Short of the stop.
            right: size * 0.3,
            bottom: -size * 0.3,
            height: size * 0.26,
            child: CustomPaint(painter: _Stroke(drawn, color: ink.withValues(alpha: 0.75), width: size * 0.075)),
          ),
      ],
    );
  }
}

/// Clips only below its child, [extra] under its foot (the line a phrase
/// rises out of); open above and to the sides, so nothing else is cut.
class _Below extends CustomClipper<Rect> {
  final double extra;

  const _Below(this.extra);

  @override
  Rect getClip(Size size) => Rect.fromLTRB(-size.width, -size.height, size.width * 2, size.height + extra);

  @override
  bool shouldReclip(_Below oldClipper) => oldClipper.extra != extra;
}

/// A hand-drawn stroke under the green's words, [t] of the way along: dipping
/// under the middle, rising a little to the right.
class _Stroke extends CustomPainter {
  final double t;
  final Color color;
  final double width;

  const _Stroke(this.t, {required this.color, required this.width});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final path = Path()
      ..moveTo(w * 0.01, h * 0.7)
      ..cubicTo(w * 0.3, h * 0.95, w * 0.65, h * 0.2, w, h * 0.35);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round;
    for (final metric in path.computeMetrics()) {
      canvas.drawPath(metric.extractPath(0, metric.length * t), paint);
    }
  }

  @override
  bool shouldRepaint(_Stroke oldDelegate) => oldDelegate.t != t || oldDelegate.color != color || oldDelegate.width != width;
}

/// [text] written on word by word, [delay] after it first shows: each word
/// fades up in [highlight] and settles into the style's colour, so a wave of
/// it runs through the line while the line rises a little into place. Still
/// with Reduce motion.
class _WordsIn extends StatefulWidget {
  final String text;
  final TextStyle style;
  final Color highlight;
  final Duration delay;

  const _WordsIn(this.text, {required this.style, required this.highlight, this.delay = Duration.zero});

  @override
  State<_WordsIn> createState() => _WordsInState();
}

class _WordsInState extends State<_WordsIn> with SingleTickerProviderStateMixin {
  /// From one word to the next (half Motion.stagger).
  static const _step = Duration(milliseconds: 35);

  late final List<String> _words = widget.text.split(' ');
  late final Duration _length = widget.delay + _step * (_words.length - 1) + Motion.card;
  late final AnimationController _in = AnimationController(vsync: this, duration: _length);
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (reduceMotion(context)) {
      _in.value = 1;
    } else {
      _in.forward();
    }
  }

  @override
  void dispose() {
    _in.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.style.color ?? Colors.white;
    return AnimatedBuilder(
      animation: _in,
      builder: (context, _) {
        final now = _in.value * _length.inMicroseconds;
        double at(Duration from) =>
            Motion.ease.transform(((now - from.inMicroseconds) / Motion.card.inMicroseconds).clamp(0.0, 1.0));
        return Transform.translate(
          offset: Offset(0, 12 * (1 - at(widget.delay))),
          child: Text.rich(
            TextSpan(children: [
              for (var i = 0; i < _words.length; i++)
                if (at(widget.delay + _step * i) case final t)
                  TextSpan(
                    text: i == 0 ? _words[i] : ' ${_words[i]}',
                    style: TextStyle(
                      color: Color.lerp(widget.highlight, color, t)!.withValues(alpha: color.a * (t * 2).clamp(0.0, 1.0)),
                    ),
                  ),
            ]),
            style: widget.style,
          ),
        );
      },
    );
  }
}

// ─── Where are you based ───────────────────────────────────────────────────

/// Whether [venue] is in [area].
bool _inArea(ServicesArea area, Venue venue) =>
    venue.dzongkhag == area.dzongkhag && (area.town == null || venueArea(venue) == area.town);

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

/// On the top's green, beside the slides (the client's layout): Right near
/// you. (the end of the client's words, the rest over the slides), Hand-picked
/// gyms..., then Where in Paro are you looking: the dzongkhag they are in,
/// from their location, which the page asks for each time it opens, or the
/// one they chose (just Where are you looking until then, or if they say no:
/// no place named that may not be theirs), and one drop-down of its areas
/// (Thimphu's until one is known), the one nearest them chosen. The areas are its first ones
/// ([_WhereAreYouState.startingAreas]) and every town a place is registered
/// in, so a new area joins the list by itself; under them the other
/// dzongkhags with places, and over them Use my location while it is not
/// known. Every kind of service under the top counts its places in the area
/// shown, and Find services starts there.
class _WhereAreYou extends ConsumerStatefulWidget {
  final _Layout layout;
  final VoidCallback onExplore;

  /// Right near you.'s size, the same as the words over the slides.
  final double headSize;

  const _WhereAreYou({required this.layout, required this.onExplore, required this.headSize});

  @override
  ConsumerState<_WhereAreYou> createState() => _WhereAreYouState();
}

class _WhereAreYouState extends ConsumerState<_WhereAreYou> {
  /// Where the page looks until it knows where they are.
  static const home = 'Thimphu';

  /// Areas listed before any place is registered in them (the client's
  /// list); every town with a place joins them.
  static const startingAreas = {
    'Thimphu': ['Babesa', 'Changzamtog', 'Motithang'],
  };

  bool _locating = false;

  /// Asks for their location as the page opens (the browser or phone asks
  /// them, unless they have already answered); nothing said on a no.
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
    // Where they are, rather than an area picked before.
    if (ok) ref.read(servicesAreaProvider.notifier).state = null;
  }

  void _choose(ServicesArea area) => ref.read(servicesAreaProvider.notifier).state = area;

  @override
  Widget build(BuildContext context) {
    final layout = widget.layout;
    final ink = _Ink.of(context);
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

    Widget entry(String label, ServicesArea area) {
      final on = shown == area;
      return MenuItemButton(
        onPressed: () => _choose(area),
        trailingIcon: on ? Icon(Icons.check_rounded, size: 18, color: context.brand.accent) : null,
        child: Text(label, style: TextStyle(fontWeight: on ? FontWeight.w700 : FontWeight.w500)),
      );
    }

    final entries = <Widget>[
      if (here == null) ...[
        MenuItemButton(
          onPressed: _locating ? null : _useMyLocation,
          leadingIcon: const Icon(Icons.my_location_rounded, size: 18),
          child: Text(_locating ? 'Finding you…' : 'Use my location'),
        ),
        const Divider(height: 9),
      ],
      entry('All of $dzongkhag', (dzongkhag: dzongkhag, town: null)),
      for (final a in areas) entry(a, (dzongkhag: dzongkhag, town: a)),
      if (others.isNotEmpty) ...[
        const Divider(height: 9),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
          child: Text(
            'OTHER DZONGKHAGS',
            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: 1.2, color: ink.body),
          ),
        ),
        for (final d in others) entry(d, (dzongkhag: d, town: null)),
      ],
    ];

    // One field, as wide as the words (the width of a phone), its list the
    // same width under it.
    final picker = LayoutBuilder(
      builder: (context, box) {
        final width = math.min(box.maxWidth, 470.0);
        return MenuAnchor(
          // So the list takes the field's width (style's sizes) rather than its words'.
          crossAxisUnconstrained: false,
          alignmentOffset: const Offset(0, 6),
          style: MenuStyle(
            minimumSize: WidgetStatePropertyAll(Size(width, 0)),
            maximumSize: WidgetStatePropertyAll(Size(width, 380)),
            backgroundColor: const WidgetStatePropertyAll(LightColors.card),
            surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
            shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
            padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(vertical: 8)),
          ),
          menuChildren: entries,
          builder: (context, menu, _) => SizedBox(
            width: width,
            child: _AreaField(
              label: shown == null ? null : (shown.town ?? 'All of ${shown.dzongkhag}'),
              // The one nearest them, marked.
              nearMe: shown != null && fromLocation,
              // The anchor rebuilds this as it opens and closes.
              open: menu.isOpen,
              onTap: () => menu.isOpen ? menu.close() : menu.open(),
            ),
          ),
        );
      },
    );
    // White on the green, its words the green's.
    final explore = _PillButton(
      label: 'Explore services',
      icon: Icons.arrow_forward_rounded,
      color: Colors.white,
      foreground: _GreenSide.deep,
      onPressed: widget.onExplore,
    );

    // What Health Pro has, under Explore services: the kinds with places (in
    // the team's order), and real counts only.
    final master = ref.watch(venueTypesProvider).valueOrNull ?? const <VenueType>[];
    final withPlaces = {for (final v in venues) v.type};
    final kinds = [
      for (final t in findableTypes(master, venues))
        if (withPlaces.contains(t.key)) t,
    ];

    // On the green: Better mind. (white) Stronger body. (lime) rising, the
    // line under it written on word by word, then the rest in a short
    // cascade; then still (but for the glint now and then).
    const rest = Duration(milliseconds: 800);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.only(bottom: layout.wide ? 26 : 22),
          child: _Headline(_Headline.words,
              size: widget.headSize,
              color: Colors.white,
              lastColor: _GreenSide.lime,
              accent: _GreenSide.lime,
              delay: const Duration(milliseconds: 250),
              flourish: true),
        ),
        Padding(
          padding: EdgeInsets.only(bottom: layout.wide ? 26 : 22),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: _WordsIn(
              'Hand-picked services, meditation centres, spas and active communities, right in your neighbourhood.',
              highlight: _GreenSide.lime,
              delay: const Duration(milliseconds: 650),
              style: TextStyle(
                fontSize: layout.wide ? 25 : (layout.medium ? 23 : 20),
                fontWeight: FontWeight.w600,
                height: 1.45,
                letterSpacing: -0.2,
                color: Colors.white,
              ),
            ),
          ),
        ),
        for (final (i, part) in <Widget>[
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              children: [
                // The pin drops in, with a little bounce.
                PopIn(
                  delay: rest + const Duration(milliseconds: 120),
                  child: const Icon(Icons.place_rounded, size: 20, color: _GreenSide.lime),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    // Their place only once it's known (where they are, or
                    // chosen); never a place they might not be in.
                    shown == null ? 'Where are you looking?' : 'Where in ${shown.dzongkhag} are you looking?',
                    style: TextStyle(fontSize: layout.wide ? 18 : 16, fontWeight: FontWeight.w700, color: Colors.white),
                  ),
                ),
              ],
            ),
          ),
          Padding(padding: EdgeInsets.only(bottom: layout.wide ? 22 : 20), child: picker),
          // The width of a phone, across it.
          if (layout.medium) explore else SizedBox(width: double.infinity, child: explore),
        ].indexed)
          FadeSlideIn(delay: rest + const Duration(milliseconds: 90) * i, offset: 18, child: part),
        if (venues.isNotEmpty && kinds.isNotEmpty) ...[
          SizedBox(height: layout.wide ? 28 : 26),
          HeroProof(
            kinds: kinds,
            places: venues.length,
            dzongkhags: {for (final v in venues) v.dzongkhag}.length,
            lime: _GreenSide.lime,
            rim: _GreenSide.green,
            delay: rest + const Duration(milliseconds: 450),
          ),
        ],
      ],
    );
  }
}

/// The area drop-down's face: a white field with a pin (an arrow when it is
/// where they are), the area chosen or Choose your area, and a chevron that
/// turns up while it is open; its edge turns green under the mouse, on
/// focus and while open.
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
    final ink = _Ink.of(context);
    final accent = context.brand.accent;
    final label = widget.label;
    final lit = _hover || _focus || widget.open;
    final duration = reduceMotion(context) ? Duration.zero : Motion.hover;
    final radius = BorderRadius.circular(16);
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
            height: 58,
            padding: const EdgeInsets.symmetric(horizontal: 18),
            decoration: BoxDecoration(
              color: LightColors.card,
              borderRadius: radius,
              border: Border.all(color: lit ? accent : LightColors.fieldBorder, width: 1.4),
              boxShadow: ink.shadow(light: lit ? 0.12 : 0.07, blur: 20, dy: 8),
            ),
            child: Row(
              children: [
                Icon(widget.nearMe ? Icons.near_me_rounded : Icons.place_outlined, size: 20, color: accent),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label ?? 'Choose your area',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: label == null ? FontWeight.w500 : FontWeight.w700,
                      color: label == null ? ink.body : ink.heading,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                AnimatedRotation(
                  turns: widget.open ? 0.5 : 0,
                  duration: duration,
                  curve: Motion.ease,
                  child: Icon(Icons.expand_more_rounded, color: ink.heading),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─── The top's slides ──────────────────────────────────────────────────────

/// One side of training and health in the top's slide show, from the gym
/// photography already in the app (local, so the page never waits on an
/// image service).
class _Slide {
  /// Its photo in assets/welcome.
  final String photo;
  final String name;

  /// What the photo keeps in view as it fills its space.
  final Alignment alignment;

  /// Where it slowly draws closer to (the bar, the people training).
  final Alignment focus;

  const _Slide(this.photo, this.name, {this.alignment = Alignment.center, this.focus = Alignment.center});
}

const _slides = [
  _Slide('hero', 'Strength', focus: Alignment(-0.1, -0.5)),
  _Slide('cardio', 'Cardio', focus: Alignment(-0.2, -0.1)),
  _Slide('training', 'Training', alignment: Alignment(0.2, 0), focus: Alignment(0.1, -0.2)),
  _Slide('classes', 'Classes', focus: Alignment(-0.1, -0.2)),
  _Slide('active', 'Healthy Living', alignment: Alignment(0, 0.3), focus: Alignment(0, 0.3)),
];

/// A photo on the stage: [reveal] sweeps it in; [life] draws it closer
/// while it shows (and on while the next sweeps over it).
class _SlideLayer {
  final int serial;
  final _Slide slide;
  final AnimationController reveal;
  final AnimationController life;

  _SlideLayer({required this.serial, required this.slide, required this.reveal, required this.life});

  void stop() {
    reveal.stop();
    life.stop();
  }

  void dispose() {
    reveal.dispose();
    life.dispose();
  }
}

/// The top's slide show: which slide is showing, the photos still sweeping
/// in over it, and the clock that moves it on. It keeps going round (the
/// client's call; Pause stops it), rests while the top is out of sight, and
/// stands still when motion is reduced (the arrows and ticks still change
/// slide, at once).
class _SlideShow extends ChangeNotifier {
  _SlideShow(this._vsync) {
    _clock = AnimationController(vsync: _vsync, duration: dwell)
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed) _advance();
      });
  }

  /// How long each slide shows, from when it starts to sweep in.
  static const dwell = Duration(milliseconds: 6500);

  /// How long a photo takes to sweep in.
  static const sweep = Duration(milliseconds: 1150);

  final TickerProvider _vsync;
  late final AnimationController _clock;
  Timer? _intro;

  /// The photos on the stage, bottom first; the top one may still be
  /// sweeping in.
  final layers = <_SlideLayer>[];

  /// The slide showing (or sweeping in).
  int index = 0;

  /// Whether it moves on by itself (Pause stops it).
  bool playing = false;

  bool _started = false;
  bool _still = false;
  bool _visible = true;
  int _serial = 0;

  /// How far through its time the showing slide is, 0 to 1.
  Animation<double> get progress => _clock;

  /// Motion is reduced: no clock, no sweeping, no drift.
  bool get still => _still;

  bool get _moving => playing && _visible && !_still;

  /// Starts the show (sweeping the first slide in, a moment after the page
  /// arrives), or stills it or sets it going when [still] changes.
  void setStill(bool still) {
    if (_started && still == _still) return;
    final first = !_started;
    _started = true;
    _still = still;
    playing = !still;
    if (first) {
      _show(0, delay: still ? null : const Duration(milliseconds: 250));
      return;
    }
    if (still) {
      _intro?.cancel();
      _pause();
      if (layers.isNotEmpty) layers.last.reveal.value = 1;
    } else {
      _resume();
    }
    notifyListeners();
  }

  /// Rests the show while the top is out of sight.
  void setVisible(bool visible) {
    if (visible == _visible) return;
    _visible = visible;
    visible ? _resume() : _pause();
  }

  void go(int slide) {
    if (slide == index && layers.isNotEmpty) return;
    _show(slide);
  }

  void next() => go((index + 1) % _slides.length);
  void previous() => go((index - 1 + _slides.length) % _slides.length);

  /// Pause, or Play.
  void toggle() {
    if (_still) return;
    playing = !playing;
    if (playing) {
      _resume();
    } else {
      _pause();
    }
    notifyListeners();
  }

  /// Puts [slide] on top, to sweep in over the one showing.
  void _show(int slide, {Duration? delay}) {
    index = slide;
    final layer = _SlideLayer(
      serial: _serial++,
      slide: _slides[slide],
      reveal: AnimationController(vsync: _vsync, duration: sweep),
      life: AnimationController(vsync: _vsync, duration: dwell + sweep),
    );
    layer.reveal.addStatusListener((status) {
      if (status == AnimationStatus.completed) _settled(layer);
    });
    layers.add(layer);
    _clock.value = 0;
    if (_still) {
      layer.reveal.value = 1;
    } else if (delay != null) {
      _intro = Timer(delay, () => _begin(layer));
    } else {
      _begin(layer);
    }
    notifyListeners();
  }

  void _begin(_SlideLayer layer) {
    if (_still) return;
    layer.reveal.forward();
    if (_moving) {
      layer.life.forward();
      _clock.forward();
    }
  }

  /// [layer] covers the stage: the photos under it go.
  void _settled(_SlideLayer layer) {
    final at = layers.indexOf(layer);
    if (at <= 0) return;
    final gone = layers.sublist(0, at);
    layers.removeRange(0, at);
    for (final old in gone) {
      old.stop();
    }
    notifyListeners();
    // Once the stage has rebuilt without them.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final old in gone) {
        old.dispose();
      }
    });
  }

  void _advance() => _show((index + 1) % _slides.length);

  void _pause() {
    _clock.stop();
    for (final layer in layers) {
      layer.life.stop();
    }
  }

  void _resume() {
    if (!_moving) return;
    for (final layer in layers) {
      if (layer.reveal.value > 0 && !layer.life.isCompleted) layer.life.forward();
    }
    if (layers.isNotEmpty && layers.last.reveal.value > 0) _clock.forward();
  }

  @override
  void dispose() {
    _intro?.cancel();
    _clock.dispose();
    for (final layer in layers) {
      layer.dispose();
    }
    super.dispose();
  }
}

/// The slide show's photos, filling their space: each new one sweeps in
/// from the right behind a navy and an orange band (the page's stripes),
/// pushing the one under it aside and into shade, then draws slowly closer
/// while it shows.
class _SlideStage extends StatelessWidget {
  final _SlideShow show;

  const _SlideStage({required this.show});

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: show,
        builder: (context, _) {
          final layers = show.layers;
          return Stack(
            fit: StackFit.expand,
            children: [
              for (var i = 0; i < layers.length; i++)
                _SlideLayerView(
                  key: ValueKey(layers[i].serial),
                  layer: layers[i],
                  cover: i + 1 < layers.length ? layers[i + 1].reveal : null,
                ),
            ],
          );
        },
      ),
    );
  }
}

class _SlideLayerView extends StatelessWidget {
  final _SlideLayer layer;

  /// The next photo sweeping in over this one, if any.
  final Animation<double>? cover;

  const _SlideLayerView({super.key, required this.layer, this.cover});

  @override
  Widget build(BuildContext context) {
    final still = reduceMotion(context);
    final over = cover;
    final photo = GymPhoto(layer.slide.photo, alignment: layer.slide.alignment);
    return LayoutBuilder(
      builder: (context, box) => AnimatedBuilder(
        animation: Listenable.merge([layer.reveal, layer.life, if (over != null) over]),
        child: photo,
        builder: (context, photo) {
          final shown = still ? 1.0 : Motion.easeInOut.transform(layer.reveal.value);
          final covered = still || over == null ? 0.0 : Motion.easeInOut.transform(over.value);
          // It slides in a little as it sweeps, and aside as the next one
          // does; a hair larger than its space, so the slide never shows an
          // edge.
          final dx = box.maxWidth * (0.04 * (1 - shown) - 0.03 * covered);
          final image = still
              ? photo!
              : Transform.translate(
                  offset: Offset(dx, 0),
                  child: Transform.scale(
                    scale: 1.04,
                    child: Transform.scale(
                      scale: 1 + 0.05 * layer.life.value,
                      alignment: layer.slide.focus,
                      child: photo,
                    ),
                  ),
                );
          return Stack(
            fit: StackFit.expand,
            children: [
              ClipPath(
                clipper: _SweepClipper(shown),
                clipBehavior: shown >= 1 ? Clip.none : Clip.antiAlias,
                child: image,
              ),
              if (covered > 0) IgnorePointer(child: ColoredBox(color: Colors.black.withValues(alpha: 0.3 * covered))),
              if (shown > 0 && shown < 1) IgnorePointer(child: CustomPaint(painter: _SweepBandsPainter(shown, context.brand.highlight))),
            ],
          );
        },
      ),
    );
  }
}

/// Where a sweeping photo's edge is, [shown] of the way across [size]: its
/// top and its foot, leaning like the page's stripes. Off to the right at
/// 0, off to the left (bands and all) at 1.
(double, double) _sweepEdge(Size size, double shown) {
  final slant = size.height * 0.45;
  const bands = _SweepBandsPainter.width;
  final top = (size.width + slant + bands) * (1 - shown) - bands * shown;
  return (top, top - slant);
}

/// The part of the stage a sweeping photo has covered.
class _SweepClipper extends CustomClipper<Path> {
  final double shown;

  const _SweepClipper(this.shown);

  @override
  Path getClip(Size size) {
    if (shown >= 1) return Path()..addRect(Offset.zero & size);
    final (top, foot) = _sweepEdge(size, shown);
    final right = top > size.width ? top : size.width;
    return Path()
      ..moveTo(top, 0)
      ..lineTo(right, 0)
      ..lineTo(right, size.height)
      ..lineTo(foot, size.height)
      ..close();
  }

  @override
  bool shouldReclip(_SweepClipper oldClipper) => oldClipper.shown != shown;
}

/// The navy and orange bands leading a sweeping photo's edge.
class _SweepBandsPainter extends CustomPainter {
  static const orange = 12.0;
  static const navy = 30.0;
  static const width = orange + navy;

  final double shown;

  /// The orange band: the brand's, or the colour they picked.
  final Color color;

  const _SweepBandsPainter(this.shown, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final (top, foot) = _sweepEdge(size, shown);
    final h = size.height;
    // From and to, leftward of the edge.
    Path band(double from, double to) => Path()
      ..moveTo(top - to, 0)
      ..lineTo(top - from, 0)
      ..lineTo(foot - from, h)
      ..lineTo(foot - to, h)
      ..close();
    canvas.drawPath(band(orange, width), Paint()..color = BrandColors.navy.withValues(alpha: 0.92));
    // A pixel over the photo's edge, so no seam shows between.
    canvas.drawPath(band(-1, orange), Paint()..color = color);
  }

  @override
  bool shouldRepaint(_SweepBandsPainter oldDelegate) => oldDelegate.shown != shown || oldDelegate.color != color;
}

/// Which slide is showing and the way between them, on polished glass under
/// the photos: its number and name set like a scoreboard, a slim track whose
/// segment for the slide showing stretches out (tap one to see that slide),
/// the slide before and after, and beside them Pause, ringed by the time
/// the slide has left. A gleam crosses the glass as each slide arrives. Over
/// the photo's top on a phone ([compact]), where a swipe moves between them.
class _SlideControls extends StatelessWidget {
  final _SlideShow show;
  final bool compact;

  const _SlideControls({required this.show, this.compact = false});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: show,
      builder: (context, _) => compact ? _compact(context) : _panel(context),
    );
  }

  /// Small, on smoky glass over the photo, in white with the headline's lime
  /// (the user's call: the white glass was too large and its colours jarred).
  Widget _panel(BuildContext context) {
    final panel = _Glass(
      radius: 22,
      onPhoto: true,
      gleam: show.index,
      child: SizedBox(
        height: 44,
        child: LayoutBuilder(
          builder: (context, box) {
            // The track needs room; in a narrow window the name takes it.
            final roomy = box.maxWidth >= 330;
            return Row(
              children: [
                const SizedBox(width: 16),
                _SlideNumber(index: show.index, onPhoto: true),
                const _FadedRule(height: 22, onPhoto: true, gap: 12),
                if (roomy) ...[
                  SizedBox(width: 112, child: _SlideName(index: show.index, onPhoto: true)),
                  Expanded(child: _SlideTrack(show: show, onPhoto: true)),
                  const SizedBox(width: 10),
                ] else ...[
                  Expanded(child: _SlideName(index: show.index, onPhoto: true)),
                  const SizedBox(width: 6),
                ],
                _arrow(context, Icons.arrow_back_rounded, 'Previous slide', show.previous),
                const SizedBox(width: 4),
                _arrow(context, Icons.arrow_forward_rounded, 'Next slide', show.next),
                const SizedBox(width: 6),
              ],
            );
          },
        ),
      ),
    );
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: Row(
        children: [
          Expanded(child: panel),
          if (!show.still) ...[const SizedBox(width: 10), _pause(context, size: 44, onPhoto: true)],
        ],
      ),
    );
  }

  Widget _compact(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _SlideTrack(show: show, onPhoto: true),
        Row(
          children: [
            _SlideNumber(index: show.index, onPhoto: true),
            const _FadedRule(height: 22, onPhoto: true, gap: 12),
            Expanded(child: _SlideName(index: show.index, onPhoto: true)),
            if (!show.still) _pause(context, size: 40, onPhoto: true),
          ],
        ),
      ],
    );
  }

  /// A faint white hairline circle that lights up lime under the mouse.
  Widget _arrow(BuildContext context, IconData icon, String tooltip, VoidCallback onPressed) {
    const lime = _GreenSide.lime;
    bool lit(Set<WidgetState> states) => states.contains(WidgetState.hovered) || states.contains(WidgetState.focused);
    return IconButton(
      onPressed: onPressed,
      tooltip: tooltip,
      icon: Icon(icon, size: 16),
      style: ButtonStyle(
        fixedSize: const WidgetStatePropertyAll(Size.square(32)),
        minimumSize: const WidgetStatePropertyAll(Size.square(32)),
        padding: const WidgetStatePropertyAll(EdgeInsets.zero),
        shape: const WidgetStatePropertyAll(CircleBorder()),
        side: WidgetStateProperty.resolveWith((states) =>
            BorderSide(color: lit(states) ? lime.withValues(alpha: 0.8) : Colors.white.withValues(alpha: 0.22))),
        foregroundColor: WidgetStateProperty.resolveWith((states) => lit(states) ? lime : Colors.white.withValues(alpha: 0.9)),
        backgroundColor: WidgetStateProperty.resolveWith(
            (states) => lit(states) ? lime.withValues(alpha: 0.14) : Colors.white.withValues(alpha: 0.06)),
        overlayColor: WidgetStatePropertyAll(lime.withValues(alpha: 0.12)),
      ),
    );
  }

  /// Pause (or Play) on its own glass, ringed by how much of the showing
  /// slide's time has gone.
  Widget _pause(BuildContext context, {required double size, required bool onPhoto}) {
    final ink = _Ink.of(context);
    final face = Stack(
      alignment: Alignment.center,
      children: [
        Positioned.fill(
          child: Padding(
            padding: EdgeInsets.all(onPhoto ? 3 : 5),
            child: AnimatedBuilder(
              animation: show.progress,
              builder: (context, _) => CustomPaint(
                painter: _RingPainter(
                  value: show.progress.value,
                  color: onPhoto ? _GreenSide.lime : context.brand.highlight,
                  soft: onPhoto ? _GreenSide.lime.withValues(alpha: 0.3) : context.brand.themedShade(_peach),
                  track: onPhoto
                      ? Colors.white.withValues(alpha: 0.28)
                      : ink.pick(LightColors.navy.withValues(alpha: 0.08), Colors.white.withValues(alpha: 0.12)),
                ),
              ),
            ),
          ),
        ),
        IconButton(
          onPressed: show.toggle,
          tooltip: show.playing ? 'Pause the slides' : 'Play the slides',
          icon: Icon(show.playing ? Icons.pause_rounded : Icons.play_arrow_rounded, size: size * 0.38),
          style: IconButton.styleFrom(
            foregroundColor: onPhoto ? Colors.white : ink.heading.withValues(alpha: 0.85),
            hoverColor: (onPhoto ? _GreenSide.lime : context.brand.highlight).withValues(alpha: 0.12),
            fixedSize: Size.square(size),
            minimumSize: Size.square(size),
            padding: EdgeInsets.zero,
          ),
        ),
      ],
    );
    return _Glass(
      radius: size / 2,
      onPhoto: onPhoto,
      gleam: show.index,
      gleamDelay: const Duration(milliseconds: 260),
      child: face,
    );
  }
}

/// The track's and the ring's orange: full where it leads, fading to peach
/// behind.
const _peach = Color(0xFFFFC29B);

/// Polished glass: what's behind it blurred under a soft, see-through wash
/// (deep navy in the dark; clear over a photo), light pooled on its upper
/// half, a rim catching the light along its top, and a soft, wide shadow.
/// When [gleam] changes a streak of light crosses it.
class _Glass extends StatelessWidget {
  final double radius;
  final Widget child;

  /// Over a photo: clearer, with a brighter rim.
  final bool onPhoto;

  /// What sends a gleam across it when it changes; none when null.
  final Object? gleam;
  final Duration gleamDelay;

  const _Glass({
    required this.radius,
    required this.child,
    this.onPhoto = false,
    this.gleam,
    this.gleamDelay = Duration.zero,
  });

  @override
  Widget build(BuildContext context) {
    final ink = _Ink.of(context);
    final corners = BorderRadius.circular(radius);
    // An amount for light or dark, mixed while the theme switches.
    double mix(double light, double dark) => light + (dark - light) * ink.t;
    // Over a photo, smoky navy: white words read on it whatever the photo.
    final (List<Color> wash, double sheen, Color rimTop, Color rimFoot, double shine) = onPhoto
        ? (
            const [Color(0x59081428), Color(0x85081428)],
            0.1,
            Colors.white.withValues(alpha: 0.4),
            Colors.white.withValues(alpha: 0.06),
            0.28,
          )
        : (
            [
              ink.pick(Colors.white.withValues(alpha: 0.72), const Color(0xB31E2D4F)),
              ink.pick(Colors.white.withValues(alpha: 0.48), const Color(0x990B1630)),
            ],
            mix(0.8, 0.12),
            Colors.white.withValues(alpha: mix(1, 0.4)),
            Colors.white.withValues(alpha: mix(0.3, 0.05)),
            mix(0.7, 0.18),
          );
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: corners,
        boxShadow: [
          BoxShadow(
            color: onPhoto
                ? Colors.black.withValues(alpha: 0.18)
                : ink.pick(LightColors.navy.withValues(alpha: 0.13), Colors.black.withValues(alpha: 0.42)),
            blurRadius: onPhoto ? 18 : 44,
            spreadRadius: -8,
            offset: Offset(0, onPhoto ? 8 : 18),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: corners,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
          child: CustomPaint(
            foregroundPainter: _RimPainter(radius: radius, top: rimTop, foot: rimFoot),
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: wash),
              ),
              child: Stack(
                children: [
                  // Light pooled on the upper half, as on polished glass.
                  Positioned.fill(
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Colors.white.withValues(alpha: sheen), Colors.white.withValues(alpha: 0)],
                            stops: const [0, 0.55],
                          ),
                        ),
                      ),
                    ),
                  ),
                  child,
                  if (gleam != null)
                    Positioned.fill(
                      child: _Gleam(trigger: gleam!, delay: gleamDelay, color: Colors.white.withValues(alpha: shine)),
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

/// The glass's rim: bright along the top where it catches the light,
/// fading away toward the foot.
class _RimPainter extends CustomPainter {
  final double radius;
  final Color top;
  final Color foot;

  const _RimPainter({required this.radius, required this.top, required this.foot});

  @override
  void paint(Canvas canvas, Size size) {
    const width = 1.2;
    final rim = RRect.fromRectAndRadius((Offset.zero & size).deflate(width / 2), Radius.circular(radius - width / 2));
    canvas.drawRRect(
      rim,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [top, foot],
        ).createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(_RimPainter oldDelegate) =>
      oldDelegate.radius != radius || oldDelegate.top != top || oldDelegate.foot != foot;
}

/// A streak of light that crosses once, leaning like the stripes: when it
/// first shows (a moment after the glass arrives) and each time [trigger]
/// changes. Nothing when motion is reduced.
class _Gleam extends StatefulWidget {
  final Object trigger;
  final Duration delay;
  final Color color;

  const _Gleam({required this.trigger, required this.color, this.delay = Duration.zero});

  @override
  State<_Gleam> createState() => _GleamState();
}

class _GleamState extends State<_Gleam> with SingleTickerProviderStateMixin {
  static const _cross = Duration(milliseconds: 1100);

  late final AnimationController _c = AnimationController(vsync: this, duration: widget.delay + _cross);
  late final Animation<double> _t = CurvedAnimation(
    parent: _c,
    curve: Interval(widget.delay.inMilliseconds / (widget.delay + _cross).inMilliseconds, 1, curve: Motion.easeInOut),
  );
  Timer? _first;

  @override
  void initState() {
    super.initState();
    // After the glass has risen into place.
    _first = Timer(const Duration(milliseconds: 1400), _shine);
  }

  @override
  void didUpdateWidget(_Gleam old) {
    super.didUpdateWidget(old);
    if (old.trigger != widget.trigger) _shine();
  }

  void _shine() {
    if (!mounted || reduceMotion(context)) return;
    _c.forward(from: 0);
  }

  @override
  void dispose() {
    _first?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (reduceMotion(context)) return const SizedBox.shrink();
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _t,
        builder: (context, _) => CustomPaint(painter: _GleamPainter(t: _t.value, color: widget.color)),
      ),
    );
  }
}

class _GleamPainter extends CustomPainter {
  final double t;
  final Color color;

  const _GleamPainter({required this.t, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    if (t <= 0 || t >= 1) return;
    final h = size.height;
    final band = math.max(44.0, size.width * 0.14);
    final lean = h * 0.7;
    // From wholly off the left to wholly off the right.
    final left = -band - lean + (size.width + band + lean) * t;
    final streak = Path()
      ..moveTo(left + lean, 0)
      ..lineTo(left + lean + band, 0)
      ..lineTo(left + band, h)
      ..lineTo(left, h)
      ..close();
    canvas.drawPath(
      streak,
      Paint()
        ..shader = LinearGradient(colors: [color.withValues(alpha: 0), color, color.withValues(alpha: 0)])
            .createShader(Rect.fromLTWH(left, 0, band + lean, h)),
    );
  }

  @override
  bool shouldRepaint(_GleamPainter oldDelegate) => oldDelegate.t != t || oldDelegate.color != color;
}

/// A thin upright rule that fades away at both ends.
class _FadedRule extends StatelessWidget {
  final double height;
  final double gap;

  /// White over a photo, rather than on the glass.
  final bool onPhoto;

  const _FadedRule({required this.height, this.gap = 16, this.onPhoto = false});

  @override
  Widget build(BuildContext context) {
    final ink = _Ink.of(context);
    final line = onPhoto
        ? Colors.white.withValues(alpha: 0.55)
        : ink.pick(LightColors.navy.withValues(alpha: 0.2), Colors.white.withValues(alpha: 0.24));
    return Container(
      width: 1,
      height: height,
      margin: EdgeInsets.symmetric(horizontal: gap),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [line.withValues(alpha: 0), line, line.withValues(alpha: 0)],
        ),
      ),
    );
  }
}

/// A thin ring, filled clockwise from the top by [value]: orange at its
/// head, fading to peach behind.
class _RingPainter extends CustomPainter {
  static const stroke = 2.0;

  final double value;
  final Color track;

  /// The brand's orange or the colour they picked, from [soft] round to [color].
  final Color color;
  final Color soft;

  const _RingPainter({required this.value, required this.track, required this.color, required this.soft});

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(stroke / 2);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    canvas.drawOval(rect, line..color = track);
    if (value <= 0) return;
    canvas.drawArc(
      rect,
      -math.pi / 2,
      2 * math.pi * value,
      false,
      // Its own paint: the track's faint colour would dim the gradient.
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..shader = SweepGradient(
          colors: [soft, color],
          stops: [0, value.clamp(0.01, 1.0)],
          transform: const GradientRotation(-math.pi / 2),
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_RingPainter oldDelegate) =>
      oldDelegate.value != value || oldDelegate.track != track || oldDelegate.color != color || oldDelegate.soft != soft;
}

/// The showing slide's number, large and slanted like the headline and
/// fading downward, out of how many, small: "02 /06". The number rolls over
/// as the slide changes.
class _SlideNumber extends StatelessWidget {
  final int index;

  /// White over a photo, rather than on the glass.
  final bool onPhoto;

  const _SlideNumber({required this.index, this.onPhoto = false});

  @override
  Widget build(BuildContext context) {
    final ink = _Ink.of(context);
    String two(int n) => n.toString().padLeft(2, '0');
    final ink0 = onPhoto ? Colors.white : ink.heading;
    final fade = [ink0, ink0.withValues(alpha: onPhoto ? 0.6 : 0.38)];
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        _Roll(
          index: index,
          child: ShaderMask(
            key: ValueKey(index),
            blendMode: BlendMode.srcIn,
            shaderCallback: (bounds) => LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: fade,
            ).createShader(bounds),
            // Room for the slant: an italic figure leans past its own box
            // at the top right, where the roll's clip and the fade would
            // cut it off.
            child: Padding(
              padding: EdgeInsets.only(right: onPhoto ? 5 : 7),
              child: Text(
                two(index + 1),
                style: TextStyle(
                  fontSize: onPhoto ? 20 : 28,
                  fontWeight: FontWeight.w800,
                  fontStyle: FontStyle.italic,
                  letterSpacing: -0.6,
                  height: 1.1,
                  color: Colors.white,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
        ),
        Text(
          '/${two(_slides.length)}',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.4,
            color: onPhoto ? Colors.white.withValues(alpha: 0.7) : context.brand.muted.withValues(alpha: 0.8),
            fontFeatures: const [FontFeature.tabularFigures()],
            shadows: onPhoto ? const [Shadow(color: Color(0x80000000), blurRadius: 10)] : null,
          ),
        ),
      ],
    );
  }
}

/// The showing slide's name in spaced capitals, rolling over as it changes.
class _SlideName extends StatelessWidget {
  final int index;

  /// White over a photo, rather than on the glass.
  final bool onPhoto;

  const _SlideName({required this.index, this.onPhoto = false});

  @override
  Widget build(BuildContext context) {
    final ink = _Ink.of(context);
    return _Roll(
      index: index,
      duration: const Duration(milliseconds: 720),
      child: Text(
        _slides[index].name.toUpperCase(),
        key: ValueKey(index),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: onPhoto ? 11 : 12.5,
          fontWeight: FontWeight.w800,
          letterSpacing: onPhoto ? 1.4 : 1.8,
          height: 1.2,
          color: onPhoto ? Colors.white : ink.heading.withValues(alpha: 0.82),
          shadows: onPhoto ? const [Shadow(color: Color(0x80000000), blurRadius: 10)] : null,
        ),
      ),
    );
  }
}

/// [child] (keyed by [index]) rolls up into place as the one before slips
/// away upward, gone by halfway so the two never show at once; at once when
/// motion is reduced.
class _Roll extends StatelessWidget {
  final int index;
  final Duration duration;
  final Widget child;

  const _Roll({required this.index, required this.child, this.duration = const Duration(milliseconds: 640)});

  @override
  Widget build(BuildContext context) {
    if (reduceMotion(context)) return child;
    return AnimatedSwitcher(
      duration: duration,
      // A new builder each time, so the one leaving goes up, not back down.
      transitionBuilder: (child, animation) {
        final entering = child.key == ValueKey(index);
        final rise = Tween(begin: Offset(0, entering ? 0.9 : -0.9), end: Offset.zero)
            .chain(CurveTween(curve: Motion.ease));
        return ClipRect(
          child: SlideTransition(
            position: animation.drive(rise),
            child: FadeTransition(opacity: animation.drive(CurveTween(curve: const Interval(0.5, 1))), child: child),
          ),
        );
      },
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.centerLeft,
        children: [...previous, if (current != null) current],
      ),
      child: child,
    );
  }
}

/// A slim track, a segment for each slide: the one showing stretches out,
/// glowing orange fading to peach, as the others draw in; tap a segment to
/// see that slide.
class _SlideTrack extends StatelessWidget {
  final _SlideShow show;

  /// Over a photo, rather than on the glass.
  final bool onPhoto;

  const _SlideTrack({required this.show, this.onPhoto = false});

  @override
  Widget build(BuildContext context) {
    final ink = _Ink.of(context);
    final rest = onPhoto
        ? Colors.white.withValues(alpha: 0.38)
        : ink.pick(LightColors.navy.withValues(alpha: 0.12), Colors.white.withValues(alpha: 0.16));
    final duration = Motion.of(context, const Duration(milliseconds: 520));
    // Over a photo, the headline's lime.
    final (lead, soft) = onPhoto
        ? (_GreenSide.lime, _GreenSide.lime.withValues(alpha: 0.35))
        : (context.brand.highlight, context.brand.themedShade(_peach));
    const gap = 4.0;
    return LayoutBuilder(
      builder: (context, box) {
        // Too little room for a line each (large text): none.
        if (box.maxWidth < 48) return const SizedBox.shrink();
        // The one showing is three shares wide, the rest one each.
        final share =((box.maxWidth - gap * (_slides.length - 1)) / (_slides.length + 2)).clamp(0.0, 400.0);
        return Row(
          children: [
            for (var i = 0; i < _slides.length; i++) ...[
              if (i > 0) const SizedBox(width: gap),
              Semantics(
                button: true,
                selected: i == show.index,
                label: 'Show ${_slides[i].name}, ${i + 1} of ${_slides.length}',
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => show.go(i),
                    child: AnimatedContainer(
                      duration: duration,
                      curve: Motion.ease,
                      width: share * (i == show.index ? 3 : 1),
                      height: 28,
                      alignment: Alignment.center,
                      child: AnimatedContainer(
                        duration: duration,
                        curve: Motion.ease,
                        height: i == show.index ? 3 : 2,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: i == show.index ? [soft, lead] : [rest, rest],
                          ),
                          borderRadius: BorderRadius.circular(2),
                          boxShadow: [
                            BoxShadow(
                              color: lead.withValues(alpha: i == show.index ? 0.35 : 0),
                              blurRadius: 10,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

/// The top's foot: low on the left, rising to the right.
class _WaveClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) {
    final w = size.width;
    final h = size.height;
    return Path()
      ..lineTo(0, h - 36)
      ..cubicTo(w * 0.28, h + 8, w * 0.58, h - 96, w, h - 70)
      ..lineTo(w, 0)
      ..close();
  }

  @override
  bool shouldReclip(_WaveClipper oldClipper) => false;
}

/// Fades [child] up into place the first time it scrolls into view (at
/// once with Reduce motion on).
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
    if (box.localToGlobal(Offset.zero).dy < MediaQuery.sizeOf(context).height * 0.92) {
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

/// The page's beat. On every one the lights on the page (what it does, how
/// it works) move on together, and what they set moving is still again
/// within [settle], so the page rests a moment before the next. It counts
/// nothing with Reduce motion on.
class _Beat extends InheritedNotifier<ValueNotifier<int>> {
  /// Starts the beat again from now.
  final VoidCallback restart;

  const _Beat({required ValueNotifier<int> beats, required this.restart, required super.child}) : super(notifier: beats);

  static const interval = Duration(seconds: 2);

  /// How long what moves on a beat may take.
  static const settle = Duration(milliseconds: 1600);

  /// The beats so far, from 0.
  static int of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<_Beat>()?.notifier?.value ?? 0;

  /// The beats so far, without listening for more (in a tap, say).
  static int peek(BuildContext context) => context.getInheritedWidgetOfExactType<_Beat>()?.notifier?.value ?? 0;

  /// Starts the page's beat again from now, as when someone picks a step.
  static void restartOf(BuildContext context) => context.getInheritedWidgetOfExactType<_Beat>()?.restart();
}

/// One of a section's cards: it rises into place [order] beats after the
/// section comes into view, so a row of cards arrives one after another
/// (bhutanesports.org's fade-in-up, a fifth of a second apart).
class _RevealItem extends StatefulWidget {
  final int order;
  final Widget child;

  const _RevealItem({required this.order, required this.child});

  @override
  State<_RevealItem> createState() => _RevealItemState();
}

class _RevealItemState extends State<_RevealItem> with SingleTickerProviderStateMixin {
  static const _beat = Duration(milliseconds: 200);
  late final Duration _delay = _beat * widget.order.clamp(0, 8) + const Duration(milliseconds: 150);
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
        child: Transform.translate(offset: Offset(0, 40 * (1 - _t.value)), child: child),
      ),
    );
  }
}

// ─── Your town ─────────────────────────────────────────────────────────────

/// Under the words on the map: a lime light, how many places are on Health
/// Pro there, and Explore (Find services), on frosted glass that brightens
/// under the mouse.
class _PlacesPill extends StatefulWidget {
  final int count;
  final String where;
  final VoidCallback onTap;

  const _PlacesPill({required this.count, required this.where, required this.onTap});

  @override
  State<_PlacesPill> createState() => _PlacesPillState();
}

class _PlacesPillState extends State<_PlacesPill> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    const lime = _GreenSide.lime;
    final places = widget.count == 1 ? '1 place' : '${widget.count} places';
    return Semantics(
      button: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: Pressable(
            child: AnimatedContainer(
              duration: Motion.of(context, Motion.hover),
              curve: Motion.ease,
              padding: const EdgeInsets.fromLTRB(14, 9, 16, 9),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: _hover ? 0.14 : 0.08),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: lime.withValues(alpha: _hover ? 0.6 : 0.3)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      color: lime,
                      shape: BoxShape.circle,
                      boxShadow: [BoxShadow(color: lime, blurRadius: 8)],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text.rich(
                      TextSpan(children: [
                        TextSpan(text: '$places on Health Pro ${widget.where}'),
                        TextSpan(text: '  ·  ', style: TextStyle(color: Colors.white.withValues(alpha: 0.4))),
                        const TextSpan(text: 'Explore', style: TextStyle(color: lime, fontWeight: FontWeight.w700)),
                      ]),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: Colors.white),
                    ),
                  ),
                  const SizedBox(width: 4),
                  AnimatedSlide(
                    offset: Offset(_hover ? 0.25 : 0, 0),
                    duration: Motion.of(context, Motion.hover),
                    child: const Icon(Icons.arrow_forward_rounded, size: 16, color: lime),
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

/// Under the top (the user's call, after cult.fit's map): the visitor's town
/// at night (the user's call: the town of the area the page shows, chosen or
/// where they are; Thimphu's streets under "Bhutan's" until that's known), its real streets tipped back
/// into the distance in the top's greens, a pin on every place on Health Pro
/// there (each opens its page) and Health Pro's own over the town's centre
/// (it opens Find services), with "Paro's most flexible fitness membership"
/// (the town's name in the top's lime) over the near end. Smaller than the
/// top (the user's call).
class _TownBand extends ConsumerWidget {
  final _Layout layout;
  final VoidCallback onFindGym;

  const _TownBand({required this.layout, required this.onFindGym});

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
    final size = layout.wide ? 40.0 : (layout.medium ? 34.0 : 26.0);
    final corners = BorderRadius.circular(layout.wide ? 28 : 22);
    final caption = Padding(
      padding: EdgeInsets.fromLTRB(24, 0, 24, layout.wide ? 40 : 30),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'HEALTH PRO',
            style: TextStyle(
              fontSize: layout.medium ? 12.5 : 11.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 3,
              color: Colors.white.withValues(alpha: 0.8),
            ),
          ),
          const SizedBox(height: 10),
          // Fading over to their town once it's known.
          AnimatedSwitcher(
            duration: Motion.of(context, Motion.card),
            child: Text.rich(
              key: ValueKey(place),
              TextSpan(children: [
                TextSpan(text: '$place’s', style: const TextStyle(color: _GreenSide.lime)),
                // One line on a computer; two on a tablet, the break before fitness.
                TextSpan(text: layout.medium && !layout.wide ? ' most flexible\nfitness membership' : ' most flexible fitness membership'),
              ]),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: size,
                fontWeight: FontWeight.w800,
                height: 1.08,
                letterSpacing: -size * 0.03,
                color: Colors.white,
                shadows: const [Shadow(color: Color(0x99000000), blurRadius: 24)],
              ),
            ),
          ),
          // How many places are on the map: every one registered there
          // (across Bhutan until the area is known).
          if (counted.isNotEmpty) ...[
            SizedBox(height: layout.medium ? 16 : 12),
            _PlacesPill(
              count: counted.length,
              where: area == null ? 'across Bhutan' : 'in ${area.town ?? area.dzongkhag}',
              onTap: onFindGym,
            ),
          ],
        ],
      ),
    );
    return Padding(
      padding: EdgeInsets.only(top: layout.section * 0.5),
      child: _Frame(
        layout: layout,
        child: DecoratedBox(
          decoration: BoxDecoration(borderRadius: corners, boxShadow: _Ink.of(context).shadow(light: 0.1, blur: 32, dy: 12)),
          child: ClipRRect(
            borderRadius: corners,
            child: SizedBox(
              // Room under the pins for the words and the count.
              height: layout.wide ? 470 : (layout.medium ? 450 : 420),
              child: TownMap(
                town: town,
                places: venues,
                focus: focus,
                shown: _Revealed.of(context),
                beat: _Beat.of(context),
                // Big enough to read each place's icon in its pin.
                pinSize: layout.wide ? 28 : 24,
                onPlace: (place) => context.push(GymRoutes.gymFor(place.id)),
                onCentre: onFindGym,
                caption: caption,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Services ──────────────────────────────────────────────────────────────

/// What are you looking for (the user's layout, under the top): every kind
/// of service the team has set up in Service types (Gym, Swimming,
/// Massage...), each with how many places there are in the area the top
/// shows (all told when none). Each opens its places in Find services, in
/// that area.
class _ServiceTypes extends ConsumerWidget {
  final _Layout layout;
  final List<ModuleMenuItem> serviceLinks;
  final VoidCallback onFindGym;

  const _ServiceTypes({super.key, required this.layout, required this.serviceLinks, required this.onFindGym});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ink = _Ink.of(context);
    final venues = ref.watch(moduleVenuesProvider(gymModuleKey)).valueOrNull ?? const <Venue>[];
    final master = ref.watch(venueTypesProvider).valueOrNull ?? const <VenueType>[];
    final area = ref.watch(_shownAreaProvider);
    final count = <String, int>{};
    final total = <String, int>{};
    for (final v in venues) {
      total[v.type] = (total[v.type] ?? 0) + 1;
      if (area == null || _inArea(area, v)) count[v.type] = (count[v.type] ?? 0) + 1;
    }
    // In the team's order; one with none yet only when they show it (Coming soon).
    final types = [
      for (final t in findableTypes(master, venues))
        if (t.showWhenEmpty || (total[t.key] ?? 0) > 0) t,
    ];
    final title = TextStyle(
      fontSize: layout.titleSize,
      fontWeight: FontWeight.w800,
      height: 1.08,
      letterSpacing: -layout.titleSize * 0.03,
      color: ink.heading,
    );
    final buttons = Wrap(
      alignment: WrapAlignment.center,
      spacing: 12,
      runSpacing: 12,
      children: [
        _PillButton(label: 'All services', icon: Icons.arrow_forward_rounded, onPressed: onFindGym),
        for (final link in serviceLinks)
          _PillButton(label: link.title, icon: link.icon, outlined: true, onPressed: () => link.open(context)),
      ],
    );
    // What Health Pro has, counted up as it comes into view: real numbers only.
    String counted(int n, String one, String many) => n == 1 ? one : many;
    final dzongkhagCount = {for (final v in venues) v.dzongkhag}.length;
    final counters = [
      _CountUp(value: venues.length, label: counted(venues.length, 'Place', 'Places'), layout: layout),
      _CountUp(value: total.length, label: counted(total.length, 'Kind of service', 'Kinds of service'), layout: layout),
      _CountUp(value: dzongkhagCount, label: counted(dzongkhagCount, 'Dzongkhag', 'Dzongkhags'), layout: layout),
    ];
    // Side by side with a fine rule between them; wrapping on a phone.
    final stats = venues.isEmpty
        ? null
        : layout.medium
            ? IntrinsicHeight(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final (i, counter) in counters.indexed) ...[
                      if (i > 0)
                        Padding(
                          padding: EdgeInsets.symmetric(horizontal: layout.wide ? 30 : 22),
                          child: VerticalDivider(width: 1, thickness: 1, color: context.brand.glassBorder),
                        ),
                      counter,
                    ],
                  ],
                ),
              )
            : Wrap(spacing: 30, runSpacing: 16, children: counters);
    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _Eyebrow('OUR SERVICES', lineBefore: true),
        const SizedBox(height: 16),
        Text('What are you', style: title),
        _AccentText('looking for?', style: title),
      ],
    );
    void open(VenueType type) {
      // The area they were shown, kept for the list.
      if (area != null) ref.read(servicesAreaProvider.notifier).state = area;
      context.push('${GymRoutes.gyms}?type=${Uri.encodeQueryComponent(type.key)}');
    }

    return Padding(
      padding: EdgeInsets.only(top: layout.section * 0.5, bottom: layout.section),
      child: _Frame(
        layout: layout,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (layout.medium)
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [Expanded(child: heading), if (stats != null) ...[const SizedBox(width: 24), stats]],
              )
            else ...[
              heading,
              if (stats != null) ...[const SizedBox(height: 24), stats],
            ],
            const SizedBox(height: 32),
            if (types.isEmpty)
              Text('Services open soon.', style: TextStyle(fontSize: 16, color: ink.body))
            else
              ResponsiveGrid(
                minItemWidth: 230,
                // Five across on a big screen, each card the size it was.
                maxColumns: 5,
                spacing: 18,
                runSpacing: 18,
                children: [
                  for (final (i, t) in types.indexed)
                    _RevealItem(
                      order: i,
                      child: _ServiceCard(
                        number: i + 1,
                        type: t,
                        none: (count[t.key] ?? 0) == 0,
                        countText: serviceCountText(
                          count: count[t.key] ?? 0,
                          total: total[t.key] ?? 0,
                          inArea: area == null ? null : (area.town ?? area.dzongkhag),
                        ),
                        onTap: () => open(t),
                      ),
                    ),
                ],
              ),
            const SizedBox(height: 36),
            Center(child: buttons),
          ],
        ),
      ),
    );
  }
}

/// One kind of service under What are you looking for, numbered in the
/// team's order (01, 02...): a panel tinted its colour with its number drawn
/// as a fine outline and its icon's 3D picture (or the photo the team set),
/// floating up and back on the page's beat in a wave along each row; then
/// its name, what it is, and how many places there are. Under the pointer the
/// card lifts, its number fills in, the picture rises and the arrow fills.
/// Still with Reduce motion.
class _ServiceCard extends StatefulWidget {
  final int number;
  final VenueType type;
  final String countText;

  /// None in the area shown (the count is greyed).
  final bool none;
  final VoidCallback onTap;

  const _ServiceCard({required this.number, required this.type, required this.countText, required this.none, required this.onTap});

  @override
  State<_ServiceCard> createState() => _ServiceCardState();
}

class _ServiceCardState extends State<_ServiceCard> with SingleTickerProviderStateMixin {
  late final AnimationController _float = AnimationController(vsync: this, duration: _Beat.settle);

  /// Up and back once, a little later for each card along a row of four.
  late final Animation<double> _lift = CurvedAnimation(
    parent: _float,
    curve: Interval((widget.number - 1) % 4 * 0.08, (widget.number - 1) % 4 * 0.08 + 0.75, curve: Curves.easeInOut),
  );
  int? _beat;
  bool _hover = false;

  /// Where the mouse is over the card, for the light that follows it.
  final _pointer = ValueNotifier<Offset?>(null);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final beat = _Beat.of(context);
    if (reduceMotion(context)) {
      _float.value = 0;
    } else if (beat != _beat) {
      _beat = beat;
      _float.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _float.dispose();
    _pointer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ink = _Ink.of(context);
    final brand = context.brand;
    final accent = widget.type.colorOr(context.colors.primary);
    final photo = widget.type.photo;
    final hover = _hover && !reduceMotion(context);
    final duration = Motion.of(context, Motion.card);
    final line = brand.glassBorder;
    return AnimatedContainer(
      duration: duration,
      curve: Motion.ease,
      transform: Matrix4.translationValues(0, hover ? -6 : 0, 0),
      decoration: BoxDecoration(
        color: ink.card,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: hover ? accent.withValues(alpha: 0.45) : line),
        boxShadow: hover ? ink.shadow(light: 0.14, blur: 36, dy: 18) : ink.shadow(light: 0.06, blur: 20, dy: 8),
      ),
      child: _lit(accent, Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: widget.onTap,
          onHover: (h) => setState(() => _hover = h),
          // Its own lift shows the pointer; no grey wash over it.
          hoverColor: Colors.transparent,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _panel(ink, accent, photo, hover, duration),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.type.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: -0.3, color: ink.heading),
                    ),
                    const SizedBox(height: 6),
                    // Always two lines' room, so the cards in a row line up.
                    ConstrainedBox(
                      constraints: BoxConstraints(minHeight: MediaQuery.textScalerOf(context).scale(13.5) * 1.45 * 2),
                      child: Text(
                        widget.type.description ?? '',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13.5, height: 1.45, color: ink.body),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Container(height: 1, color: line),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: widget.none ? ink.body.withValues(alpha: 0.4) : accent,
                            boxShadow: [
                              if (!widget.none) BoxShadow(color: accent.withValues(alpha: 0.35), blurRadius: 0, spreadRadius: 3),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            widget.countText,
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: widget.none ? ink.body : accent),
                          ),
                        ),
                        const SizedBox(width: 8),
                        AnimatedContainer(
                          duration: duration,
                          curve: Motion.ease,
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: hover ? accent : Colors.transparent,
                            border: Border.all(color: hover ? accent : accent.withValues(alpha: 0.3)),
                          ),
                          child: AnimatedRotation(
                            turns: hover ? 0 : -0.125,
                            duration: duration,
                            curve: Motion.ease,
                            child: Icon(Icons.arrow_forward_rounded, size: 18, color: hover ? Colors.white : accent),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      )),
    );
  }

  /// [child] with a soft light of [accent] following the mouse over it, and
  /// the card's edge lit up nearest the mouse.
  Widget _lit(Color accent, Widget child) => MouseRegion(
        onHover: (event) => _pointer.value = event.localPosition,
        onExit: (_) => _pointer.value = null,
        child: CustomPaint(
          painter: PointerGlowPainter(pointer: _pointer, color: accent, radius: 24),
          foregroundPainter: PointerGlowPainter(pointer: _pointer, color: accent, radius: 24, edge: true),
          child: child,
        ),
      );

  /// The tinted panel at the top: the number, and the floating picture (or the photo).
  Widget _panel(_Ink ink, Color accent, String? photo, bool hover, Duration duration) {
    final onPhoto = photo != null;
    final digits = widget.number.toString().padLeft(2, '0');
    final numberStyle = TextStyle(fontSize: 58, fontWeight: FontWeight.w800, height: 1, letterSpacing: -2);
    final numberInk = onPhoto ? Colors.white : accent;
    return Container(
      height: 138,
      margin: const EdgeInsets.fromLTRB(8, 8, 8, 0),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            accent.withValues(alpha: ink.dark ? 0.26 : 0.16),
            accent.withValues(alpha: ink.dark ? 0.08 : 0.04),
          ],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (onPhoto) ...[
            AnimatedScale(
              scale: hover ? 1.06 : 1,
              duration: duration,
              curve: Motion.ease,
              child: Image.network(photo, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox.shrink()),
            ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomLeft,
                  end: Alignment.topRight,
                  colors: [Color(0x99000000), Color(0x00000000)],
                ),
              ),
            ),
          ] else ...[
            // Two fine rings around where the picture floats.
            for (final (size, alpha) in [(180.0, 0.14), (118.0, 0.2)])
              Positioned(
                right: 58 - size / 2,
                top: 69 - size / 2,
                width: size,
                height: size,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: accent.withValues(alpha: alpha)),
                  ),
                ),
              ),
          ],
          // Its number: a fine outline that fills in under the pointer.
          Positioned(
            left: 16,
            bottom: 14,
            child: ExcludeSemantics(
              child: Stack(
                children: [
                  Text(
                    digits,
                    style: numberStyle.copyWith(
                      foreground: Paint()
                        ..style = PaintingStyle.stroke
                        ..strokeWidth = 1.3
                        ..color = numberInk.withValues(alpha: onPhoto ? 0.9 : 0.55),
                    ),
                  ),
                  AnimatedOpacity(
                    opacity: hover ? 1 : 0,
                    duration: duration,
                    child: Text(digits, style: numberStyle.copyWith(color: numberInk.withValues(alpha: onPhoto ? 1 : 0.85))),
                  ),
                ],
              ),
            ),
          ),
          if (!onPhoto)
            Positioned(
              right: 14,
              top: 14,
              bottom: 8,
              width: 88,
              child: _art(accent, hover, duration),
            ),
        ],
      ),
    );
  }

  /// The 3D picture over its shadow, rising and turning a little on each
  /// beat (its shadow shrinking), and further under the pointer.
  Widget _art(Color accent, bool hover, Duration duration) {
    final picture = AnimatedSlide(
      offset: Offset(0, hover ? -0.08 : 0),
      duration: duration,
      curve: Motion.ease,
      child: AnimatedScale(
        scale: hover ? 1.1 : 1,
        duration: duration,
        curve: Motion.pop,
        child: Image.asset(
          widget.type.artAsset,
          package: 'health_pro_core',
          width: 84,
          height: 84,
          filterQuality: FilterQuality.medium,
          excludeFromSemantics: true,
          errorBuilder: (_, __, ___) =>
              SizedBox.square(dimension: 84, child: Icon(widget.type.iconData, size: 52, color: accent)),
        ),
      ),
    );
    return AnimatedBuilder(
      animation: _lift,
      child: picture,
      builder: (context, child) {
        final up = math.sin(math.pi * _lift.value);
        return Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Transform.translate(
              offset: Offset(0, -7 * up),
              child: Transform.rotate(angle: -0.05 * up, child: child),
            ),
            const SizedBox(height: 4),
            Transform.scale(
              scaleX: 1 - 0.3 * up,
              child: Container(
                width: 54,
                height: 8,
                decoration: BoxDecoration(
                  borderRadius: const BorderRadius.all(Radius.elliptical(27, 4)),
                  boxShadow: [
                    BoxShadow(color: Colors.black.withValues(alpha: 0.16 - 0.07 * up), blurRadius: 8, spreadRadius: -1),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// [value] counting up from nought the first time its section comes into
/// view, over its [label] in small capitals (bhutanesports.org's counters).
/// At once with Reduce motion.
class _CountUp extends StatefulWidget {
  final int value;
  final String label;
  final _Layout layout;

  const _CountUp({required this.value, required this.label, required this.layout});

  @override
  State<_CountUp> createState() => _CountUpState();
}

class _CountUpState extends State<_CountUp> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));
  late final Animation<double> _t = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);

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
    final ink = _Ink.of(context);
    final size = widget.layout.wide ? 46.0 : 38.0;
    final number = TextStyle(fontSize: size, fontWeight: FontWeight.w800, height: 1, letterSpacing: -size * 0.03);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedBuilder(
          animation: _t,
          builder: (context, _) => _AccentText('${(widget.value * _t.value).round()}', style: number),
        ),
        const SizedBox(height: 8),
        Text(
          widget.label.toUpperCase(),
          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: 1.4, color: ink.body),
        ),
      ],
    );
  }
}

// ─── About ─────────────────────────────────────────────────────────────────

/// What Health Pro is, beside a gym's floor: what members get, three facts
/// about it on a card, and the way to more, on a tinted band.
class _About extends StatelessWidget {
  final _Layout layout;
  final VoidCallback onKnowMore;

  const _About({super.key, required this.layout, required this.onKnowMore});

  static const points = ['Easy membership management', 'Real-time attendance', 'Secure, reliable platform'];

  static const facts = [
    (Icons.event_available_rounded, '6 plan lengths', 'Day pass to a year'),
    (Icons.payments_outlined, '3 ways to pay', 'Cash, mBoB or bank'),
    (Icons.location_on_outlined, 'Made for Bhutan', 'Prices in Ngultrum'),
  ];

  @override
  Widget build(BuildContext context) {
    final ink = _Ink.of(context);
    final brand = context.brand;
    final title = TextStyle(
      fontSize: layout.titleSize,
      fontWeight: FontWeight.w800,
      height: 1.08,
      letterSpacing: -layout.titleSize * 0.03,
      color: ink.heading,
    );
    final cells = [
      for (final (i, (icon, value, label)) in facts.indexed)
        _RevealItem(order: i + 2, child: _AboutFact(icon: icon, value: value, label: label, inRow: !layout.medium)),
    ];
    // The facts on one card: side by side, or a list on a phone.
    final factCard = Container(
      decoration: BoxDecoration(
        color: ink.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: brand.glassBorder),
        boxShadow: ink.shadow(light: 0.07, dark: 0.3, blur: 32, dy: 14),
      ),
      child: layout.medium
          ? IntrinsicHeight(
              child: Row(
                children: [
                  for (var i = 0; i < cells.length; i++) ...[
                    if (i > 0) VerticalDivider(width: 1, color: brand.glassBorder, indent: 16, endIndent: 16),
                    Expanded(child: cells[i]),
                  ],
                ],
              ),
            )
          : Column(
              children: [
                for (var i = 0; i < cells.length; i++) ...[
                  if (i > 0) Divider(height: 1, color: brand.glassBorder, indent: 16, endIndent: 16),
                  cells[i],
                ],
              ],
            ),
    );
    // Navy in the light, blue in the dark; white words on either (they
    // were navy on navy in the light, so the button read as empty).
    final knowMore = _PillButton(
      label: 'Know More',
      icon: Icons.arrow_forward_rounded,
      color: ink.dark ? BrandColors.blue : LightColors.navy,
      foreground: ink.dark ? BrandColors.navy : Colors.white,
      onPressed: onKnowMore,
    );
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _Eyebrow('ABOUT HEALTH PRO', lineBefore: true),
        const SizedBox(height: 16),
        Text('The Digital Home', style: title),
        _AccentText('for Services & Fitness', style: title),
        const SizedBox(height: 18),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Text(
            'Health Pro brings members, trainers and services together on one platform built for Bhutan. '
            'Memberships, check-ins and payments live in one place, so you can focus on training and staying healthy.',
            style: TextStyle(fontSize: layout.wide ? 16.5 : 16, height: 1.65, color: ink.body),
          ),
        ),
        const SizedBox(height: 22),
        Wrap(spacing: 10, runSpacing: 10, children: [for (final point in points) _AboutPoint(point)]),
        const SizedBox(height: 28),
        factCard,
        const SizedBox(height: 30),
        if (layout.medium) knowMore else SizedBox(width: double.infinity, child: knowMore),
      ],
    );
    return Container(
      margin: EdgeInsets.only(bottom: layout.section),
      padding: EdgeInsets.symmetric(vertical: layout.section * 0.9),
      color: ink.pick(LightColors.backgroundAlt, Colors.white.withValues(alpha: 0.03)),
      child: _Frame(
        layout: layout,
        child: layout.wide
            ? Row(
                children: [
                  const Expanded(flex: 10, child: _AboutArt(height: 540)),
                  const SizedBox(width: 72),
                  Expanded(flex: 11, child: words),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _AboutArt(height: layout.medium ? 360 : 250, compact: !layout.medium),
                  SizedBox(height: layout.medium ? 48 : 40),
                  words,
                ],
              ),
      ),
    );
  }
}

/// What members get, on a slim pill after a soft orange tick.
class _AboutPoint extends StatelessWidget {
  final String text;

  const _AboutPoint(this.text);

  @override
  Widget build(BuildContext context) {
    final ink = _Ink.of(context);
    final brand = context.brand;
    return Container(
      padding: const EdgeInsets.fromLTRB(7, 7, 14, 7),
      decoration: BoxDecoration(
        color: ink.card,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: brand.glassBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(color: brand.accent.withValues(alpha: 0.14), shape: BoxShape.circle),
            child: Icon(Icons.check_rounded, size: 14, color: brand.accentText),
          ),
          const SizedBox(width: 9),
          Flexible(
            child: Text(text, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: ink.heading)),
          ),
        ],
      ),
    );
  }
}

/// One fact about Health Pro: its icon on a softly lit tile, the fact, and
/// what it means. Beside the words on a phone ([inRow]).
class _AboutFact extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;
  final bool inRow;

  const _AboutFact({required this.icon, required this.value, required this.label, this.inRow = false});

  @override
  Widget build(BuildContext context) {
    final ink = _Ink.of(context);
    final brand = context.brand;
    final tile = Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [brand.accent.withValues(alpha: 0.18), brand.accent.withValues(alpha: 0.05)],
        ),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: brand.accent.withValues(alpha: 0.18)),
      ),
      child: Icon(icon, size: 21, color: brand.accentText),
    );
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(value,
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, height: 1.25, letterSpacing: -0.3, color: ink.heading)),
        const SizedBox(height: 2),
        Text(label, style: TextStyle(fontSize: 12.5, height: 1.4, color: brand.muted)),
      ],
    );
    if (inRow) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(children: [tile, const SizedBox(width: 14), Expanded(child: words)]),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [tile, const SizedBox(height: 14), words],
      ),
    );
  }
}

/// A gym's floor in a rounded frame, graded to navy at its foot with the
/// page's stripes over its corner; a slim orange outline set off behind it,
/// and Health Pro's promise floating over its edge. Smaller on a phone
/// ([compact]).
class _AboutArt extends StatelessWidget {
  final double height;
  final bool compact;

  const _AboutArt({required this.height, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final ink = _Ink.of(context);
    final brand = context.brand;
    const radius = 28.0;
    return ExcludeSemantics(
      child: SizedBox(
        height: height,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: compact ? -10 : -18,
              top: compact ? 14 : 22,
              right: compact ? 14 : 22,
              bottom: compact ? -10 : -18,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(radius + 4),
                  border: Border.all(color: brand.highlight.withValues(alpha: 0.85), width: 2),
                ),
              ),
            ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(radius),
                  boxShadow: [
                    BoxShadow(
                      color: ink.pick(LightColors.navy.withValues(alpha: 0.22), Colors.black.withValues(alpha: 0.4)),
                      blurRadius: 44,
                      spreadRadius: -6,
                      offset: const Offset(0, 22),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(radius),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      const GymPhoto('about'),
                      const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Color(0x00081428), Color(0x8C081428)],
                            stops: [0.4, 1],
                          ),
                        ),
                      ),
                      CustomPaint(painter: GymStripesPainter.of(context)),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(radius),
                          border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            // As wide as its words, and never past the picture's edge: the
            // tagline wraps first.
            Positioned(
              left: compact ? 14 : 28,
              right: compact ? 14 : 28,
              bottom: compact ? 16 : 30,
              child: Align(
                alignment: Alignment.bottomLeft,
                child: GentleFloat(
                  phase: 0.3,
                  distance: 5,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(10, 10, 18, 10),
                    decoration: BoxDecoration(
                      color: ink.dark ? const Color(0xF216213C) : const Color(0xF7FFFFFF),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: brand.glassBorder),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: ink.dark ? 0.4 : 0.18),
                          blurRadius: 28,
                          offset: const Offset(0, 12),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        HealthProLogo(markOnly: true, height: compact ? 30 : 36),
                        const SizedBox(width: 10),
                        Flexible(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text('Health Pro',
                                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: ink.heading)),
                              Text('All your well-being, all in one place.',
                                  style: TextStyle(fontSize: 12, color: brand.muted)),
                            ],
                          ),
                        ),
                      ],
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


// ─── How it works ──────────────────────────────────────────────────────────

class _Step {
  final IconData icon;
  final String title;
  final String text;

  const _Step(this.icon, this.title, this.text);
}

/// Five steps from signing up to training, on a line from the first to the
/// goal: side by side on a wide window, down the page on a narrow one.
///
/// Once the section is in view the light walks through them, one step on
/// every beat of the page (_Beat), then starts again: a spark runs along the
/// line to the next step, whose circle fills and breathes and whose card
/// lifts, its title in orange. The dots underneath show where it is; tapping
/// one goes there. With less motion it stands still on the goal.
class _Steps extends StatefulWidget {
  final _Layout layout;

  const _Steps({super.key, required this.layout});

  static const steps = [
    _Step(Icons.person_add_alt_1_rounded, 'Sign Up', 'Create your account in minutes'),
    _Step(Icons.event_note_rounded, 'Choose a Plan', 'Pick a service and a membership plan'),
    _Step(Icons.payments_outlined, 'Make Payment', 'Pay the service in cash or by mBoB'),
    _Step(Icons.qr_code_2_rounded, 'Check In', 'Show your QR code at the desk'),
    _Step(Icons.emoji_events_outlined, 'Achieve Goals', 'Train on, and renew before it ends'),
  ];

  @override
  State<_Steps> createState() => _StepsState();
}

class _StepsState extends State<_Steps> with SingleTickerProviderStateMixin {
  static final _last = _Steps.steps.length - 1;

  /// The lit step; those before it are passed.
  int _active = _last;

  /// The beat the walk was on the first step; none until the section is seen.
  int? _from;
  late final AnimationController _breath = AnimationController(vsync: this, duration: _Beat.settle);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final shown = _Revealed.of(context);
    final beat = _Beat.of(context);
    if (reduceMotion(context)) {
      _from = null;
      _breath.value = 0;
      _active = _last;
    } else if (shown) {
      if (_from == null) {
        // Seen at last: the walk starts from the first step, on a fresh beat.
        _from = beat;
        _Beat.restartOf(context);
      }
      final step = (beat - _from!) % _Steps.steps.length;
      if (step != _active) _light(step);
    }
  }

  /// Lights [step], its breath starting now.
  void _light(int step) {
    _active = step;
    _breath.forward(from: 0);
  }

  /// Moves the light to [step], to walk on from there a whole beat later.
  void _pick(int step) {
    if (reduceMotion(context)) return setState(() => _active = step);
    _from = _Beat.peek(context) - step;
    _Beat.restartOf(context);
    setState(() => _light(step));
  }

  @override
  void dispose() {
    _breath.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final layout = widget.layout;
    const steps = _Steps.steps;
    final active = _active;
    final ink = _Ink.of(context);
    final title = TextStyle(
      fontSize: layout.titleSize,
      fontWeight: FontWeight.w800,
      height: 1.12,
      letterSpacing: -layout.titleSize * 0.03,
      color: ink.heading,
    );
    return Padding(
      padding: EdgeInsets.only(bottom: layout.section),
      child: _Frame(
        layout: layout,
        child: Column(
          children: [
            const _Eyebrow('HOW IT WORKS', lineBefore: true, lineAfter: true),
            const SizedBox(height: 16),
            // Breaks between the two halves when it must, never mid-promise.
            Wrap(
              alignment: WrapAlignment.center,
              children: [Text('Get Started in ', style: title), _AccentText('5 Simple Steps', style: title)],
            ),
            SizedBox(height: layout.stepsInRow ? 60 : 40),
            if (layout.stepsInRow)
              LayoutBuilder(
                builder: (context, box) {
                  final each = box.maxWidth / steps.length;
                  final along = (box.maxWidth - each) * active / _last;
                  final accent = context.brand.accent;
                  final move = reduceMotion(context) ? Duration.zero : Motion.card;
                  const middle = _StepColumn.circle / 2;
                  return Stack(
                    clipBehavior: Clip.none,
                    children: [
                      // The line through the steps, from the first to the goal.
                      Positioned(
                        left: each / 2,
                        right: each / 2,
                        top: middle - 1,
                        height: 2,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(2),
                            gradient: LinearGradient(
                              colors: [accent.withValues(alpha: 0.1), accent.withValues(alpha: 0.24), accent.withValues(alpha: 0.1)],
                            ),
                          ),
                        ),
                      ),
                      // How far the light has come, and the spark running at its head.
                      AnimatedPositioned(
                        duration: move,
                        curve: Motion.easeInOut,
                        left: each / 2,
                        width: along,
                        top: middle - 1,
                        height: 2,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(2),
                            gradient: LinearGradient(colors: [accent.withValues(alpha: 0.55), accent]),
                          ),
                        ),
                      ),
                      AnimatedPositioned(
                        duration: move,
                        curve: Motion.easeInOut,
                        left: each / 2 + along - 5,
                        top: middle - 5,
                        width: 10,
                        height: 10,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: accent,
                            boxShadow: [BoxShadow(color: accent.withValues(alpha: 0.6), blurRadius: 12, spreadRadius: 1)],
                          ),
                        ),
                      ),
                      // The cards stand level, as tall as the tallest.
                      IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (var i = 0; i < steps.length; i++)
                              Expanded(
                                child: _RevealItem(
                                  order: i,
                                  child: _StepColumn(number: i + 1, step: steps[i], lit: i == active, breath: _breath),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Column(
                  children: [
                    for (var i = 0; i < steps.length; i++)
                      _RevealItem(
                        order: i,
                        child: _StepRow(
                          number: i + 1,
                          step: steps[i],
                          lit: i == active,
                          reached: i <= active,
                          passed: i < active,
                          last: i == _last,
                          breath: _breath,
                        ),
                      ),
                  ],
                ),
              ),
            SizedBox(height: layout.stepsInRow ? 44 : 28),
            _StepDots(active: active, onPick: _pick),
          ],
        ),
      ),
    );
  }
}

/// How far along a lit step's [breath] (0 to 1) it has swelled: in, then
/// out again.
double _swell(double breath) => math.sin(math.pi * breath);

/// How a step lights up or goes dark: going dark starts at once, lighting
/// waits for the spark to run along the line to it.
({Duration duration, Curve curve}) _lighting(BuildContext context, bool lit) {
  if (reduceMotion(context)) return (duration: Duration.zero, curve: Motion.ease);
  return lit
      ? (duration: Motion.card * 2, curve: const Interval(0.5, 1, curve: Motion.ease))
      : (duration: Motion.card, curve: Motion.ease);
}

/// A little wiggle, 3° each way, a third of the way into a [breath].
double _wiggle(double breath) {
  const from = 0.3, length = 0.25;
  if (breath < from || breath > from + length) return 0;
  return math.sin(2 * math.pi * (breath - from) / length) * 3 * math.pi / 180;
}

/// A step's icon in a card-coloured ring, on a soft orange disc. Lit, the
/// disc fills with the brand's orange and the ring glows; the whole circle
/// takes one slow [breath], a halo swelling in the ring and the icon giving a
/// little wiggle. Under the pointer ([hover]) it lifts and its ring warms.
class _StepCircle extends StatelessWidget {
  final IconData icon;
  final double size;
  final bool lit;
  final bool hover;
  final Animation<double> breath;

  const _StepCircle({required this.icon, required this.size, required this.breath, this.lit = false, this.hover = false});

  @override
  Widget build(BuildContext context) {
    final ink = _Ink.of(context);
    final brand = context.brand;
    final accent = brand.accent;
    final still = reduceMotion(context);
    final ring = hover ? accent.withValues(alpha: 0.55) : brand.glassBorder;
    final soft = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [accent.withValues(alpha: 0.16), accent.withValues(alpha: 0.04)],
    );
    final filled = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color.lerp(brand.highlight, Colors.white, 0.2)!, brand.highlight],
    );
    return AnimatedSlide(
      offset: Offset(0, hover ? -3 / size : 0),
      duration: still ? Duration.zero : Motion.hover,
      curve: Motion.ease,
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: lit ? 1 : 0),
        duration: _lighting(context, lit).duration,
        curve: _lighting(context, lit).curve,
        builder: (context, l, _) => AnimatedBuilder(
          animation: breath,
          builder: (context, _) {
            final b = lit ? _swell(breath.value) : 0.0;
            return Transform.scale(
              scale: 1 + 0.05 * b,
              child: Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: ink.card,
                  border: Border.all(color: Color.lerp(ring, accent.withValues(alpha: 0.45), l)!, width: 1.5),
                  boxShadow: BoxShadow.lerpList(
                    ink.shadow(light: hover ? 0.12 : 0.08, dark: 0.3, blur: 24, dy: 10),
                    [BoxShadow(color: brand.highlight.withValues(alpha: 0.32), blurRadius: 26, offset: const Offset(0, 10))],
                    l,
                  ),
                ),
                child: Stack(
                  alignment: Alignment.center,
                  clipBehavior: Clip.none,
                  children: [
                    // A glow round the disc that swells with the breath.
                    Opacity(
                      opacity: ((0.35 + 0.5 * b) * l).clamp(0.0, 1.0),
                      child: Transform.scale(
                        scale: 1 + 0.2 * b,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: RadialGradient(
                              colors: [accent.withValues(alpha: 0.5), accent.withValues(alpha: 0)],
                              stops: const [0.6, 1],
                            ),
                          ),
                          child: const SizedBox.expand(),
                        ),
                      ),
                    ),
                    Container(
                      margin: EdgeInsets.all(size * 0.1),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient.lerp(soft, filled, l),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.25 * l)),
                      ),
                      alignment: Alignment.center,
                      child: Transform.rotate(
                        angle: lit ? _wiggle(breath.value) : 0,
                        child: Icon(icon, size: size * 0.38, color: Color.lerp(brand.accentText, Colors.white, l)),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// "STEP 01" in small orange capitals.
class _StepLabel extends StatelessWidget {
  final int number;

  const _StepLabel(this.number);

  @override
  Widget build(BuildContext context) {
    return Text(
      'STEP ${number.toString().padLeft(2, '0')}',
      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: 1.6, color: context.brand.accentText),
    );
  }
}

/// A step's words on a card. Lit, the card lifts a little, its edge and title
/// warm to orange and, when [centred], a small dot breathes at its foot.
class _StepCard extends StatelessWidget {
  final int number;
  final _Step step;
  final bool lit;
  final bool hover;
  final bool centred;
  final Animation<double> breath;

  const _StepCard({
    required this.number,
    required this.step,
    required this.breath,
    this.lit = false,
    this.hover = false,
    this.centred = true,
  });

  @override
  Widget build(BuildContext context) {
    final ink = _Ink.of(context);
    final brand = context.brand;
    final accent = brand.accent;
    final move = reduceMotion(context) ? Duration.zero : Motion.card;
    final light = _lighting(context, lit);
    final hairline = ink.pick(LightColors.navy.withValues(alpha: 0.08), Colors.white.withValues(alpha: 0.08));
    final align = centred ? TextAlign.center : TextAlign.start;
    return AnimatedContainer(
      duration: hover && !lit ? move : light.duration,
      curve: hover && !lit ? Motion.ease : light.curve,
      transform: Matrix4.translationValues(0, lit || hover ? -4 : 0, 0),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(centred ? 18 : 16),
        color: lit ? Color.alphaBlend(accent.withValues(alpha: 0.05), ink.card) : ink.card.withValues(alpha: 0.75),
        border: Border.all(color: lit || hover ? accent.withValues(alpha: 0.3) : hairline),
        boxShadow: lit ? ink.shadow(light: 0.1, dark: 0.35, blur: 26, dy: 12) : ink.shadow(light: 0.03, dark: 0.15, blur: 16, dy: 6),
      ),
      child: Stack(
        alignment: centred ? Alignment.topCenter : AlignmentDirectional.topStart,
        children: [
          Padding(
            padding: centred ? const EdgeInsets.fromLTRB(14, 18, 14, 26) : const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: centred ? CrossAxisAlignment.center : CrossAxisAlignment.start,
              children: [
                _StepLabel(number),
                SizedBox(height: centred ? 6 : 4),
                // Over the page's own text style, so it keeps the brand's font.
                AnimatedDefaultTextStyle(
                  duration: light.duration,
                  curve: light.curve,
                  style: DefaultTextStyle.of(context).style.merge(TextStyle(
                    fontSize: centred ? 17 : 16.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: centred ? -0.3 : -0.2,
                    color: lit ? brand.accentText : ink.heading,
                  )),
                  child: Text(step.title, textAlign: align),
                ),
                SizedBox(height: centred ? 6 : 3),
                Text(step.text, textAlign: align, style: TextStyle(fontSize: 13.5, height: 1.5, color: brand.muted)),
              ],
            ),
          ),
          if (centred)
            Positioned(
              left: 0,
              right: 0,
              bottom: 11,
              child: Center(
                child: AnimatedOpacity(
                  opacity: lit ? 1 : 0,
                  duration: light.duration,
                  curve: light.curve,
                  child: AnimatedBuilder(
                    animation: breath,
                    builder: (context, child) {
                      final b = lit ? _swell(breath.value) : 0.0;
                      return Opacity(
                        opacity: 0.45 + 0.45 * b,
                        child: Transform.scale(scale: 1 + 0.4 * b, child: child),
                      );
                    },
                    child: DecoratedBox(
                      decoration: BoxDecoration(shape: BoxShape.circle, color: accent),
                      child: const SizedBox.square(dimension: 5),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A step: its circle on the line, its card under it.
class _StepColumn extends StatefulWidget {
  /// The circle's size; the line runs through its middle.
  static const circle = 80.0;

  final int number;
  final _Step step;
  final bool lit;
  final Animation<double> breath;

  const _StepColumn({required this.number, required this.step, required this.breath, this.lit = false});

  @override
  State<_StepColumn> createState() => _StepColumnState();
}

class _StepColumnState extends State<_StepColumn> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final hover = _hover && !reduceMotion(context);
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 7),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: _StepCircle(
                icon: widget.step.icon,
                size: _StepColumn.circle,
                lit: widget.lit,
                hover: hover,
                breath: widget.breath,
              ),
            ),
            const SizedBox(height: 22),
            Expanded(
              child: _StepCard(number: widget.number, step: widget.step, lit: widget.lit, hover: hover, breath: widget.breath),
            ),
          ],
        ),
      ),
    );
  }
}

/// A step beside its circle, one under the other, the line running down from
/// each circle to the next; it warms from the top once the light has
/// [reached] the step, and all the way down once it has [passed] it.
class _StepRow extends StatelessWidget {
  final int number;
  final _Step step;
  final bool lit;
  final bool reached;
  final bool passed;

  /// The goal, with no line under it.
  final bool last;
  final Animation<double> breath;

  const _StepRow({
    required this.number,
    required this.step,
    required this.breath,
    this.lit = false,
    this.reached = false,
    this.passed = false,
    this.last = false,
  });

  @override
  Widget build(BuildContext context) {
    final accent = context.brand.accent;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Column(
            children: [
              _StepCircle(icon: step.icon, size: 58, lit: lit, breath: breath),
              if (!last)
                Expanded(
                  child: AnimatedContainer(
                    duration: reduceMotion(context) ? Duration.zero : Motion.card,
                    curve: Motion.easeInOut,
                    width: 2,
                    margin: const EdgeInsets.symmetric(vertical: 6),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(2),
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          accent.withValues(alpha: reached ? 0.5 : 0.14),
                          accent.withValues(alpha: passed ? 0.9 : 0.14),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(top: 2, bottom: last ? 0 : 18),
              child: _StepCard(number: number, step: step, lit: lit, centred: false, breath: breath),
            ),
          ),
        ],
      ),
    );
  }
}

/// Where the light is: a dot for each step, joined by hairlines, the lit one
/// drawn out into a bar. Tapping a dot moves the light there.
class _StepDots extends StatelessWidget {
  final int active;
  final ValueChanged<int> onPick;

  const _StepDots({required this.active, required this.onPick});

  @override
  Widget build(BuildContext context) {
    final accent = context.brand.accent;
    final move = reduceMotion(context) ? Duration.zero : Motion.card;
    const steps = _Steps.steps;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < steps.length; i++) ...[
          if (i > 0) Container(width: 28, height: 1, color: accent.withValues(alpha: 0.18)),
          Semantics(
            button: true,
            selected: i == active,
            label: 'Step ${i + 1}: ${steps[i].title}',
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onPick(i),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
                  child: AnimatedContainer(
                    duration: move,
                    curve: Motion.ease,
                    width: i == active ? 24 : 8,
                    height: 8,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(4),
                      color: i == active ? accent : accent.withValues(alpha: 0.25),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

// ─── Plans ─────────────────────────────────────────────────────────────────

class _PlanKind {
  final IconData icon;
  final String name;
  final String tagline;

  /// The lengths gyms offer, " · " between them.
  final String lengths;
  final List<String> points;
  final bool featured;

  const _PlanKind(this.icon, this.name, this.tagline, this.lengths, this.points, {this.featured = false});
}

/// The plan lengths gyms offer. Each gym sets its own plans and prices, so
/// there are no prices here: Find a gym shows them.
class _Plans extends StatelessWidget {
  final _Layout layout;
  final VoidCallback onFindGym;

  const _Plans({super.key, required this.layout, required this.onFindGym});

  static const kinds = [
    _PlanKind(Icons.bolt_rounded, 'Short Stay', 'Try a service first', 'Day pass · 1 week',
        ['QR check-in from day one', 'No long commitment']),
    _PlanKind(
      Icons.calendar_month_rounded,
      'Monthly',
      'The everyday choice',
      '1 month · 3 months',
      ['Reminder 3 days before the end', 'Renew without losing days'],
      featured: true,
    ),
    _PlanKind(Icons.workspace_premium_rounded, 'Long Term', 'For the committed', '6 months · 1 year',
        ['Your card and visits in one place', 'Fewer renewals to think of']),
  ];

  @override
  Widget build(BuildContext context) {
    final ink = _Ink.of(context);
    final title = TextStyle(
      fontSize: layout.titleSize,
      fontWeight: FontWeight.w800,
      height: 1.08,
      letterSpacing: -layout.titleSize * 0.03,
      color: ink.heading,
    );
    final seePlans = _PillButton(label: 'See plans at services', icon: Icons.arrow_forward_rounded, onPressed: onFindGym);
    final intro = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _Eyebrow('MEMBERSHIP PLANS', lineBefore: true),
        const SizedBox(height: 16),
        Text('Choose Your', style: title),
        _AccentText('Perfect Plan', style: title),
        const SizedBox(height: 18),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 470),
          child: Text(
            'Flexible plans for every fitness goal. Each service sets its own plans and prices in Ngultrum.',
            style: TextStyle(fontSize: layout.wide ? 16.5 : 16, height: 1.65, color: ink.body),
          ),
        ),
        const SizedBox(height: 28),
        if (layout.medium) seePlans else SizedBox(width: double.infinity, child: seePlans),
      ],
    );
    // Laid across where the cards stand one over another, but there's room.
    final across = layout.medium && !layout.wide;
    final cards = [
      for (final (i, k) in kinds.indexed)
        _RevealItem(
          order: i + 1,
          child: HoverLift(radius: 24, lift: 4, child: _PlanCard(kind: k, onFindGym: onFindGym, wide: across)),
        ),
    ];
    return Padding(
      padding: EdgeInsets.only(bottom: layout.section),
      child: _Frame(
        layout: layout,
        child: layout.wide
            ? Row(
                children: [
                  Expanded(flex: 3, child: intro),
                  const SizedBox(width: 44),
                  // Side by side the cards share a height, and the buttons
                  // line up at the foot.
                  Expanded(
                    flex: 9,
                    child: IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (var i = 0; i < cards.length; i++) ...[
                            if (i > 0) const SizedBox(width: 16),
                            Expanded(child: cards[i]),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  intro,
                  const SizedBox(height: 36),
                  for (var i = 0; i < cards.length; i++) ...[if (i > 0) const SizedBox(height: 16), cards[i]],
                ],
              ),
      ),
    );
  }
}

/// A kind of plan on its card: its icon, name and who it's for, the lengths
/// gyms offer (each gym sets the prices), what it brings, and the way to a
/// gym. The everyday choice ([_PlanKind.featured]) leads the row: deep navy
/// with a warm light in the light, tinted orange and ringed in the dark.
/// Laid across on a tablet ([wide]), where the cards stand one over another.
class _PlanCard extends StatelessWidget {
  final _PlanKind kind;
  final VoidCallback onFindGym;
  final bool wide;

  const _PlanCard({required this.kind, required this.onFindGym, this.wide = false});

  @override
  Widget build(BuildContext context) {
    final ink = _Ink.of(context);
    final brand = context.brand;
    final featured = kind.featured;
    final tinted = Color.alphaBlend(brand.accent.withValues(alpha: ink.dark ? 0.12 : 0.05), ink.card);
    // On the navy card, white words in the light; the page's own in the dark.
    Color on(Color navy, Color page) => featured ? ink.pick(navy, page) : page;
    final heading = on(Colors.white, ink.heading);
    final body = on(Colors.white.withValues(alpha: 0.88), ink.body);
    final muted = on(Colors.white.withValues(alpha: 0.66), brand.muted);
    final rule = on(Colors.white.withValues(alpha: 0.14), brand.glassBorder);
    final orange = on(brand.highlight, brand.accentText);
    final [first, ...rest] = kind.lengths.split(' · ');
    // Its icon, name and who it's for, then the lengths gyms offer.
    final about = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [brand.accent.withValues(alpha: featured ? 0.26 : 0.18), brand.accent.withValues(alpha: 0.05)],
                ),
                borderRadius: BorderRadius.circular(13),
                border: Border.all(color: brand.accent.withValues(alpha: featured ? 0.3 : 0.18)),
              ),
              child: Icon(kind.icon, size: 22, color: orange),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(kind.name, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: -0.3, color: heading)),
                  Text(kind.tagline, style: TextStyle(fontSize: 12.5, color: muted)),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        if (!wide) ...[Divider(height: 1, color: rule), const SizedBox(height: 20)],
        Text.rich(
          TextSpan(
            children: [
              TextSpan(text: first),
              for (final length in rest) ...[
                TextSpan(text: ' · ', style: TextStyle(color: orange)),
                TextSpan(text: length),
              ],
            ],
          ),
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -0.4, height: 1.25, color: heading),
        ),
        const SizedBox(height: 4),
        Text('Prices set by each service', style: TextStyle(fontSize: 12.5, color: muted)),
      ],
    );
    final points = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, point) in kind.points.indexed)
          Padding(
            padding: EdgeInsets.only(top: i > 0 ? 10 : 0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                    color: brand.accent.withValues(alpha: featured ? (ink.dark ? 0.22 : 0.34) : 0.14),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.check_rounded, size: 13, color: orange),
                ),
                const SizedBox(width: 9),
                Expanded(child: Text(_noWidow(point), style: TextStyle(fontSize: 13.5, height: 1.4, color: body))),
              ],
            ),
          ),
      ],
    );
    final button = SizedBox(
      width: double.infinity,
      child: featured
          ? _PillButton(label: 'Services', compact: true, onPressed: onFindGym)
          : _PillButton(label: 'Services', compact: true, outlined: true, onPressed: onFindGym),
    );
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: featured ? null : ink.card,
        gradient: featured
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [ink.pick(const Color(0xFF0B1530), tinted), ink.pick(const Color(0xFF1B3F8A), tinted)],
              )
            : null,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: featured ? ink.pick(Colors.white.withValues(alpha: 0.1), brand.accent) : brand.glassBorder,
          width: featured && ink.dark ? 1.6 : 1,
        ),
        boxShadow: featured ? ink.shadow(light: 0.3, dark: 0.4, blur: 44, dy: 22) : ink.shadow(light: 0.07, blur: 32, dy: 14),
      ),
      child: Stack(
        children: [
          if (featured)
            Positioned(
              right: -70,
              top: -90,
              child: GymGlow(color: brand.highlight.withValues(alpha: ink.dark ? 0.12 : 0.3), size: 240),
            ),
          Padding(
            padding: wide ? const EdgeInsets.all(26) : const EdgeInsets.fromLTRB(22, 24, 20, 22),
            child: wide ? _across(rule, about, points, button) : _down(about, points, button),
          ),
        ],
      ),
    );
  }

  /// One part under the next, the button at the foot (side by side the
  /// cards share a height, so the buttons line up).
  Widget _down(Widget about, Widget points, Widget button) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [about, const SizedBox(height: 18), points, const SizedBox(height: 14)],
        ),
        button,
      ],
    );
  }

  /// The plan on the left; what it brings and the button on the right.
  Widget _across(Color rule, Widget about, Widget points, Widget button) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(flex: 5, child: about),
          const SizedBox(width: 26),
          VerticalDivider(width: 1, color: rule),
          const SizedBox(width: 26),
          Expanded(
            flex: 5,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [points, const SizedBox(height: 14), button],
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Questions ─────────────────────────────────────────────────────────────

/// What people ask, opening one at a time, and where to turn when the answer
/// isn't here: the front desk at a gym.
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
      'Sign up, then Register your venue, choose Gym and add your packages and prices. Once the Health Pro '
          'team has verified your service, add your staff and start registering members at the front desk.',
    ),
  ];

  @override
  State<_Faq> createState() => _FaqState();
}

class _FaqState extends State<_Faq> {
  /// The question open, if one is.
  int? _open;

  @override
  Widget build(BuildContext context) {
    final layout = widget.layout;
    final ink = _Ink.of(context);
    final title = TextStyle(
      fontSize: layout.titleSize,
      fontWeight: FontWeight.w800,
      height: 1.08,
      letterSpacing: -layout.titleSize * 0.03,
      color: ink.heading,
    );
    final intro = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _Eyebrow('FREQUENTLY ASKED QUESTIONS', lineBefore: true),
        const SizedBox(height: 16),
        Wrap(children: [Text('Have ', style: title), _AccentText('Questions?', style: title)]),
        const SizedBox(height: 18),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 470),
          child: Text(
            _noWidow('Answers about joining, paying and checking in.'),
            style: TextStyle(fontSize: layout.wide ? 16.5 : 16, height: 1.65, color: ink.body),
          ),
        ),
      ],
    );
    final help = _FaqHelp(onFindGym: widget.onFindGym, compact: !layout.medium);
    final list = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, (question, answer)) in _Faq.questions.indexed) ...[
          if (i > 0) const SizedBox(height: 12),
          _RevealItem(
            order: i + 1,
            child: _Question(
              number: i + 1,
              question: question,
              answer: answer,
              open: _open == i,
              compact: !layout.medium,
              onTap: () => setState(() => _open = _open == i ? null : i),
            ),
          ),
        ],
      ],
    );
    return Padding(
      padding: EdgeInsets.only(bottom: layout.section),
      child: _Frame(
        layout: layout,
        child: layout.wide
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 4,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [intro, const SizedBox(height: 36), help],
                    ),
                  ),
                  const SizedBox(width: 56),
                  Expanded(flex: 7, child: list),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [intro, const SizedBox(height: 32), list, const SizedBox(height: 24), help],
              ),
      ),
    );
  }
}

/// One question on its own card: its number, the question and a round
/// toggle. Open, the answer unfolds under it, the number fills orange and
/// the plus turns to a cross.
class _Question extends StatefulWidget {
  final int number;
  final String question;
  final String answer;
  final bool open;
  final VoidCallback onTap;

  /// Tighter, for a phone.
  final bool compact;

  const _Question({
    required this.number,
    required this.question,
    required this.answer,
    required this.open,
    required this.onTap,
    this.compact = false,
  });

  @override
  State<_Question> createState() => _QuestionState();
}

class _QuestionState extends State<_Question> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final ink = _Ink.of(context);
    final brand = context.brand;
    final accent = brand.accent;
    final open = widget.open;
    final hover = _hover && !reduceMotion(context);
    final compact = widget.compact;
    final pad = compact ? 16.0 : 20.0;
    final tile = compact ? 34.0 : 38.0;
    final gap = compact ? 12.0 : 16.0;
    final unfold = Motion.of(context, Motion.page);
    final number = AnimatedContainer(
      duration: Motion.hover,
      curve: Motion.ease,
      width: tile,
      height: tile,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: open ? brand.highlight : null,
        gradient: open
            ? null
            : LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [accent.withValues(alpha: 0.18), accent.withValues(alpha: 0.05)],
              ),
        borderRadius: BorderRadius.circular(compact ? 11 : 12),
        border: Border.all(color: accent.withValues(alpha: open ? 0 : 0.18)),
      ),
      child: Text(
        widget.number.toString().padLeft(2, '0'),
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.6,
          color: open ? BrandColors.navy : brand.accentText,
        ),
      ),
    );
    final toggle = AnimatedContainer(
      duration: Motion.hover,
      curve: Motion.ease,
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: open ? accent : (hover ? accent.withValues(alpha: 0.16) : ink.tint),
      ),
      child: AnimatedRotation(
        turns: open ? 0.125 : 0,
        duration: unfold,
        curve: Motion.ease,
        child: Icon(
          Icons.add_rounded,
          size: 20,
          color: open ? BrandColors.navy : (hover ? brand.accentText : ink.heading),
        ),
      ),
    );
    final header = Padding(
      padding: EdgeInsets.fromLTRB(pad, compact ? 14 : 16, compact ? 14 : 18, compact ? 14 : 16),
      child: Row(
        children: [
          number,
          SizedBox(width: gap),
          Expanded(
            child: Text(
              widget.question,
              style: TextStyle(
                fontSize: compact ? 15 : 16,
                fontWeight: FontWeight.w700,
                height: 1.35,
                letterSpacing: -0.2,
                color: ink.heading,
              ),
            ),
          ),
          const SizedBox(width: 12),
          toggle,
        ],
      ),
    );
    // Only there while open, so a closed question holds no hidden answer.
    final answer = AnimatedSwitcher(
      duration: unfold,
      switchInCurve: Motion.ease,
      switchOutCurve: Motion.ease,
      layoutBuilder: (current, previous) =>
          Stack(alignment: Alignment.topLeft, children: [...previous, if (current != null) current]),
      transitionBuilder: (child, animation) => SizeTransition(
        sizeFactor: animation,
        axisAlignment: -1,
        child: FadeTransition(opacity: animation, child: child),
      ),
      child: open
          ? Padding(
              key: const ValueKey(true),
              padding: EdgeInsets.fromLTRB(pad + tile + gap, 0, compact ? 16 : 26, compact ? 16 : 20),
              child: Text(
                _noWidow(widget.answer),
                style: TextStyle(fontSize: compact ? 14 : 14.5, height: 1.65, color: ink.body),
              ),
            )
          : const SizedBox(key: ValueKey(false), width: double.infinity),
    );
    final warm = Color.alphaBlend(accent.withValues(alpha: ink.dark ? 0.08 : 0.04), ink.card);
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: Motion.hover,
        curve: Motion.ease,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: open ? warm : ink.card,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: open
                ? accent.withValues(alpha: 0.45)
                : (hover ? accent.withValues(alpha: 0.3) : brand.glassBorder),
          ),
          boxShadow: open ? ink.shadow(light: 0.1, blur: 36, dy: 16) : ink.shadow(light: 0.05, blur: 22, dy: 8),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                button: true,
                expanded: open,
                child: InkWell(
                  onTap: widget.onTap,
                  hoverColor: Colors.transparent,
                  highlightColor: Colors.transparent,
                  splashColor: accent.withValues(alpha: 0.08),
                  focusColor: accent.withValues(alpha: 0.08),
                  child: header,
                ),
              ),
              answer,
            ],
          ),
        ),
      ),
    );
  }
}

/// Where to turn when the answer isn't here: the front desk at a gym. Deep
/// navy with a warm light, like the everyday plan; on the page's card in the
/// dark.
class _FaqHelp extends StatelessWidget {
  final VoidCallback onFindGym;

  /// Its button the full width, for a phone.
  final bool compact;

  const _FaqHelp({required this.onFindGym, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final ink = _Ink.of(context);
    final brand = context.brand;
    final tinted = Color.alphaBlend(brand.accent.withValues(alpha: ink.dark ? 0.08 : 0.05), ink.card);
    final button = _PillButton(label: 'Services', icon: Icons.arrow_forward_rounded, compact: true, onPressed: onFindGym);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [ink.pick(const Color(0xFF0B1530), tinted), ink.pick(const Color(0xFF1B3F8A), tinted)],
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: ink.pick(Colors.white.withValues(alpha: 0.1), brand.glassBorder)),
        boxShadow: ink.shadow(light: 0.24, dark: 0.35, blur: 40, dy: 18),
      ),
      child: Stack(
        children: [
          Positioned(
            right: -80,
            top: -100,
            child: GymGlow(color: brand.highlight.withValues(alpha: ink.dark ? 0.1 : 0.28), size: 240),
          ),
          Padding(
            padding: EdgeInsets.all(compact ? 22 : 26),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: ink.pick(Colors.white.withValues(alpha: 0.1), brand.accent.withValues(alpha: 0.14)),
                        border: Border.all(
                          color: ink.pick(Colors.white.withValues(alpha: 0.18), brand.accent.withValues(alpha: 0.25)),
                        ),
                      ),
                      child: Icon(
                        Icons.support_agent_rounded,
                        size: 22,
                        color: ink.pick(brand.highlight, brand.accentText),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        'Still have a question?',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                          color: ink.pick(Colors.white, ink.heading),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  _noWidow('The front desk at your service can help with packages, payments and your card.'),
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.6,
                    color: ink.pick(Colors.white.withValues(alpha: 0.78), ink.body),
                  ),
                ),
                const SizedBox(height: 20),
                if (compact) SizedBox(width: double.infinity, child: button) else button,
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─── The last call ─────────────────────────────────────────────────────────

/// The last call, on navy over Bhutan's snow peaks: a GET STARTED tag, Ready
/// to transform your fitness journey? (its promise in lime), and Join Now
/// beside registering a gym, as two buttons of a size. As it comes into view
/// the peaks settle slowly into place; still with Reduce motion.
class _LastCall extends StatelessWidget {
  final _Layout layout;
  final VoidCallback onJoin;
  final VoidCallback onRegisterGym;

  const _LastCall({required this.layout, required this.onJoin, required this.onRegisterGym});

  static const _corner = 32.0;

  @override
  Widget build(BuildContext context) {
    final size = layout.wide ? 46.0 : (layout.medium ? 38.0 : 30.0);
    final tag = Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _GreenSide.lime,
              boxShadow: [BoxShadow(color: _GreenSide.lime.withValues(alpha: 0.6), blurRadius: 8)],
            ),
          ),
          const SizedBox(width: 8),
          const Text(
            'GET STARTED',
            style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1.6),
          ),
        ],
      ),
    );
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        tag,
        SizedBox(height: layout.wide ? 22 : 18),
        // Upright: the brand font has no italic.
        Text.rich(
          const TextSpan(children: [
            TextSpan(text: 'Ready to transform your '),
            TextSpan(text: 'fitness journey?', style: TextStyle(color: _GreenSide.lime)),
          ]),
          style: TextStyle(
            color: Colors.white,
            fontSize: size,
            fontWeight: FontWeight.w800,
            height: 1.1,
            letterSpacing: -size * 0.03,
          ),
        ),
        const SizedBox(height: 14),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Text(
            _noWidow('Join Health Pro today and take the first step towards a healthier you.'),
            style: TextStyle(color: Colors.white.withValues(alpha: 0.82), fontSize: layout.wide ? 18 : 16.5, height: 1.55),
          ),
        ),
      ],
    );
    final join = _PillButton(label: 'Join Now', icon: Icons.arrow_forward_rounded, onPressed: onJoin);
    final register = OutlinedButton(
      onPressed: onRegisterGym,
      style: OutlinedButton.styleFrom(
        // See-through on the navy (the theme's own outlined buttons are white).
        backgroundColor: Colors.white.withValues(alpha: 0.06),
        foregroundColor: Colors.white,
        overlayColor: Colors.white,
        side: BorderSide(color: Colors.white.withValues(alpha: 0.45), width: 1.4),
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
        minimumSize: const Size(0, 54),
        textStyle: (Theme.of(context).textTheme.labelLarge ?? const TextStyle()).copyWith(fontSize: 15.5, fontWeight: FontWeight.w700),
      ),
      child: const Text('Run a service? Register it'),
    );
    // Beside the words on a computer, one over the other at a size; under
    // them on a tablet; across a phone.
    final Widget body;
    if (layout.wide) {
      body = Row(
        children: [
          Expanded(child: words),
          const SizedBox(width: 48),
          IntrinsicWidth(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [join, const SizedBox(height: 12), register],
            ),
          ),
        ],
      );
    } else {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          words,
          const SizedBox(height: 28),
          if (layout.medium)
            Wrap(spacing: 12, runSpacing: 12, children: [join, register])
          else ...[join, const SizedBox(height: 12), register],
        ],
      );
    }
    return Padding(
      padding: EdgeInsets.only(bottom: layout.section * 0.75),
      child: _Frame(
        layout: layout,
        // Its shadow outside, everything in it clipped to its corners.
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(_corner),
            gradient: const LinearGradient(
              colors: [BrandColors.navy, BrandColors.slateNavy],
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
            ),
            boxShadow: [
              BoxShadow(color: BrandColors.navy.withValues(alpha: 0.28), blurRadius: 48, spreadRadius: -8, offset: const Offset(0, 24)),
            ],
          ),
          foregroundDecoration: BoxDecoration(
            borderRadius: BorderRadius.circular(_corner),
            border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
          ),
          child: Stack(
            children: [
              // Snow peaks on the right, the navy deepening to the left
              // under the words; settling slowly as it comes into view.
              Positioned.fill(
                child: AnimatedScale(
                  scale: _Revealed.of(context) ? 1 : 1.14,
                  duration: Motion.of(context, const Duration(seconds: 7)),
                  curve: Curves.easeOutCubic,
                  child: const GymPhoto('mountains', alignment: Alignment(0, -0.2)),
                ),
              ),
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        const Color(0xFA0A1C45),
                        const Color(0xE00A1C45),
                        BrandColors.navy.withValues(alpha: layout.medium ? 0.35 : 0.75),
                      ],
                      stops: const [0, 0.45, 1],
                    ),
                  ),
                ),
              ),
              // A lime light low on the left, the green's high on the right.
              Positioned(left: -140, bottom: -200, child: GymGlow(color: _GreenSide.lime.withValues(alpha: 0.14), size: 460)),
              Positioned(right: -60, top: -120, child: GymGlow(color: context.brand.highlight.withValues(alpha: 0.3), size: 320)),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: layout.wide ? 64 : 28, vertical: layout.wide ? 72 : 40),
                child: body,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Footer ────────────────────────────────────────────────────────────────

/// On navy: the logo, the links, Bhutan's mountains and the copyright.
class _Footer extends StatelessWidget {
  final _Layout layout;
  final List<(String, VoidCallback)> links;

  const _Footer({required this.layout, required this.links});

  @override
  Widget build(BuildContext context) {
    final dim = Colors.white.withValues(alpha: 0.7);
    final linkRow = Wrap(
      alignment: layout.medium ? WrapAlignment.end : WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (var i = 0; i < links.length; i++) ...[
          if (i > 0) Text('|', style: TextStyle(color: Colors.white.withValues(alpha: 0.25))),
          TextButton(
            onPressed: links[i].$2,
            style: TextButton.styleFrom(
              foregroundColor: Colors.white.withValues(alpha: 0.85),
              textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(fontSize: 14, fontWeight: FontWeight.w500),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              minimumSize: Size.zero,
            ),
            child: Text(links[i].$1),
          ),
        ],
      ],
    );
    // The bar's sharp logo, white-lettered, straight on the footer's navy,
    // light theme or dark, with the tagline under it as text: inside the
    // whole logo's picture it is a smudge this small.
    final logo = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: layout.medium ? CrossAxisAlignment.start : CrossAxisAlignment.center,
      children: [
        const HealthProBarLogo(onDark: true),
        const SizedBox(height: 10),
        Text(
          'All your well-being, all in one place.',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, height: 1.4, color: Colors.white.withValues(alpha: 0.78)),
        ),
      ],
    );
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [BrandColors.navy, BrandColors.night],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: layout.wide ? 130 : 90,
            child: CustomPaint(
              painter: _MountainsPainter(
                far: Colors.white.withValues(alpha: 0.04),
                near: Colors.white.withValues(alpha: 0.07),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.only(top: layout.wide ? 48 : 36, bottom: 22),
            child: Column(
              children: [
                _Frame(
                  layout: layout,
                  child: layout.medium
                      ? Row(children: [logo, const SizedBox(width: 24), Expanded(child: linkRow)])
                      : Column(children: [logo, const SizedBox(height: 18), linkRow]),
                ),
                SizedBox(height: layout.wide ? 56 : 40),
                Divider(height: 1, color: Colors.white.withValues(alpha: 0.1)),
                const SizedBox(height: 18),
                Text(
                  '© ${BhutanTime.today().year} Health Pro. All rights reserved.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: dim),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Two ranges of mountains, [far] behind [near].
class _MountainsPainter extends CustomPainter {
  final Color far;
  final Color near;

  const _MountainsPainter({required this.far, required this.near});

  static const _far = [
    (0.0, 0.62),
    (0.07, 0.34),
    (0.14, 0.56),
    (0.23, 0.18),
    (0.32, 0.5),
    (0.41, 0.3),
    (0.5, 0.56),
    (0.6, 0.12),
    (0.7, 0.46),
    (0.79, 0.24),
    (0.89, 0.52),
    (1.0, 0.3),
  ];
  static const _near = [
    (0.0, 0.82),
    (0.1, 0.6),
    (0.2, 0.8),
    (0.3, 0.54),
    (0.42, 0.84),
    (0.55, 0.6),
    (0.66, 0.86),
    (0.78, 0.62),
    (0.9, 0.82),
    (1.0, 0.66),
  ];

  void _range(Canvas canvas, Size size, List<(double, double)> peaks, Color color) {
    final path = Path()..moveTo(0, size.height);
    for (final (x, y) in peaks) {
      path.lineTo(x * size.width, y * size.height);
    }
    path
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  void paint(Canvas canvas, Size size) {
    _range(canvas, size, _far, far);
    _range(canvas, size, _near, near);
  }

  @override
  bool shouldRepaint(_MountainsPainter oldDelegate) => oldDelegate.far != far || oldDelegate.near != near;
}

// ─── Small parts ───────────────────────────────────────────────────────────

/// [text] with its last two words held together, so a line that wraps never
/// leaves one word alone.
String _noWidow(String text) {
  final at = text.lastIndexOf(' ');
  return at < 0 ? text : '${text.substring(0, at)} ${text.substring(at + 1)}';
}

/// [text] in the brand's orange, warming along the line: the part of a title
/// that promises.
class _AccentText extends StatelessWidget {
  final String text;
  final TextStyle style;

  const _AccentText(this.text, {required this.style});

  @override
  Widget build(BuildContext context) {
    final accent = context.brand.accentText;
    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (bounds) => LinearGradient(
        colors: [accent, Color.lerp(accent, context.brand.highlight, 0.5)!],
      ).createShader(bounds),
      child: Text(text, style: style),
    );
  }
}

/// Small capitals over a title, with orange rules before and/or after.
class _Eyebrow extends StatelessWidget {
  final String text;
  final bool lineBefore;
  final bool lineAfter;

  const _Eyebrow(this.text, {this.lineBefore = false, this.lineAfter = false});

  @override
  Widget build(BuildContext context) {
    final rule = Container(
      width: 34,
      height: 2.5,
      decoration: BoxDecoration(color: context.brand.highlight, borderRadius: BorderRadius.circular(2)),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (lineBefore) ...[rule, const SizedBox(width: 10)],
        Flexible(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.6,
              color: _Ink.of(context).heading,
            ),
          ),
        ),
        if (lineAfter) ...[const SizedBox(width: 10), rule],
      ],
    );
  }
}

/// A round-ended button: filled with [color] (the brand's orange unless
/// given) in [foreground] (navy unless given), or [outlined]. It gives a
/// little under a press, and its arrow nudges forward under the mouse.
class _PillButton extends StatefulWidget {
  final String label;
  final VoidCallback onPressed;
  final IconData? icon;
  final bool outlined;
  final Color? color;
  final Color foreground;

  /// Smaller, for the bar.
  final bool compact;

  const _PillButton({
    required this.label,
    required this.onPressed,
    this.icon,
    this.outlined = false,
    this.color,
    this.foreground = BrandColors.navy,
    this.compact = false,
  });

  @override
  State<_PillButton> createState() => _PillButtonState();
}

class _PillButtonState extends State<_PillButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Pressable(child: _button(context)),
    );
  }

  Widget _button(BuildContext context) {
    final label = widget.label;
    final onPressed = widget.onPressed;
    final icon = widget.icon;
    final outlined = widget.outlined;
    final compact = widget.compact;
    final color = widget.color ?? context.brand.accent;
    final ink = _Ink.of(context);
    final padding = compact
        ? const EdgeInsets.symmetric(horizontal: 18, vertical: 10)
        : const EdgeInsets.symmetric(horizontal: 26, vertical: 18);
    final minimumSize = compact ? const Size(0, 40) : const Size(0, 54);
    final textStyle = (Theme.of(context).textTheme.labelLarge ?? const TextStyle())
        .copyWith(fontSize: compact ? 14 : 16, fontWeight: FontWeight.w700);
    final child = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis)),
        if (icon != null) ...[
          const SizedBox(width: 8),
          AnimatedSlide(
            offset: Offset(_hover && !reduceMotion(context) ? 0.2 : 0, 0),
            duration: Motion.hover,
            curve: Motion.ease,
            child: Icon(icon, size: 19),
          ),
        ],
      ],
    );
    if (outlined) {
      return OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          foregroundColor: ink.heading,
          side: BorderSide(color: ink.heading, width: 1.4),
          shape: const StadiumBorder(),
          padding: padding,
          minimumSize: minimumSize,
          textStyle: textStyle,
        ),
        child: child,
      );
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        boxShadow: [
          if (!compact)
            BoxShadow(
                color: color.withValues(alpha: ink.dark ? 0.35 : 0.26), blurRadius: ink.dark ? 20 : 16, offset: const Offset(0, 8)),
        ],
      ),
      child: FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: color,
          foregroundColor: widget.foreground,
          shape: const StadiumBorder(),
          padding: padding,
          minimumSize: minimumSize,
          textStyle: textStyle,
        ),
        child: child,
      ),
    );
  }
}
