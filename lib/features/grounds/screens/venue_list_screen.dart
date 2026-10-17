import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/constants/dzongkhags.dart';
import '../../../core/location/location_service.dart';
import '../../../core/location/my_position.dart';
import '../../../core/router/route_names.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/bhutan_time.dart';
import '../../../core/utils/error_messages.dart';
import '../../../shared/models/venue.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/error_view.dart';
import '../../../shared/widgets/icon_tile.dart';
import '../../../shared/widgets/info_note.dart';
import '../../../shared/widgets/loading_view.dart';
import '../../../shared/widgets/location_problem.dart';
import '../../../shared/widgets/search_box_button.dart';
import '../../../shared/widgets/section_header.dart';
import '../../../web/web_card_grid.dart';
import '../../../web/web_layout.dart';
import '../../../web/web_strings.dart';
import '../../../web/web_widgets.dart';
import '../../auth/data/auth_repository.dart';
import '../../customer/providers/search_providers.dart';
import '../../customer/widgets/dzongkhag_selector.dart';
import '../providers/booking_providers.dart';
import '../providers/opponent_providers.dart';
import '../providers/venue_providers.dart';
import '../widgets/opponent_manager_sheets.dart' show opponentIcon;
import '../widgets/sport_icon.dart';
import '../widgets/venue_card.dart';
import 'play_tonight_screen.dart' show playTonightIcon;

/// Sports grounds, on their own screen (workers, whose home is their
/// dashboard, and visitors from Welcome who haven't logged in). Customers see
/// the same list on Customer Home, and players on theirs (PlayerHomeScreen).
class VenueListScreen extends ConsumerWidget {
  const VenueListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // A wide browser window: the page opens on the website's night panel,
    // with the search on it, rather than a bar.
    if (WebLayout.isWide(context)) {
      return Scaffold(
        body: RefreshIndicator(
          onRefresh: () => refreshSportsGrounds(ref),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(Space.lg, 28, Space.lg, 48),
            children: [
              WebReveal(
                child: WebHero(
                  title: AppStrings.sportsGrounds,
                  subtitle: WebStrings.groundsHint,
                  child: WebSearchField(
                    hint: AppStrings.searchGrounds,
                    onTap: () => context.push(Routes.searchGrounds),
                  ),
                ),
              ),
              const SizedBox(height: 28),
              const SportsGroundsSection(showTitle: false),
            ],
          ),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.sportsGrounds)),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () => refreshSportsGrounds(ref),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
            children: const [
              SearchBoxButton(hint: AppStrings.searchGrounds, route: Routes.searchGrounds, outlined: true),
              SizedBox(height: 20),
              SportsGroundsSection(),
            ],
          ),
        ),
      ),
    );
  }
}

/// Pull to refresh on a list of sports grounds: the venues, the customer's
/// bookings, the free times and open matches, and where the phone is now (it
/// may have moved).
Future<void> refreshSportsGrounds(WidgetRef ref) {
  ref.invalidate(myPositionProvider);
  ref.invalidate(openMatchesProvider);
  ref.invalidate(freeTimesProvider);
  return Future.wait([ref.refresh(venuesProvider.future), ref.refresh(myBookingsProvider.future)]);
}

/// Venues in the chosen dzongkhag, which can be narrowed to one sport, and
/// the way to My bookings (once logged in). Not scrollable itself: it sits in a list.
/// [showTitle] false: the page above it already says Sports grounds.
class SportsGroundsSection extends ConsumerWidget {
  final bool showTitle;

  const SportsGroundsSection({super.key, this.showTitle = true});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final venues = ref.watch(venuesProvider);
    final loggedIn = ref.watch(authRepositoryProvider).isLoggedIn;
    final text = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // A wide browser window has My bookings in its sidebar already.
        if (loggedIn && !WebLayout.isWide(context)) ...[
          const _MyBookingsCard(),
          const SizedBox(height: 12),
        ],
        // Play tonight, Find a match and Tournaments, in view from the start.
        const _Shortcuts(),
        const SizedBox(height: 24),
        if (showTitle) ...[
          const SectionHeader(AppStrings.sportsGrounds),
          const SizedBox(height: 10),
        ],
        Row(
          children: [
            Text(AppStrings.yourArea, style: text.labelLarge?.copyWith(color: context.palette.muted)),
            const SizedBox(width: 12),
            const Flexible(child: DzongkhagSelector()),
          ],
        ),
        const SizedBox(height: 16),
        venues.when(
          loading: () => const Padding(padding: EdgeInsets.all(32), child: LoadingView()),
          error: (e, _) => ErrorView(message: ErrorMessages.from(e), onRetry: () => ref.invalidate(venuesProvider)),
          data: (venues) => _VenueResults(venues: venues),
        ),
        const SizedBox(height: 8),
        InfoNote(
          icon: Icons.verified_user_outlined,
          iconColor: context.palette.success,
          text: AppStrings.venuesCheckedNote,
        ),
      ],
    );
  }
}

