import 'package:health_pro_core/health_pro_core.dart';

import 'gym_models.dart';
import 'registered_member.dart';

/// Where a gym's members stand today, one count per member.
class MemberStanding {
  /// A paid membership covering today, or starting later.
  final int active;

  /// Had one; none now.
  final int expired;

  /// Only a request, waiting for the gym to confirm the payment.
  final int waiting;

  const MemberStanding({required this.active, required this.expired, required this.waiting});

  /// Everyone who has had a membership here.
  int get members => active + expired;
}

/// Packages by registration, so the counts are the Members page's people: a person's packages count once even when
/// some still carry their account too, and a package on an account alone (never moved into the register, see
/// migration 20261118000015) isn't a member the desk can see.
Map<String, List<GymSubscription>> _byMember(Iterable<GymSubscription> subs) {
  final byMember = <String, List<GymSubscription>>{};
  for (final s in subs) {
    final member = s.gymMemberId;
    if (member != null) byMember.putIfAbsent(member, () => []).add(s);
  }
  return byMember;
}

MemberStanding memberStanding(Iterable<GymSubscription> subs, DateTime today) {
  var active = 0;
  var expired = 0;
  var waiting = 0;
  for (final list in _byMember(subs).values) {
    if (list.any((s) => s.isCurrentOn(today) || s.isUpcomingOn(today))) {
      active++;
    } else if (list.any((s) =>
        s.status == SubscriptionStatus.expired ||
        // Past its end, before the daily job has marked it expired.
        (s.status == SubscriptionStatus.active && s.endDate != null && s.endDate!.isBefore(today)))) {
      expired++;
    } else if (list.any((s) => s.isPending)) {
      waiting++;
    }
  }
  return MemberStanding(active: active, expired: expired, waiting: waiting);
}

/// The memberships ending within [days] days ([today] counted), with no
/// renewal paid after them; soonest first.
List<GymSubscription> endingWithin(Iterable<GymSubscription> subs, DateTime today, int days) {
  final ending = <GymSubscription>[];
  for (final list in _byMember(subs).values) {
    if (list.any((s) => s.isUpcomingOn(today))) continue;
    final current = list.where((s) => s.isCurrentOn(today)).toList()..sort((a, b) => b.endDate!.compareTo(a.endDate!));
    if (current.isNotEmpty && current.first.daysLeftOn(today) <= days) ending.add(current.first);
  }
  return ending..sort((a, b) => a.endDate!.compareTo(b.endDate!));
}

/// The periods the revenue chart shows.
enum RevenueRange {
  week('7D', 'last 7 days'),
  month('30D', 'last 30 days'),
  quarter('90D', 'last 90 days'),
  year('1Y', 'last 12 months');

  const RevenueRange(this.label, this.description);
  final String label;
  final String description;
}

/// One point of a chart over [start] to [end] (Bhutan dates, both
/// included): what came in (revenue), or a member's visits (visitSeries).
class RevenuePoint {
  final String label;
  final DateTime start;
  final DateTime end;
  final int amount;

  const RevenuePoint({required this.label, required this.start, required this.end, required this.amount});
}

const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// The first day the chart can need: the 1st of the month 11 months back.
DateTime revenueFrom(DateTime today) => DateTime(today.year, today.month - 11, 1);

/// Completed payments in [range] up to [today], added up by day (7 and 30
/// days), week (90 days) or month (12 months).
List<RevenuePoint> revenueSeries(Iterable<Payment> payments, DateTime today, RevenueRange range) => _series(
      [for (final p in payments.where((p) => p.isCompleted)) (p.createdAt, p.amount)],
      today,
      range,
    );

