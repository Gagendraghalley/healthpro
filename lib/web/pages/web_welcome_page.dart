import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/config/env.dart';
import '../../core/constants/app_constants.dart';
import '../../core/constants/app_images.dart';
import '../../core/constants/dzongkhags.dart';
import '../../core/router/route_names.dart';
import '../../core/sharing/share_links.dart';
import '../../core/strings/app_strings.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/theme/theme_mode.dart';
import '../../core/utils/launcher_utils.dart';
import '../../features/customer/providers/search_providers.dart';
import '../../features/grounds/providers/venue_providers.dart';
import '../../features/grounds/widgets/sport_icon.dart';
import '../../features/grounds/widgets/venue_card.dart';
import '../../features/tournaments/providers/tournament_providers.dart';
import '../../features/tournaments/widgets/tournament_widgets.dart';
import '../../shared/models/venue.dart';
import '../../shared/widgets/choice_sheet.dart';
import '../../shared/widgets/theme_toggle_button.dart';
import '../web_app_picture.dart';
import '../web_art.dart';
import '../web_fonts.dart';
import '../web_get_app.dart';
import '../web_layout.dart';
import '../web_palette.dart';
import '../web_strings.dart';
import '../web_widgets.dart';

/// Welcome in a wide browser window: the website's landing page, for the
/// sports side of Kuzu Help. A bar over the top, with the headline and a
/// search for grounds (sport and dzongkhag), beside a picture of booking;
/// the sports; the best-rated grounds; why to use it; how it works; the
/// tournaments; the phone apps; for venue owners; questions; a last call;
/// the footer.
/// Grounds and tournaments open for everyone; Get started signs up a player.
class WebWelcomePage extends ConsumerStatefulWidget {
  /// Opens log in.
  final VoidCallback onLogIn;

  /// Opens sign-up, to book grounds.
  final VoidCallback onSignUp;

  /// Opens Register your ground, for someone who runs one (no account needed).
  final VoidCallback onRegisterGround;

  const WebWelcomePage({super.key, required this.onLogIn, required this.onSignUp, required this.onRegisterGround});

  @override
  ConsumerState<WebWelcomePage> createState() => _WebWelcomePageState();
}

class _WebWelcomePageState extends ConsumerState<WebWelcomePage> {
  final _scroll = ScrollController();
  final _heroKey = GlobalKey();
  final _sportsKey = GlobalKey();
  final _howKey = GlobalKey();
  final _appKey = GlobalKey();
  final _venuesKey = GlobalKey();
  final _faqKey = GlobalKey();
  _NavTone _tone = _NavTone.clear;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      final tone = _toneAt(_scroll.offset);
      if (tone != _tone) setState(() => _tone = tone);
    });
  }

  /// Clear at the very top; night glass while the bar is still over the
  /// hero's night; frosted white once past it.
  _NavTone _toneAt(double offset) {
    if (offset <= 8) return _NavTone.clear;
    final hero = _heroKey.currentContext?.findRenderObject();
    final heroBottom = hero is RenderBox && hero.hasSize ? hero.size.height - offset : 0.0;
    return heroBottom > _NavBar.heightOf(context) ? _NavTone.night : _NavTone.light;
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// The grounds, narrowed to [sport] (all of them when null).
  void _grounds([String? sport]) {
    ref.read(sportFilterProvider.notifier).state = sport;
    context.push(Routes.grounds);
  }

  void _tournaments() => context.push(Routes.tournaments);

  /// Downloads the features guide (the website always has its address).
  void _featuresGuide() => LauncherUtils.openLink(ShareLinks.featuresGuide!);

  void _scrollTo(GlobalKey key) {
    final target = key.currentContext;
    if (target != null) {
      Scrollable.ensureVisible(target, duration: const Duration(milliseconds: 650), curve: Curves.easeInOutCubic);
    }
  }

  void _toTop() => _scroll.animateTo(0, duration: const Duration(milliseconds: 650), curve: Curves.easeInOutCubic);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return LayoutBuilder(
      builder: (context, constraints) {
        // Under log in as it fades in, in a wide window, this page is
        // squeezed into the log in form's narrow panel (WebAuthFrame): it's
        // covered then, so it shows only its background rather than a
        // layout made for the whole window. A narrow window (a phone's
        // browser) gets the page in one column.
        final squeezed =
            MediaQuery.sizeOf(context).width >= WebLayout.minWidth && constraints.maxWidth < WebLayout.minWidth;
        if (squeezed) return ColoredBox(color: _pageColor(p));
        return _page(p);
      },
    );
  }

  Widget _page(AppPalette p) {
    return Scaffold(
      backgroundColor: _pageColor(p),
      body: Stack(
        children: [
          Positioned.fill(
            child: SingleChildScrollView(
              // Keeps its place while the page is set aside under log in.
              key: const PageStorageKey('welcome'),
              controller: _scroll,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Hero(key: _heroKey, onSearch: _grounds),
                  _Sports(key: _sportsKey, onSport: _grounds),
                  _PopularGrounds(onAll: () => _grounds()),
                  const _Features(),
                  _HowItWorks(key: _howKey),
                  _Tournaments(onTournaments: _tournaments),
                  _GetTheApp(key: _appKey),
                  _ForVenues(
                    key: _venuesKey,
                    onLogIn: widget.onLogIn,
                    onRegister: widget.onRegisterGround,
                    onFeaturesGuide: _featuresGuide,
                  ),
                  _Faq(key: _faqKey),
                  _Band(onGrounds: () => _grounds(), onSignUp: widget.onSignUp),
                  _Footer(
                    onGrounds: () => _grounds(),
                    onTournaments: _tournaments,
                    onHowItWorks: () => _scrollTo(_howKey),
                    onFaq: () => _scrollTo(_faqKey),
                    onVenues: () => _scrollTo(_venuesKey),
                    onFeaturesGuide: _featuresGuide,
                    onLogIn: widget.onLogIn,
                    onSignUp: widget.onSignUp,
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            child: _NavBar(
              tone: _tone,
              onLogo: _toTop,
              onGrounds: () => _grounds(),
              onTournaments: _tournaments,
              onHowItWorks: () => _scrollTo(_howKey),
              onApp: () => _scrollTo(_appKey),
              onVenues: () => _scrollTo(_venuesKey),
              onFaq: () => _scrollTo(_faqKey),
              onRegister: widget.onRegisterGround,
              onLogIn: widget.onLogIn,
              onGetStarted: widget.onSignUp,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Layout ────────────────────────────────────────────────────────────────

/// The page's width: centred, no wider than [_maxWidth], with room at the
/// sides. [inset]: how far in from the window's edges it already is (inside
/// a night panel), so its content still lines up with the bar's.
class _Section extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final Color? color;
  final double inset;

  const _Section({required this.child, required this.padding, this.color, this.inset = 0});

  static const _maxWidth = 1200.0;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final side = (width >= 1200 ? 40.0 : (_phone(context) ? 20.0 : 32.0)) - inset;
    return DecoratedBox(
      decoration: BoxDecoration(color: color),
      child: Padding(
        padding: padding.add(EdgeInsets.symmetric(horizontal: side)),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _maxWidth),
            // As wide as it may be, so what's in it lines up on the left.
            child: SizedBox(width: double.infinity, child: child),
          ),
        ),
      ),
    );
  }
}

/// A section's title: an [eyebrow] over it, a line of [info] under it, and
/// an optional [action] on the right. [centered] for the sections that
/// stand alone.
class _SectionHead extends StatelessWidget {
  final String? eyebrow;
  final String title;
  final String info;
  final Widget? action;
  final bool centered;

  const _SectionHead({this.eyebrow, required this.title, required this.info, this.action, this.centered = false});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final action = this.action;
    final eyebrow = this.eyebrow;
    final align = centered ? CrossAxisAlignment.center : CrossAxisAlignment.start;
    final textAlign = centered ? TextAlign.center : TextAlign.start;
    final words = Column(
      crossAxisAlignment: align,
      children: [
        if (eyebrow != null) ...[_Eyebrow(eyebrow), const SizedBox(height: 18)],
        Semantics(
          header: true,
          child: Text(title, textAlign: textAlign, style: _titleStyle(context, p.ink)),
        ),
        const SizedBox(height: 14),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Text(
            info,
            textAlign: textAlign,
            style: TextStyle(color: p.muted, fontSize: _phone(context) ? 16 : 17.5, height: 1.6),
          ),
        ),
      ],
    );
    if (action == null) return words;
    // A phone: the link under the words, where there's room for it.
    if (_phone(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [words, const SizedBox(height: 18), action],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [Expanded(child: words), const SizedBox(width: Space.lg), action],
    );
  }
}

/// A section's title, in [color]: large and firm, in the Display cut set a
/// little close; smaller in a narrow window.
TextStyle _titleStyle(BuildContext context, Color color) {
  final size = _phone(context) ? 31.0 : (_narrow(context) ? 38.0 : 44.0);
  return TextStyle(
      color: color,
      fontFamily: WebFonts.display,
      fontSize: size,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.8 * size / 44,
      height: 1.12);
}

/// A short label in capitals over a title, on a pill with a glowing dot: the
/// brand's tint and orange; [onNight], frosted glass and gold, as the hero's.
class _Eyebrow extends StatelessWidget {
  final String label;
  final bool onNight;

  const _Eyebrow(this.label, {this.onNight = false});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final dot = onNight ? WebNight.gold : p.brand;
    return Container(
      padding: const EdgeInsets.fromLTRB(11, 6, 13, 6),
      decoration: BoxDecoration(
        color: onNight ? Colors.white.withValues(alpha: 0.07) : p.brandTint,
        borderRadius: BorderRadius.circular(Radii.pill),
        border: Border.all(color: onNight ? Colors.white.withValues(alpha: 0.14) : p.brand.withValues(alpha: 0.16)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: dot,
              shape: BoxShape.circle,
              boxShadow: [BoxShadow(color: dot.withValues(alpha: 0.7), blurRadius: 8)],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            label.toUpperCase(),
            style: TextStyle(
              color: onNight ? WebNight.gold : p.onBrandTint,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}

/// The page's one background, under every section: a warm off-white, so the
/// white cards on it stand forward. The night panels and the cards give it
/// its rhythm, not bands of colour.
Color _pageColor(AppPalette p) => p.canvas;

/// Is the window roomy enough for two columns side by side, a picture beside words.
bool _roomy(BuildContext context) => MediaQuery.sizeOf(context).width >= 1100;

/// Narrower than a laptop's (a tablet's or a phone's browser): the bar's
/// links go into a menu, and rows of tiles stack.
bool _narrow(BuildContext context) => MediaQuery.sizeOf(context).width < WebLayout.minWidth;

/// A phone's browser: one column, smaller type, tighter margins.
bool _phone(BuildContext context) => MediaQuery.sizeOf(context).width < 640;

// ─── The bar ───────────────────────────────────────────────────────────────

/// How the bar sits on what's under it.
enum _NavTone {
  /// At the top of the page, on the hero's night, with nothing behind.
  clear,

  /// Scrolled, still over the hero: frosted night glass.
  night,

  /// Past the hero: frosted white with a hairline under it.
  light;

  bool get onNight => this != light;
}

/// Across the top, over the hero's night; frosted once the page scrolls
/// ([tone]). Its links are as many as fit ([_NavLinks]), the others in the
/// menu; Register your ground, the last, is the last to go there. In a
/// narrow window they're all in the menu.
class _NavBar extends StatelessWidget {
  final _NavTone tone;
  final VoidCallback onLogo;
  final VoidCallback onGrounds;
  final VoidCallback onTournaments;
  final VoidCallback onHowItWorks;
  final VoidCallback onApp;
  final VoidCallback onVenues;
  final VoidCallback onFaq;
  final VoidCallback onRegister;
  final VoidCallback onLogIn;
  final VoidCallback onGetStarted;

  const _NavBar({
    required this.tone,
    required this.onLogo,
    required this.onGrounds,
    required this.onTournaments,
    required this.onHowItWorks,
    required this.onApp,
    required this.onVenues,
    required this.onFaq,
    required this.onRegister,
    required this.onLogIn,
    required this.onGetStarted,
  });

  /// Lower in a narrow window, where the page has less room under it.
  static double heightOf(BuildContext context) => _narrow(context) ? 64 : 76;

  /// Every link in a sheet, when the bar hasn't room for all of them; with
  /// Get started and Log in in a narrow window, whose bar hasn't them.
  void _openMenu(BuildContext context) {
    final links = [
      (Icons.stadium_outlined, WebStrings.navGrounds, onGrounds),
      (Icons.emoji_events_outlined, AppStrings.tournaments, onTournaments),
      (Icons.route_outlined, WebStrings.navHowItWorks, onHowItWorks),
      (Icons.phone_iphone_rounded, WebStrings.navApp, onApp),
      (Icons.storefront_outlined, WebStrings.navVenues, onVenues),
      (Icons.add_business_outlined, AppStrings.registerGround, onRegister),
      (Icons.help_outline_rounded, WebStrings.navFaq, onFaq),
    ];
    final withGetStarted = _narrow(context);
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheet) {
        final p = sheet.palette;
        void go(VoidCallback action) {
          Navigator.pop(sheet);
          action();
        }

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(Space.md, 0, Space.md, Space.md),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (icon, label, onTap) in links)
                  ListTile(
                    leading: Icon(icon, color: p.brand),
                    title: Text(label),
                    trailing: Icon(Icons.chevron_right_rounded, color: p.muted),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.lg)),
                    onTap: () => go(onTap),
                  ),
                // Here too, for when the bar hasn't room for its switch.
                const _ThemeMenuTile(),
                if (withGetStarted) ...[
                  const SizedBox(height: Space.md),
                  _CtaButton(label: WebStrings.getStarted, onPressed: () => go(onGetStarted)),
                  const SizedBox(height: Space.xs),
                  TextButton(
                    style: TextButton.styleFrom(foregroundColor: p.ink, minimumSize: const Size.fromHeight(48)),
                    onPressed: () => go(onLogIn),
                    child: const Text(AppStrings.logIn),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final roomy = _roomy(context);
    final narrow = _narrow(context);
    final night = tone.onNight;
    final menu = IconButton(
      tooltip: WebStrings.menu,
      style: IconButton.styleFrom(
        foregroundColor: night ? WebNight.ink : p.ink,
        backgroundColor: night ? Colors.white.withValues(alpha: 0.10) : p.surfaceSunken,
        shape: const CircleBorder(),
      ),
      icon: const Icon(Icons.menu_rounded, size: 22),
      onPressed: () => _openMenu(context),
    );
    final bar = AnimatedContainer(
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOut,
      height: heightOf(context),
      decoration: BoxDecoration(
        color: switch (tone) {
          _NavTone.clear => Colors.transparent,
          _NavTone.night => WebNight.middle.withValues(alpha: 0.72),
          _NavTone.light => p.surface.withValues(alpha: 0.82),
        },
        border: Border(
          bottom: BorderSide(
            color: switch (tone) {
              _NavTone.clear => Colors.transparent,
              _NavTone.night => WebNight.line,
              _NavTone.light => p.line,
            },
          ),
        ),
        boxShadow: [
          if (tone == _NavTone.light)
            BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 24, offset: const Offset(0, 6)),
        ],
      ),
      child: _Section(
        padding: EdgeInsets.zero,
        child: Row(
          children: [
            WebLogo(onTap: onLogo, onNight: night, size: narrow ? 30 : 34),
            if (narrow)
              const Spacer()
            else
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(left: roomy ? 44 : 24, right: Space.xs),
                  child: _NavLinks(
                    onNight: night,
                    menu: menu,
                    // Light or dark, before logging in too.
                    trailing: ThemeToggleButton(
                      color: night ? WebNight.ink : p.ink,
                      background: night ? Colors.white.withValues(alpha: 0.10) : p.surfaceSunken,
                    ),
                    links: [
                      (WebStrings.navGrounds, onGrounds),
                      (AppStrings.tournaments, onTournaments),
                      (WebStrings.navHowItWorks, onHowItWorks),
                      (WebStrings.navApp, onApp),
                      (WebStrings.navVenues, onVenues),
                      (WebStrings.navFaq, onFaq),
                      (AppStrings.registerGround, onRegister),
                    ],
                    // Into the menu first when not all fit; Register your
                    // ground, the last of the links, goes last. The light
                    // or dark switch (null) gives way before the grounds
                    // and tournaments, by when the menu, which has it, shows.
                    dropFirst: const [
                      WebStrings.navVenues,
                      WebStrings.navApp,
                      WebStrings.navHowItWorks,
                      WebStrings.navFaq,
                      null,
                      AppStrings.tournaments,
                      WebStrings.navGrounds,
                    ],
                  ),
                ),
              ),
            TextButton(
              style: TextButton.styleFrom(
                foregroundColor: night ? WebNight.ink : p.ink,
                overlayColor: night ? Colors.white : null,
                padding: EdgeInsets.symmetric(horizontal: narrow ? 12 : 16),
              ),
              onPressed: onLogIn,
              child: const Text(AppStrings.logIn),
            ),
            const SizedBox(width: Space.xs),
            if (narrow) menu else _CtaButton(label: WebStrings.getStarted, compact: true, onPressed: onGetStarted),
          ],
        ),
      ),
    );
    if (tone == _NavTone.clear) return bar;
    return ClipRect(
      child: BackdropFilter(filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18), child: bar),
    );
  }
}

/// Light or dark, in the bar's menu: what a tap changes to, at once (the
/// sheet stays, in the new colours).
class _ThemeMenuTile extends ConsumerWidget {
  const _ThemeMenuTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final dark = ref.watch(themeModeProvider) == ThemeMode.dark;
    return ListTile(
      leading: Icon(dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined, color: p.brand),
      title: Text(AppStrings.switchTheme(toDark: !dark)),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.lg)),
      onTap: () => ref.read(themeModeProvider.notifier).setDark(!dark),
    );
  }
}

