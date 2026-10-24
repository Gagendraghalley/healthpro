import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../core/constants/app_constants.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/bhutan_time.dart';
import '../../../core/utils/error_messages.dart';
import '../../../core/utils/price_utils.dart';
import '../../../core/utils/text_utils.dart';
import '../../../shared/models/ground.dart';
import '../../../shared/models/ground_booking.dart';
import '../../../shared/models/opponent_post.dart';
import '../../../shared/widgets/app_sheet.dart';
import '../../../shared/widgets/async_view.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/form_error.dart';
import '../../../shared/widgets/icon_tile.dart';
import '../../../shared/widgets/info_note.dart';
import '../../../shared/widgets/primary_button.dart';
import '../../../shared/widgets/sheet_title.dart';
import '../../../web/web_card_grid.dart';
import '../../../web/web_layout.dart';
import '../../../web/web_widgets.dart';
import '../data/booking_repository.dart';
import '../logic/booking_insights.dart';
import '../providers/booking_providers.dart';
import '../providers/opponent_providers.dart';
import '../providers/venue_providers.dart';
import '../widgets/booking_actions.dart';
import '../widgets/contact_row.dart';
import '../widgets/fact_row.dart';
import '../widgets/opponent_manager_sheets.dart';
import '../widgets/phone_booking_sheet.dart';
import '../widgets/status_pill.dart';

/// Bookings at a ground (its manager, and admins)
/// Purpose: Today at a glance (how many, how long, the money, who's next);
/// requests to answer (with how long is left), what's coming and what's
/// past, by day; one tap to confirm, reject or mark paid; bookings taken by
/// phone (everyone then sees the time as booked), and blocked time.
/// Backend: Reads ground_booking_list; set_booking_status, set_booking_paid,
/// book_by_phone, block_ground_time.
/// Done when: Each answer reaches the customer as a notification, and the
/// manager sees what needs them without opening each booking.
class VenueBookingsScreen extends ConsumerStatefulWidget {
  final String venueId;

  const VenueBookingsScreen({super.key, required this.venueId});

  @override
  ConsumerState<VenueBookingsScreen> createState() => _VenueBookingsScreenState();
}

class _VenueBookingsScreenState extends ConsumerState<VenueBookingsScreen> {
  // One of AppStrings.requests, upcoming, past.
  String _tab = AppStrings.requests;
  String _query = '';

  /// How many bookings a list has before it can be searched.
  static const _searchFrom = 6;

  /// Which tab a booking goes under.
  static String _tabOf(GroundBooking b, DateTime now) {
    if (b.status == BookingStatus.pending && !b.hasStarted(now)) return AppStrings.requests;
    if (b.isUpcoming(now)) return AppStrings.upcoming;
    return AppStrings.past;
  }

  void _openTab(String tab) => setState(() {
        _tab = tab;
        _query = '';
      });

