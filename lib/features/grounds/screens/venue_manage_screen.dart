import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FunctionException, PostgrestException;

import '../../../core/constants/app_constants.dart';
import '../../../core/router/route_names.dart';
import '../../../core/sharing/file_sharer.dart';
import '../../../core/sharing/share_links.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/bhutan_time.dart';
import '../../../core/utils/error_messages.dart';
import '../../../core/utils/phone_utils.dart';
import '../../../shared/models/ground.dart';
import '../../../shared/models/ground_booking.dart';
import '../../../shared/models/income.dart';
import '../../../shared/models/regular_booking.dart';
import '../../../shared/models/venue.dart';
import '../../../shared/widgets/app_sheet.dart';
import '../../../shared/widgets/async_view.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/form_error.dart';
import '../../../shared/widgets/hub_tile.dart';
import '../../../shared/widgets/icon_tile.dart';
import '../../../shared/widgets/info_note.dart';
import '../../../shared/widgets/primary_button.dart';
import '../../../shared/widgets/section_header.dart';
import '../../../shared/widgets/share_sheet.dart';
import '../../../shared/widgets/sheet_title.dart';
import '../../../web/web_card_grid.dart';
import '../../../web/web_layout.dart';
import '../../../web/web_widgets.dart';
import '../../admin/providers/admin_providers.dart';
import '../../tournaments/providers/tournament_providers.dart';
import '../data/booking_repository.dart';
import '../data/venue_poster_pdf.dart';
import '../data/venue_repository.dart';
import '../logic/booking_insights.dart';
import '../providers/booking_providers.dart';
import '../providers/inventory_providers.dart';
import '../providers/opponent_providers.dart';
import '../providers/venue_providers.dart';
import '../widgets/contact_row.dart';
import '../widgets/edit_regular_sheet.dart';
import '../widgets/fact_row.dart';
import '../widgets/inventory_icon.dart';
import '../widgets/manager_fields.dart';
import '../widgets/opponent_manager_sheets.dart';
import '../widgets/phone_booking_sheet.dart';
import '../widgets/sport_icon.dart';
import '../widgets/status_pill.dart';
import '../widgets/subscription_card.dart';
import '../widgets/week_timings.dart';
import 'venue_bookings_screen.dart' show OwnerBookingTile, bookingWho;

/// Running a venue: its manager's (their home shows [VenueManagePanel]) and
/// admins'
/// Purpose: Bookings, grounds, income and details of one venue, in one place,
/// with its subscription. Admins also add, change or remove the person who
/// runs it.
/// Backend: Reads venues and grounds; pauses bookings (venues.is_active);
/// set_venue_manager and the create-venue-manager Edge Function (admins).
/// Done when: The manager can answer bookings, keep grounds up to date and
/// pause the venue; an admin can give it a manager.
class VenueManageScreen extends ConsumerWidget {
  final String venueId;

  const VenueManageScreen({super.key, required this.venueId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = ref.watch(venueDetailsProvider(venueId)).valueOrNull?.venue.name;
    return Scaffold(
      appBar: AppBar(title: Text(name ?? AppStrings.myVenues)),
      body: SafeArea(child: VenueManagePanel(venueId: venueId)),
    );
  }
}

/// Everything about running one venue, scrollable, without its own app bar.
class VenueManagePanel extends ConsumerWidget {
  final String venueId;

  const VenueManagePanel({super.key, required this.venueId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AsyncView(
      value: ref.watch(venueDetailsProvider(venueId)),
      onRetry: () => ref.invalidate(venueDetailsProvider(venueId)),
      data: (details) => details == null
          ? const EmptyState(icon: Icons.stadium_outlined, message: AppStrings.venueNotListed)
          : RefreshIndicator(
              onRefresh: () => Future.wait([
                ref.refresh(venueDetailsProvider(venueId).future),
                ref.refresh(venueBookingsProvider(venueId).future),
                ref.refresh(dayBookingsProvider((venueId: venueId, day: BhutanTime.today())).future),
                ref.refresh(venueOpponentPostsProvider(venueId).future),
                ref.refresh(venueContactSummaryProvider((venueId: venueId, month: _monthStart())).future),
              ]),
              child: _Manage(details: details),
            ),
    );
  }
}

class _Manage extends ConsumerWidget {
  final VenueDetails details;

  const _Manage({required this.details});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final venue = details.venue;
    final ground = details.grounds.firstOrNull; // its type, price and timings; none until they're added

    Widget link(IconData icon, String label, VoidCallback onTap) => ListTile(
          leading: IconTile(icon: icon),
          title: Text(label),
          trailing: Icon(Icons.chevron_right_rounded, color: context.palette.muted),
          onTap: onTap,
        );