/// The bar's [links], in their order, as many as fit its width in the text
/// as it's drawn (the browser's text size, and the font it has so far);
/// the others go, [dropFirst]'s first, then from the end, and [menu] after
/// them has every link. So the bar never runs out of room. [trailing] (the
/// light or dark switch) comes after the links while it fits; it gives way
/// where [dropFirst] has null, and always before the last link.
class _NavLinks extends StatelessWidget {
  final List<(String, VoidCallback)> links;
  final List<String?> dropFirst;
  final bool onNight;
  final Widget menu;
  final Widget? trailing;

  const _NavLinks({
    required this.links,
    required this.dropFirst,
    required this.onNight,
    required this.menu,
    this.trailing,
  });

  static const _menuWidth = 48.0 + Space.xs; // an IconButton, after a gap
  static const _trailingWidth = _menuWidth; // the same

  @override
  Widget build(BuildContext context) {
    final style = DefaultTextStyle.of(context).style.merge(_NavLink.textStyle);
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    final widths = {
      for (final (label, _) in links)
        label: (TextPainter(
                  text: TextSpan(text: label, style: style),
                  textScaler: scaler,
                  textDirection: direction,
                  maxLines: 1,
                )..layout())
                .width
                .ceilToDouble() +
            _NavLink.around,
    };
    return LayoutBuilder(
      builder: (context, constraints) {
        final shown = [...links];
        final trailing = this.trailing;
        var withTrailing = trailing != null;
        double needed() =>
            shown.fold(0.0, (sum, link) => sum + widths[link.$1]!) +
            (shown.length < links.length ? _menuWidth : 0) +
            (withTrailing ? _trailingWidth : 0);
        for (final label in dropFirst) {
          if (needed() <= constraints.maxWidth) break;
          if (label == null) {
            withTrailing = false;
          } else {
            shown.removeWhere((link) => link.$1 == label);
          }
        }
        if (needed() > constraints.maxWidth) withTrailing = false;
        while (shown.isNotEmpty && needed() > constraints.maxWidth) {
          shown.removeLast();
        }
        return Row(
          children: [
            for (final (label, onTap) in shown) _NavLink(label: label, onNight: onNight, onTap: onTap),
            if (withTrailing && trailing != null) ...[const SizedBox(width: Space.xs), trailing],
            if (shown.length < links.length) ...[const SizedBox(width: Space.xs), menu],
          ],
        );
      },
    );
  }
}

class _NavLink extends StatefulWidget {
  final String label;
  final bool onNight;
  final VoidCallback onTap;

  const _NavLink({required this.label, required this.onNight, required this.onTap});

  /// Its label's look, besides colour; and how much wider it is than the
  /// label (its padding and margin), for [_NavLinks] to measure it.
  static const textStyle = TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5);
  static const around = 2 * (14.0 + 2);

  @override
  State<_NavLink> createState() => _NavLinkState();
}

class _NavLinkState extends State<_NavLink> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final night = widget.onNight;
    return Semantics(
      button: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            margin: const EdgeInsets.symmetric(horizontal: 2),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: _hovered ? (night ? Colors.white.withValues(alpha: 0.08) : p.brandTint) : Colors.transparent,
              borderRadius: BorderRadius.circular(Radii.pill),
            ),
            child: Text(
              widget.label,
              maxLines: 1,
              style: _NavLink.textStyle.copyWith(
                color: night
                    ? (_hovered ? WebNight.ink : WebNight.inkSoft.withValues(alpha: 0.78))
                    : (_hovered ? p.onBrandTint : p.inkSoft),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The page's main button: the brand's orange catching the light at its
/// top, lifting a little under the pointer. [compact] for the bar. [light]:
/// white with the night's ink, for the night panels' second choice.
class _CtaButton extends StatefulWidget {
  final String label;
  final IconData? icon;
  final bool compact;
  final bool light;
  final VoidCallback onPressed;

  const _CtaButton({
    required this.label,
    required this.onPressed,
    this.icon,
    this.compact = false,
    this.light = false,
  });

  @override
  State<_CtaButton> createState() => _CtaButtonState();
}

class _CtaButtonState extends State<_CtaButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final light = widget.light;
    final icon = widget.icon;
    final radius = BorderRadius.circular(widget.compact ? Radii.pill : 16);
    final foreground = light ? WebNight.middle : Colors.white;
    return Semantics(
      button: true,
      label: widget.label,
      excludeSemantics: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onTap: widget.onPressed,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            height: widget.compact ? 42 : 56,
            padding: EdgeInsets.symmetric(horizontal: widget.compact ? 20 : 26),
            transform: Matrix4.translationValues(0, _hovered ? -1.5 : 0, 0),
            decoration: BoxDecoration(
              borderRadius: radius,
              color: light ? Colors.white : null,
              gradient: light
                  ? null
                  : LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: _hovered
                          ? [const Color(0xFFF08A3A), p.isDark ? const Color(0xFFD9661F) : const Color(0xFFC9520D)]
                          : [const Color(0xFFE8782A), p.isDark ? const Color(0xFFC85A16) : const Color(0xFFB94A0B)],
                    ),
              border: Border.all(color: Colors.white.withValues(alpha: light ? 0 : 0.14)),
              boxShadow: [
                BoxShadow(
                  color: (light ? Colors.black : WebNight.flame).withValues(alpha: _hovered ? 0.26 : 0.14),
                  blurRadius: _hovered ? 20 : 10,
                  offset: Offset(0, _hovered ? 8 : 3),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  widget.label,
                  style: TextStyle(
                    color: foreground,
                    fontSize: widget.compact ? 14.5 : 15.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.1,
                  ),
                ),
                if (icon != null) ...[
                  AnimatedPadding(
                    duration: const Duration(milliseconds: 200),
                    padding: EdgeInsets.only(left: _hovered ? 12 : 9),
                    child: Icon(icon, size: 19, color: foreground),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─── The top ───────────────────────────────────────────────────────────────

/// How far the night panels sit in from the window's edges.
const _panelInset = 12.0;

/// The panels' corners.
const _panelRadius = BorderRadius.all(Radius.circular(32));

/// The headline, what the website is for and the search for grounds, on
/// the night (WebNightPanel), inset from the window's edges with a pitch's
/// lines lying away into the distance, beside a picture of booking.
class _Hero extends StatelessWidget {
  final ValueChanged<String?> onSearch;

  const _Hero({super.key, required this.onSearch});

  @override
  Widget build(BuildContext context) {
    final large = MediaQuery.sizeOf(context).width >= 1240;
    final roomy = _roomy(context);
    final phone = _phone(context);
    final headline = large ? 74.0 : (roomy ? 62.0 : (phone ? 42.0 : 56.0));

    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _Reveal(delay: 0, child: _HeroPill()),
        SizedBox(height: phone ? 22 : 28),
        _Reveal(delay: 80, child: WebHeadline(AppStrings.welcomeTitle, size: headline, onNight: true)),
        SizedBox(height: phone ? 18 : 24),
        _Reveal(
          delay: 160,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 540),
            child: Text(
              WebStrings.heroInfo,
              style: TextStyle(
                color: WebNight.muted,
                fontSize: phone ? 16.5 : 19,
                height: 1.6,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ),
        SizedBox(height: phone ? 28 : 40),
        _Reveal(
          delay: 240,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 660),
            child: _SearchBar(onSearch: onSearch),
          ),
        ),
        const SizedBox(height: 28),
        const _Reveal(
          delay: 320,
          child: Wrap(
            spacing: 26,
            runSpacing: 10,
            children: [
              _HeroPoint(WebStrings.noAccountToBrowse),
              _HeroPoint(WebStrings.verifiedVenues),
              _HeroPoint(WebStrings.realReviews),
            ],
          ),
        ),
      ],
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(_panelInset, _panelInset, _panelInset, 0),
      child: WebNightPanel(
          borderRadius: _panelRadius,
          glow: const Alignment(0.55, -0.75),
          art: const [Positioned.fill(child: _HeroBackdrop())],
          child: _Section(
            inset: _panelInset,
            padding: EdgeInsets.fromLTRB(
              0,
              _NavBar.heightOf(context) + (roomy ? 60 : (phone ? 24 : 48)),
              0,
              roomy ? 104 : (phone ? 48 : 84),
            ),
            child: roomy
                ? Row(
                    children: [
                      Expanded(flex: 11, child: words),
                      const SizedBox(width: 56),
                      const Expanded(
                        flex: 9,
                        child: _Reveal(delay: 220, child: WebAppPicture(height: 540, onNight: true)),
                      ),
                    ],
                  )
                : words,
          ),
      ),
    );
  }
}

/// Behind a night panel's words, its night coming alive, lightly: [layers]
/// drawn on the clock of a [_backdropLoop]-second loop, or at rest (null)
/// when the system asks for less motion. It rests while scrolled out of
/// sight, keeps out of the pointer's and screen readers' way, and is its own
/// layer, so nothing over it is redrawn as it moves.
class _NightBackdrop extends StatelessWidget {
  final List<Widget> Function(Animation<double>? clock) layers;

  const _NightBackdrop({required this.layers});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: WebLoop(
            seconds: _backdropLoop,
            builder: (context, clock) => Stack(children: layers(clock)),
          ),
        ),
      ),
    );
  }
}

