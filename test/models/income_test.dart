import 'package:bhutan_services/core/constants/app_constants.dart';
import 'package:bhutan_services/core/strings/app_strings.dart';
import 'package:bhutan_services/core/utils/bhutan_time.dart';
import 'package:bhutan_services/features/grounds/data/income_pdf.dart';
import 'package:bhutan_services/shared/models/ground_booking.dart';
import 'package:bhutan_services/shared/models/income.dart';
import 'package:flutter_test/flutter_test.dart';

// Income: what a ground collected in a day, a week, a month or a year
// (supabase/updates.sql, section 15).

/// A Nu. [price] booking from 6 pm on the Bhutan [day].
GroundBooking booking(
  DateTime day, {
  int price = 1000,
  String status = BookingStatus.completed,
  String payment = PaymentStatus.paid,
  String kind = BookingKind.customer,
}) =>
    GroundBooking(
      id: 'b',
      groundId: 'ground-1',
      bookedBy: 'karma',
      kind: kind,
      startsAt: BhutanTime.at(day, 18),
      endsAt: BhutanTime.at(day, 20),
      status: status,
      priceNu: price,
      paymentStatus: payment,
      createdAt: BhutanTime.at(day, 8),
      groundName: 'Changli Futsal',
      venueId: 'venue-1',
      venueName: 'Changli Futsal',
    );