  @override
  Widget build(BuildContext context) {
    final bookings = ref.watch(venueBookingsProvider(widget.venueId));
    final grounds = ref.watch(venueDetailsProvider(widget.venueId)).valueOrNull?.grounds ?? const <Ground>[];
    final now = DateTime.now();
    final all = bookings.valueOrNull ?? const <GroundBooking>[];
    int countOf(String tab) => all.where((b) => !b.isBlock && _tabOf(b, now) == tab).length;

    // Scaled down to fit a phone's third of the width, count and all.
    Widget tabLabel(String tab, int count) => FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(tab),
              if (count > 0) ...[const SizedBox(width: 6), _CountBubble(count: count, urgent: tab == AppStrings.requests)],
            ],
          ),
        );

    return Scaffold(
      appBar: AppBar(
        title: const Text(AppStrings.bookings),
        actions: [
          if (grounds.isNotEmpty)
            TextButton.icon(
              // White on the maroon bar.
              style: TextButton.styleFrom(foregroundColor: WebLayout.onBar(context, Colors.white)),
              icon: const Icon(Icons.block_rounded),
              label: const Text(AppStrings.blockTime),
              onPressed: () => showAppSheet<void>(
                context: context,
                showDragHandle: true,
                isScrollControlled: true,
                useSafeArea: true,
                builder: (_) => _BlockTimeSheet(venueId: widget.venueId, grounds: grounds),
              ),
            ),
        ],
      ),
      // Someone called: book one of the ground's times for them.
      floatingActionButton: grounds.isEmpty
          ? null
          : FloatingActionButton.extended(
              icon: const Icon(Icons.add_call),
              label: const Text(AppStrings.addBooking),
              onPressed: () => showAppSheet<void>(
                context: context,
                showDragHandle: true,
                isScrollControlled: true,
                useSafeArea: true,
                builder: (_) => PhoneBookingSheet(venueId: widget.venueId, ground: grounds.first),
              ),
            ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: WebTabs(
                child: SegmentedButton<String>(
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment(value: AppStrings.requests, label: tabLabel(AppStrings.requests, countOf(AppStrings.requests))),
                    ButtonSegment(value: AppStrings.upcoming, label: tabLabel(AppStrings.upcoming, countOf(AppStrings.upcoming))),
                    const ButtonSegment(value: AppStrings.past, label: Text(AppStrings.past)),
                  ],
                  selected: {_tab},
                  onSelectionChanged: (s) => _openTab(s.single),
                ),
              ),
            ),
            Expanded(
              child: AsyncView(
                value: bookings,
                onRetry: () => ref.invalidate(venueBookingsProvider(widget.venueId)),
                data: (bookings) {
                  final inTab = bookings.where((b) => _tabOf(b, now) == _tab).toList();
                  final shown = [for (final b in inTab) if (BookingInsights.matches(b, _query)) b];
                  final upcoming = countOf(AppStrings.upcoming);
                  final children = <Widget>[
                    _TodayCard(today: TodayAtGround.of(bookings, now: now)),
                    const SizedBox(height: 12),
                    if (inTab.length > _searchFrom || _query.isNotEmpty) ...[
                      TextField(
                        decoration: const InputDecoration(
                          hintText: AppStrings.searchBookings,
                          prefixIcon: Icon(Icons.search_rounded),
                        ),
                        textInputAction: TextInputAction.search,
                        onChanged: (q) => setState(() => _query = q),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (inTab.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 32),
                        child: EmptyState(
                          icon: Icons.event_note_outlined,
                          message: AppStrings.noVenueBookings(_tab),
                          // Nothing to answer: what's coming, a tap away.
                          actionLabel: _tab == AppStrings.requests && upcoming > 0 ? AppStrings.seeUpcoming(upcoming) : null,
                          onAction: () => _openTab(AppStrings.upcoming),
                        ),
                      )
                    else if (shown.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 24),
                        child: Text(AppStrings.noBookingsMatch,
                            textAlign: TextAlign.center, style: TextStyle(color: context.palette.muted)),
                      )
                    else if (_tab == AppStrings.requests)
                      // The soonest to lapse first.
                      ...webCards(context, [
                        for (final b in shown..sort((a, b) => a.startsAt.compareTo(b.startsAt)))
                          OwnerBookingTile(key: ValueKey(b.id), booking: b, showDay: true),
                      ], gap: 8)
                    else
                      // What's next first; the past, latest first; by day.
                      for (final (i, group)
                          in BookingInsights.byDay(shown, latestFirst: _tab == AppStrings.past).indexed) ...[
                        if (i > 0) const SizedBox(height: 12),
                        _DayHeader(day: group.day, bookings: group.bookings),
                        const SizedBox(height: 8),
                        ...webCards(context, [
                          for (final b in group.bookings) OwnerBookingTile(key: ValueKey(b.id), booking: b),
                        ], gap: 8),
                      ],
                  ];
                  return RefreshIndicator(
                    onRefresh: () => ref.refresh(venueBookingsProvider(widget.venueId).future),
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 96), // room for the add button
                      children: children,
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A count on a tab: orange for requests waiting.
class _CountBubble extends StatelessWidget {
  final int count;
  final bool urgent;

  const _CountBubble({required this.count, required this.urgent});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      constraints: const BoxConstraints(minWidth: 20),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: urgent ? p.accent : p.surfaceSunken,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        '$count',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w800,
          color: urgent ? Colors.white : p.inkSoft,
        ),
      ),
    );
  }
}

/// Today at a glance: how many bookings, how many hours, the money they
/// bring, and who's playing now or next.
class _TodayCard extends StatelessWidget {
  final TodayAtGround today;

