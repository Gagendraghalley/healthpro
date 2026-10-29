import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/location/location_service.dart';
import '../../../core/location/my_position.dart';
import '../../../core/router/route_names.dart';
import '../../../core/sharing/share_links.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/launcher_utils.dart';
import '../../../shared/models/ground.dart';
import '../../../shared/models/venue.dart';
import '../../../shared/models/venue_review.dart';
import '../../../shared/widgets/async_view.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/icon_tile.dart';
import '../../../shared/widgets/info_note.dart';
import '../../../shared/widgets/location_problem.dart';
import '../../../shared/widgets/qr_code.dart';
import '../../../shared/widgets/section_header.dart';
import '../../../shared/widgets/share_sheet.dart';
import '../../../shared/widgets/star_rating.dart';
import '../../../web/web_layout.dart';
import '../../../web/web_widgets.dart';
import '../../admin/providers/admin_providers.dart';
import '../../auth/data/auth_repository.dart';
import '../../customer/data/contact_repository.dart';
import '../../customer/providers/contact_area.dart';
import '../../tournaments/widgets/ground_request_widgets.dart' show startOrganizing;
import '../data/venue_repository.dart';
import '../providers/booking_providers.dart';
import '../providers/opponent_providers.dart';
import '../providers/venue_providers.dart';
import '../widgets/open_match_widgets.dart';
import '../widgets/sport_icon.dart';
import '../widgets/status_pill.dart';
import '../widgets/venue_card.dart';
import '../widgets/week_timings.dart';

/// A venue's page
/// Purpose: Show customers the grounds, prices, each day's hours and reviews,
/// so they can choose a ground and book it, or call the venue; how far away
/// it is and directions in Google Maps, once it's on the map. Visitors who
/// haven't logged in see all of it too.
/// Backend: Reads venue_directory (or venues, for its manager and admins),
/// grounds with their opening hours, and venue_reviews.
/// Layout: booking comes first: 'Book', with the price beside it, stays
/// pinned at the foot of the page, Call and WhatsApp under it; a ground that
/// can't be booked keeps Call and WhatsApp as the main way in.
/// Done when: 'Book' opens the booking screen for that ground. The venue's
/// manager sees its page as customers do, without booking; admins also get a
/// way to run it. A ground shown before it has a manager says booking opens
/// soon, with WhatsApp only, and no reviews or cancelling rules.
class VenueDetailsScreen extends ConsumerWidget {
  final String venueId;

  const VenueDetailsScreen({super.key, required this.venueId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final details = ref.watch(venueDetailsProvider(venueId));
    final venue = details.valueOrNull?.venue;
    // A ground with no manager yet is nobody's, not that of a visitor who isn't logged in.
    final managerId = venue?.managerId;
    final isManager = managerId != null && managerId == ref.watch(authRepositoryProvider).userId;
    // Its type, price and timings; none until they're added.
    final ground = details.valueOrNull?.grounds.firstOrNull;
    // Only customers book, and only listed grounds with timings.
    final bookable = venue != null &&
        !isManager &&
        venue.isListed &&
        ground != null &&
        ground.isActive &&
        ground.slots.isNotEmpty;

    // A wide browser window: booking in a panel beside the page, which
    // starts with the venue's photo and name rather than an empty bar.
    final wide = WebLayout.isWide(context);
    final actions =
        venue == null || isManager ? null : _ActionBar(venue: venue, ground: bookable ? ground : null, inPanel: wide);

    return Scaffold(
      // Opened from a shared link, with nothing to go back to: the other grounds.
      appBar: wide
          ? null
          : AppBar(
              leading: context.canPop()
                  ? null
                  : IconButton(
                      tooltip: AppStrings.allGrounds,
                      icon: const Icon(Icons.arrow_back_rounded),
                      onPressed: () => context.go(Routes.grounds),
                    ),
            ),
      body: AsyncView(
        value: details,
        onRetry: () => ref.invalidate(venueDetailsProvider(venueId)),
        data: (details) => details == null
            ? const EmptyState(icon: anySportIcon, message: AppStrings.venueNotListed)
            : _VenuePage(details: details, isManager: isManager, wide: wide, side: wide ? actions : null),
      ),
      bottomNavigationBar: wide ? null : actions,
    );
  }
}

/// A wide browser window has no bar with a back arrow: back where they came
/// from, or (from a shared link) to every ground, to look at others.
class _BackToGrounds extends StatelessWidget {
  const _BackToGrounds();