/// Completed payments from the 1st to [today], against the same days of
/// last month (to the same date, or that month's last day): the change as a
/// share (0.12 is 12% more). Null when last month had nothing in those days,
/// so there's nothing fair to compare with.
double? incomeChangeMonthToDate(Iterable<Payment> payments, DateTime today) {
  final thisStart = DateTime(today.year, today.month, 1);
  final lastStart = DateTime(today.year, today.month - 1, 1);
  final lastLength = DateTime(today.year, today.month, 0).day;
  final lastEnd = DateTime(lastStart.year, lastStart.month, today.day < lastLength ? today.day : lastLength);
  var now = 0;
  var before = 0;
  for (final p in payments.where((p) => p.isCompleted)) {
    final day = _bhutanDay(p.createdAt);
    if (!day.isBefore(thisStart) && !day.isAfter(today)) {
      now += p.amount;
    } else if (!day.isBefore(lastStart) && !day.isAfter(lastEnd)) {
      before += p.amount;
    }
  }
  if (before == 0) return null;
  return (now - before) / before;
}

/// A member's check-ins in [range] up to [today], counted by day (7 and 30
/// days) or week (90 days).
List<RevenuePoint> visitSeries(Iterable<GymCheckIn> checkIns, DateTime today, RevenueRange range) =>
    _series([for (final c in checkIns) (c.checkedInAt, 1)], today, range);

/// Members who joined in [range] up to [today], counted by day (7 and 30
/// days), week (90 days) or month (12 months).
List<RevenuePoint> joinedSeries(Iterable<GymMember> members, DateTime today, RevenueRange range) => _series(
      [
        for (final m in members)
          // Midnight of the day they joined, in Bhutan.
          (DateTime.utc(m.joinedOn.year, m.joinedOn.month, m.joinedOn.day).subtract(BhutanTime.offset), 1),
      ],
      today,
      range,
    );

/// [events] (a moment and an amount) added up into [range]'s points.
List<RevenuePoint> _series(List<(DateTime, int)> events, DateTime today, RevenueRange range) {
  final List<(DateTime, DateTime, String)> buckets;
  switch (range) {
    case RevenueRange.week:
    case RevenueRange.month:
      final days = range == RevenueRange.week ? 7 : 30;
      buckets = [
        for (var i = days - 1; i >= 0; i--)
          () {
            final d = DateTime(today.year, today.month, today.day - i);
            return (d, d, range == RevenueRange.week ? _weekdays[d.weekday - 1] : formatShortDate(d));
          }(),
      ];
    case RevenueRange.quarter:
      // 13 weeks; the first is a day short, so the last ends today.
      buckets = [
        for (var i = 12; i >= 0; i--)
          () {
            final end = DateTime(today.year, today.month, today.day - 7 * i);
            final start = i == 12
                ? DateTime(today.year, today.month, today.day - 89)
                : DateTime(end.year, end.month, end.day - 6);
            return (start, end, formatShortDate(start));
          }(),
      ];
    case RevenueRange.year:
      buckets = [
        for (var i = 11; i >= 0; i--)
          () {
            final start = DateTime(today.year, today.month - i, 1);
            final end = DateTime(start.year, start.month + 1, 0);
            return (start, end, _months[start.month - 1]);
          }(),
      ];
  }
  final amounts = List.filled(buckets.length, 0);
  for (final (at, amount) in events) {
    final day = _bhutanDay(at);
    for (var i = 0; i < buckets.length; i++) {
      if (!day.isBefore(buckets[i].$1) && !day.isAfter(buckets[i].$2)) {
        amounts[i] += amount;
        break;
      }
    }
  }
  return [
    for (var i = 0; i < buckets.length; i++)
      RevenuePoint(label: buckets[i].$3, start: buckets[i].$1, end: buckets[i].$2, amount: amounts[i]),
  ];
}

enum GymActivityKind { checkIn, request, joined, renewed }

/// Something that happened at the gym, for Recent activity.
class GymActivity {
  final DateTime at;
  final GymActivityKind kind;
  final String text;

  const GymActivity({required this.at, required this.kind, required this.text});
}