/// The hero's: its two lights drifting slowly about, a floodlight passing to
/// and fro over the pitch lying away into the distance as bookings land on
/// it, and a few embers rising; the pitch fading into the night at the foot.
class _HeroBackdrop extends StatelessWidget {
  const _HeroBackdrop();

  /// Where on the pitch the bookings land, in turn, left and right: on the
  /// open ground under and beside the picture of booking, above most of the
  /// fade at the foot.
  static const _bookings = [Offset(0.3, 0.3), Offset(0.62, 0.38), Offset(0.2, 0.34), Offset(0.72, 0.33), Offset(0.45, 0.32)];

  @override
  Widget build(BuildContext context) {
    return _NightBackdrop(
      layers: (clock) => [
        Positioned.fill(child: CustomPaint(painter: _DriftingLightsPainter(clock))),
        Positioned(
          right: -160,
          bottom: -230,
          width: 1040,
          height: 600,
          child: Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.0011)
              ..rotateX(0.98)
              ..rotateZ(-0.12),
            child: _LitCourt(clock: clock, alpha: 0.075, lit: 0.22, strokeWidth: 2.4, every: 4, bookings: _bookings),
          ),
        ),
        if (clock != null) Positioned.fill(child: CustomPaint(painter: _EmbersPainter(clock))),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: 160,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [WebNight.bottom.withValues(alpha: 0), WebNight.bottom.withValues(alpha: 0.85)],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The tournaments': the lights drifting, and embers rising as over a final.
class _TournamentsBackdrop extends StatelessWidget {
  const _TournamentsBackdrop();

  @override
  Widget build(BuildContext context) {
    return _NightBackdrop(
      layers: (clock) => [
        Positioned.fill(child: CustomPaint(painter: _DriftingLightsPainter(clock))),
        if (clock != null) Positioned.fill(child: CustomPaint(painter: _EmbersPainter(clock))),
      ],
    );
  }
}

/// The last call's: the lights drifting, and its court on the right lit by
/// a passing floodlight, with bookings landing on it.
class _BandBackdrop extends StatelessWidget {
  const _BandBackdrop();

  static const _bookings = [Offset(0.3, 0.35), Offset(0.7, 0.62), Offset(0.55, 0.24), Offset(0.22, 0.7)];

  @override
  Widget build(BuildContext context) {
    return _NightBackdrop(
      layers: (clock) => [
        Positioned.fill(child: CustomPaint(painter: _DriftingLightsPainter(clock))),
        Positioned(
          right: -30,
          top: 28,
          bottom: 28,
          width: 440,
          child: _LitCourt(clock: clock, alpha: 0.12, lit: 0.3, strokeWidth: 1.6, every: 6, bookings: _bookings),
        ),
      ],
    );
  }
}

/// A night panel's backdrop comes round every this many seconds: each of
/// its movements' cycles divides it, so there's no seam where it starts again.
const _backdropLoop = 240;

/// A swing of [period] seconds at [s] seconds, -1 to 1, [phase] of the way in.
double _wave(double s, double period, [double phase = 0]) => math.sin(2 * math.pi * (s / period + phase));

/// A pitch's lines in white at [alpha], with, on [clock]: a floodlight
/// passing to and fro along them every 20 s, bringing them up to [lit] in a
/// soft round patch; and every [every] seconds a booking landing on it, at
/// each of [bookings] (fractions of its size) in turn. The lines alone at rest.
class _LitCourt extends StatelessWidget {
  final Animation<double>? clock;
  final double alpha;
  final double lit;
  final double strokeWidth;
  final int every;
  final List<Offset> bookings;

  const _LitCourt({
    required this.clock,
    required this.alpha,
    required this.lit,
    required this.strokeWidth,
    required this.every,
    required this.bookings,
  });

  @override
  Widget build(BuildContext context) {
    final clock = this.clock;
    return Stack(
      fit: StackFit.expand,
      children: [
        CourtLines(color: Colors.white.withValues(alpha: alpha), strokeWidth: strokeWidth),
        if (clock != null) ...[
          AnimatedBuilder(
            animation: clock,
            builder: (context, lines) {
              final s = clock.value;
              final spot = Alignment(0.95 * _wave(s, 20), 0.3 * _wave(s, 30));
              return ShaderMask(
                blendMode: BlendMode.dstIn,
                shaderCallback: (bounds) => RadialGradient(
                  center: spot,
                  radius: 0.34,
                  colors: const [Colors.white, Color(0x00FFFFFF)],
                ).createShader(bounds),
                child: lines,
              );
            },
            child: CourtLines(color: Colors.white.withValues(alpha: lit), strokeWidth: strokeWidth),
          ),
          CustomPaint(painter: _BookingsPainter(clock, every: every, at: bookings, strokeWidth: strokeWidth)),
        ],
      ],
    );
  }
}

/// A booking landing on a court every [every] seconds, at each of [at] in
/// turn: a gold light coming up there, and two rings spreading out from it
/// as it fades. [strokeWidth]: the court's lines', which it's sized to.
class _BookingsPainter extends CustomPainter {
  final Animation<double> clock;
  final int every;
  final List<Offset> at;
  final double strokeWidth;

  _BookingsPainter(this.clock, {required this.every, required this.at, required this.strokeWidth})
      : super(repaint: clock);

  /// How long each shows, in seconds: less than [every], so one is gone
  /// before the next.
  static const _shows = 2.8;

  @override
  void paint(Canvas canvas, Size size) {
    final s = clock.value;
    final n = s ~/ every;
    final t = (s - n * every) / _shows; // 0 → 1 as it shows
    if (t >= 1) return;
    final where = at[n % at.length];
    final center = Offset(where.dx * size.width, where.dy * size.height);
    // Up quickly, then fading as the rings spread.
    final light = t < 0.12 ? t / 0.12 : 1 - (t - 0.12) / 0.88;
    canvas.drawCircle(
      center,
      strokeWidth * 6,
      Paint()
        ..color = WebNight.gold.withValues(alpha: 0.3 * light)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, strokeWidth * 4),
    );
    canvas.drawCircle(center, strokeWidth * 1.6, Paint()..color = WebNight.goldLight.withValues(alpha: 0.85 * light));
    for (final delay in const [0.0, 0.22]) {
      final r = ((t - delay) / (1 - delay)).clamp(0.0, 1.0);
      if (r <= 0) continue;
      canvas.drawCircle(
        center,
        strokeWidth * (3 + 24 * Curves.easeOutCubic.transform(r)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth * 0.8
          ..color = WebNight.goldLight.withValues(alpha: 0.45 * (1 - r)),
      );
    }
  }

  @override
  bool shouldRepaint(_BookingsPainter oldDelegate) =>
      oldDelegate.clock != clock ||
      oldDelegate.every != every ||
      oldDelegate.at != at ||
      oldDelegate.strokeWidth != strokeWidth;
}

/// Under the night's own lights: an ember one wandering high on the right,
/// brightening and dimming a little, and a gold one, slower, low on the
/// left. Where they start, at rest.
class _DriftingLightsPainter extends CustomPainter {
  final Animation<double>? clock;

  _DriftingLightsPainter(this.clock) : super(repaint: clock);

  @override
  void paint(Canvas canvas, Size size) {
    final s = clock?.value ?? 0;
    final rect = Offset.zero & size;
    void light(Alignment at, double radius, Color color) {
      final shader = RadialGradient(colors: [color, color.withValues(alpha: 0)])
          .createShader(Rect.fromCircle(center: at.alongSize(size), radius: radius));
      canvas.drawRect(rect, Paint()..shader = shader);
    }

    final longest = size.longestSide;
    light(
      Alignment(0.45 + 0.25 * _wave(s, 40), -0.45 + 0.2 * _wave(s, 24, 0.2)),
      longest * 0.42,
      WebNight.ember.withValues(alpha: 0.10 * (0.8 + 0.2 * _wave(s, 20))),
    );
    light(
      Alignment(-0.6 + 0.2 * _wave(s, 48, 0.3), 0.3 + 0.2 * _wave(s, 30, 0.6)),
      longest * 0.34,
      WebNight.gold.withValues(alpha: 0.06),
    );
  }

  @override
  bool shouldRepaint(_DriftingLightsPainter oldDelegate) => oldDelegate.clock != clock;
}

/// A few faint embers rising slowly through the night, swaying a little,
/// fading in at the bottom and out by the top; half as many in a narrow
/// window.
class _EmbersPainter extends CustomPainter {
  final Animation<double> clock;

  _EmbersPainter(this.clock) : super(repaint: clock);

  static final _embers = _Ember.scatter(18);

  @override
  void paint(Canvas canvas, Size size) {
    final s = clock.value;
    final count = size.width >= 1100 ? _embers.length : _embers.length ~/ 2;
    for (final e in _embers.take(count)) {
      final rise = (s / e.seconds + e.phase) % 1; // 0 below the bottom → 1 above the top
      final alpha = e.alpha * math.sin(math.pi * rise);
      final at = Offset(
        e.x * size.width + e.sway * math.sin(2 * math.pi * (rise * e.swings + e.phase)),
        size.height * (1.04 - 1.1 * rise),
      );
      canvas.drawCircle(
        at,
        e.size * 3,
        Paint()
          ..color = e.color.withValues(alpha: alpha * 0.35)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, e.size * 2),
      );
      canvas.drawCircle(at, e.size, Paint()..color = e.color.withValues(alpha: alpha));
    }
  }

  @override
  bool shouldRepaint(_EmbersPainter oldDelegate) => oldDelegate.clock != clock;
}

/// One ember: where across it rises ([x], of the width), how long it takes
/// ([seconds], dividing [_backdropLoop]), how far in it starts ([phase]),
/// how wide ([sway] points) and how often ([swings] a rise) it sways, and
/// its [size], [alpha] at its brightest and [color].
class _Ember {
  final double x;
  final int seconds;
  final double phase;
  final double sway;
  final int swings;
  final double size;
  final double alpha;
  final Color color;

  const _Ember({
    required this.x,
    required this.seconds,
    required this.phase,
    required this.sway,
    required this.swings,
    required this.size,
    required this.alpha,
    required this.color,
  });

  /// [count] of them, the same each time the page opens.
  static List<_Ember> scatter(int count) {
    final random = math.Random(7);
    double between(double low, double high) => low + (high - low) * random.nextDouble();
    const seconds = [30, 40, 48, 60];
    const colors = [WebNight.gold, WebNight.goldLight, WebNight.ember];
    return List.generate(
      count,
      (_) => _Ember(
        x: between(0.03, 0.97),
        seconds: seconds[random.nextInt(seconds.length)],
        phase: random.nextDouble(),
        sway: between(6, 18),
        swings: 1 + random.nextInt(2),
        size: between(0.9, 2.1),
        alpha: between(0.18, 0.42),
        color: colors[random.nextInt(colors.length)],
      ),
    );
  }
}

/// A soft round light of [color], fading out at its edge.
class _Glow extends StatelessWidget {
  final double size;
  final Color color;

  const _Glow({required this.size, required this.color});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(colors: [color, color.withValues(alpha: 0)]),
        ),
      ),
    );
  }
}

/// Over the headline, on frosted glass: a glowing light and where the
/// website is for.
class _HeroPill extends StatelessWidget {
  const _HeroPill();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 16, 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(Radii.pill),
        border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: WebNight.gold,
              shape: BoxShape.circle,
              boxShadow: [BoxShadow(color: WebNight.gold.withValues(alpha: 0.8), blurRadius: 10)],
            ),
          ),
          const SizedBox(width: 10),
          const Text(
            WebStrings.eyebrow,
            style: TextStyle(color: WebNight.inkSoft, fontSize: 13.5, fontWeight: FontWeight.w600, letterSpacing: 0.1),
          ),
        ],
      ),
    );
  }
}

/// A tick and why to trust it, under the search.
class _HeroPoint extends StatelessWidget {
  final String label;

  const _HeroPoint(this.label);

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 20,
          height: 20,
          decoration: BoxDecoration(shape: BoxShape.circle, color: WebNight.gold.withValues(alpha: 0.16)),
          child: const Icon(Icons.check_rounded, size: 13, color: WebNight.goldLight),
        ),
        const SizedBox(width: 9),
        Text(label, style: const TextStyle(color: WebNight.inkSoft, fontSize: 14.5, fontWeight: FontWeight.w600)),
      ],
    );
  }
}

/// The search for grounds: which sport, which dzongkhag (the choice the
/// grounds' list uses too), and Find grounds.
class _SearchBar extends ConsumerStatefulWidget {
  final ValueChanged<String?> onSearch;

  const _SearchBar({required this.onSearch});

  @override
  ConsumerState<_SearchBar> createState() => _SearchBarState();
}

class _SearchBarState extends ConsumerState<_SearchBar> {
  static const _allSports = ''; // a menu item can't hold null
  String _sport = _allSports;

  static String _areaLabel(String dzongkhag) => dzongkhag == kAllDzongkhags ? AppStrings.allDzongkhags : dzongkhag;