class _VenueResults extends ConsumerWidget {
  final List<Venue> venues;

  const _VenueResults({required this.venues});

  /// Finds the phone, asking to use its location if need be; says why not
  /// when it can't. True once found.
  static Future<bool> _findPhone(BuildContext context, WidgetRef ref) async {
    try {
      await ref.read(myPositionProvider.notifier).locate();
      return true;
    } on LocationUnavailable catch (e) {
      if (context.mounted) showLocationProblem(context, ref.read(locationServiceProvider), e.problem);
      return false;
    }
  }

  /// Nearest first: finds the phone first, if need be.
  Future<void> _sortByDistance(BuildContext context, WidgetRef ref, bool on) async {
    if (on && ref.read(myPositionProvider).valueOrNull == null && !await _findPhone(context, ref)) return;
    ref.read(nearestFirstProvider.notifier).state = on;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sport = ref.watch(sportFilterProvider);
    final everywhere = ref.watch(selectedDzongkhagProvider).valueOrNull == kAllDzongkhags;
    final position = ref.watch(myPositionProvider);
    final here = position.valueOrNull;
    final nearestFirst = ref.watch(nearestFirstProvider) && here != null;
    // Only the sports these venues have, in the usual order.
    final sports = [for (final s in Sport.all) if (venues.any((v) => v.sports.contains(s))) s];
    final choosesSport = sports.length > 1 || sport != null;
    final onMap = venues.any((v) => v.coordinates != null);

    double? distanceTo(Venue venue) => switch ((here, venue.coordinates)) {
          (final from?, final to?) => from.distanceKm(to),
          _ => null,
        };
    final shown = sport == null ? [...venues] : venues.where((v) => v.sports.contains(sport)).toList();
    // Grounds not on the map yet go last.
    if (nearestFirst) {
      shown.sort((a, b) => (distanceTo(a) ?? double.infinity).compareTo(distanceTo(b) ?? double.infinity));
    }

    void select(String? choice) => ref.read(sportFilterProvider.notifier).state = choice;

    Widget card(Venue venue) => VenueCard(
          venue: venue,
          distanceKm: distanceTo(venue),
          onTap: () => context.push(Routes.venueDetailsFor(venue.id)),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (onMap || choosesSport) ...[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (onMap)
                FilterChip(
                  avatar: position.isLoading
                      ? const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
                      : Icon(Icons.near_me_rounded, size: 18, color: context.palette.brand),
                  showCheckmark: false,
                  label: const Text(AppStrings.nearestFirst),
                  selected: nearestFirst,
                  onSelected: position.isLoading ? null : (on) => _sortByDistance(context, ref, on),
                ),
              if (choosesSport) ...[
                ChoiceChip(
                  label: const Text(AppStrings.allSports),
                  selected: sport == null,
                  onSelected: (_) => select(null),
                ),
                for (final s in {...sports, if (sport != null) sport})
                  ChoiceChip(
                    label: Text(AppStrings.sportLabel(s)),
                    selected: sport == s,
                    onSelected: (_) => select(sport == s ? null : s),
                  ),
              ],
            ],
          ),
          const SizedBox(height: 16),
        ],
        // Not allowed yet, or only once (iOS forgets that when the app closes).
        if (onMap && here == null && shown.isNotEmpty && !ref.watch(distancePromptClosedProvider)) ...[
          _DistancePrompt(
            finding: position.isLoading,
            onTap: () => _findPhone(context, ref),
            onClose: () => ref.read(distancePromptClosedProvider.notifier).state = true,
          ),
          const SizedBox(height: 12),
        ],
        if (shown.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: EmptyState(
              icon: anySportIcon,
              message: sport != null && venues.isNotEmpty
                  ? AppStrings.noVenuesForSport(sport)
                  : AppStrings.noVenuesYet(everywhere: everywhere),
            ),
          )
        // A wide browser window: side by side.
        else if (WebLayout.isWide(context))
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: WebCardGrid(children: [for (final venue in shown) card(venue)]),
          )
        else
          for (final venue in shown) ...[
            card(venue),
            const SizedBox(height: 12),
          ],
      ],
    );
  }
}

