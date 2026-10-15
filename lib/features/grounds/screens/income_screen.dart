import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/sharing/file_sharer.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/bhutan_time.dart';
import '../../../core/utils/error_messages.dart';
import '../../../core/utils/price_utils.dart';
import '../../../shared/models/ground_booking.dart';
import '../../../shared/models/income.dart';
import '../../../shared/widgets/async_view.dart';
import '../../../shared/widgets/icon_tile.dart';
import '../../../shared/widgets/info_note.dart';
import '../../../shared/widgets/section_header.dart';
import '../../../web/web_layout.dart';
import '../../../web/web_widgets.dart';
import '../data/income_pdf.dart';
import '../providers/booking_providers.dart';
import '../logic/booking_insights.dart';
import '../providers/venue_providers.dart';
import '../widgets/booking_actions.dart';

/// Income (a ground's manager, and admins)
/// Purpose: The money the ground collected in a day, a week, a month or a
/// year, and what is still to collect, going back as far as its bookings:
/// how it compares with the one before, how much of it is in, its best day
/// or month; a booking marked paid right here; each report downloads as a
/// PDF. Moving between periods keeps the last one up until the next loads.
/// Backend: venue_income for weeks, months and years; ground_booking_list
/// for a day's bookings.
/// Done when: The manager sees what came in today, this week, this month and
/// this year, which of a day's bookings haven't paid yet, and can save or
/// send the report.
class IncomeScreen extends ConsumerStatefulWidget {
  final String venueId;

  const IncomeScreen({super.key, required this.venueId});

  @override
  ConsumerState<IncomeScreen> createState() => _IncomeScreenState();
}

class _IncomeScreenState extends ConsumerState<IncomeScreen> {
  IncomePeriod _period = IncomePeriod.daily;
  // A day in the period shown: switching between day, week, month and year
  // shows the one it's in.
  DateTime _day = BhutanTime.today();
  bool _downloading = false;
  // The last report shown: kept up (faded) while the next one loads.
  IncomeReport? _lastReport;

  /// Bookings are made up to a week ahead, so there's nothing to show later.
  static DateTime _lastDay() => BhutanTime.today().add(const Duration(days: AppConstants.bookingDaysAhead));

  /// The report shown, as a PDF, to the share sheet: to save or send on.
  /// [origin]: the button, for iPads.
  Future<void> _download(IncomeReport report, String venueName, Rect? origin) async {
    setState(() => _downloading = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final bookings = report.period == IncomePeriod.daily
          ? ref.read(dayBookingsProvider((venueId: widget.venueId, day: report.start))).valueOrNull ?? const []
          : const <GroundBooking>[];
      final pdf = await IncomePdf.build(venueName: venueName, report: report, bookings: bookings);
      await ref.read(fileSharerProvider).share(
            pdf,
            fileName: AppStrings.incomeFileName(venueName, report.period, report.start, report.lastDay),
            mimeType: 'application/pdf',
            origin: origin,
          );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(ErrorMessages.from(e))));
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final start = _period.startOf(_day);
    final end = _period.after(start);
    final query = (venueId: widget.venueId, period: _period, start: start);
    final dayQuery = (venueId: widget.venueId, day: start);
    final report = ref.watch(incomeReportProvider(query));
    final before = ref.watch(incomeReportProvider((venueId: widget.venueId, period: _period, start: _period.before(start))))
        .valueOrNull;
    final venueName = ref.watch(venueDetailsProvider(widget.venueId)).valueOrNull?.venue.name ?? '';
    if (report.valueOrNull case final value?) _lastReport = value;
    final shown = report.valueOrNull ?? (report.isLoading ? _lastReport : null);
    final today = BhutanTime.today();
    final showsToday = !today.isBefore(start) && today.isBefore(end);