  Future<void> _chooseArea(String? selected) async {
    final choice = await showChoiceSheet<String>(
      context,
      title: AppStrings.chooseArea,
      options: areaChoices,
      selected: selected,
      labelOf: _areaLabel,
      searchHint: AppStrings.searchDzongkhags,
      searchTermsOf: (d) => d == kAllDzongkhags ? const [] : dzongkhagSearchTerms(d),
      unavailableOf: (d) => dzongkhagIsOpen(d) ? null : AppStrings.dzongkhagComingSoon,
    );
    if (choice != null) ref.read(selectedDzongkhagProvider.notifier).select(choice);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final area = ref.watch(selectedDzongkhagProvider).valueOrNull;
    final sports = [_allSports, Sport.futsal, Sport.football, Sport.basketball, Sport.badminton];
    String sportLabel(String sport) => sport == _allSports ? AppStrings.allSports : AppStrings.sportLabel(sport);
    // A phone: the two choices one over the other, Find grounds across under them.
    final phone = _phone(context);

    final sportField = PopupMenuButton<String>(
      tooltip: '',
      position: PopupMenuPosition.under,
      offset: const Offset(0, 10),
      constraints: const BoxConstraints(minWidth: 220),
      onSelected: (sport) => setState(() => _sport = sport),
      itemBuilder: (context) => [
        for (final sport in sports)
          PopupMenuItem(
            value: sport,
            height: 44,
            child: Row(
              children: [
                Icon(sport == _allSports ? anySportIcon : sportIcon(sport), size: 19, color: p.brand),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(sportLabel(sport),
                      style: TextStyle(
                          color: p.ink,
                          fontWeight: sport == _sport ? FontWeight.w700 : FontWeight.w500,
                          fontSize: 14.5)),
                ),
                if (sport == _sport) Icon(Icons.check_rounded, size: 18, color: p.brand),
              ],
            ),
          ),
      ],
      child: _SearchField(
        label: WebStrings.sport,
        icon: _sport == _allSports ? anySportIcon : sportIcon(_sport),
        value: sportLabel(_sport),
      ),
    );
    final whereField = _SearchField(
      label: WebStrings.where,
      icon: Icons.location_on_outlined,
      value: area == null ? '…' : _areaLabel(area),
      onTap: area == null ? null : () => _chooseArea(area),
    );
    final find = FilledButton.icon(
      style: FilledButton.styleFrom(
        minimumSize: phone ? const Size.fromHeight(54) : const Size(0, 60),
        padding: const EdgeInsets.symmetric(horizontal: 26),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
      ),
      icon: const Icon(Icons.search_rounded, size: 21),
      label: const Text(WebStrings.findGrounds),
      onPressed: () => widget.onSearch(_sport == _allSports ? null : _sport),
    );

    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: p.line),
        boxShadow: [
          BoxShadow(
              color: p.heading.withValues(alpha: p.isDark ? 0.3 : 0.10), blurRadius: 44, offset: const Offset(0, 18)),
          BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 6, offset: const Offset(0, 2)),
        ],
      ),
      child: phone
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                sportField,
                Divider(height: 1, thickness: 1, indent: 12, endIndent: 12, color: p.line),
                whereField,
                const SizedBox(height: 8),
                find,
              ],
            )
          : IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: sportField),
                  VerticalDivider(width: 1, thickness: 1, indent: 12, endIndent: 12, color: p.line),
                  Expanded(child: whereField),
                  const SizedBox(width: 8),
                  find,
                ],
              ),
            ),
    );
  }
}

/// One part of the search: what it asks ([label]) over what's chosen.
/// [onTap] null: it opens nothing itself (a menu around it does).
class _SearchField extends StatefulWidget {
  final String label;
  final IconData icon;
  final String value;
  final VoidCallback? onTap;

  const _SearchField({required this.label, required this.icon, required this.value, this.onTap});

  @override
  State<_SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<_SearchField> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final field = AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
      decoration: BoxDecoration(
        color: _hovered ? p.surfaceSunken : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            widget.label.toUpperCase(),
            style: TextStyle(color: p.muted, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Icon(widget.icon, size: 18, color: p.brand),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  widget.value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: p.ink, fontSize: 15.5, fontWeight: FontWeight.w700),
                ),
              ),
              Icon(Icons.expand_more_rounded, size: 20, color: p.muted),
            ],
          ),
        ],
      ),
    );
    final onTap = widget.onTap;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: onTap == null
          ? field
          : Semantics(
              button: true,
              label: '${widget.label}: ${widget.value}',
              excludeSemantics: true,
              child: GestureDetector(onTap: onTap, child: field),
            ),
    );
  }
}

// ─── Sports ────────────────────────────────────────────────────────────────

const _sports = [Sport.futsal, Sport.football, Sport.basketball, Sport.badminton];

/// The four sports, each a card with its court's lines and how many grounds
/// have it, opening the grounds for it.
class _Sports extends ConsumerWidget {
  final ValueChanged<String?> onSport;

  const _Sports({super.key, required this.onSport});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final venues = ref.watch(venuesProvider).valueOrNull;
    int? countOf(String sport) => venues?.where((v) => v.sports.contains(sport)).length;
    final phone = _phone(context);
    final gap = phone ? 12.0 : 20.0;

