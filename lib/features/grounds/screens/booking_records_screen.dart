import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/price_utils.dart';
import '../../../shared/models/ground.dart';
import '../../../shared/models/regular_booking.dart';
import '../../../shared/widgets/app_sheet.dart';
import '../../../shared/widgets/async_view.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/info_note.dart';
import '../../../shared/widgets/sheet_title.dart';
import '../../../web/web_card_grid.dart';
import '../logic/booking_insights.dart';
import '../providers/booking_providers.dart';
import '../providers/venue_providers.dart';
import '../widgets/contact_row.dart';
import '../widgets/phone_booking_sheet.dart';
import '../widgets/status_pill.dart';

/// Booking records (a ground's manager, and admins)
/// Purpose: Everyone who has booked the ground, in the app, by phone or every
/// week, for future reference: how many come back; each person's bookings,
/// what they spent, any no-shows, and how to reach them; found by name,
/// phone or team, and sorted by the latest, the most bookings or the most
/// spent; booked again, or held every week, with their details filled in.
/// Backend: Reads ground_booking_list (all of it, not only the last 30 days)
/// and ground_regular_bookings.
/// Done when: The manager finds someone who booked before and books them
/// again in a few taps.
class BookingRecordsScreen extends ConsumerStatefulWidget {
  final String venueId;

  const BookingRecordsScreen({super.key, required this.venueId});

  @override
  ConsumerState<BookingRecordsScreen> createState() => _BookingRecordsScreenState();
}

class _BookingRecordsScreenState extends ConsumerState<BookingRecordsScreen> {
  String _query = '';
  RecordSort _sort = RecordSort.recent;

  /// How many people there are before they can be searched.
  static const _searchFrom = 6;

  static String _sortLabel(RecordSort sort) => switch (sort) {
        RecordSort.recent => AppStrings.sortRecent,
        RecordSort.mostBookings => AppStrings.sortMostBookings,
        RecordSort.topSpenders => AppStrings.sortTopSpenders,
      };

  @override
  Widget build(BuildContext context) {
    final ground = ref.watch(venueDetailsProvider(widget.venueId)).valueOrNull?.grounds.firstOrNull;
    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.bookingRecords)),
      body: SafeArea(
        child: AsyncView(
          value: ref.watch(bookingRecordsProvider(widget.venueId)),
          onRetry: () => ref.invalidate(bookingRecordsProvider(widget.venueId)),
          data: (records) {
            final shown = RecordsSummary.arrange(records, query: _query, sort: _sort);
            return RefreshIndicator(
              onRefresh: () => ref.refresh(bookingRecordsProvider(widget.venueId).future),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                children: [
                  if (records.isEmpty) ...[
                    const InfoNote(icon: Icons.people_alt_outlined, text: AppStrings.bookingRecordsHint),
                    const Padding(
                      padding: EdgeInsets.only(top: 48),
                      child: EmptyState(icon: Icons.people_alt_outlined, message: AppStrings.noBookingRecords),
                    ),
                  ] else ...[
                    _Summary(summary: RecordsSummary.of(records)),
                    const SizedBox(height: 12),
                    if (records.length > _searchFrom || _query.isNotEmpty) ...[
                      TextField(
                        decoration: const InputDecoration(
                          hintText: AppStrings.searchRecords,
                          prefixIcon: Icon(Icons.search_rounded),
                        ),
                        textInputAction: TextInputAction.search,
                        onChanged: (q) => setState(() => _query = q),
                      ),
                      const SizedBox(height: 10),
                    ],
                    // One row, swiped sideways on a narrow phone.
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final (i, sort) in RecordSort.values.indexed) ...[
                            if (i > 0) const SizedBox(width: 8),
                            ChoiceChip(
                              showCheckmark: false,
                              label: Text(_sortLabel(sort)),
                              selected: _sort == sort,
                              onSelected: (_) => setState(() => _sort = sort),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (shown.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 24),
                        child: Text(AppStrings.noRecordsMatch,
                            textAlign: TextAlign.center, style: TextStyle(color: context.palette.muted)),
                      )
                    else
                      ...webCards(context, [
                        for (final record in shown) _RecordTile(record: record, venueId: widget.venueId, ground: ground),
                      ], gap: 8),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// How many people booked, how many came back, how many play every week.
class _Summary extends StatelessWidget {
  final RecordsSummary summary;

  const _Summary({required this.summary});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget stat(String value, String label, Color color) => Expanded(
          child: Column(
            children: [
              Text(value, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: color)),
              const SizedBox(height: 2),
              Text(label, textAlign: TextAlign.center, style: TextStyle(color: p.muted, fontSize: 13)),
            ],
          ),
        );
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                stat('${summary.people}', AppStrings.recordsPeople, p.ink),
                stat('${summary.returning}', AppStrings.recordsReturning, p.brand),
                stat('${summary.regulars}', AppStrings.recordsRegulars, p.success),
              ],
            ),
            const SizedBox(height: 10),
            Text(AppStrings.bookingRecordsHint,
                textAlign: TextAlign.center, style: TextStyle(color: p.muted, fontSize: 12.5)),
          ],
        ),
      ),
    );
  }
}

/// What the person's page asks the list to open next.
enum _RecordAction { bookAgain, holdEveryWeek }