    return Scaffold(
      appBar: AppBar(
        title: const Text(AppStrings.income),
        actions: [
          // Its own context: where the button is, for the share sheet on iPads.
          Builder(
            builder: (context) => TextButton.icon(
              // White on the maroon bar.
              style: TextButton.styleFrom(
                foregroundColor: WebLayout.onBar(context, Colors.white),
                disabledForegroundColor: WebLayout.onBar(context, Colors.white54),
              ),
              icon: _downloading
                  ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.download_rounded),
              label: const Text(AppStrings.downloadPdf),
              onPressed: switch (report) {
                AsyncData(:final value) when !_downloading => () {
                    final box = context.findRenderObject() as RenderBox?;
                    _download(value, venueName, box == null ? null : box.localToGlobal(Offset.zero) & box.size);
                  },
                _ => null, // until the report is there
              },
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: WebTabs(
                child: SegmentedButton<IncomePeriod>(
                  showSelectedIcon: false,
                  segments: [
                    for (final period in IncomePeriod.values)
                      ButtonSegment(value: period, label: Text(AppStrings.incomePeriodLabel(period))),
                  ],
                  selected: {_period},
                  onSelectionChanged: (s) => setState(() => _period = s.single),
                ),
              ),
            ),
            // The arrows beside the dates (not at the window's edges), and
            // the way back to now from another period.
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: AppStrings.earlier,
                        icon: const Icon(Icons.chevron_left_rounded),
                        onPressed: () => setState(() => _day = _period.before(start)),
                      ),
                      Expanded(
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 200),
                          child: Text(
                            AppStrings.incomeDates(_period, start, end.subtract(const Duration(days: 1))),
                            key: ValueKey((_period, start)),
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: AppStrings.later,
                        icon: const Icon(Icons.chevron_right_rounded),
                        onPressed: end.isAfter(_lastDay()) ? null : () => setState(() => _day = end),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 200),
              child: showsToday
                  ? const SizedBox(width: double.infinity)
                  : TextButton.icon(
                      icon: const Icon(Icons.today_rounded, size: 18),
                      label: Text(AppStrings.backToNow(_period)),
                      onPressed: () => setState(() => _day = today),
                    ),
            ),
            // Loading the next period: the last one stays, faded, under a thin bar.
            SizedBox(
              height: 2,
              child: report.isLoading && shown != null ? const LinearProgressIndicator(minHeight: 2) : null,
            ),
            Expanded(
              child: AsyncView(
                value: shown == null ? report : AsyncData(shown),
                onRetry: () {
                  ref.invalidate(dayBookingsProvider(dayQuery));
                  ref.invalidate(incomeReportProvider(query));
                },
                data: (report) => AnimatedOpacity(
                  duration: const Duration(milliseconds: 150),
                  opacity: report.period == _period && report.start == start ? 1 : 0.45,
                  child: RefreshIndicator(
                  onRefresh: () {
                    ref.invalidate(dayBookingsProvider(dayQuery)); // a day's report is made from them
                    return ref.refresh(incomeReportProvider(query).future);
                  },
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                    children: [
                      // A wide browser window: the total beside what makes it up.
                      ...webColumns(context, [
                        _TotalCard(
                          total: report.total,
                          period: report.period,
                          change: report.period == _period && report.start == start
                              ? IncomeInsights.change(report.total, before?.total)
                              : null,
                        ),
                      ], [
                        if (report.period == IncomePeriod.daily)
                          _DayBookings(query: dayQuery)
                        else
                          _Breakdown(
                            report: report,
                            onOpen: (partStart) => setState(() {
                              _period = report.period.brokenInto!;
                              _day = partStart;
                            }),
                          ),
                      ], phoneGap: 28),
                      const SizedBox(height: 16),
                      const InfoNote(icon: Icons.info_outline_rounded, text: AppStrings.incomeHint),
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

/// The period's total: what was collected (and how that compares with the
/// period before), from how many bookings, what isn't paid yet, and how
/// much of the money is in.
class _TotalCard extends StatelessWidget {
  final Income total;
  final IncomePeriod period;
  final int? change; // collected, against the period before; null: nothing to compare

  const _TotalCard({required this.total, required this.period, required this.change});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(AppStrings.collected, style: TextStyle(color: context.palette.muted, fontWeight: FontWeight.w600)),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                PriceUtils.nu(total.collectedNu),
                style: Theme.of(context)
                    .textTheme
                    .headlineLarge
                    ?.copyWith(fontWeight: FontWeight.w800, color: context.palette.ink, letterSpacing: -0.5),
              ),
            ),
            if (change case final change?) ...[
              const SizedBox(height: 4),
              Row(
                children: [
                  Icon(
                    change > 0
                        ? Icons.trending_up_rounded
                        : change < 0
                            ? Icons.trending_down_rounded
                            : Icons.trending_flat_rounded,
                    size: 18,
                    color: change > 0 ? p.success : change < 0 ? p.danger : p.muted,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      AppStrings.incomeChange(change, period),
                      style: TextStyle(
                        color: change > 0 ? p.success : change < 0 ? p.danger : p.muted,
                        fontWeight: FontWeight.w600,
                        fontSize: 13.5,
                      ),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 14),
            const Divider(height: 1),
            const SizedBox(height: 14),
            Row(
              children: [
                _Figure(value: '${total.paidCount}', label: AppStrings.paidBookings),
                _Figure(value: PriceUtils.nu(total.unpaidNu), label: AppStrings.notPaidYet(total.unpaidCount)),
              ],
            ),
            // How much of the money is in: the rest is still to collect.
            if (IncomeInsights.collectedShare(total) case final share?) ...[
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: LinearProgressIndicator(
                  value: share,
                  minHeight: 6,
                  color: p.success,
                  backgroundColor: p.surfaceSunken,
                  semanticsLabel: AppStrings.collectedShare(share),
                ),
              ),
              const SizedBox(height: 6),
              Text(AppStrings.collectedShare(share), style: TextStyle(color: p.muted, fontSize: 13)),
            ],
          ],
        ),
      ),
    );
  }
}

class _Figure extends StatelessWidget {
  final String value;
  final String label;

  const _Figure({required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 2),
          Text(label, style: TextStyle(color: context.palette.muted, fontSize: 13)),
        ],
      ),
    );
  }
}