  const _TodayCard({required this.today});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final next = today.next;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const IconTile(icon: Icons.today_rounded, size: 44),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(AppStrings.todayAtGround, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                  const SizedBox(height: 4),
                  Text(
                    today.count == 0
                        ? AppStrings.nothingBookedToday
                        : [
                            AppStrings.bookingCount(today.count),
                            AppStrings.hoursCount(today.hours),
                            AppStrings.expectedToday(today.expectedNu),
                          ].join(' · '),
                    style: TextStyle(color: p.inkSoft),
                  ),
                  if (next != null) ...[
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(today.nextIsNow ? Icons.sports_soccer_rounded : Icons.schedule_rounded,
                            size: 16, color: today.nextIsNow ? p.success : p.brand),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            today.nextIsNow
                                ? AppStrings.playingNow(bookingWho(next), next.endsAt)
                                : AppStrings.nextUp(next.startsAt, bookingWho(next)),
                            style: TextStyle(
                              color: today.nextIsNow ? p.success : p.brand,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A day's heading: 'Today · 3 bookings · Nu. 4,500'.
class _DayHeader extends StatelessWidget {
  final DateTime day;
  final List<GroundBooking> bookings;

  const _DayHeader({required this.day, required this.bookings});

  @override
  Widget build(BuildContext context) {
    final people = bookings.where((b) => !b.isBlock).toList();
    final nu = people
        .where((b) => b.status == BookingStatus.pending || b.status == BookingStatus.confirmed || b.status == BookingStatus.completed)
        .fold(0, (total, b) => total + b.priceNu);
    final isToday = day == BhutanTime.today();
    return Padding(
      padding: const EdgeInsets.only(top: 4, left: 4),
      child: Text(
        AppStrings.bookingDay(day, people.length, nu, blocks: bookings.length - people.length),
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
              color: isToday ? context.palette.brand : context.palette.inkSoft,
            ),
      ),
    );
  }
}

/// Who a booking is for, as the manager sees it: 'Karma · Changzamtog FC',
/// or why the time is blocked.
String bookingWho(GroundBooking b) {
  if (b.isBlock) return AppStrings.blockedFor(b.ownerNote);
  final team = b.teamName?.trim() ?? '';
  return [AppStrings.bookedBy(b.contactName), if (team.isNotEmpty) team].join(' · ');
}

/// One booking: its time on the left, who and how it stands, and the one
/// thing it needs now, a tap away: an answer (a request), or the money (a
/// game played and not paid). Tap it for everything else. Here, and the
/// requests on the manager's home.
class OwnerBookingTile extends ConsumerStatefulWidget {
  final GroundBooking booking;
  final bool showDay; // not under a day's heading: say which day

  const OwnerBookingTile({super.key, required this.booking, this.showDay = false});

  @override
  ConsumerState<OwnerBookingTile> createState() => OwnerBookingTileState();
}

class OwnerBookingTileState extends ConsumerState<OwnerBookingTile> {
  bool _busy = false;

  void _setBusy(bool busy) {
    if (mounted) setState(() => _busy = busy);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final booking = widget.booking;
    final muted = TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 13.5);
    final waiting = booking.status == BookingStatus.pending;
    final within = BookingInsights.answerWithin(booking);
    final toAnswer = waiting && !booking.hasStarted();
    final toCollect = booking.isOwed && booking.hasStarted();
    final opponent = booking.isBlock
        ? null
        : ref.watch(bookingOpponentPostProvider((venueId: booking.venueId, bookingId: booking.id)));

    final Widget trailing;
    if (_busy) {
      trailing = const SizedBox.square(dimension: 24, child: CircularProgressIndicator(strokeWidth: 2.5));
    } else if (toAnswer) {
      trailing = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: AppStrings.rejectBooking,
            icon: Icon(Icons.close_rounded, color: p.danger),
            onPressed: () => changeBookingStatus(context, ref, booking, BookingStatus.rejected, onBusy: _setBusy),
          ),
          IconButton.filled(
            tooltip: AppStrings.confirmBooking,
            style: IconButton.styleFrom(backgroundColor: p.success, foregroundColor: Colors.white),
            icon: const Icon(Icons.check_rounded),
            onPressed: () => changeBookingStatus(context, ref, booking, BookingStatus.confirmed, onBusy: _setBusy),
          ),
        ],
      );
    } else if (toCollect) {
      trailing = FilledButton.tonal(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 40),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          visualDensity: VisualDensity.compact,
        ),
        onPressed: () => setBookingPaid(context, ref, booking, true, onBusy: _setBusy),
        child: const Text(AppStrings.markPaidShort),
      );
    } else {
      trailing = Icon(Icons.chevron_right_rounded, color: p.muted);
    }

    return Card(
      color: waiting ? p.highlight : null,
      shape: waiting
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: p.accent.withValues(alpha: 0.35)),
            )
          : null,
      child: ListTile(
        contentPadding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
        leading: _TimeTile(booking: booking),
        title: Text(bookingWho(booking), style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 2),
            Text(
              widget.showDay
                  ? AppStrings.bookingTime(booking.startsAt, booking.endsAt)
                  : AppStrings.hoursRange(booking.weeklyTime.startHour, booking.weeklyTime.endHour),
              style: TextStyle(color: p.inkSoft),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                // A request with time left says how long instead: it's waiting, as its tab says.
                if (within == null) BookingStatusChip(booking: booking),
                if (within != null)
                  StatusPill(
                    label: AppStrings.answerWithin(within),
                    color: within < const Duration(hours: 2) ? p.danger : p.brand,
                  ),
                if (booking.isPhone) Text(AppStrings.byPhone, style: muted),
                if (!booking.isBlock)
                  Text('${PriceUtils.nu(booking.priceNu)} · ${AppStrings.paymentStatusLabel(booking.paymentStatus)}',
                      style: muted),
                if (opponent != null && OpponentStatus.isLive(opponent.status))
                  Text(
                    opponent.isMatched && opponent.opponentTeam != null
                        ? AppStrings.vsTeam(opponent.opponentTeam!)
                        : AppStrings.needsOpponent,
                    style: muted.copyWith(color: p.brand, fontWeight: FontWeight.w600),
                  ),
              ],
            ),
          ],
        ),
        trailing: trailing,
        onTap: () => showAppSheet<void>(
          context: context,
          showDragHandle: true,
          isScrollControlled: true,
          useSafeArea: true,
          builder: (_) => _OwnerBookingDetails(booking: booking),
        ),
      ),
    );
  }
}