    // Customers see the ground once it has its type, price and some timings.
    final canBeBooked = ground != null && ground.isActive && ground.slots.isNotEmpty;
    // The subscription goes on top in its last days and once it has ended
    // (pay to stay listed); otherwise below everything that's used daily.
    final subscription = venue.subscription;
    final subscriptionOnTop = subscription != null && (subscription.isEnded() || subscription.endsSoon());
    final cards = [
      _BookingsCard(venueId: venue.id),
      _IncomeCard(venueId: venue.id),
      if (venue.hostsTournaments) _TournamentsCard(venueId: venue.id),
      _InventoryCard(venueId: venue.id),
      _OpponentsCard(venueId: venue.id),
      _ContactsCard(venueId: venue.id),
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
      children: [
        _StatusCard(venue: venue, canBeBooked: canBeBooked),
        if (subscriptionOnTop) ...[
          const SizedBox(height: 12),
          SubscriptionCard(venue: venue),
        ],
        if (ref.watch(isAdminProvider)) ...[
          const SizedBox(height: 12),
          _ManagerCard(venue: venue),
        ],
        // New requests first, each answered right here.
        _RequestsToAnswer(venueId: venue.id),
        const SizedBox(height: 12),
        // A wide browser window: the ones used every day side by side, three to a row.
        if (WebLayout.isWide(context))
          for (var i = 0; i < cards.length; i += 3) ...[
            if (i > 0) const SizedBox(height: 12),
            WebRow(gap: 12, children: cards.skip(i).take(3).toList()),
          ]
        else
          for (final (i, card) in cards.indexed) ...[
            if (i > 0) const SizedBox(height: 12),
            card,
          ],
        const SizedBox(height: 28),
        // A wide browser window: timings beside regular bookings, the
        // subscription beside the links.
        ...webColumns(context, [
          const SectionHeader(AppStrings.timings),
          const SizedBox(height: 10),
          _TimingsCard(venueId: venue.id, ground: ground),
        ], [
          if (ground != null && ground.slots.isNotEmpty) ...[
            const SectionHeader(AppStrings.regularBookings),
            const SizedBox(height: 10),
            _RegularBookingsCard(venueId: venue.id, ground: ground),
          ],
        ], phoneGap: 28),
        const SizedBox(height: 16),
        ...webColumns(context, [
          if (subscription != null && !subscriptionOnTop) SubscriptionCard(venue: venue),
        ], [
          Card(
            child: Column(
              children: [
                link(Icons.people_alt_outlined, AppStrings.bookingRecords,
                    () => context.push(Routes.venueRecordsFor(venue.id))),
                const Divider(indent: 70, endIndent: 16),
                link(Icons.edit_outlined, AppStrings.editVenue, () => context.push(Routes.editVenueFor(venue.id))),
                const Divider(indent: 70, endIndent: 16),
                link(Icons.visibility_outlined, AppStrings.seePublicVenue,
                    () => context.push(Routes.venueDetailsFor(venue.id))),
                // Bring players in: on WhatsApp, and on a poster at the ground.
                if (venue.isListed) ...[
                  const Divider(indent: 70, endIndent: 16),
                  link(Icons.share_outlined, AppStrings.shareMyGround,
                      () => shareMessage(context, ShareMessages.venue(venue))),
                ],
                if (ShareLinks.venue(venue.id, permanent: true) case final page? when venue.isListed) ...[
                  const Divider(indent: 70, endIndent: 16),
                  ListTile(
                    leading: const IconTile(icon: Icons.qr_code_2_rounded),
                    title: const Text(AppStrings.posterTitle),
                    subtitle: const Text(AppStrings.posterHint),
                    trailing: Icon(Icons.chevron_right_rounded, color: context.palette.muted),
                    onTap: () => _sharePoster(context, ref, venue, page),
                  ),
                ],
              ],
            ),
          ),
        ], phoneGap: 16),
        // Admins: one added to try things out goes for good.
        if (ref.watch(isAdminProvider)) ...[
          const SizedBox(height: 24),
          _DeleteVenueButton(venue: venue),
        ],
      ],
    );
  }

  /// The ground's poster with its QR code ([page]), as a PDF to print or send on.
  static Future<void> _sharePoster(BuildContext context, WidgetRef ref, Venue venue, String page) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final pdf = await VenuePosterPdf.build(venueName: venue.name, place: venue.location, link: page);
      await ref.read(fileSharerProvider).share(pdf, fileName: AppStrings.posterFileName(venue.name), mimeType: 'application/pdf');
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(ErrorMessages.from(e))));
    }
  }
}

/// The ground's type, price and week of timings, and the way to change them.
/// Before it has a type and price, the way to add them (Edit ground); its
/// price, when it was registered without one.
class _TimingsCard extends StatelessWidget {
  final String venueId;
  final Ground? ground;

  const _TimingsCard({required this.venueId, required this.ground});

