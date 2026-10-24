import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/constants/app_images.dart';
import '../../../core/router/route_names.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../shared/widgets/app_sheet.dart';
import '../../../shared/widgets/section_header.dart';
import '../../../shared/widgets/theme_toggle_button.dart';
import '../../../web/pages/web_welcome_page.dart';
import '../../../web/web_get_app.dart';
import '../../../web/web_layout.dart';
import '../../../web/web_strings.dart';
import '../../../web/web_theme.dart';
import '../../grounds/providers/venue_providers.dart';
import '../../grounds/widgets/sport_icon.dart';
import '../providers/auth_providers.dart';
import '../widgets/dzong_hero.dart';

/// A2 Welcome
/// Purpose: What people come to do comes first, explained before they
/// choose. Sports lead: book a ground (browsing needs no account), straight
/// to one sport if they like, or follow the tournaments; or, for those who
/// run a ground, send it for approval (no account needed).
/// Home services comes after, and splits into finding a worker (signs up a
/// customer) and offering services (signs up a worker). Logging in, for
/// everyone with an account, closes the page.
/// Layout: the brand's roof (as on log in, so the two read as one app) with
/// the logo and Log in across the top, staying there while the rest scrolls,
/// then a sports headline and why to trust it; then Book a sports ground as the featured card, with a tile for
/// each sport, and Tournaments under it; then, set apart as the second
/// service, Home services. Home services opens a sheet with its two halves,
/// each saying who it's for.
/// Backend: None; remembers the chosen role for sign-up.
/// Done when: Each choice opens sign-up with its role, the grounds (narrowed
/// to a sport from its tile), or the tournaments; Log in opens login.
class WelcomeScreen extends ConsumerWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void continueAs(String? role) {
      ref.read(chosenRoleProvider.notifier).state = role;
      context.push(Routes.login);
    }

    // Someone who runs a ground sends it for approval, with no account.
    void registerGround() => context.push(Routes.registerGround);

    final p = context.palette;
    final text = Theme.of(context).textTheme;
    final barExtent = MediaQuery.paddingOf(context).top + _TopBar.height;

    Future<void> chooseHomeService() async {
      final role = await _chooseHomeService(context);
      if (role != null) continueAs(role); // signs up
    }

    // The website, at any width: its landing page, sports only (lib/web/),
    // so a phone's browser shows all of it too. A narrow window doesn't get
    // the web's theme by itself (WebTheme.scope), so the page brings it.
    // The phone apps keep the screen below.
    if (WebLayout.sportsOnly) {
      final page = WebWelcomePage(
        onLogIn: () => continueAs(null),
        onSignUp: () => continueAs(UserRole.player),
        onRegisterGround: registerGround,
      );
      if (WebLayout.isWide(context)) return page;
      final dark = Theme.of(context).brightness == Brightness.dark;
      return Theme(data: dark ? WebTheme.dark : WebTheme.light, child: page);
    }

    return AnnotatedRegion<SystemUiOverlayStyle>(
      // White status bar icons on the roof.
      value: SystemUiOverlayStyle.light.copyWith(statusBarColor: Colors.transparent),
      child: Scaffold(
        body: CustomScrollView(
          physics: const ClampingScrollPhysics(),
          slivers: [
            // The logo and Log in stay at the top; the rest scrolls under them.
            SliverPersistentHeader(
              pinned: true,
              delegate: _TopBarDelegate(extent: barExtent, onLogIn: () => continueAs(null)),
            ),
            SliverToBoxAdapter(
              // Kept short and close-set. The roof reaches up behind the bar,
              // so at the top the two are one.
              child: DzongHero(
                lift: 24,
                bleed: barExtent,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(Space.lg, Space.xs, Space.lg, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          AppStrings.welcomeTitle,
                          style: text.headlineSmall?.copyWith(
                            color: Colors.white,
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.7,
                            height: 1.12,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        // The website is the sports side alone.
                        WebLayout.sportsOnly ? WebStrings.tagline : AppStrings.tagline,
                        style: text.bodyLarge?.copyWith(
                          color: Colors.white.withValues(alpha: 0.9),
                          fontWeight: FontWeight.w500,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: Space.sm),
                      // Why it can be trusted: grounds and workers are
                      // checked by admins, and only real customers review.
                      const Wrap(
                        spacing: Space.xs,
                        runSpacing: Space.xs,
                        children: [
                          _TrustPoint(icon: Icons.verified_rounded, label: AppStrings.trustVerified),
                          _TrustPoint(icon: Icons.star_rounded, label: AppStrings.trustReviews),
                          _TrustPoint(icon: Icons.place_rounded, label: AppStrings.trustNearby),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.xl),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SectionHeader(AppStrings.whatToDo),
                      const SizedBox(height: Space.sm),
                      // Sports first: the grounds, featured, then the
                      // tournaments played on them. Both are open to
                      // everyone; booking or registering asks them to log in.
                      const _GroundsCard(),
                      const SizedBox(height: Space.sm),
                      _ChoiceCard(
                        icon: Icons.emoji_events_rounded,
                        title: AppStrings.tournaments,
                        info: AppStrings.tournamentsInfo,
                        onTap: () => context.push(Routes.tournaments),
                      ),
                      const SizedBox(height: Space.sm),
                      _ChoiceCard(
                        icon: Icons.add_business_rounded,
                        title: AppStrings.registerGround,
                        info: AppStrings.registerGroundInfo,
                        onTap: registerGround,
                      ),
                      // In a phone's browser: the app, which has the rest.
                      if (WebLayout.sportsOnly) ...[
                        const SizedBox(height: Space.xl),
                        const WebGetAppCard(),
                      ],
                      // The second service, set apart under a quieter label;
                      // the website leaves it to the phone apps.
                      if (!WebLayout.sportsOnly) ...[
                        const SizedBox(height: Space.xl),
                        Semantics(
                          header: true,
                          child: Text(
                            AppStrings.moreFromKuzuHelp,
                            style: text.titleSmall?.copyWith(color: p.muted, fontWeight: FontWeight.w700),
                          ),
                        ),
                        const SizedBox(height: Space.xs),
                        _ChoiceCard(
                          icon: Icons.handyman_rounded,
                          title: AppStrings.homeServices,
                          info: AppStrings.homeServicesInfo,
                          // Then: finding a worker, or being one.
                          onTap: chooseHomeService,
                        ),
                      ],
                    ],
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

/// [_TopBar], pinned: the same height however far the page scrolls.
class _TopBarDelegate extends SliverPersistentHeaderDelegate {
  final double extent;
  final VoidCallback onLogIn;

  const _TopBarDelegate({required this.extent, required this.onLogIn});

  @override
  double get minExtent => extent;

  @override
  double get maxExtent => extent;

  // Fills in over the first few points of scrolling, as the headline
  // starts to slide under it.
  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) =>
      _TopBar(fill: (shrinkOffset / Space.xs).clamp(0.0, 1.0), onLogIn: onLogIn);

  @override
  bool shouldRebuild(_TopBarDelegate oldDelegate) => oldDelegate.extent != extent || oldDelegate.onLogIn != onLogIn;
}

/// The logo and Log in, across the top under the status bar. Clear at the
/// top of the page, over the roof behind it; once the page scrolls under it,
/// it takes the roof's colours and a shadow ([fill], 0 to 1), so what passes
/// beneath doesn't show through.
class _TopBar extends StatelessWidget {
  /// Its height under the status bar: the row (Log in's tap target) and a gap.
  static const height = _rowHeight + Space.xs;
  static const _rowHeight = 48.0;

  final double fill;
  final VoidCallback onLogIn;

  const _TopBar({required this.fill, required this.onLogIn});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Stack(
      fit: StackFit.expand,
      children: [
        Opacity(
          opacity: fill,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: p.hero,
              boxShadow: [
                BoxShadow(color: Colors.black.withValues(alpha: 0.2), blurRadius: 12, offset: const Offset(0, 3)),
              ],
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(Space.lg, MediaQuery.paddingOf(context).top, Space.lg, Space.xs),
          // The bar's height is fixed, so large text is capped to fit it.
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.3,
            child: Row(
              children: [
                const _LogoPill(),
                const Spacer(),
                // Light or dark before logging in, without Settings: white on the roof.
                ThemeToggleButton(color: Colors.white, background: Colors.white.withValues(alpha: 0.14)),
                const SizedBox(width: Space.xs),
                // Everyone with an account logs in, whatever they use the app
                // for: up here, so it's always in sight. Solid white like the
                // logo, in the brand's orange in dark mode too (the light one
                // fails contrast on white).
                FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 40),
                    padding: const EdgeInsets.symmetric(horizontal: Space.lg),
                    backgroundColor: Colors.white,
                    foregroundColor: AppPalette.light.brand,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.lg)),
                    textStyle:
                        Theme.of(context).textTheme.labelLarge?.copyWith(fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                  onPressed: onLogIn,
                  child: const Text(AppStrings.logIn),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// The logo, mark and name, on a white pill: its dark brown 'Kuzu' needs a
/// light ground, in dark mode too.
class _LogoPill extends StatelessWidget {
  const _LogoPill();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: AppStrings.appName,
      header: true,
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(Space.xs, Space.xxs, Space.md, Space.xxs),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(Radii.lg),
          boxShadow: [
            BoxShadow(color: Colors.black.withValues(alpha: 0.18), blurRadius: 20, offset: const Offset(0, 8)),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.asset(AppImages.mark, height: 32),
            const SizedBox(width: 6),
            Image.asset(AppImages.wordmark, height: 18),
          ],
        ),
      ),
    );
  }
}

/// A gold icon and white [label] on a frosted pill, on the roof.
class _TrustPoint extends StatelessWidget {
  final IconData icon;
  final String label;

  const _TrustPoint({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 6, Space.sm, 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: context.palette.gold),
          const SizedBox(width: 6),
          Text(
            label,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
          ),
        ],
      ),
    );
  }
}

/// The sports a tile on [_GroundsCard] opens straight to.
const _sports = [Sport.futsal, Sport.football, Sport.basketball, Sport.badminton];

/// Book a sports ground, the service Kuzu Help leads with: brand-edged, with
/// the filled icon, and under it a tile for each sport that opens the grounds
/// narrowed to it.
class _GroundsCard extends ConsumerWidget {
  const _GroundsCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;

    // All the grounds when [sport] is null, so a sport picked before is let go.
    void open(String? sport) {
      ref.read(sportFilterProvider.notifier).state = sport;
      context.push(Routes.grounds);
    }

    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.xl),
        side: BorderSide(color: p.brand.withValues(alpha: 0.45), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _ChoiceRow(
            icon: anySportIcon,
            title: AppStrings.browseGrounds,
            info: AppStrings.browseGroundsInfo,
            filled: true,
            onTap: () => open(null),
          ),
          Divider(height: 1, thickness: 1, indent: Space.md, endIndent: Space.md, color: p.line),
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.sm, Space.sm, Space.sm, Space.md),
            child: Row(
              children: [
                for (final (i, sport) in _sports.indexed) ...[
                  if (i > 0) const SizedBox(width: Space.xs),
                  Expanded(child: _SportTile(sport: sport, onTap: () => open(sport))),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One sport: its icon on a tinted tile, and its name under it.
class _SportTile extends StatelessWidget {
  final String sport;
  final VoidCallback onTap;

  const _SportTile({required this.sport, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(Radii.md),
          child: Padding(
            padding: const EdgeInsets.all(Space.xxs),
            child: Column(
              children: [
                Container(
                  height: 52,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: p.brandTint, borderRadius: BorderRadius.circular(Radii.md)),
                  child: Icon(sportIcon(sport), size: 28, color: p.brand),
                ),
                const SizedBox(height: 6),
                // Shrinks rather than cut off with large text.
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    AppStrings.sportLabel(sport),
                    maxLines: 1,
                    semanticsLabel: AppStrings.sportGrounds(sport),
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: p.inkSoft,
                        ),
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

/// One choice, the same everywhere on Welcome and in Home services, on its
/// own card (with [color], if given). See [_ChoiceRow].
class _ChoiceCard extends StatelessWidget {
  final IconData icon;
  final String? tag;
  final String title;
  final String info;
  final Color? color;
  final VoidCallback onTap;

  const _ChoiceCard({
    required this.icon,
    required this.title,
    required this.info,
    required this.onTap,
    this.tag,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      color: color,
      child: _ChoiceRow(icon: icon, tag: tag, title: title, info: info, onTap: onTap),
    );
  }
}

/// A choice's tappable row: an icon, an optional [tag] saying who it's for,
/// the [title], one sentence of [info], and a chevron. [filled]: the
/// brand-filled icon of the choice Kuzu Help leads with.
class _ChoiceRow extends StatelessWidget {
  final IconData icon;
  final String? tag;
  final String title;
  final String info;
  final bool filled;
  final VoidCallback onTap;

  const _ChoiceRow({
    required this.icon,
    required this.title,
    required this.info,
    required this.onTap,
    this.tag,
    this.filled = false,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final text = Theme.of(context).textTheme;
    final tag = this.tag;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Space.md, Space.md, Space.sm, Space.md),
        child: Row(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: filled ? p.brand : p.brandTint,
                borderRadius: BorderRadius.circular(Radii.lg),
              ),
              child: Icon(icon, size: 28, color: filled ? p.onBrand : p.brand),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (tag != null) ...[
                    Text(tag, style: text.labelMedium?.copyWith(color: p.onBrandTint, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                  ],
                  Text(title, style: text.titleMedium?.copyWith(fontSize: 17, fontWeight: FontWeight.w800)),
                  const SizedBox(height: Space.xxs),
                  Text(info, style: TextStyle(fontSize: 14, height: 1.4, color: p.inkSoft)),
                ],
              ),
            ),
            const SizedBox(width: Space.xs),
            Icon(Icons.chevron_right_rounded, color: filled ? p.brand : p.muted),
          ],
        ),
      ),
    );
  }
}

/// Home services, split in two: finding a worker (signs up a customer) or
/// being one (signs up a worker). Returns the role chosen, or null if closed.
Future<String?> _chooseHomeService(BuildContext context) => showAppSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (context) {
        final p = context.palette;
        final text = Theme.of(context).textTheme;
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.xl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text(AppStrings.homeServices, style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
              ),
              const SizedBox(height: Space.xxs),
              Text(AppStrings.homeServicesQuestion, style: text.bodyLarge?.copyWith(color: p.muted)),
              const SizedBox(height: Space.md),
              _ChoiceCard(
                icon: Icons.search_rounded,
                tag: AppStrings.needServiceWho,
                title: AppStrings.needService,
                info: AppStrings.needServiceInfo,
                color: p.canvas,
                onTap: () => Navigator.pop(context, UserRole.customer),
              ),
              const SizedBox(height: Space.sm),
              _ChoiceCard(
                icon: Icons.handyman_outlined,
                tag: AppStrings.offerServiceWho,
                title: AppStrings.offerService,
                info: AppStrings.offerServiceInfo,
                color: p.canvas,
                onTap: () => Navigator.pop(context, UserRole.worker),
              ),
            ],
          ),
        );
      },
    );
