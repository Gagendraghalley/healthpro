import 'ground_booking.dart';

/// Money at a venue over some time (supabase/updates.sql, section 15): what
/// was collected (bookings marked paid) and what isn't paid yet (confirmed
/// or played, not marked paid).
class Income {
  final int collectedNu;
  final int paidCount;
  final int unpaidNu;
  final int unpaidCount;

  const Income({this.collectedNu = 0, this.paidCount = 0, this.unpaidNu = 0, this.unpaidCount = 0});

  static const zero = Income();

  /// One row of venue_income, without its day.
  factory Income.fromJson(Map<String, dynamic> json) => Income(
        collectedNu: (json['collected_nu'] as num?)?.toInt() ?? 0,
        paidCount: (json['paid_count'] as num?)?.toInt() ?? 0,
        unpaidNu: (json['unpaid_nu'] as num?)?.toInt() ?? 0,
        unpaidCount: (json['unpaid_count'] as num?)?.toInt() ?? 0,
      );

  /// [bookings] added up, as venue_income adds them.
  factory Income.of(Iterable<GroundBooking> bookings) => bookings.fold(
        zero,
        (total, b) =>
            total +
            Income(
              collectedNu: b.isCollected ? b.priceNu : 0,
              paidCount: b.isCollected ? 1 : 0,
              unpaidNu: b.isOwed ? b.priceNu : 0,
              unpaidCount: b.isOwed ? 1 : 0,
            ),
      );

  /// No booking collected or still to collect.
  bool get isEmpty => paidCount == 0 && unpaidCount == 0;

  Income operator +(Income other) => Income(
        collectedNu: collectedNu + other.collectedNu,
        paidCount: paidCount + other.paidCount,
        unpaidNu: unpaidNu + other.unpaidNu,
        unpaidCount: unpaidCount + other.unpaidCount,
      );

  @override
  bool operator ==(Object other) =>
      other is Income &&
      other.collectedNu == collectedNu &&
      other.paidCount == paidCount &&
      other.unpaidNu == unpaidNu &&
      other.unpaidCount == unpaidCount;

  @override
  int get hashCode => Object.hash(collectedNu, paidCount, unpaidNu, unpaidCount);

  @override
  String toString() => 'Income($collectedNu from $paidCount, $unpaidNu from $unpaidCount unpaid)';
}

/// How much time an income report covers. Its days are Bhutan days
/// (BhutanTime); weeks start on Monday, as the ground's timings do.
enum IncomePeriod {
  daily,
  weekly,
  monthly,
  yearly;

  /// The first day of the period [day] falls in.
  DateTime startOf(DateTime day) => switch (this) {
        daily => day,
        weekly => day.subtract(Duration(days: day.weekday - DateTime.monday)),
        monthly => DateTime.utc(day.year, day.month),
        yearly => DateTime.utc(day.year),
      };

  /// The first day of the period after the one starting on [start].
  DateTime after(DateTime start) => switch (this) {
        daily => start.add(const Duration(days: 1)),
        weekly => start.add(const Duration(days: 7)),
        monthly => DateTime.utc(start.year, start.month + 1),
        yearly => DateTime.utc(start.year + 1),
      };

  /// The first day of the period before the one starting on [start].
  DateTime before(DateTime start) => startOf(start.subtract(const Duration(days: 1)));

  /// What its report lists under the total, each opening as a report of its
  /// own: the days of a week or a month, the months of a year. A day lists
  /// its bookings instead.
  IncomePeriod? get brokenInto => switch (this) {
        daily => null,
        weekly || monthly => daily,
        yearly => monthly,
      };
}

/// The money a venue collected over one day, week, month or year, from its
/// [days] (the days with bookings to count, from venue_income).
class IncomeReport {
  final IncomePeriod period;
  final DateTime start; // its first Bhutan day
  final Map<DateTime, Income> days;

  const IncomeReport({required this.period, required this.start, required this.days});

  /// The day after its last.
  DateTime get end => period.after(start);

  DateTime get lastDay => end.subtract(const Duration(days: 1));

  Income get total => days.values.fold(Income.zero, (total, day) => total + day);

  /// Each part ([IncomePeriod.brokenInto]) with its money, in order: every
  /// day of a week, the days of a month with some, every month of a year.
  List<({DateTime start, Income income})> get breakdown => switch (period) {
        IncomePeriod.daily => const [],
        IncomePeriod.weekly => [
            for (var day = start; day.isBefore(end); day = day.add(const Duration(days: 1)))
              (start: day, income: days[day] ?? Income.zero),
          ],
        IncomePeriod.monthly => [
            for (final day in days.keys.toList()..sort())
              if (!days[day]!.isEmpty) (start: day, income: days[day]!),
          ],
        IncomePeriod.yearly => [
            for (var month = start; month.isBefore(end); month = IncomePeriod.monthly.after(month))
              (
                start: month,
                income: days.entries
                    .where((e) => e.key.year == month.year && e.key.month == month.month)
                    .fold(Income.zero, (total, e) => total + e.value),
              ),
          ],
      };
}