/// The latest check-ins, requests and memberships started, newest first.
/// With [payments] (owners and managers), a start says what was paid.
List<GymActivity> recentActivity({
  required Iterable<GymSubscription> subs,
  required Iterable<GymCheckIn> checkIns,
  Iterable<Payment>? payments,
  int limit = 8,
}) {
  // A package split between now and later has two.
  final paidFor = <String, List<Payment>>{};
  for (final p in payments ?? const <Payment>[]) {
    if (p.referenceId != null) (paidFor[p.referenceId!] ??= []).add(p);
  }
  String paidText(List<Payment>? parts) {
    if (parts == null) return '';
    if (parts.length == 1) return ' · ${formatNu(parts.first.amount)} by ${parts.first.method.label}';
    final credit = parts.where((p) => p.method == PaymentMethod.credit).fold(0, (sum, p) => sum + p.amount);
    return ' · ${formatNu(parts.fold(0, (sum, p) => sum + p.amount))}, ${formatNu(credit)} of it on credit';
  }

  final firstStart = <String, DateTime>{};
  for (final s in subs) {
    final at = s.activatedAt;
    if (at != null && (firstStart[s.memberId] == null || at.isBefore(firstStart[s.memberId]!))) {
      firstStart[s.memberId] = at;
    }
  }
  final events = <GymActivity>[
    for (final c in checkIns)
      GymActivity(
        at: c.checkedInAt,
        kind: GymActivityKind.checkIn,
        text: '${(c.memberName ?? '').trim().isEmpty ? 'A member' : c.memberName!.trim()} checked in',
      ),
    for (final s in subs) ...[
      GymActivity(
          at: s.requestedAt, kind: GymActivityKind.request, text: '${s.memberDisplayName} asked to join ${s.planName}'),
      if (s.activatedAt != null)
        () {
          final renewed = firstStart[s.memberId] != null && firstStart[s.memberId]!.isBefore(s.activatedAt!);
          final what = renewed ? 'renewed ${s.planName}' : 'started ${s.planName}';
          return GymActivity(
            at: s.activatedAt!,
            kind: renewed ? GymActivityKind.renewed : GymActivityKind.joined,
            text:
                '${s.memberDisplayName} $what${paidText(paidFor[s.id])}',
          );
        }(),
    ],
  ]..sort((a, b) => b.at.compareTo(a.at));
  return events.take(limit).toList();
}

DateTime _bhutanDay(DateTime at) => BhutanTime.dateOnly(BhutanTime.toBhutan(at));

/// Good morning / afternoon / evening, by the hour in Bhutan.
String greetingAt(DateTime bhutanNow) {
  if (bhutanNow.hour < 12) return 'Good morning';
  if (bhutanNow.hour < 17) return 'Good afternoon';
  return 'Good evening';
}

// ─── The owner's dashboard ──────────────────────────────────────────────────

/// What came in over the periods an owner watches: membership payments and
/// the counter's sales (the Sales & counter module) together, completed
/// payments only.
class SalesPulse {
  final int today;
  final int yesterday;
  final int countToday;

  /// The last 7 days, today included.
  final int week;

  /// The 1st to today, and the same days of last month.
  final int month;
  final int lastMonthToDate;
  final int membershipsMonth;
  final int counterMonth;
  final Map<PaymentMethod, int> monthByMethod;

  /// Each of the last 7 days, oldest first.
  final List<RevenuePoint> days;

  const SalesPulse({
    required this.today,
    required this.yesterday,
    required this.countToday,
    required this.week,
    required this.month,
    required this.lastMonthToDate,
    required this.membershipsMonth,
    required this.counterMonth,
    required this.monthByMethod,
    required this.days,
  });

  /// Today against yesterday (0.12 is 12% more); null with nothing yesterday.
  double? get dayChange => yesterday == 0 ? null : (today - yesterday) / yesterday;

  /// This month so far against the same days of last month.
  double? get monthChange => lastMonthToDate == 0 ? null : (month - lastMonthToDate) / lastMonthToDate;
}