void main() {
  final friday = DateTime.utc(2026, 10, 2);

  group('what counts', () {
    test('collected: marked paid, unless rejected or cancelled since', () {
      expect(booking(friday).isCollected, isTrue);
      expect(booking(friday, status: BookingStatus.noShow).isCollected, isTrue); // paid ahead, didn't come
      expect(booking(friday, status: BookingStatus.cancelled).isCollected, isFalse);
      expect(booking(friday, status: BookingStatus.rejected).isCollected, isFalse);
      expect(booking(friday, payment: PaymentStatus.depositClaimed).isCollected, isFalse); // not checked yet
    });

    test('not paid yet: confirmed or played, and not marked paid', () {
      expect(booking(friday, payment: PaymentStatus.unpaid).isOwed, isTrue);
      expect(booking(friday, status: BookingStatus.confirmed, payment: PaymentStatus.depositClaimed).isOwed, isTrue);
      expect(booking(friday, status: BookingStatus.pending, payment: PaymentStatus.unpaid).isOwed, isFalse);
      expect(booking(friday, status: BookingStatus.noShow, payment: PaymentStatus.unpaid).isOwed, isFalse);
      expect(booking(friday).isOwed, isFalse); // paid
    });

    test('blocked time never counts', () {
      final block = booking(friday, kind: BookingKind.ownerBlock, status: BookingStatus.confirmed);
      expect((block.isCollected, block.isOwed), (false, false));
    });

    test("a day's bookings add up as venue_income adds them", () {
      final income = Income.of([
        booking(friday, price: 1500),
        booking(friday, price: 1000, kind: BookingKind.phone),
        booking(friday, price: 2000, payment: PaymentStatus.unpaid),
        booking(friday, price: 900, status: BookingStatus.cancelled),
      ]);
      expect(income, const Income(collectedNu: 2500, paidCount: 2, unpaidNu: 2000, unpaidCount: 1));
    });

    test('a row of venue_income', () {
      expect(
        Income.fromJson({'day': '2026-10-02', 'collected_nu': 2500, 'paid_count': 2, 'unpaid_nu': 0, 'unpaid_count': 0}),
        const Income(collectedNu: 2500, paidCount: 2),
      );
      expect(BhutanTime.parseDate('2026-10-02'), friday);
    });
  });

  group('periods', () {
    test('weeks start on Monday', () {
      expect(IncomePeriod.weekly.startOf(friday), DateTime.utc(2026, 9, 28));
      expect(IncomePeriod.weekly.startOf(DateTime.utc(2026, 9, 28)), DateTime.utc(2026, 9, 28));
      expect(IncomePeriod.weekly.startOf(DateTime.utc(2026, 10, 4)), DateTime.utc(2026, 9, 28)); // Sunday
      expect(IncomePeriod.weekly.after(DateTime.utc(2026, 9, 28)), DateTime.utc(2026, 10, 5));
      expect(IncomePeriod.weekly.before(DateTime.utc(2026, 9, 28)), DateTime.utc(2026, 9, 21));
    });

    test('months and years, across the end of the year', () {
      expect(IncomePeriod.monthly.startOf(friday), DateTime.utc(2026, 10));
      expect(IncomePeriod.monthly.after(DateTime.utc(2026, 12)), DateTime.utc(2027));
      expect(IncomePeriod.monthly.before(DateTime.utc(2027)), DateTime.utc(2026, 12));
      expect(IncomePeriod.yearly.startOf(friday), DateTime.utc(2026));
      expect(IncomePeriod.yearly.before(DateTime.utc(2026)), DateTime.utc(2025));
      expect(IncomePeriod.daily.before(DateTime.utc(2027)), DateTime.utc(2026, 12, 31));
    });

    test('a week across the new year', () {
      final report = IncomeReport(period: IncomePeriod.weekly, start: DateTime.utc(2026, 12, 28), days: const {});
      expect(report.lastDay, DateTime.utc(2027, 1, 3));
      expect(AppStrings.incomeDates(report.period, report.start, report.lastDay), '28 Dec – 3 Jan 2027');
    });

    test('what each period is broken into', () {
      expect(IncomePeriod.values.map((p) => p.brokenInto),
          [null, IncomePeriod.daily, IncomePeriod.daily, IncomePeriod.monthly]);
    });
  });

  group('reports', () {
    final days = {
      DateTime.utc(2026, 9, 29): const Income(collectedNu: 2000, paidCount: 2),
      DateTime.utc(2026, 10, 2): const Income(collectedNu: 1500, paidCount: 1, unpaidNu: 1000, unpaidCount: 1),
      DateTime.utc(2026, 10, 20): const Income(collectedNu: 3000, paidCount: 2),
    };

    test('a week lists all seven days, the empty ones too', () {
      final week = IncomeReport(period: IncomePeriod.weekly, start: DateTime.utc(2026, 9, 28), days: days);
      expect(week.breakdown.map((d) => d.start.day), [28, 29, 30, 1, 2, 3, 4]);
      expect(week.breakdown.map((d) => d.income.collectedNu), [0, 2000, 0, 0, 1500, 0, 0]);
    });

    test('a month lists only its days with money', () {
      final month = IncomeReport(
        period: IncomePeriod.monthly,
        start: DateTime.utc(2026, 10),
        days: {...days, DateTime.utc(2026, 10, 5): Income.zero}..remove(DateTime.utc(2026, 9, 29)),
      );
      expect(month.breakdown.map((d) => d.start), [DateTime.utc(2026, 10, 2), DateTime.utc(2026, 10, 20)]);
      expect(month.total, const Income(collectedNu: 4500, paidCount: 3, unpaidNu: 1000, unpaidCount: 1));
    });

    test('a year lists its twelve months, each the sum of its days', () {
      final year = IncomeReport(period: IncomePeriod.yearly, start: DateTime.utc(2026), days: days);
      expect(year.breakdown, hasLength(12));
      expect(year.breakdown[8], (start: DateTime.utc(2026, 9), income: const Income(collectedNu: 2000, paidCount: 2)));
      expect(year.breakdown[9].income, const Income(collectedNu: 4500, paidCount: 3, unpaidNu: 1000, unpaidCount: 1));
      expect(year.breakdown[0].income, Income.zero);
      expect(year.total.collectedNu, 6500);
    });

    group('as a PDF', () {
      TestWidgetsFlutterBinding.ensureInitialized(); // the app's fonts, from its assets

      test("a day's table lists its bookings that count", () {
        final report = IncomeReport(period: IncomePeriod.daily, start: friday, days: const {});
        final bookings = [
          booking(friday),
          booking(friday, price: 1500, payment: PaymentStatus.unpaid, kind: BookingKind.phone),
          booking(friday, status: BookingStatus.cancelled), // doesn't count
        ];
        expect(IncomePdf.headers(report), [AppStrings.whenLabel, AppStrings.bookedByLabel, 'Payment', 'Price']);
        expect(IncomePdf.rows(report, bookings), [
          ['6 pm – 8 pm', 'A customer', 'Paid', 'Nu. 1,000'],
          ['6 pm – 8 pm', 'A customer', 'Not paid yet · By phone', 'Nu. 1,500'],
        ]);
      });

      test("a year's table lists each month, then the total", () {
        final year = IncomeReport(period: IncomePeriod.yearly, start: DateTime.utc(2026), days: days);
        final rows = IncomePdf.rows(year, const []);
        expect(IncomePdf.headers(year), ['Month', 'Paid bookings', 'Collected', 'Not paid yet']);
        expect(rows, hasLength(13));
        expect(rows[9], ['Oct', '3', 'Nu. 4,500', 'Nu. 1,000']);
        expect(rows.last, ['Total', '5', 'Nu. 6,500', 'Nu. 1,000']);
      });

      test('a month with nothing has no table', () {
        final month = IncomeReport(period: IncomePeriod.monthly, start: DateTime.utc(2026, 11), days: const {});
        expect(IncomePdf.rows(month, const []), isEmpty);
      });

      test('every period makes a PDF', () async {
        for (final period in IncomePeriod.values) {
          final report = IncomeReport(period: period, start: period.startOf(friday), days: days);
          final pdf = await IncomePdf.build(venueName: 'Changli Futsal', report: report, bookings: [booking(friday)]);
          expect(String.fromCharCodes(pdf.take(5)), '%PDF-', reason: '$period');
        }
      });

      test('file names: the ground, then the dates as they sort', () {
        String name(IncomePeriod period, DateTime start) =>
            AppStrings.incomeFileName("Changli Futsal / Dorji's", period, start, period.after(start).subtract(
                const Duration(days: 1)));
        expect(name(IncomePeriod.daily, friday), 'Changli Futsal Dorjis income 2026-10-02.pdf');
        expect(name(IncomePeriod.weekly, DateTime.utc(2026, 9, 28)),
            'Changli Futsal Dorjis income 2026-09-28 to 2026-10-04.pdf');
        expect(name(IncomePeriod.monthly, DateTime.utc(2026, 10)), 'Changli Futsal Dorjis income 2026-10.pdf');
        expect(name(IncomePeriod.yearly, DateTime.utc(2026)), 'Changli Futsal Dorjis income 2026.pdf');
        expect(AppStrings.incomeFileName('', IncomePeriod.yearly, DateTime.utc(2026), DateTime.utc(2026, 12, 31)),
            'income 2026.pdf');
      });
    });

    test('labels', () {
      expect(AppStrings.incomeDates(IncomePeriod.daily, friday, friday), 'Fri 2 Oct 2026');
      expect(AppStrings.incomeDates(IncomePeriod.monthly, DateTime.utc(2026, 10), DateTime.utc(2026, 10, 31)),
          'Oct 2026');
      expect(AppStrings.incomeLine(paidCount: 3, unpaidNu: 1000, unpaidCount: 1), '3 paid · Nu. 1,000 not paid yet');
      expect(AppStrings.incomeLine(paidCount: 0, unpaidNu: 0, unpaidCount: 0), 'No bookings');
    });
  });
}