  @override
  Widget build(BuildContext context) {
    final ground = this.ground;
    final muted = TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: switch (ground) {
            null => [
                const InfoNote(icon: anySportIcon, text: AppStrings.typeAndPriceFirst),
                const SizedBox(height: 12),
                WebNarrow(
                  child: FilledButton.icon(
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text(AppStrings.addTypeAndPrice),
                    onPressed: () => context.push(Routes.editVenueFor(venueId)),
                  ),
                ),
              ],
            // Registered before its manager, without a price: that first.
            Ground(pricePerHourNu: null, :final sport) => [
                Text(AppStrings.sportLabel(sport), style: muted),
                const SizedBox(height: 10),
                const InfoNote(icon: Icons.payments_outlined, text: AppStrings.addPriceFirst),
                const SizedBox(height: 12),
                WebNarrow(
                  child: FilledButton.icon(
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text(AppStrings.addPrice),
                    onPressed: () => context.push(Routes.editVenueFor(venueId)),
                  ),
                ),
              ],
            Ground(pricePerHourNu: final price?) && final ground => [
                Text(
                  [
                    AppStrings.sportLabel(ground.sport),
                    AppStrings.groundPrice(price, eveningPrice: ground.eveningPriceNu, eveningFrom: ground.eveningFromHour),
                  ].join(' · '),
                  style: muted,
                ),
                const SizedBox(height: 10),
                if (ground.slots.isEmpty)
                  const InfoNote(icon: Icons.schedule_rounded, text: AppStrings.noTimingsYet)
                else
                  WeekTimings(ground: ground),
                const SizedBox(height: 12),
                WebNarrow(
                  child: FilledButton.icon(
                    icon: const Icon(Icons.schedule_rounded),
                    label: const Text(AppStrings.setTimings),
                    onPressed: () => context.push(Routes.venueTimingsFor(venueId)),
                  ),
                ),
              ],
          },
        ),
      ),
    );
  }
}

/// The times held every week for someone who always plays then, and the
/// way to add one.
class _RegularBookingsCard extends ConsumerWidget {
  final String venueId;
  final Ground ground;