SalesPulse salesPulse({required Iterable<Payment> memberships, Iterable<Payment> counter = const [], required DateTime today}) {
  final paid = [...memberships, ...counter].where((p) => p.isCompleted).toList();
  final counterIds = {for (final p in counter) p.id};
  final yesterday = DateTime(today.year, today.month, today.day - 1);
  final weekStart = DateTime(today.year, today.month, today.day - 6);
  final monthStart = DateTime(today.year, today.month, 1);
  final lastStart = DateTime(today.year, today.month - 1, 1);
  final lastLength = DateTime(today.year, today.month, 0).day;
  final lastEnd = DateTime(lastStart.year, lastStart.month, today.day < lastLength ? today.day : lastLength);
  var onDay = 0, before = 0, count = 0, week = 0, month = 0, last = 0, members = 0, sold = 0;
  final byMethod = <PaymentMethod, int>{};
  for (final p in paid) {
    final day = _bhutanDay(p.createdAt);
    if (day == today) {
      onDay += p.amount;
      count++;
    }
    if (day == yesterday) before += p.amount;
    if (!day.isBefore(weekStart) && !day.isAfter(today)) week += p.amount;
    if (!day.isBefore(monthStart) && !day.isAfter(today)) {
      month += p.amount;
      byMethod[p.method] = (byMethod[p.method] ?? 0) + p.amount;
      if (counterIds.contains(p.id)) {
        sold += p.amount;
      } else {
        members += p.amount;
      }
    } else if (!day.isBefore(lastStart) && !day.isAfter(lastEnd)) {
      last += p.amount;
    }
  }
  return SalesPulse(
    today: onDay,
    yesterday: before,
    countToday: count,
    week: week,
    month: month,
    lastMonthToDate: last,
    membershipsMonth: members,
    counterMonth: sold,
    monthByMethod: byMethod,
    days: revenueSeries(paid, today, RevenueRange.week),
  );
}

/// The member lists on the owner's dashboard.
enum DeskList {
  expiring('Expiring soon'),
  expired('Expired'),
  joined('New this month'),
  all('All members');

  const DeskList(this.label);
  final String label;
}

/// One registered member with where their package stands, for the owner's
/// dashboard lists.
class DeskMember {
  final String id;
  final String name;
  final String? phone;
  final String? code;
  final String? photoUrl;
  final DateTime? joinedOn;

  /// Their paid package that ends last: running, to come, or ended.
  final GymSubscription? latest;

  /// The last day paid for, renewals included, while one is running or to come.
  final DateTime? paidUntil;

  const DeskMember({
    required this.id,
    required this.name,
    this.phone,
    this.code,
    this.photoUrl,
    this.joinedOn,
    this.latest,
    this.paidUntil,
  });

  bool get isActive => paidUntil != null;

  /// Days still paid for, [today] included: 1 on the last day.
  int? daysLeftOn(DateTime today) => paidUntil == null ? null : BhutanTime.daysBetween(today, paidUntil!) + 1;

  /// Days since their last package ended, when none runs now.
  int? daysSinceEndOn(DateTime today) =>
      paidUntil != null || latest?.endDate == null ? null : BhutanTime.daysBetween(latest!.endDate!, today);
}