    return _Section(
      color: _pageColor(p),
      padding: phone ? const EdgeInsets.fromLTRB(0, 64, 0, 36) : const EdgeInsets.fromLTRB(0, 104, 0, 56),
      child: _InView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _SectionHead(
              eyebrow: WebStrings.sportsEyebrow,
              title: WebStrings.browseBySport,
              info: WebStrings.browseBySportInfo,
              action: _ArrowLink(label: WebStrings.viewAllGrounds, onTap: () => onSport(null)),
            ),
            SizedBox(height: phone ? 28 : 48),
            LayoutBuilder(
              builder: (context, constraints) {
                final perRow = constraints.maxWidth >= 880 ? 4 : 2;
                final cards = [
                  for (final sport in _sports)
                    _SportCard(sport: sport, count: countOf(sport), onTap: () => onSport(sport)),
                ];
                return Column(
                  children: [
                    for (var start = 0; start < cards.length; start += perRow) ...[
                      if (start > 0) SizedBox(height: gap),
                      Row(
                        children: [
                          for (final (i, card) in cards.skip(start).take(perRow).indexed) ...[
                            if (i > 0) SizedBox(width: gap),
                            Expanded(child: card),
                          ],
                        ],
                      ),
                    ],
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// One sport: its court floodlit at night (_FloodlitCourt) filling the card,
/// with its name and how many grounds have it over the dark at its foot.
/// Under the pointer the card lifts and the lights come up.
class _SportCard extends StatefulWidget {
  final String sport;
  final int? count;
  final VoidCallback onTap;

  const _SportCard({required this.sport, required this.count, required this.onTap});

  @override
  State<_SportCard> createState() => _SportCardState();
}

class _SportCardState extends State<_SportCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final sport = widget.sport;
    final count = widget.count;
    final phone = _phone(context);
    final tone = _CourtTone.of(sport);
    const radius = BorderRadius.all(Radius.circular(24));

    return Semantics(
      button: true,
      label: AppStrings.sportGrounds(sport),
      excludeSemantics: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: _hovered ? 1 : 0),
            duration: const Duration(milliseconds: 320),
            curve: Curves.easeOutCubic,
            builder: (context, t, _) => Transform.translate(
              offset: Offset(0, -6 * t),
              child: Container(
                height: phone ? 188 : 300,
                decoration: BoxDecoration(
                  borderRadius: radius,
                  boxShadow: [
                    ...webShadow(p, lifted: _hovered),
                    // The court's own light, spilling under it.
                    BoxShadow(
                      color: tone.light.withValues(alpha: 0.22 * t),
                      blurRadius: 36,
                      offset: const Offset(0, 16),
                    ),
                  ],
                ),
                foregroundDecoration: BoxDecoration(
                  borderRadius: radius,
                  border: Border.all(color: Colors.white.withValues(alpha: 0.08 + 0.08 * t)),
                ),
                child: ClipRRect(
                  borderRadius: radius,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      _FloodlitCourt(
                        sport: sport,
                        light: t,
                        court: phone
                            ? const EdgeInsets.fromLTRB(16, 18, 16, 66)
                            : const EdgeInsets.fromLTRB(26, 40, 26, 96),
                      ),
                      // The dark at its foot, under the words.
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        height: phone ? 96 : 140,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [tone.night.last.withValues(alpha: 0), tone.night.last.withValues(alpha: 0.92)],
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        left: phone ? 14 : 22,
                        right: phone ? 12 : 18,
                        bottom: phone ? 14 : 20,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    AppStrings.sportLabel(sport),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: WebNight.ink,
                                      fontFamily: WebFonts.display,
                                      fontSize: phone ? 18 : 23,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -0.4,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    count != null && count > 0 ? WebStrings.groundCount(count) : WebStrings.seeGrounds,
                                    style: TextStyle(
                                      color: WebNight.inkSoft.withValues(alpha: 0.72),
                                      fontSize: phone ? 13 : 14,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            // Frosted glass at rest; the brand's orange under the pointer.
                            Container(
                              width: phone ? 30 : 38,
                              height: phone ? 30 : 38,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: Color.lerp(Colors.white.withValues(alpha: 0.12), WebNight.ember, t),
                                border: Border.all(color: Colors.white.withValues(alpha: 0.18 * (1 - t))),
                              ),
                              child: Transform.rotate(
                                angle: -0.785 * (1 - t), // ↗ at rest, → under the pointer
                                child: Icon(Icons.arrow_forward_rounded, size: phone ? 16 : 18, color: Colors.white),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The colours of a sport's court under floodlights: the [night] around it,
/// top to bottom, and the [light] its lamps cast. Each in the colour it's
/// played on, kept deep so they sit with the brand's night: futsal's indoor
/// blue, football's turf, badminton's green, and basketball's hardwood in
/// the brand's own ember.
class _CourtTone {
  final List<Color> night;
  final Color light;

  const _CourtTone(this.night, this.light);

  static _CourtTone of(String sport) => switch (sport) {
        Sport.futsal => const _CourtTone([Color(0xFF1D2858), Color(0xFF0F1534), Color(0xFF070A1D)], Color(0xFF7E9BFF)),
        Sport.football => const _CourtTone([Color(0xFF15462D), Color(0xFF0B2819), Color(0xFF05150D)], Color(0xFF6CD49A)),
        Sport.badminton => const _CourtTone([Color(0xFF114243), Color(0xFF092627), Color(0xFF041415)], Color(0xFF5ED6CB)),
        _ => const _CourtTone([WebNight.top, WebNight.middle, WebNight.bottom], WebNight.ember),
      };
}

/// A sport's court at night, seen from the stands: its lines in the
/// floodlights' warm white, lying away into the dark, lit from above, in its
/// own colours (_CourtTone). [court]: where it lies in the box. [light], 0
/// to 1: the lights coming up. Decoration only.
class _FloodlitCourt extends StatelessWidget {
  final String sport;
  final double light;
  final EdgeInsets court;

  const _FloodlitCourt({required this.sport, required this.light, required this.court});

  @override
  Widget build(BuildContext context) {
    final tone = _CourtTone.of(sport);
    return Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: tone.night,
              stops: const [0, 0.5, 1],
            ),
          ),
        ),
        // The floodlights, from above.
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(0, -1.2),
              radius: 1.25,
              colors: [tone.light.withValues(alpha: 0.30 + 0.16 * light), tone.light.withValues(alpha: 0)],
            ),
          ),
        ),
        Positioned(
          left: court.left,
          right: court.right,
          top: court.top,
          bottom: court.bottom,
          child: Transform.scale(
            scale: 1 + 0.05 * light,
            child: Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()
                ..setEntry(3, 2, 0.0018)
                ..rotateX(0.82),
              child: DecoratedBox(
                // The court's floor, catching the light.
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    radius: 0.8,
                    colors: [
                      tone.light.withValues(alpha: 0.20 + 0.10 * light),
                      tone.light.withValues(alpha: 0.04),
                    ],
                  ),
                ),
                child: CourtLines(
                  sport: sport,
                  color: Color.lerp(Colors.white, WebNight.goldLight, 0.35)!.withValues(alpha: 0.6 + 0.3 * light),
                  strokeWidth: 1.8,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ─── Popular grounds ───────────────────────────────────────────────────────

/// The best-rated grounds in the chosen dzongkhag, as many as fit a row.
/// Left out while they load, and when there are none.
class _PopularGrounds extends ConsumerWidget {
  final VoidCallback onAll;

  const _PopularGrounds({required this.onAll});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final venues = ref.watch(venuesProvider).valueOrNull;
    if (venues == null || venues.isEmpty) return const SizedBox.shrink();
    final best = [...venues]..sort((a, b) {
        final byRating = b.avgRating.compareTo(a.avgRating);
        return byRating != 0 ? byRating : b.reviewCount.compareTo(a.reviewCount);
      });

    final phone = _phone(context);
    Widget card(Venue venue) => _GroundCard(venue: venue, onTap: () => context.push(Routes.venueDetailsFor(venue.id)));

    return _Section(
      color: _pageColor(p),
      padding: EdgeInsets.symmetric(vertical: phone ? 36 : 56),
      child: _InView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _SectionHead(
              eyebrow: WebStrings.groundsEyebrow,
              title: WebStrings.popularGrounds,
              info: WebStrings.popularGroundsInfo,
              action: _ArrowLink(label: WebStrings.viewAllGrounds, onTap: onAll),
            ),
            SizedBox(height: phone ? 28 : 48),
            // A phone: the best few, one under another.
            if (phone)
              for (final (i, venue) in best.take(3).indexed) ...[
                if (i > 0) const SizedBox(height: 16),
                card(venue),
              ]
            else
              LayoutBuilder(
                builder: (context, constraints) {
                  final perRow = constraints.maxWidth >= 960 ? 3 : 2;
                  final shown = best.take(perRow).toList();
                  return IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = 0; i < perRow; i++) ...[
                          if (i > 0) const SizedBox(width: 24),
                          Expanded(
                            child: i < shown.length
                                ? card(shown[i])
                                // The first place a ground would be: every ground, one search away.
                                : i == shown.length
                                    ? _MoreGroundsCard(onTap: onAll)
                                    : const SizedBox.shrink(),
                          ),
                        ],
                      ],
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}

/// A ground: its photo with instant booking and its rating on it; its name,
/// place, sports and lowest price.
class _GroundCard extends StatefulWidget {
  final Venue venue;
  final VoidCallback onTap;

  const _GroundCard({required this.venue, required this.onTap});

  @override
  State<_GroundCard> createState() => _GroundCardState();
}

class _GroundCardState extends State<_GroundCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final v = widget.venue;
    final price = v.fromPriceNu;
    final radius = BorderRadius.circular(24);

    return Semantics(
      button: true,
      label: v.name,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            transform: Matrix4.translationValues(0, _hovered ? -6 : 0, 0),
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: radius,
              border: Border.all(color: _hovered ? p.outline : p.line),
              boxShadow: webShadow(p, lifted: _hovered),
            ),
            child: ClipRRect(
              borderRadius: radius,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Stack(
                    children: [
                      AnimatedScale(
                        duration: const Duration(milliseconds: 600),
                        curve: Curves.easeOutCubic,
                        scale: _hovered ? 1.05 : 1,
                        child: VenueCover(url: v.coverUrl, height: 210),
                      ),
                      // A soft shade at the top, so the pills read on any photo.
                      Positioned(
                        left: 0,
                        right: 0,
                        top: 0,
                        height: 80,
                        child: IgnorePointer(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [Colors.black.withValues(alpha: 0.28), Colors.black.withValues(alpha: 0)],
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (v.autoConfirm)
                        const Positioned(
                          left: 14,
                          top: 14,
                          child: _Chip(icon: Icons.bolt_rounded, label: AppStrings.instantBooking),
                        ),
                      if (v.reviewCount > 0)
                        Positioned(
                          right: 14,
                          top: 14,
                          child: _Chip(
                            icon: Icons.star_rounded,
                            iconColor: p.gold,
                            label: v.avgRating.toStringAsFixed(1),
                          ),
                        ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          v.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style:
                              TextStyle(color: p.ink, fontSize: 18, fontWeight: FontWeight.w700, letterSpacing: -0.3),
                        ),
                        const SizedBox(height: 5),
                        Row(
                          children: [
                            Icon(Icons.location_on_outlined, size: 16, color: p.muted),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                v.location,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: p.muted, fontSize: 14.5),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Divider(height: 1, color: p.line),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            for (final sport in v.sports.take(4))
                              Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: Tooltip(
                                  message: AppStrings.sportLabel(sport),
                                  child: Container(
                                    width: 32,
                                    height: 32,
                                    decoration: BoxDecoration(color: p.brandTint, shape: BoxShape.circle),
                                    child: Icon(sportIcon(sport), size: 17, color: p.brand),
                                  ),
                                ),
                              ),
                            const Spacer(),
                            if (price != null)
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(WebStrings.fromPrice, style: TextStyle(color: p.muted, fontSize: 12)),
                                  PricePerHour(price, size: 18),
                                ],
                              ),
                          ],
                        ),
                      ],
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

/// A small white pill on a photo.
class _Chip extends StatelessWidget {
  final IconData icon;
  final Color? iconColor;
  final String label;

  const _Chip({required this.icon, required this.label, this.iconColor});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 5, 11, 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(Radii.pill),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.12), blurRadius: 8, offset: const Offset(0, 2))],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: iconColor ?? WebPalette.light.brand),
          const SizedBox(width: 4),
          Text(label, style: TextStyle(color: WebPalette.light.ink, fontSize: 12.5, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

/// In a row of grounds with room to spare: on the night, every ground,
/// one search away.
class _MoreGroundsCard extends StatefulWidget {
  final VoidCallback onTap;

  const _MoreGroundsCard({required this.onTap});

  @override
  State<_MoreGroundsCard> createState() => _MoreGroundsCardState();
}

class _MoreGroundsCardState extends State<_MoreGroundsCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: WebStrings.viewAllGrounds,
      excludeSemantics: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            transform: Matrix4.translationValues(0, _hovered ? -6 : 0, 0),
            child: WebNightPanel(
              borderRadius: BorderRadius.circular(24),
              glow: const Alignment(0.8, 1.1),
              shadow: _hovered,
              art: [
                Positioned(
                  left: 24,
                  right: 24,
                  top: 24,
                  height: 170,
                  child: CourtLines(color: Colors.white.withValues(alpha: 0.10), strokeWidth: 1.5),
                ),
              ],
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 168),
                    const Text(
                      WebStrings.moreGroundsTitle,
                      style: TextStyle(
                        color: WebNight.ink,
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.4,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      WebStrings.moreGroundsInfo,
                      style: TextStyle(color: WebNight.muted, fontSize: 14.5, height: 1.55),
                    ),
                    const Spacer(),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        const Text(
                          WebStrings.viewAllGrounds,
                          style: TextStyle(color: WebNight.goldLight, fontSize: 15, fontWeight: FontWeight.w700),
                        ),
                        AnimatedPadding(
                          duration: const Duration(milliseconds: 200),
                          padding: EdgeInsets.only(left: _hovered ? 12 : 8),
                          child: const Icon(Icons.arrow_forward_rounded, size: 18, color: WebNight.goldLight),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Why ───────────────────────────────────────────────────────────────────

/// Why to use it, as a bento: four tiles of two widths, each with a small
/// picture of what it means.
class _Features extends StatelessWidget {
  const _Features();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final phone = _phone(context);
    // A narrow window: one tile under another, each across the page; the
    // pictures in them need a tile's width.
    final stacked = _narrow(context);
    Widget row(Widget wide, Widget narrow, {required bool wideFirst}) => stacked
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children:
                wideFirst ? [wide, const SizedBox(height: 16), narrow] : [narrow, const SizedBox(height: 16), wide],
          )
        : IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: wideFirst
                  ? [Expanded(flex: 3, child: wide), const SizedBox(width: 20), Expanded(flex: 2, child: narrow)]
                  : [Expanded(flex: 2, child: narrow), const SizedBox(width: 20), Expanded(flex: 3, child: wide)],
            ),
          );

    return _Section(
      color: _pageColor(p),
      padding: EdgeInsets.symmetric(vertical: phone ? 48 : 72),
      child: _InView(
        child: Column(
          children: [
            const _SectionHead(
              eyebrow: WebStrings.whyEyebrow,
              title: WebStrings.whyTitle,
              info: WebStrings.whyInfo,
              centered: true,
            ),
            SizedBox(height: phone ? 36 : 60),
            row(
              _Tile(
                icon: Icons.schedule_rounded,
                title: WebStrings.feature1,
                info: WebStrings.feature1Info,
                picture: const _FreeTimesPicture(),
                fill: !stacked,
              ),
              _Tile(
                icon: Icons.bolt_rounded,
                title: WebStrings.feature2,
                info: WebStrings.feature2Info,
                picture: const _InstantPicture(),
                fill: !stacked,
              ),
              wideFirst: true,
            ),
            SizedBox(height: stacked ? 16 : 20),
            row(
              _Tile(
                icon: Icons.verified_rounded,
                title: WebStrings.feature4,
                info: WebStrings.feature4Info,
                picture: const _VerifiedPicture(),
                fill: !stacked,
              ),
              _Tile(
                icon: Icons.emoji_events_rounded,
                title: WebStrings.feature3,
                info: WebStrings.feature3Info,
                picture: const _MatchPicture(),
                fill: !stacked,
              ),
              wideFirst: false,
            ),
          ],
        ),
      ),
    );
  }
}

/// One tile of the bento: its [picture] on top, then its icon, [title] and
/// [info]; the tile lifts a little under the pointer. [fill]: as tall as the
/// tile beside it, the room to spare around the picture, so the words of
/// both line up at the foot.
class _Tile extends StatefulWidget {
  final IconData icon;
  final String title;
  final String info;
  final Widget picture;
  final bool fill;

  const _Tile({required this.icon, required this.title, required this.info, required this.picture, this.fill = false});

  @override
  State<_Tile> createState() => _TileState();
}

class _TileState extends State<_Tile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    const radius = BorderRadius.all(Radius.circular(26));
    // The picture on a faint grid of dots that fills its part of the tile.
    final stage = Stack(
      children: [
        Positioned.fill(child: _DotGrid(color: p.brand)),
        Align(
          child: SizedBox(height: 176, width: double.infinity, child: ExcludeSemantics(child: widget.picture)),
        ),
      ],
    );
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
        transform: Matrix4.translationValues(0, _hovered ? -4 : 0, 0),
        decoration: BoxDecoration(
          borderRadius: radius,
          border: Border.all(color: _hovered ? p.outline : p.line),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color.alphaBlend(p.surfaceSunken.withValues(alpha: 0.6), p.surface),
              Color.alphaBlend(p.surfaceSunken.withValues(alpha: 0.25), p.surface),
            ],
          ),
          boxShadow: _hovered ? webShadow(p, lifted: true) : null,
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.fill) Expanded(child: stage) else SizedBox(height: 176, child: stage),
              Padding(
                padding: _phone(context)
                    ? const EdgeInsets.fromLTRB(20, 4, 20, 22)
                    : const EdgeInsets.fromLTRB(30, 6, 30, 30),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(color: p.brandTint, borderRadius: BorderRadius.circular(12)),
                      child: Icon(widget.icon, color: p.brand, size: 20),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.title,
                            style:
                                TextStyle(color: p.ink, fontSize: 19, fontWeight: FontWeight.w700, letterSpacing: -0.3),
                          ),
                          const SizedBox(height: 6),
                          Text(widget.info, style: TextStyle(color: p.muted, fontSize: 15, height: 1.6)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Small dots of [color] in a square grid, strongest in the middle and
/// fading out to the edges: the stage under a bento tile's picture.
class _DotGrid extends StatelessWidget {
  final Color color;

  const _DotGrid({required this.color});

  @override
  Widget build(BuildContext context) => CustomPaint(painter: _DotGridPainter(color));
}

class _DotGridPainter extends CustomPainter {
  final Color color;

  const _DotGridPainter(this.color);

  static const _gap = 18.0;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final reach = size.shortestSide * 0.5 + size.longestSide * 0.25;
    if (reach <= 0) return;
    final paint = Paint();
    for (var y = _gap / 2; y < size.height; y += _gap) {
      for (var x = _gap / 2; x < size.width; x += _gap) {
        final fade = 1 - (Offset(x, y) - center).distance / reach;
        if (fade <= 0) continue;
        paint.color = color.withValues(alpha: 0.16 * fade * fade);
        canvas.drawCircle(Offset(x, y), 1.1, paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DotGridPainter oldDelegate) => oldDelegate.color != color;
}

/// Tonight's hours at a ground, free and taken, one of them chosen.
class _FreeTimesPicture extends StatelessWidget {
  const _FreeTimesPicture();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final free = p.status(StatusTone.free);
    return Padding(
      padding: const EdgeInsets.fromLTRB(30, 30, 30, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: free.foreground,
                  shape: BoxShape.circle,
                  boxShadow: [BoxShadow(color: free.foreground.withValues(alpha: 0.5), blurRadius: 8)],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                WebStrings.mockLive,
                style: TextStyle(color: p.inkSoft, fontSize: 12.5, fontWeight: FontWeight.w700, letterSpacing: 0.6),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              for (final (i, slot) in WebStrings.mockSlots.indexed) ...[
                if (i > 0) const SizedBox(width: 10),
                Expanded(
                  child: _SlotChip(
                    label: slot,
                    taken: i == WebStrings.mockBookedSlot,
                    chosen: i == WebStrings.mockChosenSlot,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _SlotChip extends StatelessWidget {
  final String label;
  final bool taken;
  final bool chosen;

  const _SlotChip({required this.label, required this.taken, required this.chosen});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final free = p.status(StatusTone.free);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(
        color: chosen ? p.brandTint : (taken ? p.surfaceSunken : p.surface),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: chosen ? p.brand : p.line, width: chosen ? 1.6 : 1),
        boxShadow: chosen
            ? [BoxShadow(color: p.brand.withValues(alpha: 0.18), blurRadius: 18, offset: const Offset(0, 8))]
            : webShadow(p),
      ),
      child: Column(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              style: TextStyle(
                color: taken ? p.muted : p.ink,
                fontSize: 14,
                fontWeight: FontWeight.w700,
                decoration: taken ? TextDecoration.lineThrough : null,
              ),
            ),
          ),
          const SizedBox(height: 3),
          Text(
            taken ? WebStrings.taken : WebStrings.free,
            style: TextStyle(
              color: chosen ? p.brand : (taken ? p.muted : free.foreground),
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

/// A bolt in rings of light, and the booking it confirmed.
class _InstantPicture extends StatelessWidget {
  const _InstantPicture();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final ok = p.status(StatusTone.approved);
    return Stack(
      alignment: Alignment.center,
      children: [
        for (final (size, alpha) in const [(170.0, 0.05), (124.0, 0.08), (82.0, 0.12)])
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: p.brand.withValues(alpha: alpha * 2)),
              color: p.brand.withValues(alpha: alpha * 0.5),
            ),
          ),
        Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: p.hero,
            boxShadow: [BoxShadow(color: p.brand.withValues(alpha: 0.4), blurRadius: 22, offset: const Offset(0, 8))],
          ),
          child: const Icon(Icons.bolt_rounded, color: Colors.white, size: 28),
        ),
        Positioned(
          right: 22,
          bottom: 18,
          child: Container(
            padding: const EdgeInsets.fromLTRB(8, 6, 12, 6),
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: BorderRadius.circular(Radii.pill),
              border: Border.all(color: p.line),
              boxShadow: webShadow(p, lifted: true),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(color: ok.background, shape: BoxShape.circle),
                  child: Icon(Icons.check_rounded, size: 14, color: ok.foreground),
                ),
                const SizedBox(width: 7),
                Text(
                  WebStrings.mockConfirmed,
                  style: TextStyle(color: p.ink, fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// A verified venue's seal, its stars and a player's word for it.
class _VerifiedPicture extends StatelessWidget {
  const _VerifiedPicture();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final verified = p.status(StatusTone.verified);
    // A phone: the stars under the words, so the ground's name has the width.
    final phone = _phone(context);
    final stars = Row(
      mainAxisSize: MainAxisSize.min,
      children: [for (var i = 0; i < 5; i++) Icon(Icons.star_rounded, size: phone ? 15 : 16, color: p.gold)],
    );
    final rating = Text('4.9', style: TextStyle(color: p.ink, fontSize: 13, fontWeight: FontWeight.w800));
    return Stack(
      children: [
        Positioned(
          left: phone ? 20 : 30,
          right: phone ? 20 : 30,
          top: phone ? 24 : 30,
          child: Container(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: p.line),
              boxShadow: webShadow(p, lifted: true),
            ),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(color: verified.background, borderRadius: BorderRadius.circular(13)),
                  child: Icon(Icons.verified_rounded, color: verified.foreground, size: 24),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              WebStrings.mockGround,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: p.ink, fontSize: 15, fontWeight: FontWeight.w800),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: verified.background,
                              borderRadius: BorderRadius.circular(Radii.pill),
                            ),
                            child: Text(
                              WebStrings.verifiedTag,
                              style: TextStyle(color: verified.foreground, fontSize: 11.5, fontWeight: FontWeight.w700),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        WebStrings.mockReview,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: p.muted, fontSize: 13, fontStyle: FontStyle.italic),
                      ),
                      if (phone) ...[
                        const SizedBox(height: 8),
                        Row(children: [stars, const SizedBox(width: 6), rating]),
                      ],
                    ],
                  ),
                ),
                if (!phone) ...[
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [stars, const SizedBox(height: 4), rating],
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// A match's result in a cup, as its tournament's page shows it: the cup
/// and the round, then each team with its goals, the winner first.
class _MatchPicture extends StatelessWidget {
  const _MatchPicture();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(30, 30, 30, 0),
      child: Align(
        alignment: Alignment.topCenter,
        child: Container(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
          decoration: _floatingCard(p),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.emoji_events_rounded, size: 17, color: p.gold),
                  const SizedBox(width: 7),
                  Text(WebStrings.mockCup, style: TextStyle(color: p.ink, fontSize: 13.5, fontWeight: FontWeight.w700)),
                  const Spacer(),
                  Text(WebStrings.mockMatchStage, style: TextStyle(color: p.muted, fontSize: 12)),
                ],
              ),
              const SizedBox(height: 10),
              Divider(height: 1, color: p.line),
              for (final (i, (team, goals)) in WebStrings.mockMatch.indexed)
                Padding(
                  padding: EdgeInsets.only(top: i == 0 ? 12 : 8),
                  child: Row(
                    children: [
                      Container(
                        width: 26,
                        height: 26,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: i == 0 ? p.brandTint : p.surfaceSunken,
                        ),
                        child: Text(
                          team.split(' ').map((word) => word[0]).join(),
                          style: TextStyle(
                            color: i == 0 ? p.brand : p.muted,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        team,
                        style: TextStyle(
                          color: i == 0 ? p.ink : p.muted,
                          fontSize: 14.5,
                          fontWeight: i == 0 ? FontWeight.w700 : FontWeight.w500,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        '$goals',
                        style: TextStyle(
                          color: i == 0 ? p.ink : p.muted,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── How it works ──────────────────────────────────────────────────────────

class _HowItWorks extends StatelessWidget {
  const _HowItWorks({super.key});

  static const _steps = [
    (Icons.travel_explore_rounded, WebStrings.step1, WebStrings.step1Info),
    (Icons.event_available_rounded, WebStrings.step2, WebStrings.step2Info),
    (Icons.sports_score_rounded, WebStrings.step3, WebStrings.step3Info),
  ];

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final phone = _phone(context);
    return _Section(
      color: _pageColor(p),
      padding: phone ? const EdgeInsets.fromLTRB(0, 48, 0, 64) : const EdgeInsets.fromLTRB(0, 72, 0, 112),
      child: _InView(
        child: Column(
          children: [
            const _SectionHead(
              eyebrow: WebStrings.howEyebrow,
              title: WebStrings.howItWorks,
              info: WebStrings.howItWorksInfo,
              centered: true,
            ),
            SizedBox(height: phone ? 40 : 64),
            // A narrow window: one step under another, with no line running on to the next.
            if (_narrow(context))
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, (icon, title, info)) in _steps.indexed) ...[
                    if (i > 0) const SizedBox(height: 36),
                    _Step(number: i + 1, icon: icon, title: title, info: info, last: true),
                  ],
                ],
              )
            else
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (i, (icon, title, info)) in _steps.indexed)
                      Expanded(
                        child: _Step(
                          number: i + 1,
                          icon: icon,
                          title: title,
                          info: info,
                          last: i == _steps.length - 1,
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Step extends StatelessWidget {
  final int number;
  final IconData icon;
  final String title;
  final String info;
  final bool last;

  const _Step({required this.number, required this.icon, required this.title, required this.info, required this.last});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: EdgeInsets.only(right: last ? 0 : 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // The step's icon, lit in the brand's glow, in a ring of its tint.
              Container(
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: p.brandTint,
                  border: Border.all(color: p.brand.withValues(alpha: 0.14)),
                ),
                child: Container(
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [WebNight.ember, WebNight.flame],
                    ),
                    boxShadow: [
                      BoxShadow(color: WebNight.flame.withValues(alpha: 0.30), blurRadius: 18, offset: const Offset(0, 8)),
                    ],
                  ),
                  child: Icon(icon, color: Colors.white, size: 23),
                ),
              ),
              const SizedBox(width: 18),
              // On to the next step, fading as it goes.
              if (!last)
                Expanded(
                  child: Container(
                    height: 2,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(1),
                      gradient: LinearGradient(colors: [p.brand.withValues(alpha: 0.45), p.line]),
                    ),
                  ),
                )
              else
                const Spacer(),
            ],
          ),
          const SizedBox(height: 26),
          // The step's number, large and faint in the Display cut.
          Text(
            number.toString().padLeft(2, '0'),
            semanticsLabel: WebStrings.stepNumber(number),
            style: TextStyle(
              color: p.brand.withValues(alpha: 0.32),
              fontFamily: WebFonts.display,
              fontSize: 44,
              fontWeight: FontWeight.w800,
              letterSpacing: -1.4,
              height: 1,
            ),
          ),
          const SizedBox(height: 10),
          Text(title, style: TextStyle(color: p.ink, fontSize: 21, fontWeight: FontWeight.w700, letterSpacing: -0.3)),
          const SizedBox(height: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 330),
            child: Text(info, style: TextStyle(color: p.muted, fontSize: 15.5, height: 1.6)),
          ),
        ],
      ),
    );
  }
}

// ─── Tournaments ───────────────────────────────────────────────────────────

/// On the night, lit gold: what the tournaments offer, beside the next ones
/// (a picture of a cup while there are none).
class _Tournaments extends StatelessWidget {
  final VoidCallback onTournaments;

  const _Tournaments({required this.onTournaments});

  @override
  Widget build(BuildContext context) {
    final roomy = _roomy(context);
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _Eyebrow(WebStrings.tournamentsEyebrow, onNight: true),
        const SizedBox(height: 18),
        Text(WebStrings.tournamentsTitle, style: _titleStyle(context, WebNight.ink)),
        const SizedBox(height: 18),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Text(
            WebStrings.tournamentsInfo,
            style: TextStyle(color: WebNight.muted, fontSize: _phone(context) ? 16 : 18, height: 1.6),
          ),
        ),
        const SizedBox(height: 30),
        for (final point in WebStrings.tournamentPoints) _Point(point, onNight: true),
        const SizedBox(height: 32),
        _CtaButton(
          label: WebStrings.seeTournaments,
          icon: Icons.arrow_forward_rounded,
          light: true,
          onPressed: onTournaments,
        ),
      ],
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: _panelInset),
      child: WebNightPanel(
        borderRadius: _panelRadius,
        glow: const Alignment(0.9, -0.2),
        art: [
          Positioned(right: -200, top: -260, child: _Glow(size: 820, color: WebNight.gold.withValues(alpha: 0.14))),
          const Positioned.fill(child: _TournamentsBackdrop()),
        ],
        child: _Section(
          inset: _panelInset,
          padding: EdgeInsets.symmetric(vertical: _phone(context) ? 56 : 112),
          child: _InView(
            child: roomy
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(child: words),
                      const SizedBox(width: 72),
                      const Expanded(child: _TournamentShowcase()),
                    ],
                  )
                // Narrower: the next tournaments under the words.
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [words, const SizedBox(height: 44), const _TournamentShowcase()],
                  ),
          ),
        ),
      ),
    );
  }
}

/// The next tournaments, those taking teams first; a cup while there are none.
class _TournamentShowcase extends ConsumerWidget {
  const _TournamentShowcase();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tournaments = ref.watch(tournamentsProvider).valueOrNull;
    final shown = [
      for (final t in tournaments ?? const [])
        if (!t.isPast()) t
    ]..sort((a, b) => (b.registrationOpen() ? 1 : 0) - (a.registrationOpen() ? 1 : 0));
    if (shown.isEmpty) return const _CupPicture();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          WebStrings.upcomingTournaments.toUpperCase(),
          style: const TextStyle(color: WebNight.muted, fontSize: 12.5, fontWeight: FontWeight.w800, letterSpacing: 1.6),
        ),
        const SizedBox(height: 14),
        for (final (i, t) in shown.take(2).indexed) ...[
          if (i > 0) const SizedBox(height: 16),
          TournamentCard(tournament: t, onTap: () => context.push(Routes.tournamentFor(t.id))),
        ],
      ],
    );
  }
}

/// A gold cup on frosted glass, with what a tournament's page has.
class _CupPicture extends StatelessWidget {
  const _CupPicture();

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        height: _phone(context) ? 300 : 400,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: WebNight.line),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Colors.white.withValues(alpha: 0.09), Colors.white.withValues(alpha: 0.02)],
          ),
        ),
        child: Stack(
          children: [
            Positioned.fill(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: CourtLines(color: Colors.white.withValues(alpha: 0.08), strokeWidth: 1.5),
              ),
            ),
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 120,
                    height: 120,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFFFBE29A), Color(0xFFF2B640), Color(0xFFD98A12)],
                      ),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.5), width: 2),
                      boxShadow: [BoxShadow(color: WebNight.gold.withValues(alpha: 0.5), blurRadius: 48)],
                    ),
                    child: const Icon(Icons.emoji_events_rounded, size: 60, color: Colors.white),
                  ),
                  const SizedBox(height: 32),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    alignment: WrapAlignment.center,
                    children: [
                      for (final label in WebStrings.cupParts)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.07),
                            borderRadius: BorderRadius.circular(Radii.pill),
                            border: Border.all(color: WebNight.line),
                          ),
                          child: Text(
                            label,
                            style: const TextStyle(color: WebNight.inkSoft, fontSize: 13.5, fontWeight: FontWeight.w700),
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
    );
  }
}