  @override
  Widget build(BuildContext context) {
    final canPop = context.canPop();
    return Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        icon: const Icon(Icons.arrow_back_rounded),
        label: Text(canPop ? AppStrings.back : AppStrings.allGrounds),
        onPressed: () => canPop ? context.pop() : context.go(Routes.grounds),
      ),
    );
  }
}

class _VenuePage extends ConsumerWidget {
  final VenueDetails details;
  final bool isManager;
  final bool wide; // a wide browser window: no bar above, so its own way back
  final Widget? side; // beside the page, in a wide browser window

  const _VenuePage({required this.details, required this.isManager, this.wide = false, this.side});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final venue = details.venue;
    final isAdmin = ref.watch(isAdminProvider);
    // Its type, price and timings; none until they're added (only its manager and admins see it then).
    final ground = details.grounds.firstOrNull;
    final about = venue.description?.trim() ?? '';
    final policy = venue.cancellationPolicy?.trim() ?? '';
    final text = Theme.of(context).textTheme;
    // Not on Kuzu Help yet: players message it, and can't book or review it.
    final beforeManager = venue.shownBeforeManager;

    final children = [
      if (wide) ...[
        const _BackToGrounds(),
        const SizedBox(height: 8),
      ],
      if (isManager) ...[
        const InfoNote(icon: Icons.visibility_outlined, text: AppStrings.yourPublicVenue),
        const SizedBox(height: 16),
      ] else if (isAdmin) ...[
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          icon: const Icon(Icons.manage_accounts_outlined),
          label: const Text(AppStrings.manageVenue),
          onPressed: () => context.push(Routes.venueManageFor(venue.id)),
        ),
        const SizedBox(height: 16),
      ],
      if (beforeManager) ...[
        const InfoNote(icon: Icons.chat_rounded, text: AppStrings.bookingOpensSoon),
        const SizedBox(height: 16),
      ],
      _Header(venue: venue, showStatus: isManager || isAdmin),
      // Friends and teammates book it too: on WhatsApp, or anywhere. And a
      // player can ask for it for their own tournament.
      if (venue.isListed || beforeManager)
        Wrap(
          children: [
            TextButton.icon(
              icon: const Icon(Icons.share_outlined),
              label: const Text(AppStrings.shareThisGround),
              onPressed: () => shareMessage(context, ShareMessages.venue(venue)),
            ),
            if (!isManager && !isAdmin && venue.isListed && venue.hostsTournaments)
              TextButton.icon(
                icon: const Icon(Icons.emoji_events_outlined),
                label: const Text(AppStrings.organizeHere),
                onPressed: () =>
                    startOrganizing(context, ref, venueId: venue.id, returnTo: Routes.venueDetailsFor(venue.id)),
              ),
          ],
        ),
      if (about.isNotEmpty) ...[
        const SizedBox(height: 28),
        const SectionHeader(AppStrings.about),
        const SizedBox(height: 10),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Text(about, style: text.bodyLarge?.copyWith(color: context.palette.inkSoft)),
          ),
        ),
      ],
      const SizedBox(height: 28),
      const SectionHeader(AppStrings.timings),
      const SizedBox(height: 10),
      if (ground == null)
        const InfoNote(icon: Icons.schedule_rounded, text: AppStrings.noTimingsYet)
      else
        _GroundCard(ground: ground, beforeManager: beforeManager), // booked from the bar at the foot
      if (!beforeManager) ...[
        _OpenMatchesHere(venueId: venue.id),
        const SizedBox(height: 28),
        const SectionHeader(AppStrings.cancelling),
        const SizedBox(height: 10),
        InfoNote(
          icon: Icons.event_busy_outlined,
          text: [
            AppStrings.freeCancelNote(venue.freeCancelHours),
            if (policy.isNotEmpty) policy,
            venue.autoConfirm ? AppStrings.confirmedAtOnce : AppStrings.confirmedByVenue,
          ].join('\n\n'),
        ),
        const SizedBox(height: 28),
        _Reviews(
          venue: venue,
          isCustomer: ref.watch(authRepositoryProvider).isLoggedIn && !isManager && !isAdmin,
        ),
      ],
    ];

    if (side case final side?) {
      // No bar above it, so room at the top.
      return WebSplitPage(
          main: children, side: [side], padding: const EdgeInsets.fromLTRB(Space.lg, Space.xl, Space.lg, Space.xxxl));
    }
    return RefreshIndicator(
      onRefresh: () => Future.wait([
        ref.refresh(venueDetailsProvider(venue.id).future),
        ref.refresh(venueReviewsProvider(venue.id).future),
        ref.refresh(venueOpenMatchesProvider(venue.id).future),
      ]),
      child: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 32), children: children),
    );
  }
}