  const _RegularBookingsCard({required this.venueId, required this.ground});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final regulars = ref.watch(regularBookingsProvider(ground.id));
    final muted = TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant);
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ...switch (regulars) {
              AsyncData(value: final list) when list.isNotEmpty => [
                  for (final r in list)
                    ListTile(
                      leading: const IconTile(icon: Icons.event_repeat_rounded),
                      title: Text(AppStrings.everyWeekday(r.weekday, r.startHour, r.endHour),
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text([r.name, if (r.teamName case final team?) team].join(' · ')),
                      trailing: Icon(Icons.chevron_right_rounded, color: context.palette.muted),
                      onTap: () async {
                        final edit = await showAppSheet<bool>(
                          context: context,
                          showDragHandle: true,
                          builder: (_) => _RegularBookingSheet(venueId: venueId, regular: r),
                        );
                        if (edit != true || !context.mounted) return;
                        await showAppSheet<void>(
                          context: context,
                          showDragHandle: true,
                          isScrollControlled: true,
                          useSafeArea: true,
                          builder: (_) => EditRegularSheet(venueId: venueId, ground: ground, regular: r),
                        );
                      },
                    ),
                ],
              AsyncData() => [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                    child: Text(AppStrings.noRegularBookings, style: muted),
                  ),
                ],
              AsyncError() => [
                  ListTile(
                    title: const Text(AppStrings.genericError),
                    trailing: TextButton(
                      onPressed: () => ref.invalidate(regularBookingsProvider(ground.id)),
                      child: const Text(AppStrings.retry),
                    ),
                  ),
                ],
              _ => [const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator()))],
            },
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: WebNarrow(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.add_rounded),
                  label: const Text(AppStrings.addRegularBooking),
                  onPressed: () => showAppSheet<void>(
                    context: context,
                    showDragHandle: true,
                    isScrollControlled: true,
                    useSafeArea: true,
                    builder: (_) => PhoneBookingSheet(venueId: venueId, ground: ground, regular: true),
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

/// One regular booking: who, how to reach them, and editing (it closes with
/// true, for the card to open [EditRegularSheet]) or removing it.
class _RegularBookingSheet extends ConsumerStatefulWidget {
  final String venueId;
  final RegularBooking regular;

  const _RegularBookingSheet({required this.venueId, required this.regular});

  @override
  ConsumerState<_RegularBookingSheet> createState() => _RegularBookingSheetState();
}

class _RegularBookingSheetState extends ConsumerState<_RegularBookingSheet> {
  bool _saving = false;

  Future<void> _stop() async {
    final ok = await confirm(
      context,
      title: AppStrings.stopRegularTitle,
      message: AppStrings.stopRegularMessage,
      confirmLabel: AppStrings.stopRegular,
      destructive: true,
    );
    if (!ok || !mounted) return;
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final regular = widget.regular;
    try {
      await ref.read(bookingRepositoryProvider).removeRegularBooking(regular.id);
      ref.invalidate(regularBookingsProvider(regular.groundId));
      ref.invalidate(bookingRecordsProvider(widget.venueId));
      navigator.pop();
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(const SnackBar(content: Text(AppStrings.regularStopped)));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(ErrorMessages.from(e))));
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.regular;
    final phone = r.phone;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SheetTitle(AppStrings.everyWeekday(r.weekday, r.startHour, r.endHour)),
            const SizedBox(height: 12),
            FactRow(icon: Icons.person_outline, label: AppStrings.callerName, value: r.name),
            if (r.teamName case final team?) FactRow(icon: Icons.groups_outlined, label: AppStrings.teamLabel, value: team),
            if (phone != null) FactRow(icon: Icons.phone_outlined, label: AppStrings.jobPhoneLabel, value: phone),
            const SizedBox(height: 16),
            if (_saving)
              const Center(child: CircularProgressIndicator())
            else ...[
              if (phone != null) ...[
                ContactRow(phone: phone),
                const SizedBox(height: 10),
              ],
              OutlinedButton.icon(
                icon: const Icon(Icons.edit_outlined),
                label: const Text(AppStrings.editRegular),
                onPressed: () => Navigator.of(context).pop(true),
              ),
              const SizedBox(height: 4),
              TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: context.palette.danger),
                icon: const Icon(Icons.event_busy_outlined),
                label: const Text(AppStrings.stopRegular),
                onPressed: _stop,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The venue's name, where it stands, and the switch that pauses bookings.
class _StatusCard extends ConsumerStatefulWidget {
  final Venue venue;
  final bool canBeBooked; // false: customers can't see it yet, even when it's taking bookings

  const _StatusCard({required this.venue, required this.canBeBooked});

  @override
  ConsumerState<_StatusCard> createState() => _StatusCardState();
}

class _StatusCardState extends ConsumerState<_StatusCard> {
  bool _saving = false;

  Future<void> _setActive(bool active) => _change(() => ref.read(venueRepositoryProvider).setVenueActive(widget.venue.id, active));

  /// Admins, before it has a manager: shows it to players (WhatsApp only),
  /// once it has its photo and place on the map, or hides it.
  Future<void> _setShown(bool shown) async {
    final venue = widget.venue;
    if (shown && (venue.coverUrl == null || venue.coordinates == null)) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: const Text(AppStrings.showNeedsPhotoAndMap),
        action: SnackBarAction(label: AppStrings.editVenue, onPressed: () => context.push(Routes.editVenueFor(venue.id))),
      ));
      return;
    }
    await _change(() async {
      final repo = ref.read(venueRepositoryProvider);
      await repo.setListedBeforeManager(venue.id, shown);
      // Shown means not paused, too.
      if (shown && !venue.isActive) await repo.setVenueActive(venue.id, true);
      ref.invalidate(venuesProvider);
    });
  }

  Future<void> _change(Future<void> Function() change) async {
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await change();
      ref.invalidate(venueDetailsProvider(widget.venue.id));
      ref.invalidate(myVenuesProvider);
      ref.invalidate(allVenuesProvider);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(ErrorMessages.from(e))));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final venue = widget.venue;
    final text = Theme.of(context).textTheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const IconTile(icon: Icons.stadium_outlined, size: 44),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(venue.name, style: text.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                      const SizedBox(height: 4),
                      if (venue.isListed && !widget.canBeBooked)
                        StatusPill(label: AppStrings.notVisibleYet, color: context.palette.disabled)
                      else
                        VenueStatusPill(venue: venue),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            // No manager yet (only admins see this then): whether players see
            // it meanwhile, in place of taking bookings, which it can't.
            if (!venue.hasManager)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text(AppStrings.showToPlayers),
                subtitle: Text(venue.shownBeforeManager
                    ? AppStrings.shownBeforeManagerHint
                    : '${AppStrings.hiddenBeforeManagerHint} ${AppStrings.showNeedsPhotoAndMap}'),
                value: venue.shownBeforeManager,
                onChanged: _saving ? null : _setShown,
              )
            else
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text(AppStrings.takingBookings),
                subtitle: Text(venue.subscriptionEnded
                    ? AppStrings.subscriptionEndedHint
                    : !venue.isActive
                        ? AppStrings.pausedHint
                        : widget.canBeBooked
                            ? AppStrings.takingBookingsHint
                            : AppStrings.notVisibleNoGrounds),
                value: venue.isActive,
                onChanged: _saving ? null : _setActive,
              ),
          ],
        ),
      ),
    );
  }
}

/// Admins: who runs the venue, and adding, changing or removing them.
class _ManagerCard extends ConsumerStatefulWidget {
  final Venue venue;

  const _ManagerCard({required this.venue});

  @override
  ConsumerState<_ManagerCard> createState() => _ManagerCardState();
}

class _ManagerCardState extends ConsumerState<_ManagerCard> {
  bool _saving = false;