/// A tick and one thing on offer, in a list. [onNight]: in gold and white.
class _Point extends StatelessWidget {
  final String label;
  final bool onNight;

  const _Point(this.label, {this.onNight = false});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        children: [
          Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: onNight ? WebNight.gold.withValues(alpha: 0.16) : p.brandTint,
            ),
            child: Icon(Icons.check_rounded, size: 15, color: onNight ? WebNight.goldLight : p.brand),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              label,
              style: TextStyle(color: onNight ? WebNight.inkSoft : p.inkSoft, fontSize: 16, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── The phone apps ────────────────────────────────────────────────────────

/// The app for Android and iPhone: what it adds to the website, the stores'
/// badges, and that one account logs in to both; beside a phone with the
/// app open and a booking's news arriving on it.
class _GetTheApp extends StatelessWidget {
  const _GetTheApp({super.key});

  /// For WebStrings.appPoints, in order.
  static const _icons = [
    Icons.notifications_active_rounded,
    Icons.near_me_rounded,
    Icons.touch_app_rounded,
    Icons.handyman_rounded,
  ];

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final roomy = _roomy(context);
    final phone = _phone(context);
    const points = WebStrings.appPoints;
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _Eyebrow(WebStrings.appEyebrow),
        const SizedBox(height: 18),
        Semantics(header: true, child: Text(WebStrings.appTitle, style: _titleStyle(context, p.ink))),
        const SizedBox(height: 18),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 500),
          child: Text(WebStrings.appInfo, style: TextStyle(color: p.muted, fontSize: phone ? 16 : 18, height: 1.6)),
        ),
        const SizedBox(height: 36),
        // A phone: one under another.
        if (phone)
          for (final (i, (title, info)) in points.indexed) ...[
            if (i > 0) const SizedBox(height: 24),
            _AppPoint(icon: _icons[i], title: title, info: info),
          ]
        // Two by two.
        else
          for (var i = 0; i < points.length; i += 2) ...[
            if (i > 0) const SizedBox(height: 28),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final j in [i, i + 1]) ...[
                  if (j > i) const SizedBox(width: 28),
                  Expanded(
                    child: j < points.length
                        ? _AppPoint(icon: _icons[j], title: points[j].$1, info: points[j].$2)
                        : const SizedBox(),
                  ),
                ],
              ],
            ),
          ],
        const SizedBox(height: 40),
        const StoreBadges(height: 52),
        const SizedBox(height: 24),
        const _SameAccount(),
      ],
    );

    return _Section(
      color: _pageColor(p),
      padding: EdgeInsets.only(top: phone ? 64 : 120),
      child: _InView(
        child: roomy
            ? Row(
                children: [
                  Expanded(child: words),
                  const SizedBox(width: 72),
                  const Expanded(child: _PhonePicture()),
                ],
              )
            : words,
      ),
    );
  }
}