/// One person: their initials, how to reach them, how often and when last
/// they booked, what they spent, and what to know (every week, loyal,
/// no-shows). Tap for everything, and to book them again.
class _RecordTile extends StatelessWidget {
  final BookerRecord record;
  final String venueId;
  final Ground? ground; // none yet: nothing to book again

  const _RecordTile({required this.record, required this.venueId, required this.ground});

  Future<void> _open(BuildContext context) async {
    final action = await showAppSheet<_RecordAction>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _RecordSheet(record: record, canBook: ground != null),
    );
    final bookOn = ground;
    if (action == null || bookOn == null || !context.mounted) return;
    await showAppSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => PhoneBookingSheet(
        venueId: venueId,
        ground: bookOn,
        regular: action == _RecordAction.holdEveryWeek,
        name: record.name,
        phone: record.phone,
        team: record.teams.firstOrNull,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final last = record.lastBooked;
    final tags = [
      if (record.isRegular) StatusPill(label: AppStrings.regular, color: p.success),
      if (record.isLoyal) StatusPill(label: AppStrings.loyal, color: p.brand),
      if (record.noShows > 0) StatusPill(label: AppStrings.noShowsCount(record.noShows), color: p.danger),
    ];
    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
        leading: _Initials(name: record.name, regular: record.isRegular),
        title: Text(record.name, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text([
              if (record.phone case final phone?) phone,
              if (record.bookings.isNotEmpty) AppStrings.timesBooked(record.bookings.length),
              if (last != null) AppStrings.lastBooked(last),
            ].join(' · ')),
            if (tags.isNotEmpty) ...[
              const SizedBox(height: 6),
              Wrap(spacing: 6, runSpacing: 4, children: tags),
            ],
          ],
        ),
        trailing: record.spentNu > 0
            ? Text(PriceUtils.nu(record.spentNu),
                style: const TextStyle(fontWeight: FontWeight.w800, fontFeatures: [FontFeature.tabularFigures()]))
            : null,
        onTap: () => _open(context),
      ),
    );
  }
}

/// A person's initials on a soft disc: green for someone who plays every week.
class _Initials extends StatelessWidget {
  final String name;
  final bool regular;

  const _Initials({required this.name, required this.regular});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final words = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    final initials = switch (words) {
      [] => '?',
      [final one] => one.characters.first,
      [final first, ..., final last] => '${first.characters.first}${last.characters.first}',
    }
        .toUpperCase();
    final color = regular ? p.success : p.brand;
    return ExcludeSemantics(
      child: CircleAvatar(
        radius: 22,
        backgroundColor: color.withValues(alpha: p.isDark ? 0.18 : 0.1),
        child: Text(initials, style: TextStyle(color: color, fontWeight: FontWeight.w800)),
      ),
    );
  }
}

/// One person: how to reach them, what they've booked and spent, their
/// regular times and every booking; 'Book again' and 'Hold every week' close
/// it with what the list opens next, filled in with their details.
class _RecordSheet extends StatelessWidget {
  final BookerRecord record;
  final bool canBook;

  const _RecordSheet({required this.record, required this.canBook});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final text = Theme.of(context).textTheme;
    final muted = TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant);
    final phone = record.phone;
    Widget stat(String value, String label, {Color? color}) => Expanded(
          child: Column(
            children: [
              Text(value, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: color)),
              Text(label, textAlign: TextAlign.center, style: TextStyle(color: p.muted, fontSize: 12.5)),
            ],
          ),
        );
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.85),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
          children: [
            SheetTitle(record.name),
            if (phone != null) ...[
              const SizedBox(height: 4),
              Text(phone, style: muted),
            ],
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  children: [
                    stat('${record.bookings.length}', AppStrings.bookingsLabel),
                    stat(PriceUtils.nu(record.spentNu), AppStrings.spentLabel, color: p.success),
                    stat('${record.noShows}', AppStrings.noShowsLabel, color: record.noShows > 0 ? p.danger : null),
                  ],
                ),
              ),
            ),
            if (phone != null) ...[
              const SizedBox(height: 12),
              ContactRow(phone: phone),
            ],
            if (canBook) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      icon: const Icon(Icons.add_call),
                      label: const Text(AppStrings.bookAgain),
                      onPressed: () => Navigator.pop(context, _RecordAction.bookAgain),
                    ),
                  ),
                  if (!record.isRegular) ...[
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.event_repeat_rounded),
                        label: const Text(AppStrings.holdEveryWeek),
                        onPressed: () => Navigator.pop(context, _RecordAction.holdEveryWeek),
                      ),
                    ),
                  ],
                ],
              ),
            ],
            if (record.isRegular) ...[
              const SizedBox(height: 16),
              Text(AppStrings.regularBookings, style: text.titleSmall),
              for (final r in record.regulars)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.event_repeat_rounded, color: p.brand),
                  title: Text(AppStrings.everyWeekday(r.weekday, r.startHour, r.endHour)),
                ),
            ],
            if (record.bookings.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(AppStrings.timesBooked(record.bookings.length), style: text.titleSmall),
              for (final b in record.bookings)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(AppStrings.bookingTime(b.startsAt, b.endsAt)),
                  subtitle: Text([
                    AppStrings.bookingStatusLabel(b.status,
                        expired: b.status == BookingStatus.cancelled && b.cancelledBy == null),
                    PriceUtils.nu(b.priceNu),
                    if (b.isPhone) AppStrings.byPhone,
                  ].join(' · ')),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