  Future<void> _remove() async {
    final ok = await confirm(
      context,
      title: AppStrings.removeManagerTitle,
      message: AppStrings.removeManagerMessage,
      confirmLabel: AppStrings.removeManager,
      destructive: true,
    );
    if (!ok || !mounted) return;
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(venueRepositoryProvider).setVenueManager(widget.venue.id, null);
      ref.invalidate(venueDetailsProvider(widget.venue.id));
      ref.invalidate(allVenuesProvider);
      messenger.showSnackBar(const SnackBar(content: Text(AppStrings.managerRemoved)));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(ErrorMessages.from(e))));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final venue = widget.venue;
    final muted = TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant);
    final details = [venue.managerEmail, venue.managerPhone].where((part) => part != null && part.isNotEmpty);

    return Card(
      color: context.palette.highlight,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: context.palette.accent.withValues(alpha: 0.35)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Row(
              children: [
                IconTile(icon: Icons.manage_accounts_outlined, size: 36),
                SizedBox(width: 12),
                Expanded(child: SectionHeader(AppStrings.groundManager)),
              ],
            ),
            const SizedBox(height: 10),
            if (!venue.hasManager) ...[
              Text(AppStrings.noManagerYet, style: TextStyle(color: context.palette.inkSoft)),
              // Who it was registered with, to add once their email is known.
              if ([venue.pendingManagerName, venue.pendingManagerPhone].nonNulls.join(' · ') case final pending
                  when pending.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(AppStrings.pendingManager(pending), style: muted),
              ],
            ] else ...[
              Wrap(
                spacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(venue.managerName ?? '', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                  if (!venue.managerActive) StatusPill(label: AppStrings.deactivated, color: context.palette.danger),
                ],
              ),
              if (details.isNotEmpty) Text(details.join(' · '), style: muted),
            ],
            const SizedBox(height: 14),
            if (_saving)
              const Center(child: CircularProgressIndicator())
            else ...[
              FilledButton.icon(
                icon: const Icon(Icons.person_add_alt_1_outlined),
                label: Text(venue.hasManager ? AppStrings.changeManager : AppStrings.addManager),
                onPressed: () => _openSheet(),
              ),
              if (venue.hasManager) ...[
                TextButton.icon(
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text(AppStrings.editManager),
                  onPressed: () => _openSheet(editing: venue),
                ),
                TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: context.palette.danger),
                  icon: const Icon(Icons.person_remove_outlined),
                  label: const Text(AppStrings.removeManager),
                  onPressed: _remove,
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  /// A new manager for the venue, or ([editing]) its manager's details put right.
  void _openSheet({Venue? editing}) => showAppSheet<void>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => _ManagerSheet(venue: widget.venue, editing: editing),
      );
}

/// Admins: deletes the venue and everything that's its, once its name is
/// typed in (supabase/updates.sql, section 25). For a ground added to try
/// things out; a real one that stops is paused instead, keeping its history.
class _DeleteVenueButton extends ConsumerStatefulWidget {
  final Venue venue;

  const _DeleteVenueButton({required this.venue});

  @override
  ConsumerState<_DeleteVenueButton> createState() => _DeleteVenueButtonState();
}

class _DeleteVenueButtonState extends ConsumerState<_DeleteVenueButton> {
  bool _deleting = false;

  Future<void> _delete() async {
    final venue = widget.venue;
    final ok = await showDialog<bool>(context: context, builder: (_) => _DeleteVenueDialog(name: venue.name));
    if (ok != true || !mounted) return;
    setState(() => _deleting = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(venueRepositoryProvider).deleteVenue(venue.id);
      ref.invalidate(allVenuesProvider);
      ref.invalidate(venuesProvider);
      ref.invalidate(groundLeadsProvider); // one it became is Interested again
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(AppStrings.venueDeleted(venue.name))));
      context.canPop() ? context.pop() : context.go(Routes.adminVenues);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(ErrorMessages.from(e))));
      if (mounted) setState(() => _deleting = false);
    }
  }

  @override
  Widget build(BuildContext context) => _deleting
      ? const Center(child: CircularProgressIndicator())
      : TextButton.icon(
          style: TextButton.styleFrom(foregroundColor: context.palette.danger),
          icon: const Icon(Icons.delete_outline_rounded),
          label: const Text(AppStrings.deleteVenue),
          onPressed: _delete,
        );
}

/// What deleting takes with it, and Delete only once the venue's [name] is
/// typed in (letter case, and how many spaces, aside: a name saved with two
/// between words is typed with one). Pops true to delete.
class _DeleteVenueDialog extends StatefulWidget {
  final String name;

  const _DeleteVenueDialog({required this.name});

  @override
  State<_DeleteVenueDialog> createState() => _DeleteVenueDialogState();
}

class _DeleteVenueDialogState extends State<_DeleteVenueDialog> {
  final _typed = TextEditingController();

  static String _key(String name) => name.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

  bool get _matches => _key(_typed.text) == _key(widget.name);

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(AppStrings.deleteVenueTitle(widget.name)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(AppStrings.deleteVenueMessage),
          const SizedBox(height: 16),
          TextField(
            controller: _typed,
            autofocus: true,
            decoration: InputDecoration(labelText: AppStrings.typeVenueNameToDelete, hintText: widget.name),
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text(AppStrings.cancel)),
        FilledButton(
          onPressed: _matches ? () => Navigator.pop(context, true) : null,
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 44),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
          child: const Text(AppStrings.delete),
        ),
      ],
    );
  }
}

/// Changing the manager: the new one's name, email and phone. Their account
/// is made (or found, when the email has one), then given the venue. A venue
/// registered before its manager starts with the name and phone it was
/// registered with. [editing]: the venue whose manager's name and phone are
/// put right instead, filled in; their email stays.
class _ManagerSheet extends ConsumerStatefulWidget {
  final Venue venue;
  final Venue? editing;