/// The days of a week or a month, or the months of a year, each with what
/// it collected (a bar against the most in the report) and what isn't paid
/// yet. Tap one for its own report.
class _Breakdown extends StatelessWidget {
  final IncomeReport report;
  final ValueChanged<DateTime> onOpen; // a part's first day

  const _Breakdown({required this.report, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final parts = report.breakdown;
    final most = parts.fold(0, (most, part) => math.max(most, part.income.collectedNu));
    final byMonth = report.period.brokenInto == IncomePeriod.monthly;
    final best = IncomeInsights.best(report);
    final perDay = IncomeInsights.perDay(report);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(byMonth ? AppStrings.byMonth : AppStrings.byDay),
        if (best != null) ...[
          const SizedBox(height: 6),
          Text(
            [
              AppStrings.bestPart(report.period.brokenInto!, best.start, best.income.collectedNu),
              if (perDay != null && perDay > 0) AppStrings.perDayAverage(perDay),
            ].join(' · '),
            style: TextStyle(color: context.palette.inkSoft, fontSize: 13.5),
          ),
        ],
        const SizedBox(height: 10),
        if (parts.isEmpty)
          Text(AppStrings.noIncomeDays, style: TextStyle(color: context.palette.muted))
        else
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (final (i, part) in parts.indexed) ...[
                  if (i > 0) const Divider(height: 1, indent: 16, endIndent: 16),
                  _PartRow(
                    label: byMonth ? AppStrings.monthName(part.start) : AppStrings.dayLabel(part.start),
                    income: part.income,
                    share: most == 0 ? 0 : part.income.collectedNu / most,
                    onTap: () => onOpen(part.start),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class _PartRow extends StatelessWidget {
  final String label;
  final Income income;
  final double share; // of the most any part collected
  final VoidCallback onTap;

  const _PartRow({required this.label, required this.income, required this.share, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(
                    AppStrings.incomeLine(
                        paidCount: income.paidCount, unpaidNu: income.unpaidNu, unpaidCount: income.unpaidCount),
                    style: TextStyle(color: context.palette.muted, fontSize: 13),
                  ),
                  const SizedBox(height: 8),
                  _Bar(share: share),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Text(
              PriceUtils.nu(income.collectedNu),
              style: const TextStyle(fontWeight: FontWeight.w800, fontFeatures: [FontFeature.tabularFigures()]),
            ),
            Icon(Icons.chevron_right_rounded, color: context.palette.muted),
          ],
        ),
      ),
    );
  }
}

/// A thin bar from the left, its length the [share]: rounded at its end,
/// square where it starts. The row's text says the same, for screen readers.
class _Bar extends StatelessWidget {
  final double share;

  const _Bar({required this.share});

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox(
        height: 6,
        child: Align(
          alignment: Alignment.centerLeft,
          child: FractionallySizedBox(
            widthFactor: share == 0 ? 0 : math.max(share, 0.02), // a little money still shows
            heightFactor: 1,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: context.palette.brand,
                borderRadius: BorderRadius.horizontal(right: Radius.circular(3)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The day's bookings that count: collected, or not paid yet.
class _DayBookings extends ConsumerWidget {
  final ({String venueId, DateTime day}) query;

  const _DayBookings({required this.query});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bookings = [
      for (final b in ref.watch(dayBookingsProvider(query)).valueOrNull ?? const <GroundBooking>[])
        if (b.countsAsIncome) b,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeader(AppStrings.bookings),
        const SizedBox(height: 10),
        if (bookings.isEmpty)
          Text(AppStrings.noIncomeBookings, style: TextStyle(color: context.palette.muted))
        else
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (final (i, booking) in bookings.indexed) ...[
                  if (i > 0) const Divider(height: 1, indent: 16, endIndent: 16),
                  _BookingRow(booking: booking),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

/// One of the day's bookings: who, when, and its money; one not paid yet
/// is marked paid right here.
class _BookingRow extends ConsumerStatefulWidget {
  final GroundBooking booking;

  const _BookingRow({required this.booking});

  @override
  ConsumerState<_BookingRow> createState() => _BookingRowState();
}

class _BookingRowState extends ConsumerState<_BookingRow> {
  bool _saving = false;

  @override
  Widget build(BuildContext context) {
    final b = widget.booking;
    final time = b.weeklyTime;
    final price = Text(
      PriceUtils.nu(b.priceNu),
      style: TextStyle(fontWeight: FontWeight.w800, color: b.isCollected ? context.palette.ink : context.palette.muted),
    );
    return ListTile(
      leading: IconTile(
        icon: b.isCollected ? Icons.check_rounded : Icons.schedule_rounded,
        color: b.isCollected ? context.palette.success : context.palette.brand,
      ),
      title: Text(AppStrings.bookerAndTeam(b.contactName, b.teamName),
          style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text([
        AppStrings.hoursRange(time.startHour, time.endHour),
        AppStrings.paymentStatusLabel(b.paymentStatus),
        if (b.isPhone) AppStrings.byPhone,
      ].join(' · ')),
      // Not paid yet: 'Mark paid' under its price, leaving the name its room.
      trailing: !b.isOwed
          ? price
          : Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                price,
                if (_saving)
                  const Padding(
                    padding: EdgeInsets.all(8),
                    child: SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                  )
                else
                  TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, 32),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      visualDensity: VisualDensity.compact,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: () => setBookingPaid(context, ref, b, true,
                        onBusy: (busy) => mounted ? setState(() => _saving = busy) : null),
                    child: const Text(AppStrings.markPaidShort),
                  ),
              ],
            ),
    );
  }
}