/// A booking's start, big, with how long it lasts: '6 pm', '2 h'. Blocked
/// time shows as blocked.
class _TimeTile extends StatelessWidget {
  final GroundBooking booking;

  const _TimeTile({required this.booking});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    if (booking.isBlock) return IconTile(icon: Icons.block_rounded, color: p.heading, size: 52);
    final open = booking.isOpen || booking.status == BookingStatus.completed;
    final color = open ? p.brand : p.disabled;
    return Container(
      width: 52,
      height: 52,
      decoration: BoxDecoration(
        color: color.withValues(alpha: p.isDark ? 0.14 : 0.08),
        borderRadius: BorderRadius.circular(Radii.sm),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              AppStrings.hourLabel(booking.weeklyTime.startHour),
              style: TextStyle(fontWeight: FontWeight.w800, color: color, fontSize: 14),
            ),
          ),
          Text('${booking.hours} h', style: TextStyle(color: p.muted, fontSize: 11.5)),
        ],
      ),
    );
  }
}

/// Everything about one booking, and what the venue can do with it now.
class _OwnerBookingDetails extends ConsumerStatefulWidget {
  final GroundBooking booking;

  const _OwnerBookingDetails({required this.booking});

  @override
  ConsumerState<_OwnerBookingDetails> createState() => _OwnerBookingDetailsState();
}

class _OwnerBookingDetailsState extends ConsumerState<_OwnerBookingDetails> {
  bool _saving = false;

  void _setSaving(bool saving) {
    if (mounted) setState(() => _saving = saving);
  }

  /// Done: the sheet closes.
  void _closeIf(bool done) {
    if (done && mounted) Navigator.of(context).pop();
  }

  Future<void> _setStatus(String status) async =>
      _closeIf(await changeBookingStatus(context, ref, widget.booking, status, onBusy: _setSaving));

  Future<void> _setPaid(bool paid) async =>
      _closeIf(await setBookingPaid(context, ref, widget.booking, paid, onBusy: _setSaving));

