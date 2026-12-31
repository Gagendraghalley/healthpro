import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:health_pro_core/health_pro_core.dart';

import '../data/dashboard_data.dart';
import '../data/exports.dart';
import '../data/gym_models.dart';
import '../data/gym_repository.dart';
import '../data/registered_member.dart';
import '../data/reports_data.dart';
import '../gym_permissions.dart';
import '../gym_routes.dart';
import '../widgets/gym_widgets.dart';

part 'reports_details.dart';

/// Reports & analytics: how the gym is doing over 30 days, 90 days or a
/// year, from its own records. New members, visits by day and hour,
/// renewals, the package mix, revenue (for those who see income), the most
/// regular members, and what it all says.
class ReportsScreen extends ConsumerStatefulWidget {
  final String venueId;

  const ReportsScreen({super.key, required this.venueId});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  ReportRange _range = ReportRange.month;

  String get _id => widget.venueId;

  @override
  Widget build(BuildContext context) {
    final today = BhutanTime.today();
    final from = _range.from(today);
    return GymStaffPage(
      venueId: _id,
      title: 'Reports & analytics',
      permission: GymPermission.members,
      builder: (context, access) {
        final checkIns = ref.watch(gymCheckInsSinceProvider((venueId: _id, since: from)));
        // Under the bar: the period and the export, kept while a new period loads.
        final toolbar = PageActions(
          text: '${access.venue.name} · ${_range.description}',
          stretch: false,
          children: [
            ConsoleRangePicker<ReportRange>(
              values: ReportRange.values,
              value: _range,
              label: (r) => r.label,
              onChanged: (r) => setState(() => _range = r),
            ),
            // Every visit in the range, to Excel.
            ExportButton(
              compact: MediaQuery.sizeOf(context).width < 600,
              label: 'Export visits',
              fileName: '${access.venue.name} visits ${isoDate(from)} to ${isoDate(today)}',
              load: () async => visitsSheet(await ref.read(gymRepositoryProvider).visitsExport(
                    _id,
                    bhutanMidnightUtc(from),
                    bhutanMidnightUtc(DateTime(today.year, today.month, today.day + 1)),
                  )),
            ),
          ],
        );
        return AppPage(
          title: 'Reports & analytics',
          body: AsyncValueView<List<GymCheckIn>>(
            value: checkIns,
            onRetry: () => ref.invalidate(gymCheckInsSinceProvider((venueId: _id, since: from))),
            loading: ListView(
              padding: pagePadding(context),
              children: [toolbar, const Padding(padding: EdgeInsets.only(top: 16), child: LoadingSkeleton.section())],
            ),
            data: (visits) => _Report(
              access: access,
              range: _range,
              from: from,
              today: today,
              visits: visits,
              toolbar: toolbar,
            ),
          ),
        );
      },
    );
  }
}

class _Report extends ConsumerWidget {
  final VenueAccess access;
  final ReportRange range;
  final DateTime from;
  final DateTime today;
  final List<GymCheckIn> visits;

  /// The period and the export, at the top.
  final Widget toolbar;

  const _Report(
      {required this.access, required this.range, required this.from, required this.today, required this.visits, required this.toolbar});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = access.venue.id;
    final members = ref.watch(gymMembersProvider(id)).valueOrNull ?? const <GymMember>[];
    final subs = ref.watch(gymSubscriptionsProvider(id)).valueOrNull ?? const <GymSubscription>[];
    final seesIncome = access.can(VenuePermission.income);
    final payments = seesIncome
        ? ref.watch(venuePaymentsProvider((
            venueId: id,
            moduleKey: gymModuleKey,
            from: bhutanMidnightUtc(from),
            to: bhutanMidnightUtc(DateTime(today.year, today.month, today.day + 1)),
          ))).valueOrNull
        : null;

