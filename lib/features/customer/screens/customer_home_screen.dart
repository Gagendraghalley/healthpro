import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/router/route_names.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/error_messages.dart';
import '../../../shared/widgets/app_bar_logo.dart';
import '../../../shared/widgets/brand_panel.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/error_view.dart';
import '../../../shared/widgets/info_note.dart';
import '../../../shared/widgets/loading_view.dart';
import '../../../shared/widgets/search_box_button.dart';
import '../../../shared/widgets/section_header.dart';
import '../../grounds/screens/venue_list_screen.dart';
import '../../grounds/widgets/sport_icon.dart';
import '../../notifications/widgets/notifications_button.dart';
import '../../profile/providers/profile_providers.dart';
import '../../profile/widgets/settings_button.dart';
import '../providers/search_providers.dart';
import '../widgets/category_grid.dart';
import '../widgets/dzongkhag_selector.dart';

/// The services Customer Home offers; one shows at a time.
enum HomeService { homeServices, sportsGrounds, partyDining }

/// Party & dining is hidden until it's ready; set to true to show its tile again.
const showPartyDining = false;

/// Which service Customer Home shows. Home services until the customer picks another.
final homeServiceProvider = StateProvider<HomeService>((ref) => HomeService.homeServices);

/// C1 Customer home
/// Purpose: Help customers find a service quickly: home services (workers),
/// sports grounds to book, and, soon, party and dining bookings.
/// Sports grounds only show for accounts that use them too (the player role,
/// UserRole.addable) and for admins: someone who signed up to find workers
/// sees home services only.
/// Layout: everything that decides the results sits in the brand panel (what,
/// search, where); then the two places returning customers go back to, as a
/// slim row; then the services, three a row so they fit the first screen,
/// with why they can be trusted right under them.
/// Backend: Reads service_categories; venue_directory for sports grounds.
/// Done when: Tapping a category opens the list for the selected dzongkhag,
/// and Sports grounds lists the venues there.
class CustomerHomeScreen extends ConsumerWidget {
  const CustomerHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(myProfileProvider).valueOrNull;
    final playsToo = profile?.hasRole(UserRole.player) ?? false; // true for admins
    final picked = ref.watch(homeServiceProvider);
    // Kept from another account on this phone, or from before the role was taken away.
    final service = picked == HomeService.sportsGrounds && !playsToo ? HomeService.homeServices : picked;
    final name = profile?.fullName.trim();
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const AppBarLogo(), actions: const [NotificationsButton(), SettingsButton()]),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () => switch (service) {
            HomeService.sportsGrounds => refreshSportsGrounds(ref),
            _ => ref.refresh(categoriesProvider.future),
          },
          child: ListView(
            padding: const EdgeInsets.fromLTRB(Space.lg, Space.xs, Space.lg, Space.section),
            children: [
              BrandPanel(
                padding: const EdgeInsets.fromLTRB(Space.lg, 22, Space.lg, Space.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      AppStrings.greeting(name),
                      style: text.headlineSmall?.copyWith(color: Colors.white),
                    ),
                    const SizedBox(height: Space.xxs),
                    Text(
                      switch (service) {
                        HomeService.homeServices => AppStrings.whatDoYouNeed,
                        HomeService.sportsGrounds => AppStrings.bookAGround,
                        HomeService.partyDining => AppStrings.planAParty,
                      },
                      style: text.bodyLarge?.copyWith(color: Colors.white, fontWeight: FontWeight.w500),
                    ),
                    if (service == HomeService.homeServices) ...[
                      const SizedBox(height: Space.md),
                      const SearchBoxButton(hint: AppStrings.searchWorkers, route: Routes.searchWorkers),
                      const SizedBox(height: Space.sm),
                      // Where the workers come from: it changes every list, so
                      // it sits with the search, not down by the services.
                      Row(
                        children: [
                          Text(
                            AppStrings.yourArea,
                            style: text.labelLarge?.copyWith(color: Colors.white.withValues(alpha: 0.9)),
                          ),
                          const SizedBox(width: 10),
                          const Flexible(child: DzongkhagSelector(onBrand: true)),
                        ],
                      ),
                    ] else if (service == HomeService.sportsGrounds) ...[
                      const SizedBox(height: Space.md),
                      const SearchBoxButton(hint: AppStrings.searchGrounds, route: Routes.searchGrounds),
                    ],
                  ],
                ),
              ),
              // Only when there's more than one service to choose from.
              if (playsToo || showPartyDining) ...[
                const SizedBox(height: Space.md),
                _ServicePicker(selected: service, showSports: playsToo),
              ],
              const SizedBox(height: Space.md),
              switch (service) {
                HomeService.homeServices => const _HomeServices(),
                HomeService.sportsGrounds => const SportsGroundsSection(),
                HomeService.partyDining => const Padding(
                    padding: EdgeInsets.only(top: Space.md),
                    child: EmptyState(icon: Icons.celebration_outlined, message: AppStrings.partyComingSoon),
                  ),
              },
            ],
          ),
        ),
      ),
    );
  }
}