  /// Its day and time, held every week for the same person from now on.
  Future<void> _makeRegular() async {
    final booking = widget.booking;
    final time = booking.weeklyTime;
    final ok = await confirm(
      context,
      title: AppStrings.markRegularTitle,
      message: AppStrings.markRegularMessage(booking.contactName, time.weekday, time.startHour, time.endHour),
      confirmLabel: AppStrings.markRegular,
    );
    if (!ok || !mounted) return;
    _setSaving(true);
    final done = await runBookingAction(
      context,
      ref,
      booking,
      (repo) async {
        await repo.makeRegular(booking.id);
        ref.invalidate(regularBookingsProvider(booking.groundId));
        ref.invalidate(bookingRecordsProvider(booking.venueId));
        ref.invalidate(availabilityProvider); // that day, every week
      },
      AppStrings.regularAdded(time.weekday, time.startHour, time.endHour),
      error: (e) => switch (e) {
        PostgrestException(code: '23P01') => AppStrings.regularClash,
        PostgrestException(code: '22023') => AppStrings.regularNotATime,
        _ => null,
      },
    );
    if (!done) _setSaving(false);
    _closeIf(done);
  }

  @override
  Widget build(BuildContext context) {
    final booking = widget.booking;
    final customerNote = booking.customerNote?.trim() ?? '';
    final ownerNote = booking.ownerNote?.trim() ?? '';
    // The regular booking holding its day and time every week, if any.
    final regulars = booking.isBlock ? null : ref.watch(regularBookingsProvider(booking.groundId)).valueOrNull;
    final regular = regulars?.where((r) => r.slot == booking.weeklyTime).firstOrNull;
    // Its search for an opponent, if it has one.
    final opponent = booking.isBlock
        ? null
        : ref.watch(bookingOpponentPostProvider((venueId: booking.venueId, bookingId: booking.id)));

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SheetTitle(bookingWho(booking)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                BookingStatusChip(booking: booking),
                if (booking.isPhone) Text(AppStrings.byPhone, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
              ],
            ),
            const SizedBox(height: 16),
            FactRow(
              icon: Icons.schedule,
              label: AppStrings.whenLabel,
              value: AppStrings.bookingTime(booking.startsAt, booking.endsAt),
            ),
            if (!booking.isBlock) ...[
              FactRow(icon: Icons.payments_outlined, label: AppStrings.priceLabel, value: PriceUtils.nu(booking.priceNu)),
              FactRow(
                icon: Icons.account_balance_wallet_outlined,
                label: AppStrings.paymentTitle,
                value: [
                  AppStrings.paymentLabel(booking.paymentMethod),
                  AppStrings.paymentStatusLabel(booking.paymentStatus),
                  if (booking.paymentReference case final reference?) reference,
                ].join(' · '),
              ),
              if (booking.contactPhone case final phone?)
                FactRow(icon: Icons.phone_outlined, label: AppStrings.jobPhoneLabel, value: phone),
              if (booking.playersCount case final players?)
                FactRow(icon: Icons.groups_outlined, label: AppStrings.playersLabel, value: '$players'),
              if (regular != null)
                FactRow(
                  icon: Icons.event_repeat_rounded,
                  label: AppStrings.regularBooking,
                  value: [AppStrings.everyWeekday(regular.weekday, regular.startHour, regular.endHour), regular.name]
                      .join(' · '),
                ),
              if (opponent != null && OpponentStatus.isLive(opponent.status))
                FactRow(
                  icon: opponentIcon,
                  label: AppStrings.opponentLabel,
                  value: switch (opponent.status) {
                    OpponentStatus.matched => opponent.opponentTeam ?? '',
                    OpponentStatus.requested => AppStrings.askedInApp,
                    _ => '${AppStrings.lookingForOpponent} · ${AppStrings.teamsWantToPlay(opponent.waitingCount).toLowerCase()}',
                  },
                ),
              if (customerNote.isNotEmpty) ...[
                const SizedBox(height: 4),
                MessageBox(title: AppStrings.messageFromCustomer, message: customerNote),
              ],
              if (ownerNote.isNotEmpty) ...[
                const SizedBox(height: 8),
                FactRow(icon: Icons.reply_rounded, label: AppStrings.yourMessage, value: ownerNote),
              ],
            ],
            const SizedBox(height: 16),
            if (_saving)
              const Center(child: CircularProgressIndicator())
            else
              ..._actions(booking,
                  canMakeRegular: regulars != null && regular == null && booking.canBeMadeRegular, opponent: opponent),
          ],
        ),
      ),
    );
  }

  /// Opens the search for its opponent over this sheet, or starts one.
  void _openOpponent(GroundBooking booking, OpponentPost? post) {
    if (post != null) {
      showOpponentPost(context, booking.venueId, post);
      return;
    }
    final ground = ref
        .read(venueDetailsProvider(booking.venueId))
        .valueOrNull
        ?.grounds
        .where((g) => g.id == booking.groundId)
        .firstOrNull;
    if (ground == null) return;
    showAppSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => FindOpponentSheet(venueId: booking.venueId, ground: ground, booking: booking),
    );
  }

  List<Widget> _actions(GroundBooking booking, {required bool canMakeRegular, OpponentPost? opponent}) {
    const gap = SizedBox(height: 10);
    final outlined = OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(54));
    final phone = booking.contactPhone;
    final started = booking.hasStarted();

    if (booking.isBlock) {
      return [
        if (booking.isOpen && !booking.hasEnded())
          TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: context.palette.danger),
            icon: const Icon(Icons.delete_outline),
            label: const Text(AppStrings.removeBlock),
            onPressed: () => _setStatus(BookingStatus.cancelled),
          ),
      ];
    }
    return [
      // The venue calls or messages the customer about an open booking.
      if (booking.isOpen && phone != null) ...[
        ContactRow(phone: phone),
        gap,
      ],
      if (booking.status == BookingStatus.pending && !started) ...[
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: context.palette.success),
          icon: const Icon(Icons.check),
          label: const Text(AppStrings.confirmBooking),
          onPressed: () => _setStatus(BookingStatus.confirmed),
        ),
        gap,
        OutlinedButton.icon(
          style: outlined.copyWith(foregroundColor: WidgetStatePropertyAll(context.palette.danger)),
          icon: const Icon(Icons.close),
          label: const Text(AppStrings.rejectBooking),
          onPressed: () => _setStatus(BookingStatus.rejected),
        ),
        gap,
      ],
      if (booking.status == BookingStatus.confirmed && started) ...[
        FilledButton.icon(
          icon: const Icon(Icons.task_alt),
          label: const Text(AppStrings.markPlayed),
          onPressed: () => _setStatus(BookingStatus.completed),
        ),
        gap,
        OutlinedButton.icon(
          style: outlined,
          icon: const Icon(Icons.person_off_outlined),
          label: const Text(AppStrings.markNoShow),
          onPressed: () => _setStatus(BookingStatus.noShow),
        ),
        gap,
      ],
      if (booking.status != BookingStatus.pending && booking.status != BookingStatus.rejected &&
          booking.status != BookingStatus.cancelled) ...[
        OutlinedButton.icon(
          style: outlined,
          icon: Icon(booking.paymentStatus == PaymentStatus.paid ? Icons.money_off_outlined : Icons.paid_outlined),
          label: Text(booking.paymentStatus == PaymentStatus.paid ? AppStrings.markNotPaid : AppStrings.markPaid),
          onPressed: () => _setPaid(booking.paymentStatus != PaymentStatus.paid),
        ),
        gap,
      ],
      // No one to play: find them an opponent, or see the search going on.
      if (booking.isOpen && !started) ...[
        OutlinedButton.icon(
          style: outlined,
          icon: const Icon(opponentIcon),
          label: Text(opponent != null && OpponentStatus.isLive(opponent.status)
              ? AppStrings.seeSearch
              : AppStrings.findOpponent),
          onPressed: () =>
              _openOpponent(booking, opponent != null && OpponentStatus.isLive(opponent.status) ? opponent : null),
        ),
        gap,
      ],
      // They play at this time every week: hold it for them.
      if (canMakeRegular) ...[
        OutlinedButton.icon(
          style: outlined,
          icon: const Icon(Icons.event_repeat_rounded),
          label: const Text(AppStrings.markRegular),
          onPressed: _makeRegular,
        ),
        gap,
      ],
      if (booking.status == BookingStatus.confirmed && !started)
        TextButton.icon(
          style: TextButton.styleFrom(foregroundColor: context.palette.danger),
          icon: const Icon(Icons.cancel_outlined),
          label: const Text(AppStrings.cancelBooking),
          onPressed: () => _setStatus(BookingStatus.cancelled),
        ),
    ];
  }
}

