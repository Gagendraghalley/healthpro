import '../../../core/constants/app_constants.dart';
import '../../../core/utils/bhutan_time.dart';
import '../../../shared/models/ground_booking.dart';
import '../../../shared/models/income.dart';
import '../../../shared/models/regular_booking.dart';

/// What the screens that run a ground work out from its bookings: today at a
/// glance, bookings by day, how long a request has to be answered, and who
/// comes back. Plain Dart, so it's tested on its own.
class BookingInsights {
  /// [bookings] by Bhutan day: the soonest day first, or the latest
  /// ([latestFirst], for the past); each day's in the same order.
  static List<({DateTime day, List<GroundBooking> bookings})> byDay(
    Iterable<GroundBooking> bookings, {
    bool latestFirst = false,
  }) {
    final days = <DateTime, List<GroundBooking>>{};
    for (final b in bookings) {
      days.putIfAbsent(BhutanTime.dayOf(b.startsAt), () => []).add(b);
    }
    int order(DateTime a, DateTime b) => latestFirst ? b.compareTo(a) : a.compareTo(b);
    return [
      for (final day in days.keys.toList()..sort(order))
        (day: day, bookings: days[day]!..sort((a, b) => order(a.startsAt, b.startsAt))),
    ];
  }

  /// How long the manager has left to answer a request before it lapses
  /// (12 hours after it was made, or when it starts, whichever is sooner);
  /// null for anything else, or once it has lapsed.
  static Duration? answerWithin(GroundBooking b, {DateTime? now}) {
    if (b.status != BookingStatus.pending) return null;
    final at = now ?? DateTime.now();
    final lapses = b.createdAt.add(BookingStatus.unansweredFor);
    final deadline = lapses.isBefore(b.startsAt) ? lapses : b.startsAt;
    final left = deadline.difference(at);
    return left.isNegative ? null : left;
  }

  /// [b] has every word of [query] in who booked it, their team, phone or
  /// note.
  static bool matches(GroundBooking b, String query) {
    final words = query.toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    final text = [b.contactName, b.teamName, b.contactPhone, b.ownerNote, b.customerNote]
        .whereType<String>()
        .join(' ')
        .toLowerCase();
    return words.every(text.contains);
  }
}

/// The ground today: its bookings (customers' and those taken by phone,
/// confirmed or played), the hours they take, the money they bring, and
/// who's next (or playing now).
class TodayAtGround {
  final int count;
  final int hours;
  final int expectedNu;
  final GroundBooking? next; // playing now, or the next to start today
  final bool nextIsNow;
  final int requests; // waiting for an answer, any day

  const TodayAtGround({
    required this.count,
    required this.hours,
    required this.expectedNu,
    required this.next,
    required this.nextIsNow,
    required this.requests,
  });

  factory TodayAtGround.of(Iterable<GroundBooking> bookings, {DateTime? now}) {
    final at = now ?? DateTime.now();
    final today = BhutanTime.today(now: at);
    final todays = [
      for (final b in bookings)
        if (!b.isBlock &&
            BhutanTime.dayOf(b.startsAt) == today &&
            (b.status == BookingStatus.confirmed || b.status == BookingStatus.completed))
          b,
    ]..sort((a, b) => a.startsAt.compareTo(b.startsAt));
    final next = todays.where((b) => !b.hasEnded(at)).firstOrNull;
    return TodayAtGround(
      count: todays.length,
      hours: todays.fold(0, (h, b) => h + b.hours),
      expectedNu: todays.fold(0, (nu, b) => nu + b.priceNu),
      next: next,
      nextIsNow: next != null && next.hasStarted(at),
      requests: bookings.where((b) => b.status == BookingStatus.pending && !b.hasStarted(at)).length,
    );
  }
}

/// What an income report has to say beyond its total: how it compares with
/// the one before, how much of its money is in, and its best day or month.
class IncomeInsights {
  /// The change in money collected from [before] to [now]; null with nothing in either.
  static int? change(Income now, Income? before) =>
      before == null || (now.collectedNu == 0 && before.collectedNu == 0) ? null : now.collectedNu - before.collectedNu;

  /// The share of the period's money already collected, 0 to 1; null with none.
  static double? collectedShare(Income total) {
    final all = total.collectedNu + total.unpaidNu;
    return all == 0 ? null : total.collectedNu / all;
  }

  /// The day (or month) that collected the most, if any collected anything.
  static ({DateTime start, Income income})? best(IncomeReport report) {
    ({DateTime start, Income income})? best;
    for (final part in report.breakdown) {
      if (part.income.collectedNu > 0 && (best == null || part.income.collectedNu > best.income.collectedNu)) {
        best = part;
      }
    }
    return best;
  }

  /// Collected a day, on average, over the days of [report] so far (all of
  /// them once it's over); null for a day's report.
  static int? perDay(IncomeReport report, {DateTime? now}) {
    if (report.period == IncomePeriod.daily) return null;
    final today = BhutanTime.today(now: now);
    final last = report.lastDay.isAfter(today) ? today : report.lastDay;
    final days = last.difference(report.start).inDays + 1;
    if (days <= 0) return null;
    return (report.total.collectedNu / days).round();
  }
}

/// How the manager's records are ordered.
enum RecordSort { recent, mostBookings, topSpenders }

/// The people in a ground's records at a glance.
class RecordsSummary {
  final int people;
  final int returning; // booked more than once, or every week
  final int regulars;

  const RecordsSummary({required this.people, required this.returning, required this.regulars});

  factory RecordsSummary.of(List<BookerRecord> records) => RecordsSummary(
        people: records.length,
        returning: records.where((r) => r.isRegular || r.bookings.length > 1).length,
        regulars: records.where((r) => r.isRegular).length,
      );

  /// [records] (as BookerRecord.from orders them: regulars, then the latest
  /// to book) with every word of [query] in their name or phone, in [sort]'s
  /// order.
  static List<BookerRecord> arrange(List<BookerRecord> records, {String query = '', RecordSort sort = RecordSort.recent}) {
    final words = query.toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    final shown = [
      for (final r in records)
        if (words.every('${r.name} ${r.phone ?? ''} ${r.teams.join(' ')}'.toLowerCase().contains)) r,
    ];
    switch (sort) {
      case RecordSort.recent:
        break;
      case RecordSort.mostBookings:
        shown.sort((a, b) => b.bookings.length.compareTo(a.bookings.length));
      case RecordSort.topSpenders:
        shown.sort((a, b) => b.spentNu.compareTo(a.spentNu));
    }
    return shown;
  }
}