/// Teams that have this ground booked but no one to play, with "We'll
/// play"; nothing when there are none.
class _OpenMatchesHere extends ConsumerWidget {
  final String venueId;

  const _OpenMatchesHere({required this.venueId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final matches = ref.watch(venueOpenMatchesProvider(venueId)).valueOrNull ?? const [];
    if (matches.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 28),
        const SectionHeader(AppStrings.playHere),
        const SizedBox(height: 10),
        for (final m in matches) ...[
          OpenMatchCard(match: m, showVenue: false, returnTo: Routes.venueDetailsFor(venueId)),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _Header extends ConsumerWidget {
  final Venue venue;
  final bool showStatus; // the manager and admins see where it stands

  const _Header({required this.venue, required this.showStatus});

  /// Finds the phone, asking to use its location the first time.
  Future<void> _locate(BuildContext context, WidgetRef ref) async {
    try {
      await ref.read(myPositionProvider.notifier).locate();
    } on LocationUnavailable catch (e) {
      if (context.mounted) showLocationProblem(context, ref.read(locationServiceProvider), e.problem);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final place = venue.coordinates;
    final position = ref.watch(myPositionProvider);
    final here = position.valueOrNull;

    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          VenueCover(url: venue.coverUrl, height: 180),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(venue.name, style: text.headlineSmall),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Icon(Icons.location_on_outlined, size: 18, color: muted),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        [venue.address, venue.location]
                            .where((part) => part != null && part.trim().isNotEmpty)
                            .join(', '),
                        style: TextStyle(color: muted),
                      ),
                    ),
                  ],
                ),
                // Not on Kuzu Help yet: its number, for players to message or save.
                if (venue.shownBeforeManager) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Icon(Icons.chat_rounded, size: 18, color: muted),
                      const SizedBox(width: 4),
                      Flexible(
                        child: SelectableText(
                          AppStrings.whatsappNumberShown(venue.whatsappNumber ?? venue.phone),
                          style: TextStyle(fontWeight: FontWeight.w600, color: context.palette.inkSoft),
                        ),
                      ),
                    ],
                  ),
                ],
                if (place != null) ...[
                  const SizedBox(height: 4),
                  if (here != null)
                    Row(
                      children: [
                        Icon(Icons.near_me_rounded, size: 18, color: context.palette.brand),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            AppStrings.distanceFromYou(here.distanceKm(place)),
                            style: TextStyle(color: context.palette.brand, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    )
                  else
                    // The phone's place isn't known yet: asks to use it, here where it's wanted.
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        visualDensity: VisualDensity.compact,
                      ),
                      icon: position.isLoading
                          ? const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.near_me_rounded, size: 18),
                      label: const Text(AppStrings.showDistance),
                      onPressed: position.isLoading ? null : () => _locate(context, ref),
                    ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.directions_rounded),
                    label: const Text(AppStrings.directions),
                    onPressed: () => openDirections(context, place),
                  ),
                ],
                // Reviews come from bookings, which it doesn't take yet.
                if (!venue.shownBeforeManager) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      StarRating(rating: venue.avgRating),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          venue.reviewCount == 0 ? AppStrings.noReviewsShort : AppStrings.reviewCount(venue.reviewCount),
                          style: TextStyle(fontWeight: FontWeight.w600, color: context.palette.inkSoft),
                        ),
                      ),
                    ],
                  ),
                ],
                if (showStatus || venue.autoConfirm) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (showStatus) VenueStatusPill(venue: venue),
                      if (venue.autoConfirm) StatusPill(label: AppStrings.instantBooking, color: context.palette.success),
                    ],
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

/// The ground's type and surface, price, the week's timings, and 'Book'.
/// [beforeManager]: shown before it has a manager, so its price may not be
/// known and its times aren't booked here (the note above says so).
class _GroundCard extends StatelessWidget {
  final Ground ground;
  final bool beforeManager;