/// The manager blocks time on the ground, on one day.
class _BlockTimeSheet extends ConsumerStatefulWidget {
  final String venueId;
  final List<Ground> grounds;

  const _BlockTimeSheet({required this.venueId, required this.grounds});

  @override
  ConsumerState<_BlockTimeSheet> createState() => _BlockTimeSheetState();
}

class _BlockTimeSheetState extends ConsumerState<_BlockTimeSheet> {
  late final String _groundId = widget.grounds.first.id;
  DateTime _day = BhutanTime.today();
  // The next whole hour today; 6 am on other days.
  late int _from = _firstHour(_day);
  late int _until = _from + 1;
  final _reason = TextEditingController();
  bool _saving = false;
  String? _error;

  static int _firstHour(DateTime day) {
    if (day != BhutanTime.today()) return 6;
    return (BhutanTime.of(DateTime.now()).hour + 1).clamp(0, 23);
  }

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _pickDay() async {
    DateTime local(DateTime day) => DateTime(day.year, day.month, day.day);
    final today = BhutanTime.today();
    final picked = await showDatePicker(
      context: context,
      initialDate: local(_day),
      firstDate: local(today),
      lastDate: local(today.add(const Duration(days: AppConstants.blockDaysAhead))),
    );
    if (picked == null) return;
    setState(() {
      _day = DateTime.utc(picked.year, picked.month, picked.day);
      _from = _firstHour(_day);
      _until = _from + 1;
    });
  }