/// One thing the app adds: its icon over its [title] and [info].
class _AppPoint extends StatelessWidget {
  final IconData icon;
  final String title;
  final String info;

  const _AppPoint({required this.icon, required this.title, required this.info});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(color: p.brandTint, borderRadius: BorderRadius.circular(12)),
          child: Icon(icon, size: 21, color: p.brand),
        ),
        const SizedBox(height: 14),
        Text(title, style: TextStyle(color: p.ink, fontSize: 16.5, fontWeight: FontWeight.w600, letterSpacing: -0.2)),
        const SizedBox(height: 6),
        Text(info, style: TextStyle(color: p.muted, fontSize: 14.5, height: 1.55)),
      ],
    );
  }
}

/// That one account logs in to the app and the website alike, by the ways
/// this website offers.
class _SameAccount extends StatelessWidget {
  const _SameAccount();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      constraints: const BoxConstraints(maxWidth: 560),
      padding: const EdgeInsets.fromLTRB(18, 16, 20, 16),
      decoration: BoxDecoration(
        color: Color.alphaBlend(p.brandTint.withValues(alpha: p.isDark ? 0.35 : 0.5), p.surface),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: p.brand.withValues(alpha: 0.18)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: p.surface, shape: BoxShape.circle, border: Border.all(color: p.line)),
            child: Icon(Icons.key_rounded, size: 19, color: p.brand),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  WebStrings.sameAccount,
                  style: TextStyle(color: p.ink, fontSize: 15.5, fontWeight: FontWeight.w700, letterSpacing: -0.1),
                ),
                const SizedBox(height: 4),
                Text(
                  WebStrings.sameAccountInfo(google: Env.googleOnWeb, apple: Env.appleOnWeb),
                  style: TextStyle(color: p.inkSoft, fontSize: 14.5, height: 1.55),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A phone with the app open on its home, a booking's news just arrived
/// over it and the nearest ground beside it. Illustration only.
class _PhonePicture extends StatelessWidget {
  const _PhonePicture();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ExcludeSemantics(
      child: SizedBox(
        height: 640,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              top: 64,
              bottom: 40,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(32),
                  border: Border.all(color: p.line),
                  gradient: RadialGradient(
                    center: const Alignment(0, -0.1),
                    radius: 0.85,
                    colors: [Color.alphaBlend(p.accent.withValues(alpha: 0.16), p.surfaceSunken), p.surfaceSunken],
                  ),
                ),
              ),
            ),
            const Align(child: _Phone()),
            // Over the greeting and the search; beside the next booking.
            const Positioned(left: 0, top: 132, width: 300, child: _PushCard()),
            const Positioned(right: 0, top: 372, width: 216, child: _NearbyCard()),
          ],
        ),
      ),
    );
  }
}

/// The phone, the app open on its home in the app's own colours: the
/// maroon bar with its gold rule, the sports, and the next booking.
class _Phone extends StatelessWidget {
  const _Phone();

  @override
  Widget build(BuildContext context) {
    final a = context.palette.isDark ? AppPalette.dark : AppPalette.light;
    return Container(
      width: 290,
      height: 600,
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: const Color(0xFF17110F),
        borderRadius: BorderRadius.circular(50),
        border: Border.all(color: const Color(0xFF3B302B), width: 1.5),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.28), blurRadius: 60, offset: const Offset(0, 30)),
          BoxShadow(color: Colors.black.withValues(alpha: 0.12), blurRadius: 12, offset: const Offset(0, 4)),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(40),
        child: ColoredBox(
          color: a.canvas,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _bar(a),
              Container(height: 3, color: a.gold),
              Expanded(child: _home(a)),
              _tabs(a),
            ],
          ),
        ),
      ),
    );
  }

  /// The time and the camera, then the logo and the bell, on the maroon.
  Widget _bar(AppPalette a) {
    const white = Colors.white;
    return Container(
      color: a.bar,
      padding: const EdgeInsets.fromLTRB(22, 10, 18, 14),
      child: Column(
        children: [
          SizedBox(
            height: 24,
            child: Stack(
              alignment: Alignment.center,
              children: [
                const Row(
                  children: [
                    Text(WebStrings.mockTime, style: TextStyle(color: white, fontSize: 12.5, fontWeight: FontWeight.w600)),
                    Spacer(),
                    Icon(Icons.signal_cellular_alt_rounded, size: 14, color: white),
                    SizedBox(width: 4),
                    Icon(Icons.wifi_rounded, size: 14, color: white),
                    SizedBox(width: 2),
                    RotatedBox(quarterTurns: 1, child: Icon(Icons.battery_full_rounded, size: 16, color: white)),
                  ],
                ),
                Container(
                  width: 82,
                  height: 24,
                  decoration: BoxDecoration(color: Colors.black, borderRadius: BorderRadius.circular(12)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Image.asset(AppImages.mark, height: 28),
              const SizedBox(width: 8),
              const Text(
                AppStrings.appName,
                style: TextStyle(color: white, fontSize: 16, fontWeight: FontWeight.w800, letterSpacing: -0.3),
              ),
              const Spacer(),
              Stack(
                clipBehavior: Clip.none,
                children: [
                  const Icon(Icons.notifications_rounded, color: white, size: 21),
                  Positioned(
                    right: 1,
                    top: 1,
                    child: Container(
                      width: 9,
                      height: 9,
                      decoration: BoxDecoration(
                        color: a.accent,
                        shape: BoxShape.circle,
                        border: Border.all(color: a.bar, width: 1.5),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// The greeting and search, the four sports, and the next booking.
  Widget _home(AppPalette a) {
    final confirmed = a.status(StatusTone.approved);
    BoxDecoration panel([double radius = 12]) => BoxDecoration(
          color: a.surface,
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: a.line),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            WebStrings.greeting(DateTime(2026, 1, 1, 19), null),
            style: TextStyle(color: a.ink, fontSize: 19, fontWeight: FontWeight.w800, letterSpacing: -0.4),
          ),
          const SizedBox(height: 12),
          Container(
            height: 38,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: panel(),
            child: Row(
              children: [
                Icon(Icons.search_rounded, size: 17, color: a.muted),
                const SizedBox(width: 8),
                Text(WebStrings.mockSearch, style: TextStyle(color: a.muted, fontSize: 12)),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              for (final (i, sport) in _sports.indexed) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    children: [
                      Container(
                        width: double.infinity,
                        height: 50,
                        decoration: panel(),
                        child: Icon(sportIcon(sport), color: a.brand, size: 22),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        AppStrings.sportLabel(sport),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: a.ink, fontSize: 10, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 18),
          Text(
            WebStrings.mockNextBooking,
            style: TextStyle(color: a.ink, fontSize: 13, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: panel(14),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(color: a.brandTint, borderRadius: BorderRadius.circular(10)),
                  child: Icon(Icons.sports_soccer_rounded, color: a.brand, size: 20),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        WebStrings.mockGround,
                        style: TextStyle(color: a.ink, fontSize: 12.5, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 2),
                      Text(WebStrings.mockConfirmedWhen, style: TextStyle(color: a.muted, fontSize: 11)),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: confirmed.background,
                          borderRadius: BorderRadius.circular(Radii.pill),
                        ),
                        child: Text(
                          WebStrings.mockConfirmedTag,
                          style: TextStyle(color: confirmed.foreground, fontSize: 10.5, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          // A tournament taking teams.
          Container(
            padding: const EdgeInsets.all(12),
            decoration: panel(14),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: a.gold.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(Icons.emoji_events_rounded, color: a.gold, size: 20),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        WebStrings.mockCup,
                        style: TextStyle(color: a.ink, fontSize: 12.5, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        WebStrings.mockCupInfo,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: a.muted, fontSize: 11),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// The tabs along the bottom, Home chosen.
  Widget _tabs(AppPalette a) {
    const icons = [Icons.home_rounded, Icons.stadium_rounded, Icons.event_note_rounded, Icons.person_rounded];
    return Container(
      height: 58,
      padding: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(color: a.surface, border: Border(top: BorderSide(color: a.line))),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          for (final (i, icon) in icons.indexed) Icon(icon, size: 22, color: i == 0 ? a.brand : a.muted),
        ],
      ),
    );
  }
}

/// A booking's news as the phone shows it, arriving over the app.
class _PushCard extends StatelessWidget {
  const _PushCard();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 16, 14),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: p.line),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: p.isDark ? 0.4 : 0.14),
            blurRadius: 40,
            offset: const Offset(0, 18),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(color: p.brandTint, borderRadius: BorderRadius.circular(10)),
            child: Image.asset(AppImages.mark),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      AppStrings.appName,
                      style: TextStyle(color: p.muted, fontSize: 11.5, fontWeight: FontWeight.w600),
                    ),
                    const Spacer(),
                    Text(WebStrings.mockNow, style: TextStyle(color: p.muted, fontSize: 11.5)),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  WebStrings.mockConfirmed,
                  style: TextStyle(color: p.ink, fontSize: 14, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 1),
                Text(
                  '${WebStrings.mockGround} · ${WebStrings.mockConfirmedWhen}',
                  style: TextStyle(color: p.inkSoft, fontSize: 13, height: 1.35),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The nearest ground, found by the phone's location.
class _NearbyCard extends StatelessWidget {
  const _NearbyCard();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final tone = p.status(StatusTone.verified);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: _floatingCard(p),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(color: tone.background, shape: BoxShape.circle),
            child: Icon(Icons.near_me_rounded, size: 18, color: tone.foreground),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  WebStrings.mockGround,
                  style: TextStyle(color: p.ink, fontSize: 13.5, fontWeight: FontWeight.w700),
                ),
                Text(WebStrings.mockDistance, style: TextStyle(color: p.muted, fontSize: 12.5)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─── For venue owners ──────────────────────────────────────────────────────

class _ForVenues extends StatelessWidget {
  final VoidCallback onLogIn;
  final VoidCallback onRegister; // send a ground for approval
  final VoidCallback onFeaturesGuide; // the features guide, a PDF

  const _ForVenues({super.key, required this.onLogIn, required this.onRegister, required this.onFeaturesGuide});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final roomy = _roomy(context);
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _Eyebrow(WebStrings.venuesEyebrow),
        const SizedBox(height: 18),
        Text(WebStrings.venuesTitle, style: _titleStyle(context, p.ink)),
        const SizedBox(height: 18),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Text(
            WebStrings.venuesInfo,
            style: TextStyle(color: p.muted, fontSize: _phone(context) ? 16 : 18, height: 1.6),
          ),
        ),
        const SizedBox(height: 30),
        for (final point in WebStrings.venuePoints) _Point(point),
        const SizedBox(height: 32),
        Wrap(
          spacing: 20,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _CtaButton(label: WebStrings.venuesRegister, icon: Icons.arrow_forward_rounded, onPressed: onRegister),
            _ArrowLink(label: WebStrings.venuesLogIn, onTap: onLogIn),
          ],
        ),
        const SizedBox(height: 16),
        Text(WebStrings.venuesNote, style: TextStyle(color: p.muted, fontSize: 14)),
        const SizedBox(height: 14),
        _ArrowLink(label: WebStrings.featuresGuide, icon: Icons.download_rounded, onTap: onFeaturesGuide),
      ],
    );

    return _Section(
      color: _pageColor(p),
      padding: _phone(context) ? const EdgeInsets.fromLTRB(0, 72, 0, 48) : const EdgeInsets.fromLTRB(0, 120, 0, 72),
      child: _InView(
        child: roomy
            ? Row(
                children: [
                  const Expanded(child: _ManagerPicture()),
                  const SizedBox(width: 72),
                  Expanded(child: words),
                ],
              )
            : words,
      ),
    );
  }
}

/// A picture of running a ground: today's hours and how they're taken, and
/// the week's takings as bars. Illustration only.
class _ManagerPicture extends StatelessWidget {
  const _ManagerPicture();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ExcludeSemantics(
      child: SizedBox(
        height: 500,
        child: Stack(
          children: [
            Positioned.fill(
              right: 40,
              bottom: 30,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(30),
                  border: Border.all(color: p.line),
                  gradient: RadialGradient(
                    center: const Alignment(0.8, 0.9),
                    radius: 1.3,
                    colors: [Color.alphaBlend(p.accent.withValues(alpha: 0.12), p.surfaceSunken), p.surfaceSunken],
                  ),
                ),
              ),
            ),
            const Positioned(left: 32, top: 36, width: 350, child: _MockDay()),
            const Positioned(right: 0, bottom: 0, width: 250, child: _MockWeek()),
          ],
        ),
      ),
    );
  }
}

BoxDecoration _floatingCard(AppPalette p) => BoxDecoration(
      color: p.surface,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: p.line),
      boxShadow: webShadow(p, lifted: true),
    );

class _MockDay extends StatelessWidget {
  const _MockDay();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    StatusColors toneOf(int i) => p.status(switch (i) {
          0 => StatusTone.booked,
          1 => StatusTone.verified,
          2 => StatusTone.pending,
          _ => StatusTone.free,
        });
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
      decoration: _floatingCard(p),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(color: p.brandTint, borderRadius: BorderRadius.circular(11)),
                child: Icon(Icons.calendar_month_rounded, color: p.brand, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(WebStrings.mockToday,
                        style: TextStyle(color: p.ink, fontSize: 15.5, fontWeight: FontWeight.w800)),
                    Text(WebStrings.mockTodayInfo, style: TextStyle(color: p.muted, fontSize: 12.5)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          for (final (i, (time, status)) in WebStrings.mockDay.indexed) ...[
            Divider(height: 1, color: p.line),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                children: [
                  Text(time, style: TextStyle(color: p.ink, fontSize: 14, fontWeight: FontWeight.w700)),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: toneOf(i).background,
                      borderRadius: BorderRadius.circular(Radii.pill),
                    ),
                    child: Text(status,
                        style: TextStyle(color: toneOf(i).foreground, fontSize: 12.5, fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _MockWeek extends StatelessWidget {
  const _MockWeek();

  static const _heights = [0.42, 0.58, 0.5, 0.72, 0.88, 1.0, 0.8];

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
      decoration: _floatingCard(p),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.payments_rounded, size: 18, color: p.brand),
              const SizedBox(width: 8),
              Text(AppStrings.income, style: TextStyle(color: p.ink, fontSize: 14.5, fontWeight: FontWeight.w800)),
              const Spacer(),
              Text(WebStrings.mockIncome, style: TextStyle(color: p.muted, fontSize: 12.5)),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 92,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final (i, h) in _heights.indexed) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      children: [
                        // The bar, [h] of the height its day's letter leaves,
                        // so the letter always fits under it.
                        Expanded(
                          child: FractionallySizedBox(
                            alignment: Alignment.bottomCenter,
                            heightFactor: h,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(5),
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: i == 5
                                      ? [p.brand, Color.lerp(p.brand, p.heading, 0.5)!]
                                      : [p.brand.withValues(alpha: 0.35), p.brand.withValues(alpha: 0.2)],
                                ),
                              ),
                              child: const SizedBox.expand(),
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(WebStrings.mockIncomeDays[i],
                            style: TextStyle(color: p.muted, fontSize: 11, fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Questions ─────────────────────────────────────────────────────────────

class _Faq extends StatelessWidget {
  const _Faq({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final roomy = _roomy(context);
    // The app's question before the last, the one for venues.
    final appAnswer =
        '${WebStrings.appFaqAnswer} ${WebStrings.sameAccountInfo(google: Env.googleOnWeb, apple: Env.appleOnWeb)}';
    final faqs = [
      ...WebStrings.faqs.take(WebStrings.faqs.length - 1),
      (WebStrings.appFaq, appAnswer),
      WebStrings.faqs.last,
    ];
    final questions = Container(
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: p.line),
        boxShadow: webShadow(p),
      ),
      child: Column(
        children: [
          for (final (i, (question, answer)) in faqs.indexed) ...[
            if (i > 0) Divider(height: 1, indent: 24, endIndent: 24, color: p.line),
            _FaqItem(question: question, answer: answer, startOpen: i == 0),
          ],
        ],
      ),
    );
    // The title over the questions, both in the middle, the questions no
    // wider than reads well.
    return _Section(
      color: _pageColor(p),
      padding: _phone(context) ? const EdgeInsets.fromLTRB(0, 48, 0, 64) : const EdgeInsets.fromLTRB(0, 72, 0, 112),
      child: _InView(
        child: Column(
          children: [
            const _SectionHead(
              eyebrow: WebStrings.faqEyebrow,
              title: WebStrings.faqTitle,
              info: WebStrings.faqInfo,
              centered: true,
            ),
            SizedBox(height: roomy ? 52 : 40),
            ConstrainedBox(constraints: const BoxConstraints(maxWidth: 820), child: questions),
          ],
        ),
      ),
    );
  }
}

class _FaqItem extends StatefulWidget {
  final String question;
  final String answer;
  final bool startOpen;

  const _FaqItem({required this.question, required this.answer, this.startOpen = false});

  @override
  State<_FaqItem> createState() => _FaqItemState();
}

class _FaqItemState extends State<_FaqItem> {
  late bool _open = widget.startOpen;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      expanded: _open,
      child: InkWell(
        onTap: () => setState(() => _open = !_open),
        borderRadius: BorderRadius.circular(22),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: _phone(context) ? 18 : 24, vertical: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.question,
                      style: TextStyle(color: p.ink, fontSize: 16.5, fontWeight: FontWeight.w700, letterSpacing: -0.2),
                    ),
                  ),
                  const SizedBox(width: Space.md),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: _open ? p.brand : p.surfaceSunken,
                    ),
                    child: AnimatedRotation(
                      duration: const Duration(milliseconds: 220),
                      turns: _open ? 0.125 : 0,
                      child: Icon(Icons.add_rounded, size: 18, color: _open ? p.onBrand : p.inkSoft),
                    ),
                  ),
                ],
              ),
              AnimatedSize(
                duration: const Duration(milliseconds: 240),
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                child: _open
                    ? Padding(
                        padding: const EdgeInsets.only(top: 12, right: 46),
                        child: Text(widget.answer, style: TextStyle(color: p.muted, fontSize: 15.5, height: 1.65)),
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

// ─── The last call ─────────────────────────────────────────────────────────

class _Band extends StatelessWidget {
  final VoidCallback onGrounds;
  final VoidCallback onSignUp;

  const _Band({required this.onGrounds, required this.onSignUp});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final phone = _phone(context);
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(WebStrings.bandTitle, style: _titleStyle(context, WebNight.ink)),
        const SizedBox(height: 12),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Text(
            WebStrings.bandInfo,
            style: TextStyle(color: WebNight.muted, fontSize: phone ? 16 : 18, height: 1.55),
          ),
        ),
      ],
    );
    final browse = _CtaButton(label: WebStrings.browseGrounds, icon: Icons.arrow_forward_rounded, onPressed: onGrounds);
    final signUp = _CtaButton(label: WebStrings.createAccount, light: true, onPressed: onSignUp);

    return _Section(
      color: _pageColor(p),
      padding: EdgeInsets.only(bottom: phone ? 64 : 120),
      child: _InView(
        child: WebNightPanel(
          borderRadius: _panelRadius,
          glow: const Alignment(0.95, 0.2),
          art: const [Positioned.fill(child: _BandBackdrop())],
          child: Padding(
            padding: phone
                ? const EdgeInsets.symmetric(horizontal: 24, vertical: 40)
                : const EdgeInsets.symmetric(horizontal: 64, vertical: 68),
            // A narrow window: the buttons under the words, each across on a phone.
            child: _narrow(context)
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      words,
                      const SizedBox(height: 28),
                      if (phone) ...[browse, const SizedBox(height: 12), signUp] else
                        Wrap(spacing: 12, runSpacing: 12, children: [browse, signUp]),
                    ],
                  )
                : Row(
                    children: [
                      Expanded(child: words),
                      const SizedBox(width: 32),
                      browse,
                      const SizedBox(width: 12),
                      signUp,
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

// ─── Footer ────────────────────────────────────────────────────────────────

class _Footer extends StatelessWidget {
  final VoidCallback onGrounds;
  final VoidCallback onTournaments;
  final VoidCallback onHowItWorks;
  final VoidCallback onFaq;
  final VoidCallback onVenues;
  final VoidCallback onFeaturesGuide;
  final VoidCallback onLogIn;
  final VoidCallback onSignUp;

  const _Footer({
    required this.onGrounds,
    required this.onTournaments,
    required this.onHowItWorks,
    required this.onFaq,
    required this.onVenues,
    required this.onFeaturesGuide,
    required this.onLogIn,
    required this.onSignUp,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final narrow = _narrow(context);
    final brand = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const WebLogo(),
        const SizedBox(height: 18),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 300),
          child: Text(WebStrings.footerInfo, style: TextStyle(color: p.muted, fontSize: 15, height: 1.6)),
        ),
      ],
    );
    final columns = [
      Expanded(
        flex: 2,
        child: _FooterColumn(title: WebStrings.footerExplore, links: [
          (AppStrings.sportsGrounds, onGrounds),
          (AppStrings.tournaments, onTournaments),
          (WebStrings.navHowItWorks, onHowItWorks),
          (WebStrings.navFaq, onFaq),
        ]),
      ),
      Expanded(
        flex: 2,
        child: _FooterColumn(title: WebStrings.footerAccount, links: [
          (AppStrings.logIn, onLogIn),
          (WebStrings.createAccount, onSignUp),
        ]),
      ),
      Expanded(
        flex: 2,
        child: _FooterColumn(title: WebStrings.footerVenues, links: [
          (WebStrings.venuesEyebrow, onVenues),
          (WebStrings.footerFeaturesGuide, onFeaturesGuide),
          (WebStrings.venuesLogIn, onLogIn),
        ]),
      ),
    ];
    final small = TextStyle(color: p.muted, fontSize: 13.5);

    return DecoratedBox(
      decoration: BoxDecoration(color: p.surface),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Its top edge: a hairline catching the brand's orange and gold in the middle.
          Container(
            height: 1,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [p.line, p.brand.withValues(alpha: 0.7), WebNight.gold.withValues(alpha: 0.85), p.line],
                stops: const [0, 0.38, 0.62, 1],
              ),
            ),
          ),
          _footerBody(p, narrow, brand, columns, small),
        ],
      ),
    );
  }

  /// The brand, the link columns and the small print.
  Widget _footerBody(AppPalette p, bool narrow, Widget brand, List<Widget> columns, TextStyle small) {
    return _Section(
      padding: EdgeInsets.fromLTRB(0, narrow ? 48 : 64, 0, 40),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // A narrow window: the brand over the links.
          if (narrow) ...[
            brand,
            const SizedBox(height: 40),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: columns),
          ] else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [Expanded(flex: 4, child: brand), ...columns],
            ),
          SizedBox(height: narrow ? 28 : 52),
          Divider(height: 1, color: p.line),
          const SizedBox(height: 22),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: Space.md,
            runSpacing: Space.xs,
            children: [
              Text(WebStrings.copyright(DateTime.now().year), style: small),
              Text(WebStrings.madeInBhutan, style: small),
            ],
          ),
        ],
      ),
    );
  }
}

class _FooterColumn extends StatelessWidget {
  final String title;
  final List<(String, VoidCallback)> links;

  const _FooterColumn({required this.title, required this.links});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title.toUpperCase(),
          style: TextStyle(color: context.palette.ink, fontSize: 12.5, fontWeight: FontWeight.w700, letterSpacing: 1.4),
        ),
        const SizedBox(height: 18),
        for (final (label, onTap) in links) _FooterLink(label: label, onTap: onTap),
      ],
    );
  }
}