  const _GroundCard({required this.ground, this.beforeManager = false});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final details = [
      AppStrings.sportLabel(ground.sport),
      if (ground.format case final format? when format.trim().isNotEmpty) format,
      if (ground.surface case final surface? when surface.trim().isNotEmpty) surface,
      ground.isIndoor ? AppStrings.indoor : AppStrings.outdoor,
      if (ground.hasFloodlights) AppStrings.floodlights,
    ];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                IconTile(icon: sportIcon(ground.sport), size: 44),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(details.join(' · '),
                      style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700, color: context.palette.inkSoft)),
                ),
                if (!ground.isActive) StatusPill(label: AppStrings.paused, color: context.palette.disabled),
              ],
            ),
            const SizedBox(height: 14),
            // One price all day, or the day and night prices one under the
            // other; or, not known yet, to ask.
            switch (ground.pricePerHourNu) {
              null => Text(AppStrings.askForPrice,
                  style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700, color: context.palette.inkSoft)),
              final price => Semantics(
                  label: AppStrings.groundPrice(price, eveningPrice: ground.eveningPriceNu, eveningFrom: ground.eveningFromHour),
                  excludeSemantics: true,
                  child: switch (ground.eveningPriceNu) {
                    null => Align(alignment: Alignment.centerLeft, child: PricePerHour(price, size: 22)),
                    final night => Column(
                        children: [
                          _PriceLine(label: AppStrings.dayPrice, price: price),
                          const SizedBox(height: 6),
                          _PriceLine(label: AppStrings.nightPriceFrom(ground.eveningFromHour), price: night),
                        ],
                      ),
                  },
                ),
            },
            if (ground.slots.isNotEmpty) ...[
              const SizedBox(height: 14),
              WeekTimings(ground: ground),
            ] else if (!beforeManager) ...[
              const SizedBox(height: 14),
              const InfoNote(icon: Icons.schedule_rounded, text: AppStrings.noTimingsYet),
            ],
          ],
        ),
      ),
    );
  }
}

/// 'Night, from 6 pm ........ Nu. 1,500 /hour'
class _PriceLine extends StatelessWidget {
  final String label;
  final int price;

  const _PriceLine({required this.label, required this.price});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Expanded(
          child: Text(label, style: TextStyle(fontWeight: FontWeight.w600, color: context.palette.inkSoft)),
        ),
        PricePerHour(price),
      ],
    );
  }
}

class _Reviews extends ConsumerWidget {
  final Venue venue;
  final bool isCustomer;

  const _Reviews({required this.venue, required this.isCustomer});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reviews = ref.watch(venueReviewsProvider(venue.id));
    final canReview = isCustomer && ref.watch(canReviewVenueProvider(venue.id));
    final hasMine = canReview && ref.watch(myVenueReviewProvider(venue.id)).valueOrNull != null;
    final muted = TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          '${AppStrings.reviews} (${venue.reviewCount})',
          action: canReview
              ? TextButton.icon(
                  icon: const Icon(Icons.rate_review_outlined),
                  label: Text(hasMine ? AppStrings.editReview : AppStrings.writeReview),
                  onPressed: () => context.push(Routes.writeVenueReviewFor(venue.id)),
                )
              : null,
        ),
        if (isCustomer && !canReview) ...[
          const SizedBox(height: 8),
          const InfoNote(icon: Icons.rate_review_outlined, text: AppStrings.reviewVenueAfterPlaying),
        ],
        const SizedBox(height: 10),
        reviews.when(
          loading: () => const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator())),
          error: (_, __) => Row(
            children: [
              const Expanded(child: Text(AppStrings.genericError)),
              TextButton(
                onPressed: () => ref.invalidate(venueReviewsProvider(venue.id)),
                child: const Text(AppStrings.retry),
              ),
            ],
          ),
          data: (reviews) => reviews.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(AppStrings.noVenueReviews, style: muted),
                )
              : Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      children: [
                        for (final (i, review) in reviews.indexed) ...[
                          if (i > 0) const Divider(),
                          _ReviewTile(review: review),
                        ],
                      ],
                    ),
                  ),
                ),
        ),
      ],
    );
  }
}

class _ReviewTile extends StatelessWidget {
  final VenueReview review;

  const _ReviewTile({required this.review});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final comment = review.comment?.trim() ?? '';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              StarRating(rating: review.rating.toDouble()),
              const Spacer(),
              Text(AppStrings.shortDate(review.createdAt),
                  style: text.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
            ],
          ),
          if (comment.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(comment, style: text.bodyLarge?.copyWith(color: context.palette.inkSoft)),
          ],
        ],
      ),
    );
  }
}

/// Pinned at the foot of the page, always in reach: 'From Nu. 1,000 /hour'
/// beside a big 'Book' when [ground] can be booked, with Call and WhatsApp
/// quieter under it; otherwise Call and WhatsApp alone. [inPanel]: the same
/// in a panel beside the page, in a wide browser window.
class _ActionBar extends StatelessWidget {
  final Venue venue;
  final Ground? ground;
  final bool inPanel;