  Future<void> _block() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      await ref.read(bookingRepositoryProvider).blockTime(
            groundId: _groundId,
            start: BhutanTime.at(_day, _from),
            end: BhutanTime.at(_day, _until),
            reason: _reason.text.orNull,
          );
      ref.invalidate(venueBookingsProvider(widget.venueId));
      ref.invalidate(availabilityProvider((groundId: _groundId, day: _day)));
      navigator.pop();
      messenger.showSnackBar(const SnackBar(content: Text(AppStrings.timeBlocked)));
    } catch (e) {
      if (mounted) {
        setState(() => _error = switch (e) {
              PostgrestException(code: '23P01') => AppStrings.blockOverlaps,
              PostgrestException(code: '22023') => AppStrings.timeNotBookable,
              _ => ErrorMessages.from(e),
            });
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {

    DropdownButtonFormField<int> hourField(String label, int value, Iterable<int> hours, ValueChanged<int> onChanged) =>
        DropdownButtonFormField<int>(
          initialValue: value,
          icon: const Icon(Icons.keyboard_arrow_down_rounded),
          borderRadius: BorderRadius.circular(16),
          dropdownColor: context.palette.surface,
          menuMaxHeight: 400,
          decoration: InputDecoration(labelText: label),
          items: [for (final h in hours) DropdownMenuItem(value: h, child: Text(AppStrings.hourLabel(h)))],
          onChanged: (h) {
            if (h != null) onChanged(h);
          },
        );

    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(24, 0, 24, 16 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SheetTitle(AppStrings.blockTime),
            const SizedBox(height: 8),
            InfoNote(icon: Icons.block_rounded, iconColor: context.palette.heading, text: AppStrings.blockTimeHint),
            const SizedBox(height: 16),
            Card(
              child: ListTile(
                leading: const IconTile(icon: Icons.calendar_month_outlined),
                title: Text(AppStrings.dayLabel(_day)),
                subtitle: const Text(AppStrings.blockDay),
                trailing: Icon(Icons.chevron_right_rounded, color: context.palette.muted),
                onTap: _pickDay,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: hourField(AppStrings.blockFrom, _from, [for (var h = 0; h < 24; h++) h], (h) {
                    setState(() {
                      _from = h;
                      if (_until <= h) _until = h + 1;
                    });
                  }),
                ),
                const SizedBox(width: 12),
                Expanded(
                  // Keyed by the start, so it resets when that moves past it.
                  child: KeyedSubtree(
                    key: ValueKey(_from),
                    child: hourField(AppStrings.blockUntil, _until, [for (var h = _from + 1; h <= 24; h++) h],
                        (h) => setState(() => _until = h)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _reason,
              maxLength: 500,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: AppStrings.blockReason, hintText: AppStrings.blockReasonHint),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              FormError(_error!),
            ],
            const SizedBox(height: 16),
            PrimaryButton(label: AppStrings.blockTime, isLoading: _saving, onPressed: _block),
          ],
        ),
      ),
    );
  }
}