class _FooterLink extends StatefulWidget {
  final String label;
  final VoidCallback onTap;

  const _FooterLink({required this.label, required this.onTap});

  @override
  State<_FooterLink> createState() => _FooterLinkState();
}

class _FooterLinkState extends State<_FooterLink> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Semantics(
        button: true,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: GestureDetector(
            onTap: widget.onTap,
            child: Text(
              widget.label,
              style: TextStyle(color: _hovered ? p.brand : p.muted, fontSize: 14.5, fontWeight: FontWeight.w500),
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Small parts ───────────────────────────────────────────────────────────

/// 'View all grounds →', the arrow (or [icon]) moving on under the pointer.
class _ArrowLink extends StatefulWidget {
  final String label;
  final IconData icon;
  final VoidCallback onTap;

  const _ArrowLink({required this.label, this.icon = Icons.arrow_forward_rounded, required this.onTap});

  @override
  State<_ArrowLink> createState() => _ArrowLinkState();
}

class _ArrowLinkState extends State<_ArrowLink> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(widget.label, style: TextStyle(color: p.brand, fontWeight: FontWeight.w700, fontSize: 15.5)),
                AnimatedPadding(
                  duration: const Duration(milliseconds: 160),
                  padding: EdgeInsets.only(left: _hovered ? 10 : 6),
                  child: Icon(widget.icon, size: 18, color: p.brand),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// [child] fades and rises into place [delay] ms after the page opens.
class _Reveal extends StatefulWidget {
  final int delay;
  final Widget child;

  const _Reveal({required this.delay, required this.child});

  @override
  State<_Reveal> createState() => _RevealState();
}

class _RevealState extends State<_Reveal> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 700));
  late final _curve = CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic);

  @override
  void initState() {
    super.initState();
    Future.delayed(Duration(milliseconds: widget.delay), () {
      if (mounted) _controller.forward();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return widget.child;
    return AnimatedBuilder(
      animation: _curve,
      builder: (context, child) => Opacity(
        opacity: _curve.value,
        child: Transform.translate(offset: Offset(0, 18 * (1 - _curve.value)), child: child),
      ),
      child: widget.child,
    );
  }
}

/// [child] fades and rises into place once it scrolls into view.
class _InView extends StatefulWidget {
  final Widget child;

  const _InView({required this.child});

  @override
  State<_InView> createState() => _InViewState();
}

class _InViewState extends State<_InView> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 700));
  late final _curve = CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic);
  ScrollPosition? _position;
  double _viewport = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _position?.removeListener(_check);
    _position = Scrollable.maybeOf(context)?.position;
    _position?.addListener(_check);
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  void _check() {
    if (!mounted || _controller.status != AnimationStatus.dismissed) return;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return;
    final top = box.localToGlobal(Offset.zero).dy;
    if (top < _viewport * 0.9) {
      _position?.removeListener(_check);
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _position?.removeListener(_check);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _viewport = MediaQuery.sizeOf(context).height;
    if (MediaQuery.disableAnimationsOf(context)) return widget.child;
    return AnimatedBuilder(
      animation: _curve,
      builder: (context, child) => Opacity(
        opacity: _curve.value,
        child: Transform.translate(offset: Offset(0, 28 * (1 - _curve.value)), child: child),
      ),
      child: widget.child,
    );
  }
}