  const _ActionBar({required this.venue, required this.ground, this.inPanel = false});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final ground = this.ground;
    final fromPrice = switch (ground) {
      Ground(pricePerHourNu: final day?, :final eveningPriceNu) =>
        [day, if (eveningPriceNu case final night?) night].reduce((a, b) => a < b ? a : b),
      _ => null,
    };

    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (ground != null && fromPrice != null) ...[
          Row(
            children: [
              Semantics(
                label: AppStrings.fromPricePerHour(fromPrice),
                excludeSemantics: true,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(AppStrings.priceFrom, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: p.muted)),
                    PricePerHour(fromPrice, size: 20),
                  ],
                ),
              ),
              const SizedBox(width: Space.md),
              Expanded(
                child: FilledButton.icon(
                  icon: const Icon(Icons.event_available_rounded),
                  label: const Text(AppStrings.book),
                  onPressed: () => context.push(Routes.bookGroundFor(venue.id, ground.id)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
        ],
        _ContactButtons(venue: venue, quiet: ground != null, whatsappOnly: venue.shownBeforeManager),
        // On a computer: the same page on a phone, to book (or call) there.
        if (inPanel)
          if (ShareLinks.venue(venue.id) case final link?) ...[
            const SizedBox(height: 4),
            OpenOnPhoneButton(
              label: ground != null ? AppStrings.bookOnPhone : AppStrings.openOnPhone,
              hint: AppStrings.onPhoneHint(venue.name, bookable: ground != null),
              link: link,
            ),
          ],
      ],
    );
    if (inPanel) return WebPanel(child: content);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(Radii.xl + 4)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: p.isDark ? 0.4 : 0.08),
            blurRadius: 24,
            offset: const Offset(0, -6),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(padding: const EdgeInsets.fromLTRB(Space.md, 14, Space.md, Space.sm), child: content),
      ),
    );
  }
}

/// Call the venue, or WhatsApp it when it has a number for that, saying they
/// found it on Kuzu Help. [quiet]: outlined, under 'Book'. [whatsappOnly]:
/// shown before it has a manager, so WhatsApp alone (its number's, without
/// one for WhatsApp). Each tap is kept, with the player's area, for the
/// records (Contacts and bookings).
class _ContactButtons extends ConsumerWidget {
  final Venue venue;
  final bool quiet;
  final bool whatsappOnly;

  const _ContactButtons({required this.venue, this.quiet = false, this.whatsappOnly = false});

  /// Recording it never holds up or stops the call: if it fails, it just isn't recorded.
  Future<void> _open(
    BuildContext context,
    WidgetRef ref,
    String method,
    Future<bool> Function() launch,
    String failMessage,
  ) async {
    ref.read(contactRepositoryProvider).recordVenueContact(venue.id, method, area: contactArea(ref)).ignore();
    bool opened;
    try {
      opened = await launch();
    } catch (_) {
      opened = false;
    }
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(failMessage)));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    // The website has no Call, so without a WhatsApp number it messages the phone.
    final canCall = LauncherUtils.canCall && !whatsappOnly;
    final whatsapp = venue.whatsappNumber ?? (canCall || venue.phone.isEmpty ? null : venue.phone);
    void call() => _open(
        context, ref, ContactMethod.call, () => LauncherUtils.call(venue.phone), AppStrings.cannotOpenPhone);
    void message(String number) => _open(context, ref, ContactMethod.whatsapp,
        () => LauncherUtils.whatsapp(number, greeting: AppStrings.venueGreeting(venue.name)),
        AppStrings.cannotOpenWhatsapp);
    const callIcon = Icon(Icons.call_rounded);
    const chatIcon = Icon(Icons.chat_rounded);

    return Row(
      children: [
        if (canCall)
          Expanded(
            child: quiet
                ? OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                    icon: callIcon,
                    label: const Text(AppStrings.call),
                    onPressed: call,
                  )
                : FilledButton.icon(icon: callIcon, label: const Text(AppStrings.call), onPressed: call),
          ),
        if (whatsapp != null) ...[
          if (canCall) const SizedBox(width: Space.sm),
          Expanded(
            child: quiet
                ? OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                      foregroundColor: p.isDark ? p.status(StatusTone.approved).foreground : p.whatsapp,
                    ),
                    icon: chatIcon,
                    label: const Text(AppStrings.whatsapp),
                    onPressed: () => message(whatsapp),
                  )
                : FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: p.whatsapp, foregroundColor: Colors.white),
                    icon: chatIcon,
                    label: const Text(AppStrings.whatsapp),
                    onPressed: () => message(whatsapp),
                  ),
          ),
        ],
      ],
    );
  }
}