  const _ManagerSheet({required this.venue, this.editing});

  @override
  ConsumerState<_ManagerSheet> createState() => _ManagerSheetState();
}

class _ManagerSheetState extends ConsumerState<_ManagerSheet> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.editing?.managerName ?? widget.venue.pendingManagerName);
  late final _email = TextEditingController(text: widget.editing?.managerEmail);
  late final _phone = TextEditingController(
      text: (widget.editing?.managerPhone ?? widget.venue.pendingManagerPhone)?.replaceFirst(AppConstants.countryCode, ''));

  String get _venueId => widget.venue.id;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final repo = ref.read(venueRepositoryProvider);
    final name = _name.text.trim();
    final email = _email.text.trim().toLowerCase();
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      if (widget.editing != null) {
        await repo.updateVenueManager(_venueId, fullName: name, phone: PhoneUtils.toInternational(_phone.text));
        ref.invalidate(venueDetailsProvider(_venueId));
        ref.invalidate(allVenuesProvider);
        navigator.pop();
        messenger.showSnackBar(const SnackBar(content: Text(AppStrings.managerUpdated)));
        return;
      }
      final account = await repo.createManagerAccount(
        email: email,
        fullName: name,
        phone: PhoneUtils.toInternational(_phone.text),
      );
      await repo.setVenueManager(_venueId, account.userId);
      ref.invalidate(venueDetailsProvider(_venueId));
      ref.invalidate(allVenuesProvider);
      // Its ground to invite is Joined now, and its page takes bookings once set up.
      ref.invalidate(groundLeadsProvider);
      ref.invalidate(venuesProvider);
      navigator.pop();
      // Straight away, not after 'Venue added' (it has what to tell them).
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(SnackBar(
        duration: const Duration(seconds: 8),
        content: Text(AppStrings.managerAdded(name, email, created: account.created)),
      ));
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = switch (e) {
            PostgrestException(code: '22023') => AppStrings.managerNotAllowed,
            FunctionException(status: 404) => AppStrings.managerSetupMissing,
            _ => ErrorMessages.from(e),
          });
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(24, 0, 24, 16 + MediaQuery.viewInsetsOf(context).bottom),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SheetTitle(widget.editing == null ? AppStrings.groundManager : AppStrings.editManager),
              const SizedBox(height: 8),
              ManagerFields(name: _name, email: _email, phone: _phone, editing: widget.editing != null),
              if (_error != null) ...[
                const SizedBox(height: 12),
                FormError(_error!),
              ],
              const SizedBox(height: 20),
              PrimaryButton(label: AppStrings.saveManager, isLoading: _saving, onPressed: _save),
            ],
          ),
        ),
      ),
    );
  }
}

/// The requests waiting for the manager's answer, the soonest first, each
/// with Confirm and Reject (as on Bookings), so a new one is answered from
/// the home without opening Bookings; past a few, the way to the rest.
/// Nothing when none wait. New ones arrive by themselves (booking_alerts.dart).
class _RequestsToAnswer extends ConsumerWidget {
  final String venueId;

  const _RequestsToAnswer({required this.venueId});

  static const _shown = 3;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    final waiting = [
      for (final b in ref.watch(venueBookingsProvider(venueId)).valueOrNull ?? const <GroundBooking>[])
        if (b.status == BookingStatus.pending && !b.hasStarted(now)) b,
    ]..sort((a, b) => a.startsAt.compareTo(b.startsAt));
    if (waiting.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 20),
        const SectionHeader(AppStrings.waitingForYou),
        const SizedBox(height: 10),
        ...webCards(context, [
          for (final b in waiting.take(_shown)) OwnerBookingTile(key: ValueKey(b.id), booking: b, showDay: true),
        ], gap: 8),
        if (waiting.length > _shown)
          TextButton(
            onPressed: () => context.push(Routes.venueBookingsFor(venueId)),
            child: Text(AppStrings.seeAllRequests(waiting.length)),
          ),
        const SizedBox(height: 8),
      ],
    );
  }
}

/// Bookings at the venue: how many requests wait for an answer, and who's
/// playing now or next today.
class _BookingsCard extends ConsumerWidget {
  final String venueId;