/// Every registered member (and anyone with a package at the desk not in
/// [registered] yet), with their package's standing on [today].
List<DeskMember> deskMembers(Iterable<GymMember> registered, Iterable<GymSubscription> subs, DateTime today) {
  final byMember = _byMember(subs);
  DeskMember of(String id, String name, String? phone, String? code, String? photo, DateTime? joined) {
    final list = byMember[id] ?? const <GymSubscription>[];
    DateTime? until;
    GymSubscription? latest;
    for (final s in list) {
      if ((s.isCurrentOn(today) || s.isUpcomingOn(today)) && (until == null || s.endDate!.isAfter(until))) until = s.endDate;
      if ((s.status == SubscriptionStatus.active || s.status == SubscriptionStatus.expired) &&
          s.endDate != null &&
          (latest == null || s.endDate!.isAfter(latest.endDate!))) {
        latest = s;
      }
    }
    return DeskMember(
        id: id, name: name, phone: phone, code: code, photoUrl: photo, joinedOn: joined, latest: latest, paidUntil: until);
  }

  final seen = <String>{};
  return [
    for (final m in registered)
      if (seen.add(m.id)) of(m.id, m.fullName, m.phone, m.code, m.avatarUrl, m.joinedOn),
    for (final e in byMember.entries)
      if (seen.add(e.key))
        of(e.key, e.value.first.memberDisplayName, e.value.first.memberPhone, e.value.first.memberCode, null, null),
  ];
}

/// [members] in each list: packages ending within [within] days (soonest
/// first), ended (latest first), joined this month (newest first), and
/// everyone (A to Z).
Map<DeskList, List<DeskMember>> deskLists(List<DeskMember> members, DateTime today, {int within = 30}) {
  int byName(DeskMember a, DeskMember b) => a.name.toLowerCase().compareTo(b.name.toLowerCase());
  return {
    DeskList.expiring: members.where((m) => m.isActive && m.daysLeftOn(today)! <= within).toList()
      ..sort((a, b) => a.paidUntil!.compareTo(b.paidUntil!)),
    DeskList.expired: members.where((m) => !m.isActive && m.latest != null).toList()
      ..sort((a, b) => b.latest!.endDate!.compareTo(a.latest!.endDate!)),
    DeskList.joined: members
        .where((m) => m.joinedOn != null && m.joinedOn!.year == today.year && m.joinedOn!.month == today.month)
        .toList()
      ..sort((a, b) => b.joinedOn!.compareTo(a.joinedOn!)),
    DeskList.all: [...members]..sort(byName),
  };
}

/// Where the members stand on [today], for the dashboard's health bar.
class MemberHealth {
  final int healthy;
  final int endingThisWeek;
  final int expired;
  final int noPackage;

  const MemberHealth({required this.healthy, required this.endingThisWeek, required this.expired, required this.noPackage});

  int get active => healthy + endingThisWeek;
  int get total => healthy + endingThisWeek + expired + noPackage;
}

MemberHealth memberHealth(Iterable<DeskMember> members, DateTime today) {
  var healthy = 0, ending = 0, expired = 0, none = 0;
  for (final m in members) {
    if (m.isActive) {
      if (m.daysLeftOn(today)! <= 7) {
        ending++;
      } else {
        healthy++;
      }
    } else if (m.latest != null) {
      expired++;
    } else {
      none++;
    }
  }
  return MemberHealth(healthy: healthy, endingThisWeek: ending, expired: expired, noPackage: none);
}

/// A package's sales this month.
class PackageSales {
  final String name;
  final int sold;
  final int amount;

  const PackageSales({required this.name, required this.sold, required this.amount});
}

/// Packages sold (started or renewed) from the 1st to [today], best first.
List<PackageSales> packageSalesThisMonth(Iterable<GymSubscription> subs, DateTime today) {
  final monthStart = DateTime(today.year, today.month, 1);
  final totals = <String, (int, int)>{};
  for (final s in subs) {
    final at = s.activatedAt;
    if (at == null || (s.status != SubscriptionStatus.active && s.status != SubscriptionStatus.expired)) continue;
    final day = _bhutanDay(at);
    if (day.isBefore(monthStart) || day.isAfter(today)) continue;
    final (n, a) = totals[s.planName] ?? (0, 0);
    totals[s.planName] = (n + 1, a + s.price);
  }
  return [for (final e in totals.entries) PackageSales(name: e.key, sold: e.value.$1, amount: e.value.$2)]
    ..sort((a, b) => b.amount != a.amount ? b.amount.compareTo(a.amount) : b.sold.compareTo(a.sold));
}