/// 'See how far each ground is': uses the phone's location when tapped, until
/// closed with its ✕.
class _DistancePrompt extends StatelessWidget {
  final bool finding;
  final VoidCallback onTap;
  final VoidCallback onClose;

  const _DistancePrompt({required this.finding, required this.onTap, required this.onClose});

  @override
  Widget build(BuildContext context) {
    return Card(
      color: context.palette.brandTint,
      child: InkWell(
        onTap: finding ? null : onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
          child: Row(
            children: [
              SizedBox.square(
                dimension: 24,
                child: finding
                    ? const Padding(padding: EdgeInsets.all(3), child: CircularProgressIndicator(strokeWidth: 2))
                    : Icon(Icons.near_me_rounded, color: context.palette.brand),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(AppStrings.distancePrompt, style: TextStyle(fontWeight: FontWeight.w700, color: context.palette.ink)),
                    SizedBox(height: 2),
                    Text(AppStrings.distancePromptHint, style: TextStyle(fontSize: 13.5, color: context.palette.inkSoft)),
                  ],
                ),
              ),
              IconButton(
                tooltip: AppStrings.close,
                icon: Icon(Icons.close_rounded, size: 20, color: context.palette.muted),
                onPressed: onClose,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The other ways to play, side by side above the grounds so they're never
/// scrolled out of sight: every time still free today (Play tonight), teams
/// that need an opponent (Find a match), and tournaments, each with how many
/// there are in the chosen area.
class _Shortcuts extends ConsumerWidget {
  const _Shortcuts();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final free = ref.watch(freeTimesProvider(BhutanTime.today())).valueOrNull?.length ?? 0;
    final open = ref.watch(openMatchesProvider).valueOrNull?.where((m) => !m.isMine).length ?? 0;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: _ShortcutTile(
              icon: playTonightIcon,
              title: AppStrings.playTonight,
              subtitle: AppStrings.playTonightShort(free),
              highlighted: free > 0,
              onTap: () => context.push(Routes.playTonight),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _ShortcutTile(
              icon: opponentIcon,
              title: AppStrings.findMatch,
              subtitle: AppStrings.findMatchShort(open),
              badge: open,
              onTap: () => context.push(Routes.findMatch),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _ShortcutTile(
              icon: Icons.emoji_events_outlined,
              title: AppStrings.tournaments,
              subtitle: AppStrings.tournamentsShort,
              onTap: () => context.push(Routes.tournaments),
            ),
          ),
        ],
      ),
    );
  }
}

class _ShortcutTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final int badge;
  final bool highlighted;
  final VoidCallback onTap;

  const _ShortcutTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.badge = 0,
    this.highlighted = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Card(
      margin: EdgeInsets.zero,
      color: highlighted ? p.brandTint : null,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: highlighted ? p.brand.withValues(alpha: 0.3) : p.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 14, 10, 12),
          child: Column(
            children: [
              Badge(
                isLabelVisible: badge > 0,
                backgroundColor: p.brand,
                label: Text('$badge'),
                child: IconTile(icon: icon, size: 44),
              ),
              const SizedBox(height: 8),
              // One line, a little smaller on a narrow phone rather than broken mid-word.
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  title,
                  maxLines: 1,
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5, height: 1.2),
                ),
              ),
              const SizedBox(height: 3),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: highlighted ? p.brand : p.muted, fontSize: 12.5, height: 1.25),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The customer's bookings: how many are still to come, and when the next is.
class _MyBookingsCard extends ConsumerWidget {
  const _MyBookingsCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final upcoming = [...?ref.watch(myBookingsProvider).valueOrNull?.where((b) => b.isUpcoming())]
      ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
    final next = upcoming.firstOrNull;
    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        leading: Badge(
          isLabelVisible: upcoming.isNotEmpty,
          backgroundColor: context.palette.brand,
          label: Text('${upcoming.length}'),
          child: const IconTile(icon: Icons.event_available_rounded, size: 44),
        ),
        title: const Text(AppStrings.myBookings, style: TextStyle(fontWeight: FontWeight.w700)),
        subtitle: next == null
            ? null
            : Text(AppStrings.nextBooking(AppStrings.bookingTime(next.startsAt, next.endsAt), next.venueName)),
        trailing: Icon(Icons.chevron_right_rounded, color: context.palette.muted),
        onTap: () => context.push(Routes.myBookings),
      ),
    );
  }
}