    final joined = members.where((m) => !m.joinedOn.isBefore(from) && !m.joinedOn.isAfter(today)).length;
    final visitors = visits.map((c) => c.memberId).toSet().length;
    final byWeekday = checkInsByWeekday(visits);
    final byHour = checkInsByHour(visits);
    final renewal = renewals(subs, from, today);
    final mix = packageMix(subs, today);
    final mixTotal = mix.fold(0, (s, p) => s + p.members);
    final top = regulars(visits);
    final revenue = payments?.where((p) => p.isCompleted).fold(0, (s, p) => s + p.amount);
    final ending = endingWithin(subs, today, 7).length;
    final notes = insights(byWeekday: byWeekday, byHour: byHour, renewal: renewal, endingSoon: ending);
    // Each card is the period's summary; a tap shows all that's behind it.
    void details(Widget dialog) => showAppDialog<void>(context: context, builder: (_) => dialog);
    return RefreshIndicator(
      onRefresh: () async {
        refreshGym(ref, id);
      },
      child: LayoutBuilder(
        builder: (context, c) {
          final wide = c.maxWidth >= 1000;
          Widget pair(Widget a, Widget b) => wide
              ? IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [Expanded(child: a), const SizedBox(width: 20), Expanded(child: b)],
                  ),
                )
              : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [a, const SizedBox(height: 16), b]);
          return ListView(
            padding: pagePadding(context, bottom: 40),
            children: [
              toolbar,
              ConsoleCells(
                columns: c.maxWidth >= 900 ? 4 : 2,
                children: staggered([
                  PosStat(
                    icon: Icons.person_add_alt_1_rounded,
                    value: '$joined',
                    count: joined,
                    label: 'Joined',
                    note: 'Of ${members.length} registered',
                    onTap: () => details(
                        _NewMembersDetails(members: members, subs: subs, range: range, from: from, today: today, venueId: id)),
                  ),
                  PosStat(
                    icon: Icons.login_rounded,
                    value: '${visits.length}',
                    count: visits.length,
                    label: 'Check-ins',
                    note: '$visitors members · ${(visits.length / range.days).toStringAsFixed(1)} a day',
                    onTap: () => details(_CheckInsDetails(
                        visits: visits, range: range, from: from, today: today, venueId: id, canCheckIn: access.can(GymPermission.checkIn))),
                  ),
                  PosStat(
                    icon: Icons.autorenew_rounded,
                    value: renewal.ended == 0 ? '—' : '${(100 * renewal.renewed / renewal.ended).round()}%',
                    count: renewal.ended == 0 ? null : (100 * renewal.renewed / renewal.ended).round(),
                    format: (v) => '${v.round()}%',
                    label: 'Renewal rate',
                    note: renewal.ended == 0 ? 'No package ended yet' : '${renewal.renewed} of ${renewal.ended} renewed',
                    onTap: () => details(_RenewalsDetails(subs: subs, range: range, from: from, today: today, venueId: id)),
                  ),
                  if (seesIncome)
                    PosStat(
                      icon: Icons.payments_rounded,
                      value: revenue == null ? '…' : formatNu(revenue),
                      count: revenue,
                      format: (v) => formatNu(v.round()),
                      label: 'Revenue',
                      note: 'Payments received',
                      // Opens once the payments are in.
                      onTap: switch (payments) {
                        final list? => () =>
                            details(_RevenueDetails(payments: list, subs: subs, range: range, from: from, today: today, venueId: id)),
                        null => null,
                      },
                    )
                  else
                    PosStat(
                      icon: Icons.event_busy_rounded,
                      value: '$ending',
                      count: ending,
                      label: 'Ending',
                      note: 'In the next 7 days',
                      onTap: () => details(_EndingDetails(subs: subs, today: today, venueId: id)),
                    ),
                ]),
              ),
              if (notes.isNotEmpty) ...[
                const SizedBox(height: 16),
                FadeSlideIn(child: _Insights(notes: notes)),
              ],
              const SizedBox(height: 20),
              FadeSlideIn(
                delay: const Duration(milliseconds: 80),
                child: pair(
                  PosSection(
                    title: 'Busiest days',
                    child: _Bars(
                      name: 'Check-ins by day of the week',
                      empty: 'No check-ins in ${range.description}.',
                      points: byWeekday,
                      color: BrandColors.orange,
                    ),
                  ),
                  PosSection(
                    title: 'Busiest hours',
                    child: _Bars(
                      name: 'Check-ins by hour',
                      empty: 'No check-ins in ${range.description}.',
                      points: byHour,
                      color: BrandColors.blue,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              FadeSlideIn(
                delay: const Duration(milliseconds: 140),
                child: pair(
                  PosSection(
                    title: range == ReportRange.year ? 'New members by month' : 'New members by week',
                    child: _Bars(
                      name: 'New members',
                      empty: 'Nobody joined in ${range.description}.',
                      points: joinedOverTime(members, range, today),
                    ),
                  ),
                  PosSection(
                    title: 'Package mix today',
                    child: mix.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.symmetric(vertical: 24),
                            child: Text('Nobody is on a package today.', style: TextStyle(color: context.brand.muted)),
                          )
                        : Row(
                            children: [
                              ConsoleRing(
                                size: 140,
                                stroke: 16,
                                parts: [for (final (i, p) in mix.indexed) (p.members, chartColor(context, i))],
                                center: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    AnimatedCount(
                                      value: mixTotal,
                                      format: AnimatedCount.whole,
                                      style: TextStyle(fontFamily: displayFont, fontSize: 26, fontWeight: FontWeight.w800, color: ConsoleInk.of(context).heading),
                                    ),
                                    Text('members', style: TextStyle(color: context.brand.muted, fontSize: 12)),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 20),
                              Expanded(
                                child: Column(
                                  children: [
                                    for (final (i, p) in mix.take(6).indexed)
                                      ConsoleShareRow(
                                        color: chartColor(context, i),
                                        label: p.name,
                                        value: '${p.members}',
                                        share: p.members / mixTotal,
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              FadeSlideIn(
                delay: const Duration(milliseconds: 200),
                child: pair(
                  seesIncome
                      ? PosSection(
                          title: 'Revenue',
                          trailing: ConsoleLink(label: 'Income', onPressed: () => context.go(GymRoutes.incomeFor(id))),
                          child: SizedBox(
                            height: 220,
                            child: payments == null
                                ? const LoadingSkeleton.rows()
                                : ConsoleLineChart(
                                    name: 'Revenue',
                                    noneText: 'no payments yet',
                                    points: [
                                      for (final p in revenueSeries(payments, today, switch (range) {
                                        ReportRange.month => RevenueRange.month,
                                        ReportRange.quarter => RevenueRange.quarter,
                                        ReportRange.year => RevenueRange.year,
                                      }))
                                        (label: p.label, value: p.amount),
                                    ],
                                    format: (v) => formatNu(v),
                                  ),
                          ),
                        )
                      : _MembershipCard(subs: subs, today: today),
                  PosSection(
                    title: 'Most regular',
                    flush: true,
                    child: top.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.all(18),
                            child: EmptyNote(icon: Icons.how_to_reg_outlined, art: Art3D.runner, message: 'No check-ins in ${range.description}.'),
                          )
                        : Column(
                            children: [
                              for (final (i, r) in top.indexed) ...[
                                if (i > 0) Divider(height: 1, thickness: 1, color: context.brand.glassBorder),
                                _RegularRow(
                                  place: i + 1,
                                  name: r.name,
                                  visits: r.visits,
                                  onTap: r.gymMemberId == null ? null : () => context.go(GymRoutes.memberFor(id, r.gymMemberId!)),
                                ),
                              ],
                            ],
                          ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// For staff who don't see income: where members stand, in place of revenue.
class _MembershipCard extends StatelessWidget {
  final List<GymSubscription> subs;
  final DateTime today;

  const _MembershipCard({required this.subs, required this.today});

  @override
  Widget build(BuildContext context) {
    final s = memberStanding(subs, today);
    return PosSection(
      title: 'Where members stand',
      child: Column(
        children: [
          ConsoleShareRow(
            color: BrandColors.green,
            label: 'Active',
            value: '${s.active}',
            share: s.members == 0 ? 0 : s.active / s.members,
          ),
          ConsoleShareRow(
            color: BrandColors.red,
            label: 'Ended',
            value: '${s.expired}',
            share: s.members == 0 ? 0 : s.expired / s.members,
          ),
        ],
      ),
    );
  }
}

/// A chart of whole numbers, or a line that says there is nothing to draw.
class _Bars extends StatelessWidget {
  final String name;
  final String empty;
  final List<({String label, num value})> points;
  final Color color;

  const _Bars({required this.name, required this.empty, required this.points, this.color = BrandColors.orange});

  @override
  Widget build(BuildContext context) => points.every((p) => p.value == 0)
      ? Padding(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: Text(empty, style: TextStyle(color: context.brand.muted)),
        )
      : ConsoleBarChart(name: name, points: points, format: (v) => '${v.round()}', color: color);
}

/// One of the most regular: their place, who, and how often they came; a tap
/// opens the page of someone registered here.
class _RegularRow extends StatelessWidget {
  final int place;
  final String name;
  final int visits;
  final VoidCallback? onTap;

  const _RegularRow({required this.place, required this.name, required this.visits, this.onTap});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    const figures = [FontFeature.tabularFigures()];
    final strong = TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: ConsoleInk.of(context).heading, fontFeatures: figures);
    return InkWell(
      onTap: onTap,
      hoverColor: brand.accent.withValues(alpha: brand.isLight ? 0.04 : 0.08),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 10, 14, 10),
        child: Row(children: [
          SizedBox(
            width: 26,
            child: Text('$place', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: brand.muted, fontFeatures: figures)),
          ),
          PersonAvatar(name: name, radius: 18),
          const SizedBox(width: 12),
          Expanded(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: strong)),
          const SizedBox(width: 12),
          Text('$visits visit${visits == 1 ? '' : 's'}', style: strong),
          // Its room is kept where there is no page to open.
          SizedBox(
            width: 24,
            child: onTap == null
                ? null
                : Align(alignment: Alignment.centerRight, child: Icon(Icons.chevron_right_rounded, size: 18, color: brand.muted)),
          ),
        ]),
      ),
    );
  }
}

/// What the figures say, in plain words.
class _Insights extends StatelessWidget {
  final List<String> notes;

  const _Insights({required this.notes});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    return PosSection(
      title: 'What this says',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, n) in notes.indexed) ...[
            if (i > 0) const SizedBox(height: 10),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(Icons.auto_awesome_rounded, size: 16, color: brand.isLight ? brand.accentText : brand.accent),
              ),
              const SizedBox(width: 12),
              Expanded(child: Text(n, style: TextStyle(fontSize: 14, height: 1.4, color: ConsoleInk.of(context).body))),
            ]),
          ],
        ],
      ),
    );
  }
}