  const _BookingsCard({required this.venueId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final waiting = ref.watch(waitingBookingCountProvider(venueId));
    final bookings = ref.watch(venueBookingsProvider(venueId)).valueOrNull;
    final today = bookings == null ? null : _todayLine(TodayAtGround.of(bookings));
    if (WebLayout.isWide(context)) {
      return HubTile(
        icon: Icons.event_note_outlined,
        title: AppStrings.bookings,
        subtitle: [AppStrings.requestsToAnswer(waiting), if (today != null) today].join('\n'),
        badge: waiting,
        onTap: () => context.push(Routes.venueBookingsFor(venueId)),
      );
    }
    return Card(
      color: waiting > 0 ? context.palette.highlight : null,
      shape: waiting > 0
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: context.palette.accent.withValues(alpha: 0.4)),
            )
          : null,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        leading: Badge(
          isLabelVisible: waiting > 0,
          label: Text('$waiting'),
          child: const IconTile(icon: Icons.event_note_outlined, size: 44),
        ),
        title: const Text(AppStrings.bookings, style: TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              AppStrings.requestsToAnswer(waiting),
              style: waiting > 0 ? TextStyle(color: context.palette.brand, fontWeight: FontWeight.w600) : null,
            ),
            if (today != null) Text(today),
          ],
        ),
        trailing: Icon(Icons.chevron_right_rounded, color: context.palette.muted),
        onTap: () => context.push(Routes.venueBookingsFor(venueId)),
      ),
    );
  }

  /// 'Playing now: Karma, until 8 pm', 'Next: 6 pm · Karma', or that
  /// today's are over or there are none.
  static String _todayLine(TodayAtGround today) {
    if (today.next case final next?) {
      return today.nextIsNow
          ? AppStrings.playingNow(bookingWho(next), next.endsAt)
          : AppStrings.nextUp(next.startsAt, bookingWho(next));
    }
    return today.count > 0 ? AppStrings.todayAllPlayed(today.count) : AppStrings.nothingBookedToday;
  }
}

/// Teams with no one to play: how many ask for an opponent, and how many
/// games have teams waiting for an answer, and the way to the Opponents page.
class _OpponentsCard extends ConsumerWidget {
  final String venueId;

  const _OpponentsCard({required this.venueId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final posts = ref.watch(venueOpponentPostsProvider(venueId)).valueOrNull ?? const [];
    final now = DateTime.now();
    final asking = posts.where((p) => p.isRequested && p.isUpcoming(now)).length;
    final answering = posts.where((p) => p.isOpen && p.isUpcoming(now) && p.waitingCount > 0).length;
    final waiting = asking + answering; // what needs the manager
    final summary = AppStrings.opponentsSummary(asking: asking, answering: answering);
    if (WebLayout.isWide(context)) {
      return HubTile(
        icon: opponentIcon,
        title: AppStrings.opponents,
        subtitle: summary,
        badge: waiting,
        onTap: () => context.push(Routes.venueOpponentsFor(venueId)),
      );
    }
    return Card(
      color: waiting > 0 ? context.palette.highlight : null,
      shape: waiting > 0
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: context.palette.accent.withValues(alpha: 0.4)),
            )
          : null,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        leading: Badge(
          isLabelVisible: waiting > 0,
          label: Text('$waiting'),
          child: const IconTile(icon: opponentIcon, size: 44),
        ),
        title: const Text(AppStrings.opponents, style: TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(
          summary,
          style: waiting > 0 ? TextStyle(color: context.palette.brand, fontWeight: FontWeight.w600) : null,
        ),
        trailing: Icon(Icons.chevron_right_rounded, color: context.palette.muted),
        onTap: () => context.push(Routes.venueOpponentsFor(venueId)),
      ),
    );
  }
}

/// The venue's tournaments: running them, starting a new one, and how many
/// players ask for the ground for theirs.
class _TournamentsCard extends ConsumerWidget {
  final String venueId;

  const _TournamentsCard({required this.venueId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final waiting = ref.watch(groundRequestsWaitingProvider(venueId));
    final summary = waiting > 0 ? AppStrings.groundRequestsWaiting(waiting) : AppStrings.runTournamentsHint;
    if (WebLayout.isWide(context)) {
      return HubTile(
        icon: Icons.emoji_events_outlined,
        title: AppStrings.tournaments,
        subtitle: summary,
        badge: waiting,
        onTap: () => context.push(Routes.venueTournamentsFor(venueId)),
      );
    }
    return Card(
      color: waiting > 0 ? context.palette.highlight : null,
      shape: waiting > 0
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: context.palette.accent.withValues(alpha: 0.4)),
            )
          : null,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        leading: Badge(
          isLabelVisible: waiting > 0,
          label: Text('$waiting'),
          child: const IconTile(icon: Icons.emoji_events_outlined, size: 44),
        ),
        title: const Text(AppStrings.tournaments, style: TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(
          summary,
          style: waiting > 0 ? TextStyle(color: context.palette.brand, fontWeight: FontWeight.w600) : null,
        ),
        trailing: Icon(Icons.chevron_right_rounded, color: context.palette.muted),
        onTap: () => context.push(Routes.venueTournamentsFor(venueId)),
      ),
    );
  }
}

/// The venue's equipment (balls, bibs, cones...): how many items, how many
/// are running low or lent and not back, and the way to its inventory.
class _InventoryCard extends ConsumerWidget {
  final String venueId;