/// Home services, Sports grounds when [showSports], and Party & dining (soon)
/// when [showPartyDining] is on: one bar of segments, the chosen one raised.
class _ServicePicker extends ConsumerWidget {
  final HomeService selected;
  final bool showSports;

  const _ServicePicker({required this.selected, required this.showSports});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    void select(HomeService service) => ref.read(homeServiceProvider.notifier).state = service;

    return Container(
      padding: const EdgeInsets.all(Space.xxs),
      decoration: BoxDecoration(
        color: p.surfaceSunken,
        borderRadius: BorderRadius.circular(Radii.lg + Space.xxs),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Grounds first: the service Kuzu Help leads with.
            if (showSports)
              Expanded(
                child: _Segment(
                  icon: anySportIcon,
                  label: AppStrings.sportsGrounds,
                  selected: selected == HomeService.sportsGrounds,
                  onTap: () => select(HomeService.sportsGrounds),
                ),
              ),
            Expanded(
              child: _Segment(
                icon: Icons.handyman_rounded,
                label: AppStrings.homeServices,
                selected: selected == HomeService.homeServices,
                onTap: () => select(HomeService.homeServices),
              ),
            ),
            if (showPartyDining)
              Expanded(
                child: _Segment(
                  icon: Icons.celebration_rounded,
                  label: AppStrings.partyDining,
                  badge: AppStrings.comingSoon,
                  selected: selected == HomeService.partyDining,
                  onTap: () => select(HomeService.partyDining),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Segment extends StatelessWidget {
  final IconData icon;
  final String label;
  final String? badge;
  final bool selected;
  final VoidCallback onTap;

  const _Segment({
    required this.icon,
    required this.label,
    this.badge,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final badge = this.badge;
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.lg));
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? p.surface : Colors.transparent,
        shape: shape,
        elevation: selected ? 1 : 0,
        shadowColor: Colors.black.withValues(alpha: 0.2),
        child: InkWell(
          customBorder: shape,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.xs, vertical: Space.sm),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 20, color: selected ? p.brand : p.muted),
                const SizedBox(width: Space.xs),
                Flexible(
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                      fontSize: 14.5,
                      height: 1.25,
                      color: selected ? p.ink : p.muted,
                    ),
                  ),
                ),
                if (badge != null) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(color: p.gold, borderRadius: BorderRadius.circular(Radii.sm)),
                    // Dark ink on gold in both modes.
                    child: Text(
                      badge,
                      style: TextStyle(color: AppPalette.light.ink, fontWeight: FontWeight.w700, fontSize: 12),
                    ),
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

/// The first service: saved workers and job requests, then the categories of
/// work, then why the workers can be trusted.
class _HomeServices extends ConsumerWidget {
  const _HomeServices();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final categories = ref.watch(categoriesProvider);
    final text = Theme.of(context).textTheme;

    return categories.when(
      loading: () => const Padding(padding: EdgeInsets.all(Space.xxl), child: LoadingView()),
      error: (e, _) => ErrorView(message: ErrorMessages.from(e), onRetry: () => ref.invalidate(categoriesProvider)),
      data: (categories) => categories.isEmpty
          ? const EmptyState(icon: Icons.handyman_outlined, message: AppStrings.noServicesYet)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: _Shortcut(
                          icon: Icons.favorite_rounded,
                          color: p.heart,
                          label: AppStrings.savedWorkers,
                          route: Routes.savedWorkers,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _Shortcut(
                          icon: Icons.assignment_outlined,
                          color: p.brand,
                          label: AppStrings.myJobRequests,
                          route: Routes.jobs,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: Space.xl),
                const SectionHeader(AppStrings.services),
                const SizedBox(height: 2),
                Text(AppStrings.tapAService, style: text.bodyMedium?.copyWith(color: p.muted, fontSize: 15)),
                const SizedBox(height: 14),
                CategoryGrid(
                  categories: categories,
                  onTap: (category) {
                    ref.read(selectedCategoryProvider.notifier).state = category;
                    context.push(Routes.workerList);
                  },
                ),
                const SizedBox(height: Space.xxs),
                InfoNote(
                  icon: Icons.verified_user_rounded,
                  iconColor: p.status(StatusTone.verified).foreground,
                  text: AppStrings.trustNote,
                ),
              ],
            ),
    );
  }
}

/// A slim card button: the places returning customers go back to.
class _Shortcut extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final String route;

  const _Shortcut({required this.icon, required this.color, required this.label, required this.route});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Card(
      child: InkWell(
        onTap: () => context.push(route),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.sm, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: p.isDark ? 0.18 : 0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: color, size: 19),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5, height: 1.3)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