  const _InventoryCard({required this.venueId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final inventory = ref.watch(inventoryProvider(venueId)).valueOrNull;
    final low = ref.watch(lowInventoryCountProvider(venueId));
    final overdue = ref.watch(overdueLoanCountProvider(venueId));
    final waiting = low + overdue; // what needs the manager
    final summary = inventory == null
        ? AppStrings.inventoryCardHint
        : AppStrings.inventorySummary(inventory.items.length, low: low, overdue: overdue);
    if (WebLayout.isWide(context)) {
      return HubTile(
        icon: inventoryCardIcon,
        title: AppStrings.inventory,
        subtitle: summary,
        badge: waiting,
        onTap: () => context.push(Routes.venueInventoryFor(venueId)),
      );
    }
    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        leading: Badge(
          isLabelVisible: waiting > 0,
          label: Text('$waiting'),
          child: const IconTile(icon: inventoryCardIcon, size: 44),
        ),
        title: const Text(AppStrings.inventory, style: TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(
          summary,
          style: waiting > 0 ? TextStyle(color: context.palette.danger, fontWeight: FontWeight.w600) : null,
        ),
        trailing: Icon(Icons.chevron_right_rounded, color: context.palette.muted),
        onTap: () => context.push(Routes.venueInventoryFor(venueId)),
      ),
    );
  }
}

/// What the venue has collected today, and the way to its income: by day,
/// week, month and year.
class _IncomeCard extends ConsumerWidget {
  final String venueId;

  const _IncomeCard({required this.venueId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(dayBookingsProvider((venueId: venueId, day: BhutanTime.today()))).valueOrNull;
    final collected = today == null ? AppStrings.incomeCardHint : AppStrings.collectedToday(Income.of(today).collectedNu);
    if (WebLayout.isWide(context)) {
      return HubTile(
        icon: Icons.bar_chart_rounded,
        title: AppStrings.income,
        subtitle: collected,
        onTap: () => context.push(Routes.venueIncomeFor(venueId)),
      );
    }
    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        leading: const IconTile(icon: Icons.bar_chart_rounded, size: 44),
        title: const Text(AppStrings.income, style: TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(collected),
        trailing: Icon(Icons.chevron_right_rounded, color: context.palette.muted),
        onTap: () => context.push(Routes.venueIncomeFor(venueId)),
      ),
    );
  }
}

/// The 1st of the Bhutan month [back] months before this one.
DateTime _monthStart({int back = 0}) {
  final today = BhutanTime.today();
  return DateTime.utc(today.year, today.month - back);
}

/// How many players got in touch through Kuzu Help this month: called,
/// messaged or booked (never who). Opens this month and last, and where
/// they're from.
class _ContactsCard extends ConsumerWidget {
  final String venueId;

  const _ContactsCard({required this.venueId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summary = ref.watch(venueContactSummaryProvider((venueId: venueId, month: _monthStart()))).valueOrNull;
    final subtitle = summary == null ? AppStrings.throughKuzuHelpHint : AppStrings.contactsThisMonth(summary.total);
    void open() => showAppSheet(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          builder: (_) => _ContactsSheet(venueId: venueId),
        );
    if (WebLayout.isWide(context)) {
      return HubTile(icon: Icons.campaign_outlined, title: AppStrings.throughKuzuHelp, subtitle: subtitle, onTap: open);
    }
    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        leading: const IconTile(icon: Icons.campaign_outlined, size: 44),
        title: const Text(AppStrings.throughKuzuHelp, style: TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(subtitle),
        trailing: Icon(Icons.chevron_right_rounded, color: context.palette.muted),
        onTap: open,
      ),
    );
  }
}

class _ContactsSheet extends ConsumerStatefulWidget {
  final String venueId;

  const _ContactsSheet({required this.venueId});

  @override
  ConsumerState<_ContactsSheet> createState() => _ContactsSheetState();
}

class _ContactsSheetState extends ConsumerState<_ContactsSheet> {
  int _back = 0; // this month, or last

  @override
  Widget build(BuildContext context) {
    final query = (venueId: widget.venueId, month: _monthStart(back: _back));
    final summary = ref.watch(venueContactSummaryProvider(query));
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SheetTitle(AppStrings.throughKuzuHelp),
            const SizedBox(height: 12),
            SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 0, label: Text(AppStrings.thisMonth)),
                ButtonSegment(value: 1, label: Text(AppStrings.lastMonth)),
              ],
              selected: {_back},
              onSelectionChanged: (s) => setState(() => _back = s.first),
            ),
            const SizedBox(height: 16),
            AsyncView(
              value: summary,
              onRetry: () => ref.invalidate(venueContactSummaryProvider(query)),
              data: (s) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  FactRow(icon: Icons.call_outlined, label: AppStrings.callsLabel, value: '${s.calls}'),
                  FactRow(icon: Icons.chat_outlined, label: AppStrings.whatsappMessages, value: '${s.whatsapps}'),
                  FactRow(icon: Icons.event_available_outlined, label: AppStrings.bookingsInApp, value: '${s.bookings}'),
                  if (s.byDzongkhag.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    const SectionHeader(AppStrings.whereTheyAreFrom),
                    const SizedBox(height: 10),
                    for (final MapEntry(key: dzongkhag, value: n) in s.byDzongkhag.entries)
                      FactRow(icon: Icons.place_outlined, label: dzongkhag, value: '$n'),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 8),
            const InfoNote(icon: Icons.lock_outline_rounded, text: AppStrings.throughKuzuHelpNote),
          ],
        ),
      ),
    );
  }
}
