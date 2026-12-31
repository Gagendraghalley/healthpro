import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:health_pro_core/health_pro_core.dart';

import '../data/dashboard_data.dart';
import '../data/follow_ups.dart';
import '../data/gym_models.dart';
import '../data/gym_repository.dart';
import '../gym_permissions.dart';
import '../data/receivables.dart' show gymPayablesProvider, gymReceivablesProvider;
import '../gym_routes.dart';
import '../screens/receivables_screen.dart' show CreditCard;
import '../shell/gym_navigation.dart' show answersJoinRequests;
import '../widgets/follow_up_widgets.dart';
import '../widgets/gym_type.dart';
import '../widgets/gym_widgets.dart';
import '../widgets/receipt_view.dart' show showReceipt;

part 'dashboard_details.dart';

/// The Sales & counter module (its own package, 20261210000001_sales_counter.sql):
/// its key (its payments' module_key), the right to sell at its counter, and
/// the counter's page. Modules never import each other: this one reads the
/// shared payments and links to the counter by its address.
const _counterModuleKey = 'sales_counter';
const _counterPermission = 'sales.counter';
String _counterRoute(String venueId) => '/sales/$venueId/counter';

/// Where a gym's owner, managers and front desk land: the owner's desk. Sales
/// today, this week and this month (memberships and the counter together) for
/// those who may see income, or the day at the door for the front desk; the
/// members to act on (packages ending soon, ended, new this month, everyone),
/// found and reminded from here; how the members stand, the packages selling,
/// check-ins, birthdays, the latest sales and what just happened. In the
/// app's frame: the gym's pages are in its menu.
///
/// Every number comes from the gym's own records.
class GymDashboardPage extends StatelessWidget {
  final String venueId;

  const GymDashboardPage({super.key, required this.venueId});

  @override
  Widget build(BuildContext context) {
    return GymStaffPage(
      venueId: venueId,
      title: 'Dashboard',
      builder: (context, access) => GymType(child: _Console(access: access)),
    );
  }
}

const _weekdays = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

class _Console extends ConsumerStatefulWidget {
  final VenueAccess access;

  const _Console({required this.access});

  @override
  ConsumerState<_Console> createState() => _ConsoleState();
}

class _ConsoleState extends ConsumerState<_Console> {
  DeskList _list = DeskList.expiring;
  String _query = '';

  String get _id => widget.access.venue.id;

  /// A module's payments from the 1st of last month (for this month's trend) to today.
  ({String venueId, String moduleKey, DateTime from, DateTime to}) _paymentsQuery(DateTime today, String moduleKey) => (
        venueId: _id,
        moduleKey: moduleKey,
        from: bhutanMidnightUtc(DateTime(today.year, today.month - 1, 1)),
        to: bhutanMidnightUtc(DateTime(today.year, today.month, today.day + 1)),
      );

  Future<void> _refresh() async {
    refreshGym(ref, _id);
    if (widget.access.can(VenuePermission.income)) {
      ref
        ..invalidate(venuePaymentsProvider)
        ..invalidate(gymReceivablesProvider)
        ..invalidate(gymPayablesProvider);
    }
    await ref.read(gymDashboardProvider(_id).future);
  }

  @override
  Widget build(BuildContext context) {
    return AppPage(
      title: 'Dashboard', // the gym is named on the badge above it
      maxWidth: double.infinity,
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: AsyncValueView<List<GymSubscription>>(
          value: ref.watch(gymSubscriptionsProvider(_id)),
          onRetry: () => ref.invalidate(gymSubscriptionsProvider(_id)),
          data: (subs) => AsyncValueView<GymDashboard>(
            value: ref.watch(gymDashboardProvider(_id)),
            onRetry: () => ref.invalidate(gymDashboardProvider(_id)),
            // The room the page really has, the menu folding or not.
            data: (dash) => LayoutBuilder(
              builder: (context, constraints) => _content(context, subs, dash, constraints.maxWidth),
            ),
          ),
        ),
      ),
    );
  }

  Widget _content(BuildContext context, List<GymSubscription> subs, GymDashboard dash, double areaWidth) {
    final access = widget.access;
    final venue = access.venue;
    final brand = context.brand;
    final today = BhutanTime.today();
    final pad = areaWidth >= 900 ? 32.0 : 16.0;
    final width = areaWidth - pad * 2;
    final phone = width < 640;
    final gap = phone ? 16.0 : 20.0;
    final income = access.can(VenuePermission.income);
    // The counter, when Sales & counter is on.
    final counterOn = (ref.watch(enabledModulesProvider).valueOrNull ?? const <HealthProModule>[])
        .any((m) => m.key == _counterModuleKey);
    final canSell = counterOn && access.can(_counterPermission);
    final memberships = income ? ref.watch(venuePaymentsProvider(_paymentsQuery(today, gymModuleKey))) : null;
    final counter =
        income && counterOn ? ref.watch(venuePaymentsProvider(_paymentsQuery(today, _counterModuleKey))).valueOrNull : null;
    final checkIns = ref.watch(gymRecentCheckInsProvider(_id)).valueOrNull ?? const <GymCheckIn>[];
    final profile = ref.watch(myProfileProvider).valueOrNull;
    final registered = ref.watch(gymMembersProvider(_id)).valueOrNull;
    final members = deskMembers(registered ?? const [], subs, today);
    final lists = deskLists(members, today);
    final health = memberHealth(members, today);
    final visits = visitSeries(checkIns, today, RevenueRange.week);

    // Getting started: what's left to do, from the gym's own records; gone
    // once it's all done (or nothing left is theirs to do).
    final plans = access.can(GymPermission.plans) ? ref.watch(gymPlansProvider((venueId: _id, all: true))).valueOrNull : null;
    final staff = access.can(VenuePermission.staff) ? ref.watch(venueStaffProvider(_id)).valueOrNull : null;
    final steps = [
      if (plans != null)
        _Step(
          done: plans.isNotEmpty,
          title: 'Create your first membership package',
          text: 'What the front desk sells, and its price.',
          action: 'Add a package',
          route: GymRoutes.newPlanFor(_id),
        ),
      if (registered != null && access.can(GymPermission.register))
        _Step(
          done: registered.isNotEmpty,
          title: 'Register your first member',
          text: 'Their details, a photo and a package; they get a QR card.',
          action: 'Register a member',
          route: GymRoutes.registerMemberFor(_id),
        ),
      if (staff != null)
        _Step(
          done: staff.length > 1,
          title: 'Add your service staff',
          text: 'The front desk and trainers, each with their own role.',
          action: 'Add staff',
          route: CoreRoutes.venueStaffFor(_id),
        ),
    ];
    final setup = steps.isEmpty || steps.every((s) => s.done) ? null : _SetupCard(steps: steps);

    // The day's jobs, one tap each, as the role allows: the same pages as the
    // menu, for owners who'd rather not hunt for them.
    final shortcuts = [
      if (canSell)
        _Shortcut('New sale', 'At the counter', Icons.point_of_sale_rounded, Art3D.coin, BrandColors.green,
            () => context.push(_counterRoute(_id))),
      if (access.can(GymPermission.checkIn))
        _Shortcut('Check in', 'Scan a QR card', Icons.qr_code_scanner_rounded, Art3D.checkMark, BrandColors.blue,
            () => context.push(GymRoutes.checkInFor(_id))),
      if (access.can(GymPermission.register))
        _Shortcut('Register member', 'Add someone new', Icons.person_add_alt_1_rounded, Art3D.memo,
            BrandColors.orange, () => context.push(GymRoutes.registerMemberFor(_id))),
      if (access.can(GymPermission.plans))
        _Shortcut('Packages', 'Plans and prices', Icons.sell_outlined, Art3D.tickets, BrandColors.amber,
            () => context.push(GymRoutes.plansFor(_id))),
      if (income)
        _Shortcut('Income', 'Every payment', Icons.payments_outlined, Art3D.moneyBag, BrandColors.green,
            () => context.push(GymRoutes.incomeFor(_id))),
      if (access.can(GymPermission.members))
        _Shortcut('Reports', 'Trends and Excel', Icons.insights_rounded, Art3D.barChart, BrandColors.blue,
            () => context.push(GymRoutes.reportsFor(_id))),
    ];

    // What needs someone now, from the gym's own records (the menu's badges
    // among them): each opens the page that deals with it.
    final soon = endingWithin(subs, today, 3);
    final answersJoins =
        access.can(GymPermission.register) && answersJoinRequests(access, ref.watch(gymSettingsProvider(_id)).valueOrNull);
    final waiting = answersJoins ? ref.watch(gymWaitingRequestsProvider(_id)).valueOrNull ?? 0 : 0;
    final toConfirm = access.can(GymPermission.payments) ? ref.watch(gymWaitingPaymentsProvider(_id)).valueOrNull ?? 0 : 0;
    final followUps = access.can(GymPermission.register)
        ? (ref.watch(gymEnquiriesProvider(_id)).valueOrNull ?? const <GymEnquiry>[]).where((e) => e.needsActionOn(today)).length
        : 0;
    String many(int n, String one, String more) => n == 1 ? '1 $one' : '$n $more';
    final todos = [
      if (!venue.isVerified)
        _Todo(
          icon: Icons.hourglass_top_rounded,
          color: BrandColors.amber,
          title: 'Health Pro is checking ${venue.name}',
          note: 'Set it up meanwhile; it shows on Find services once verified.',
        ),
      if (soon.isNotEmpty)
        _Todo(
          icon: Icons.alarm_rounded,
          color: BrandColors.red,
          title: soon.length == 1
              ? "${soon.first.memberDisplayName}'s package ends ${soon.first.daysLeftOn(today) == 1 ? 'today' : 'in ${soon.first.daysLeftOn(today)} days'}"
              : '${soon.length} packages end in the next 3 days',
          note: 'Remind them to renew',
          onTap: () => setState(() => _list = DeskList.expiring),
        ),
      if (waiting > 0)
        _Todo(
          icon: Icons.how_to_reg_rounded,
          color: BrandColors.amber,
          title: many(waiting, 'request to join', 'requests to join'),
          note: 'Waiting for your answer',
          onTap: () => context.push(GymRoutes.requestsFor(_id)),
        ),
      if (toConfirm > 0)
        _Todo(
          icon: Icons.fact_check_rounded,
          color: BrandColors.blue,
          title: many(toConfirm, 'payment to confirm', 'payments to confirm'),
          note: 'Paid online: check your bank, then confirm',
          onTap: () => context.push(GymRoutes.paymentsFor(_id)),
        ),
      if (followUps > 0)
        _Todo(
          icon: Icons.contact_phone_rounded,
          color: _violet,
          title: many(followUps, 'enquiry to follow up', 'enquiries to follow up'),
          note: 'A call due, or a trial that has ended',
          onTap: () => context.push(GymRoutes.enquiriesFor(_id)),
        ),
      if (health.noPackage > 0 && registered != null && access.can(GymPermission.payments))
        _Todo(
          icon: Icons.person_off_outlined,
          color: BrandColors.blue,
          title: health.noPackage == 1 ? '1 member has no package yet' : '${health.noPackage} members have no package yet',
          note: 'Give them a package to start',
          onTap: () => context.push(GymRoutes.membersFor(_id)),
        ),
    ];
    // A new service's checklist is its to-do; "all caught up" waits until then.
    final todoCard = todos.isEmpty && setup != null
        ? null
        : _TodoCard(todos: todos, columns: width >= 1100 ? 3 : (phone ? 1 : 2));

    // Each card and each figure on the band is the summary; a tap shows all
    // that's behind it.
    void details(Widget dialog) => showAppDialog<void>(context: context, builder: (_) => dialog);
    final remind = access.can(GymPermission.members);
    void openActive() =>
        details(_ActiveDetails(health: health, members: lists[DeskList.all]!, today: today, venueId: _id, gymName: venue.name));
    void openCheckIns() => details(_CheckInsDetails(
          checkIns: checkIns,
          days: visits,
          todayCount: dash.checkInsToday,
          today: today,
          venueId: _id,
          canCheckIn: access.can(GymPermission.checkIn),
        ));
    void openJoined() => details(
        _JoinedDetails(members: lists[DeskList.all]!, joined: lists[DeskList.joined]!, today: today, venueId: _id, gymName: venue.name));
    void openEnding() => details(_EndingDetails(
          expiring: lists[DeskList.expiring]!,
          expired: lists[DeskList.expired]!,
          today: today,
          venueId: _id,
          gymName: venue.name,
          remind: remind,
        ));

    // The band: money for those who see income, the door for the desk.
    final sold = memberships?.valueOrNull == null
        ? null
        : [
            ...memberships!.valueOrNull!.where((p) => p.moduleKey == gymModuleKey),
            ...(counter ?? const <Payment>[]).where((p) => p.moduleKey == _counterModuleKey),
          ];
    final pulse = sold == null
        ? null
        : salesPulse(
            memberships: sold.where((p) => p.moduleKey == gymModuleKey),
            counter: sold.where((p) => p.moduleKey == _counterModuleKey),
            today: today,
          );
    final Widget band = income
        ? _SalesBand(
            pulse: pulse,
            failed: memberships!.hasError && !memberships.hasValue,
            counterOn: counterOn,
            wide: width >= 900,
            onIncome: () => context.push(GymRoutes.incomeFor(_id)),
            onSpan: (span) => details(
                _SalesDetails(span: span, pulse: pulse!, payments: sold!, counterOn: counterOn, today: today, venueId: _id)),
          )
        : _DoorBand(
            checkInsToday: dash.checkInsToday,
            health: health,
            joined: lists[DeskList.joined]!.length,
            days: visits,
            wide: width >= 900,
            onCheckIns: openCheckIns,
            onActive: openActive,
            onEnding: openEnding,
            onJoined: openJoined,
          );

    // The members at a glance, under the money (the desk's band has them).
    final joined = lists[DeskList.joined]!.length;
    final week = visits.fold<int>(0, (s, p) => s + p.amount);
    final kpis = !income
        ? null
        : ConsoleCells(
            columns: width >= 900 ? 4 : 2,
            spacing: phone ? 12 : 16,
            children: [
              ConsoleKpi(
                icon: Icons.groups_rounded,
                color: BrandColors.green,
                value: '${health.active}',
                count: health.active,
                label: 'Active members',
                note: 'of ${health.total} registered',
                onTap: openActive,
              ),
              ConsoleKpi(
                icon: Icons.qr_code_scanner_rounded,
                color: BrandColors.blue,
                value: '${dash.checkInsToday}',
                count: dash.checkInsToday,
                label: 'Check-ins today',
                note: '$week in the last 7 days',
                trailing: week == 0 ? null : ConsoleSparkline(values: [for (final p in visits) p.amount], color: BrandColors.blue),
                onTap: openCheckIns,
              ),
              ConsoleKpi(
                icon: Icons.person_add_alt_1_rounded,
                color: BrandColors.orange,
                value: '$joined',
                count: joined,
                label: 'Joined this month',
                note: 'new members since ${formatShortDate(DateTime(today.year, today.month))}',
                onTap: openJoined,
              ),
              ConsoleKpi(
                icon: Icons.alarm_rounded,
                color: BrandColors.amber,
                value: '${health.endingThisWeek}',
                count: health.endingThisWeek,
                label: 'Ending this week',
                note: health.endingThisWeek == 0 ? 'Nothing ending soon' : 'Remind them to renew',
                onTap: openEnding,
              ),
            ],
          );

    final desk = _MembersDesk(
      lists: lists,
      list: _list,
      query: _query,
      today: today,
      venueId: _id,
      gymName: venue.name,
      remind: access.can(GymPermission.members),
      onList: (l) => setState(() => _list = l),
      onQuery: (q) => setState(() => _query = q),
    );
    // Birthdays this week, of members with a package now or lately.
    final birthdays = birthdaysWithin(registered ?? const [], today, 7,
        include: (m) => isRecentMember(subs.where((s) => s.gymMemberId == m.id), today));
    final sideCards = [
      if (income && CreditCard.shows(ref, _id)) CreditCard(venueId: _id),
      _HealthCard(health: health, onPick: (l) => setState(() => _list = l)),
      _PackagesCard(
        packages: packageSalesThisMonth(subs, today),
        amounts: income,
        venueId: _id,
        canPlans: access.can(GymPermission.plans),
      ),
      _DoorCard(
        checkIns: checkIns,
        today: today,
        checkInsToday: dash.checkInsToday,
        venueId: _id,
        canCheckIn: access.can(GymPermission.checkIn),
      ),
      if (birthdays.isNotEmpty) BirthdaysCard(venueId: _id, gymName: venue.name, birthdays: birthdays, today: today),
    ];
    final activity = _ActivityCard(
      activity: recentActivity(subs: subs, checkIns: checkIns, payments: memberships?.valueOrNull),
      today: today,
    );
    final latest = income
        ? _LatestSales(
            payments: [...?memberships?.valueOrNull, ...?counter]
                .where((p) => p.moduleKey == gymModuleKey || p.moduleKey == _counterModuleKey)
                .toList()
              ..sort((a, b) => b.createdAt.compareTo(a.createdAt)),
            today: today,
            onIncome: () => context.push(GymRoutes.incomeFor(_id)),
          )
        : null;

    Widget stack(List<Widget> cards) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [for (final (i, c) in cards.indexed) ...[if (i > 0) SizedBox(height: gap), c]],
        );
    final Widget work;
    if (width >= 1100) {
      // Two columns that each run their own length: the members and the
      // money on the left, how things stand on the right.
      work = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: 7, child: stack([desk, latest ?? activity])),
          SizedBox(width: gap),
          Expanded(flex: 4, child: stack([...sideCards, if (latest != null) activity])),
        ],
      );
    } else {
      work = stack([
        desk,
        ConsoleCells(columns: phone ? 1 : 2, spacing: gap, children: sideCards),
        if (latest == null)
          activity
        else if (width >= 900)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [Expanded(flex: 3, child: latest), SizedBox(width: gap), Expanded(flex: 2, child: activity)],
            ),
          )
        else ...[latest, activity],
      ]);
    }

    final ink = ConsoleInk.of(context);
    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${_weekdays[today.weekday - 1]}, ${formatDate(today)}'.toUpperCase(),
          style: TextStyle(fontSize: 12, letterSpacing: 1.4, fontWeight: FontWeight.w700, color: brand.accentText),
        ),
        const SizedBox(height: 4),
        Text(
          '${greetingAt(BhutanTime.now())}, ${firstName(profile?.fullName ?? '')}',
          style: TextStyle(fontSize: phone ? 23 : 28, fontWeight: FontWeight.w800, color: ink.heading, height: 1.15),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 10,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.storefront_rounded, size: 17, color: brand.muted),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    [venue.name, if (venue.place.trim().isNotEmpty) venue.place].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: ink.body),
                  ),
                ),
              ],
            ),
            StatusChip(
              label: venue.isVerified ? 'Verified' : 'Being verified',
              color: venue.isVerified ? brand.success : brand.warning,
              icon: venue.isVerified ? Icons.verified_rounded : Icons.hourglass_top_rounded,
            ),
          ],
        ),
      ],
    );

    final sections = [
      header,
      if (shortcuts.isNotEmpty) _Shortcuts(items: shortcuts, width: width),
      if (setup != null) setup,
      if (todoCard != null) todoCard,
      band,
      if (kpis != null) kpis,
      work,
    ];
    return ListView(
      padding: pagePadding(context, horizontal: pad, top: 18, bottom: 40),
      children: [
        for (final (i, s) in sections.indexed) ...[
          if (i > 0) SizedBox(height: i == 1 ? gap + 2 : gap),
          FadeSlideIn(delay: Duration(milliseconds: 40 * i.clamp(0, 6)), child: s),
        ],
      ],
    );
  }
}

/// The menu groups' violet (enquiries), as gym_navigation has it.
const _violet = Color(0xFF7C5CDB);

// ─── Getting started and alerts ──────────────────────────────────────────────

/// A getting-started step: done (ticked) or the way to do it.
class _Step {
  final bool done;
  final String title;
  final String text;
  final String action;
  final String route;

  const _Step({required this.done, required this.title, required this.text, required this.action, required this.route});
}

/// Get your gym ready: the steps left, how far along, and each one's way in.
class _SetupCard extends StatelessWidget {
  final List<_Step> steps;

  const _SetupCard({required this.steps});

  @override
  Widget build(BuildContext context) {
    final ink = ConsoleInk.of(context);
    final done = steps.where((s) => s.done).length;
    final next = steps.indexWhere((s) => !s.done);
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: ink.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: context.brand.accent.withValues(alpha: 0.35)),
        boxShadow: ink.shadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.rocket_launch_rounded, color: context.brand.accent),
              const SizedBox(width: 10),
              Expanded(
                child: Text('Get your service ready',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: ink.heading)),
              ),
              Text('$done of ${steps.length} done', style: TextStyle(color: context.brand.muted, fontWeight: FontWeight.w600)),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: done / steps.length),
              duration: Motion.of(context, Motion.chart),
              curve: Motion.ease,
              builder: (context, v, _) => LinearProgressIndicator(
                value: v,
                minHeight: 6,
                color: context.brand.accent,
                backgroundColor: context.brand.accent.withValues(alpha: 0.12),
              ),
            ),
          ),
          const SizedBox(height: 8),
          for (final (i, s) in steps.indexed)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: LayoutBuilder(builder: (context, c) {
                // On a phone the button goes under the step, not beside it.
                final narrow = c.maxWidth < 520;
                final Widget? button = s.done
                    ? null
                    : i == next
                        ? FilledButton(
                            onPressed: () => context.push(s.route),
                            style: FilledButton.styleFrom(minimumSize: const Size(0, 38)),
                            child: Text(s.action),
                          )
                        : TextButton(onPressed: () => context.push(s.route), child: Text(s.action));
                return Row(
                  crossAxisAlignment: narrow ? CrossAxisAlignment.start : CrossAxisAlignment.center,
                  children: [
                    AnimatedContainer(
                      duration: Motion.of(context, Motion.hover),
                      width: 30,
                      height: 30,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: s.done ? context.brand.success : Colors.transparent,
                        border: Border.all(color: s.done ? context.brand.success : context.brand.glassBorder, width: 2),
                      ),
                      child: s.done
                          ? const Icon(Icons.check_rounded, size: 18, color: Colors.white)
                          : Text('${i + 1}', style: TextStyle(fontWeight: FontWeight.w800, color: ink.body)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.title,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: s.done ? context.brand.muted : ink.heading,
                              decoration: s.done ? TextDecoration.lineThrough : null,
                            ),
                          ),
                          if (!s.done) Text(s.text, style: TextStyle(color: context.brand.muted, fontSize: 13)),
                          if (narrow && button != null) ...[const SizedBox(height: 8), button],
                        ],
                      ),
                    ),
                    if (!narrow && button != null) ...[const SizedBox(width: 8), button],
                  ],
                );
              }),
            ),
        ],
      ),
    );
  }
}

/// Something that needs someone now: a package ending, people waiting to
/// join, online payments to confirm, enquiries due, members without a
/// package, the service being verified.
class _Todo {
  final IconData icon;
  final Color color;
  final String title;
  final String note;
  final VoidCallback? onTap;

  const _Todo({required this.icon, required this.color, required this.title, required this.note, this.onTap});
}

/// What needs someone now, each a tap from the page that deals with it; when
/// nothing does, one line that says so.
class _TodoCard extends StatelessWidget {
  final List<_Todo> todos;
  final int columns;

  const _TodoCard({required this.todos, required this.columns});

  @override
  Widget build(BuildContext context) {
    final ink = ConsoleInk.of(context);
    final brand = context.brand;
    final box = BoxDecoration(
      color: ink.card,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: brand.glassBorder),
      boxShadow: ink.shadow,
    );
    if (todos.isEmpty) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        decoration: box,
        child: Row(
          children: [
            const ToneBadge(icon: Icons.done_all_rounded, color: BrandColors.green, size: 36),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text("You're all caught up", style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: ink.heading)),
                  Text('No requests, payments or packages need you right now.',
                      style: TextStyle(fontSize: 13, color: brand.muted)),
                ],
              ),
            ),
          ],
        ),
      );
    }
    final across = columns.clamp(1, todos.length);
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
      decoration: box,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const ToneBadge(icon: Icons.notifications_active_rounded, color: BrandColors.amber, size: 38),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Needs your attention', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: ink.heading)),
                    Text(todos.length == 1 ? '1 thing to do' : '${todos.length} things to do',
                        style: TextStyle(fontSize: 12.5, color: brand.muted)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          // Rows as tall as their tallest, so the tiles line up.
          for (var row = 0; row < todos.length; row += across) ...[
            if (row > 0) const SizedBox(height: 10),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = row; i < row + across; i++) ...[
                    if (i > row) const SizedBox(width: 10),
                    Expanded(child: i < todos.length ? _TodoTile(todo: todos[i]) : const SizedBox()),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// One thing to do: its icon in its colour, what it is, a hint, the way in.
class _TodoTile extends StatelessWidget {
  final _Todo todo;

  const _TodoTile({required this.todo});

  @override
  Widget build(BuildContext context) {
    final ink = ConsoleInk.of(context);
    final brand = context.brand;
    final tone = themeTone(context, todo.color);
    final radius = BorderRadius.circular(14);
    return HoverLift(
      enabled: todo.onTap != null,
      radius: 14,
      lift: 2,
      child: Material(
        color: tone.withValues(alpha: ink.dark ? 0.12 : 0.06),
        borderRadius: radius,
        child: InkWell(
          onTap: todo.onTap,
          borderRadius: radius,
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
            decoration: BoxDecoration(borderRadius: radius, border: Border.all(color: tone.withValues(alpha: 0.24))),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(color: tone.withValues(alpha: 0.15), shape: BoxShape.circle),
                  child: Icon(todo.icon, size: 19, color: brand.readable(tone)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(todo.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: ink.heading, height: 1.25)),
                      const SizedBox(height: 2),
                      Text(todo.note,
                          maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: brand.muted)),
                    ],
                  ),
                ),
                if (todo.onTap != null) Icon(Icons.chevron_right_rounded, color: brand.readable(tone), size: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Shortcuts ──────────────────────────────────────────────────────────────

/// A shortcut: its name, a hint, its picture and the page it opens.
class _Shortcut {
  final String label;
  final String hint;
  final IconData icon;
  final Art3D art;
  final Color tone;
  final VoidCallback onTap;

  const _Shortcut(this.label, this.hint, this.icon, this.art, this.tone, this.onTap);
}

/// The day's jobs as tiles: one row on a computer (or even rows where there's
/// less room), three or four to a row on a phone.
class _Shortcuts extends StatelessWidget {
  final List<_Shortcut> items;
  final double width;

  const _Shortcuts({required this.items, required this.width});

  @override
  Widget build(BuildContext context) {
    final compact = width < 640;
    final spacing = compact ? 10.0 : 14.0;
    // As many to a row as fit, about 210 wide each, in rows of even length.
    final most = compact ? (items.length == 4 ? 4 : 3) : ((width + spacing) / 224).floor().clamp(2, 6);
    final rows = (items.length / most).ceil();
    return ConsoleCells(
      columns: (items.length / rows).ceil(),
      spacing: spacing,
      children: [for (final s in items) _ShortcutTile(item: s, compact: compact)],
    );
  }
}

/// [child] with [message] on hover or a long press, if there is one.
Widget _maybeTip(String? message, Widget child) => message == null ? child : Tooltip(message: message, child: child);

/// One shortcut: its 3D picture on a soft square of its colour, its name and
/// (beside it, where there's room) a hint.
class _ShortcutTile extends StatelessWidget {
  final _Shortcut item;
  final bool compact;

  const _ShortcutTile({required this.item, required this.compact});

  @override
  Widget build(BuildContext context) {
    final ink = ConsoleInk.of(context);
    final brand = context.brand;
    final tone = themeTone(context, item.tone);
    final radius = BorderRadius.circular(compact ? 16 : 18);
    final art = Container(
      width: 46,
      height: 46,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: tone.withValues(alpha: ink.dark ? 0.2 : 0.11),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Art3DIcon(item.art, size: 30, fallback: item.icon, fallbackColor: tone),
    );
    final name = TextStyle(fontSize: compact ? 12.5 : 14.5, fontWeight: FontWeight.w800, color: ink.heading, height: 1.2);
    return HoverLift(
      radius: compact ? 16 : 18,
      lift: 3,
      child: DecoratedBox(
        decoration: BoxDecoration(borderRadius: radius, boxShadow: ink.shadow),
        child: Material(
          color: ink.card,
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: item.onTap,
            child: _maybeTip(
              compact ? item.hint : null,
              Container(
                foregroundDecoration: BoxDecoration(borderRadius: radius, border: Border.all(color: brand.glassBorder)),
                padding: compact ? const EdgeInsets.fromLTRB(6, 14, 6, 12) : const EdgeInsets.all(14),
                child: compact
                    ? Column(
                        children: [
                          art,
                          const SizedBox(height: 8),
                          // Two lines kept for every name, so the tiles match.
                          SizedBox(
                            height: 31,
                            child: Text(item.label,
                                textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: name),
                          ),
                        ],
                      )
                    : Row(
                        children: [
                          art,
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(item.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: name),
                                const SizedBox(height: 2),
                                Text(item.hint,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: 12, color: brand.muted)),
                              ],
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─── The band ───────────────────────────────────────────────────────────────

/// The deep band across the top: the theme's deep green in light, the night
/// navy in dark, with soft rings of light. White writing on it.
class _Band extends StatelessWidget {
  final Widget child;

  const _Band({required this.child});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            brand.pick(LightColors.logoNavyDeep, BrandColors.night),
            brand.pick(LightColors.logoNavy, BrandColors.slateNavy),
          ],
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: ConsoleInk.of(context).shadow,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Stack(
          children: [
            Positioned(right: -70, top: -90, child: _Glow(size: 260, color: Colors.white.withValues(alpha: 0.06))),
            Positioned(left: -50, bottom: -110, child: _Glow(size: 220, color: brand.accent.withValues(alpha: 0.16))),
            Padding(padding: const EdgeInsets.all(24 - _bandTapPad), child: child),
          ],
        ),
      ),
    );
  }
}

/// Around each figure on the band: what its tap target adds.
const _bandTapPad = 6.0;

/// A figure on the band that opens what's behind it, lit softly on hover.
/// Its padding ([_bandTapPad]) is taken off the band's and the gaps.
class _BandTap extends StatelessWidget {
  final VoidCallback? onTap;
  final Widget child;

  const _BandTap({required this.onTap, required this.child});

  @override
  Widget build(BuildContext context) {
    final inner = Padding(padding: const EdgeInsets.all(_bandTapPad), child: child);
    if (onTap == null) return inner;
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        hoverColor: Colors.white.withValues(alpha: 0.07),
        highlightColor: Colors.white.withValues(alpha: 0.06),
        splashColor: Colors.white.withValues(alpha: 0.12),
        focusColor: Colors.white.withValues(alpha: 0.1),
        child: inner,
      ),
    );
  }
}

class _Glow extends StatelessWidget {
  final double size;
  final Color color;

  const _Glow({required this.size, required this.color});

  @override
  Widget build(BuildContext context) =>
      Container(width: size, height: size, decoration: BoxDecoration(shape: BoxShape.circle, color: color));
}

const _onBand = Colors.white;
final _onBandSoft = Colors.white.withValues(alpha: 0.72);

/// A small spaced heading on the band.
class _BandLabel extends StatelessWidget {
  final String text;

  const _BandLabel(this.text);

  @override
  Widget build(BuildContext context) => Text(
        text.toUpperCase(),
        style: TextStyle(fontSize: 11.5, letterSpacing: 1.3, fontWeight: FontWeight.w700, color: _onBandSoft),
      );
}

/// Up in green, down in red, on the band, and what it's against ("vs
/// yesterday"); from real figures on both sides.
class _BandTrend extends StatelessWidget {
  final double change;
  final String against;
  final String tooltip;

  const _BandTrend(this.change, {required this.against, required this.tooltip});

  @override
  Widget build(BuildContext context) {
    final pct = (change * 100).round();
    final up = pct > 0;
    final color = pct == 0 ? _onBandSoft : (up ? const Color(0xFF8BE8B0) : const Color(0xFFFFA4A4));
    return Tooltip(
      message: tooltip,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(20)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(pct == 0 ? Icons.trending_flat_rounded : (up ? Icons.trending_up_rounded : Icons.trending_down_rounded),
              size: 15, color: color),
          const SizedBox(width: 4),
          Text('${up ? '+' : ''}$pct%', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: color)),
          const SizedBox(width: 4),
          Text(against, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: _onBandSoft)),
        ]),
      ),
    );
  }
}

/// A figure on the band: its label over it, and its trend.
class _BandStat extends StatelessWidget {
  final String label;
  final num value;
  final String Function(num) format;
  final Widget? trend;

  const _BandStat({required this.label, required this.value, required this.format, this.trend});

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: TextStyle(fontSize: 12.5, color: _onBandSoft)),
          const SizedBox(height: 2),
          Row(mainAxisSize: MainAxisSize.min, children: [
            AnimatedCount(
              value: value,
              format: format,
              duration: Motion.of(context, Motion.count),
              style: const TextStyle(fontFamily: displayFont, fontSize: 19, fontWeight: FontWeight.w800, color: _onBand),
            ),
            if (trend != null) ...[const SizedBox(width: 8), trend!],
          ]),
        ],
      );
}

/// The last 7 days as bars on the band, today's brightest, each with its
/// amount over it in short ([short]: '1.5k') and in full on hover or a long
/// press.
class _BandBars extends StatelessWidget {
  final String title;
  final List<RevenuePoint> points;
  final String Function(int) format;
  final String Function(int) short;

  const _BandBars({required this.title, required this.points, required this.format, required this.short});

  @override
  Widget build(BuildContext context) {
    final top = points.fold<int>(0, (m, p) => p.amount > m ? p.amount : m);
    return Semantics(
      label: '$title: ${[for (final p in points) '${p.label} ${format(p.amount)}'].join(', ')}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _BandLabel(title),
          const SizedBox(height: 12),
          SizedBox(
            height: 136,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final (i, p) in points.indexed)
                  Expanded(
                    child: Tooltip(
                      message: '${p.label}: ${format(p.amount)}',
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          if (p.amount > 0)
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                short(p.amount),
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: i == points.length - 1 ? _onBand : _onBandSoft,
                                ),
                              ),
                            ),
                          const SizedBox(height: 4),
                          TweenAnimationBuilder<double>(
                            tween: Tween(begin: 0, end: top == 0 ? 0 : p.amount / top),
                            duration: Motion.of(context, Motion.chart),
                            curve: Motion.ease,
                            builder: (context, v, _) => Container(
                              height: 4 + 88 * v,
                              margin: const EdgeInsets.symmetric(horizontal: 5),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: i == points.length - 1 ? 0.95 : 0.32),
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            p.label,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: i == points.length - 1 ? FontWeight.w800 : FontWeight.w500,
                              color: i == points.length - 1 ? _onBand : _onBandSoft,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// What came in: today big (against yesterday), the last 7 days and the month
/// (against the same days of last month), a week of bars, this month by
/// source (memberships, the counter) and how people paid. Each opens what's
/// behind it ([onSpan]).
class _SalesBand extends StatelessWidget {
  final SalesPulse? pulse;
  final bool failed;
  final bool counterOn;
  final bool wide;
  final VoidCallback onIncome;
  final ValueChanged<_SalesSpan> onSpan;

  const _SalesBand({
    required this.pulse,
    required this.failed,
    required this.counterOn,
    required this.wide,
    required this.onIncome,
    required this.onSpan,
  });

  @override
  Widget build(BuildContext context) {
    final p = pulse;
    if (p == null) {
      // While it loads, the shape of what's coming on the band: today's
      // figure and, when wide, the week's bars, shimmering.
      final bone = Colors.white.withValues(alpha: 0.12);
      return _Band(
        child: Container(
          height: 120 + _bandTapPad * 2,
          padding: const EdgeInsets.all(_bandTapPad),
          child: Center(
            child: failed
                ? Text("Couldn't load payments. Pull down to try again.", style: TextStyle(color: _onBandSoft))
                : Semantics(
                    label: 'Loading',
                    child: Shimmer(
                      onDark: true,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SkeletonBox(width: 90, height: 11, radius: 6, color: bone),
                                const SizedBox(height: 10),
                                SkeletonBox(width: 170, height: 30, radius: 8, color: bone),
                                const SizedBox(height: 10),
                                SkeletonBox(width: 120, height: 11, radius: 6, color: bone),
                              ],
                            ),
                          ),
                          if (wide)
                            for (final h in const [34.0, 52.0, 28.0, 64.0, 46.0, 72.0, 40.0])
                              Padding(
                                padding: const EdgeInsets.only(left: 10),
                                child: SkeletonBox(width: 16, height: h, radius: 5, color: bone),
                              ),
                        ],
                      ),
                    ),
                  ),
          ),
        ),
      );
    }
    String nu(num v) => formatNu(v.round());
    const gap = 28 - _bandTapPad * 2;
    final today = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _BandTap(
          onTap: () => onSpan(_SalesSpan.today),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _BandLabel('Sales today'),
              const SizedBox(height: 6),
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 6,
                children: [
                  AnimatedCount(
                    value: p.today,
                    format: nu,
                    duration: Motion.of(context, Motion.count),
                    style: TextStyle(fontSize: wide ? 40 : 34, fontWeight: FontWeight.w800, color: _onBand, height: 1.05),
                  ),
                  if (p.dayChange != null)
                    _BandTrend(p.dayChange!, against: 'vs yesterday', tooltip: 'Against yesterday, ${nu(p.yesterday)}'),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                p.countToday == 0
                    ? 'Nothing paid yet today'
                    : '${p.countToday} payment${p.countToday == 1 ? '' : 's'} today · memberships${counterOn ? ' and the counter' : ''}',
                style: TextStyle(fontSize: 13, color: _onBandSoft),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18 - _bandTapPad * 2),
        Wrap(
          spacing: gap,
          runSpacing: 14 - _bandTapPad * 2,
          children: [
            _BandTap(onTap: () => onSpan(_SalesSpan.week), child: _BandStat(label: 'Last 7 days', value: p.week, format: nu)),
            _BandTap(
              onTap: () => onSpan(_SalesSpan.month),
              child: _BandStat(
                label: 'This month',
                value: p.month,
                format: nu,
                trend: p.monthChange == null
                    ? null
                    : _BandTrend(p.monthChange!, against: 'vs last month', tooltip: 'Against the same days last month'),
              ),
            ),
          ],
        ),
      ],
    );
    final bars = _BandTap(
      onTap: () => onSpan(_SalesSpan.week),
      child: _BandBars(title: 'The last 7 days', points: p.days, format: formatNu, short: compactNu),
    );
    final split = _BandSplit(pulse: p, counterOn: counterOn, onIncome: onIncome, onMonth: () => onSpan(_SalesSpan.month));
    return _Band(
      child: wide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 5, child: today),
                const SizedBox(width: gap),
                Expanded(flex: 4, child: bars),
                const SizedBox(width: gap),
                Expanded(flex: 4, child: split),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [today, const SizedBox(height: 22 - _bandTapPad * 2), bars, const SizedBox(height: 22 - _bandTapPad * 2), split],
            ),
    );
  }
}

/// This month by source and by how people paid (a tap: the month's details,
/// [onMonth]), and the way to every payment.
class _BandSplit extends StatelessWidget {
  final SalesPulse pulse;
  final bool counterOn;
  final VoidCallback onIncome;
  final VoidCallback onMonth;

  const _BandSplit({required this.pulse, required this.counterOn, required this.onIncome, required this.onMonth});

  @override
  Widget build(BuildContext context) {
    final total = pulse.month;
    Widget source(String label, int amount) => Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                Expanded(child: Text(label, style: TextStyle(fontSize: 13, color: _onBandSoft))),
                Text(formatNu(amount), style: const TextStyle(fontWeight: FontWeight.w800, color: _onBand)),
              ]),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: total == 0 ? 0 : amount / total),
                  duration: Motion.of(context, Motion.chart),
                  curve: Motion.ease,
                  builder: (context, v, _) => LinearProgressIndicator(
                    value: v,
                    minHeight: 6,
                    color: _onBand,
                    backgroundColor: Colors.white.withValues(alpha: 0.14),
                  ),
                ),
              ),
            ],
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _BandTap(
          onTap: onMonth,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _BandLabel('This month by source'),
              source('Memberships', pulse.membershipsMonth),
              if (counterOn) source('Counter sales', pulse.counterMonth),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final m in PaymentMethod.values)
                    if ((pulse.monthByMethod[m] ?? 0) > 0)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text('${m.label} · ${formatNu(pulse.monthByMethod[m]!)}',
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: _onBand)),
                      ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 8 - _bandTapPad),
        Padding(
          padding: const EdgeInsets.only(left: _bandTapPad),
          child: Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: onIncome,
              style: TextButton.styleFrom(foregroundColor: _onBand, padding: EdgeInsets.zero),
              icon: const Icon(Icons.arrow_forward_rounded, size: 18),
              label: const Text('Payments & income'),
            ),
          ),
        ),
      ],
    );
  }
}

/// For the front desk (no income): the day at the door, members active, ending
/// this week and new this month, and a week of check-ins; each opens the same
/// details as its card does for the owner.
class _DoorBand extends StatelessWidget {
  final int checkInsToday;
  final MemberHealth health;
  final int joined;
  final List<RevenuePoint> days;
  final bool wide;
  final VoidCallback onCheckIns;
  final VoidCallback onActive;
  final VoidCallback onEnding;
  final VoidCallback onJoined;

  const _DoorBand({
    required this.checkInsToday,
    required this.health,
    required this.joined,
    required this.days,
    required this.wide,
    required this.onCheckIns,
    required this.onActive,
    required this.onEnding,
    required this.onJoined,
  });

  @override
  Widget build(BuildContext context) {
    const gap = 28 - _bandTapPad * 2;
    final today = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _BandTap(
          onTap: onCheckIns,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _BandLabel('Today at the door'),
              const SizedBox(height: 6),
              AnimatedCount(
                value: checkInsToday,
                format: AnimatedCount.whole,
                duration: Motion.of(context, Motion.count),
                style: TextStyle(fontSize: wide ? 40 : 34, fontWeight: FontWeight.w800, color: _onBand, height: 1.05),
              ),
              Text(checkInsToday == 1 ? 'check-in since midnight' : 'check-ins since midnight',
                  style: TextStyle(fontSize: 13, color: _onBandSoft)),
            ],
          ),
        ),
        const SizedBox(height: 18 - _bandTapPad * 2),
        Wrap(
          spacing: gap,
          runSpacing: 14 - _bandTapPad * 2,
          children: [
            _BandTap(onTap: onActive, child: _BandStat(label: 'Active members', value: health.active, format: AnimatedCount.whole)),
            _BandTap(
                onTap: onEnding,
                child: _BandStat(label: 'Ending this week', value: health.endingThisWeek, format: AnimatedCount.whole)),
            _BandTap(onTap: onJoined, child: _BandStat(label: 'New this month', value: joined, format: AnimatedCount.whole)),
          ],
        ),
      ],
    );
    final bars = _BandTap(
      onTap: onCheckIns,
      child: _BandBars(title: 'Check-ins, the last 7 days', points: days, format: (v) => '$v', short: (v) => '$v'),
    );
    return _Band(
      child: wide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [Expanded(flex: 5, child: today), const SizedBox(width: gap), Expanded(flex: 4, child: bars)],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [today, const SizedBox(height: 22 - _bandTapPad * 2), bars],
            ),
    );
  }
}

// ─── Members ────────────────────────────────────────────────────────────────

/// The members to act on, by list (packages ending soon, ended, new this
/// month, everyone), found by name, phone or member code: each opens their
/// page (to renew, pause or edit), and a WhatsApp reminder for one ending or
/// ended.
class _MembersDesk extends StatelessWidget {
  final Map<DeskList, List<DeskMember>> lists;
  final DeskList list;
  final String query;
  final DateTime today;
  final String venueId;
  final String gymName;
  final bool remind;
  final ValueChanged<DeskList> onList;
  final ValueChanged<String> onQuery;

  const _MembersDesk({
    required this.lists,
    required this.list,
    required this.query,
    required this.today,
    required this.venueId,
    required this.gymName,
    required this.remind,
    required this.onList,
    required this.onQuery,
  });

  static const _shown = 8;

  static const _tones = {
    DeskList.expiring: BrandColors.amber,
    DeskList.expired: BrandColors.red,
    DeskList.joined: BrandColors.blue,
    DeskList.all: BrandColors.green,
  };

  @override
  Widget build(BuildContext context) {
    final ink = ConsoleInk.of(context);
    final brand = context.brand;
    final q = query.trim().toLowerCase();
    final digits = q.replaceAll(RegExp(r'\D'), '');
    final found = [
      for (final m in lists[list]!)
        if (q.isEmpty ||
            m.name.toLowerCase().contains(q) ||
            (m.code ?? '').toLowerCase().contains(q) ||
            (digits.length >= 3 && (m.phone ?? '').replaceAll(RegExp(r'\D'), '').contains(digits)))
          m,
    ];
    final empty = switch (list) {
      DeskList.expiring => 'No package ends in the next 30 days.',
      DeskList.expired => 'No member has a package that has ended.',
      DeskList.joined => 'Nobody has joined this month yet.',
      DeskList.all => 'No members yet. Register your first one at the front desk.',
    };
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
      decoration: BoxDecoration(
        color: ink.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: brand.glassBorder),
        boxShadow: ink.shadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              ToneBadge(icon: Icons.groups_rounded, color: BrandColors.blue, size: 38),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Members', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: ink.heading)),
                    Text('${lists[DeskList.all]!.length} registered', style: TextStyle(fontSize: 12.5, color: brand.muted)),
                  ],
                ),
              ),
              ConsoleLink(label: 'Open the register', onPressed: () => context.push(GymRoutes.membersFor(venueId))),
            ],
          ),
          const SizedBox(height: 14),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final l in DeskList.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: _ListTab(
                      label: l.label,
                      count: lists[l]!.length,
                      tone: _tones[l]!,
                      selected: l == list,
                      onTap: () => onList(l),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search_rounded),
              hintText: 'Find by name, phone or member code',
              isDense: true,
            ),
            onChanged: onQuery,
          ),
          const SizedBox(height: 6),
          AnimatedSwitcher(
            duration: Motion.of(context, Motion.hover),
            child: found.isEmpty
                ? Padding(
                    key: ValueKey('empty-$list'),
                    padding: const EdgeInsets.symmetric(vertical: 26),
                    child: Text(q.isEmpty ? empty : 'Nobody here matches "${query.trim()}".',
                        textAlign: TextAlign.center, style: TextStyle(color: brand.muted)),
                  )
                : Column(
                    key: ValueKey('$list-$q'),
                    children: [
                      for (final (i, m) in found.take(_shown).indexed) ...[
                        if (i > 0) Divider(height: 1, color: brand.glassBorder),
                        _DeskRow(member: m, list: list, today: today, venueId: venueId, gymName: gymName, remind: remind),
                      ],
                    ],
                  ),
          ),
          if (found.length > _shown)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => context.push(GymRoutes.membersFor(venueId)),
                child: Text('${found.length - _shown} more in the register'),
              ),
            ),
        ],
      ),
    );
  }
}

/// A list's tab: its name and how many, tinted when chosen.
class _ListTab extends StatelessWidget {
  final String label;
  final int count;
  final Color tone;
  final bool selected;
  final VoidCallback onTap;

  const _ListTab({required this.label, required this.count, required this.tone, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final color = themeTone(context, tone);
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(22),
          child: AnimatedContainer(
            duration: Motion.of(context, Motion.hover),
            curve: Motion.ease,
            padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
            decoration: BoxDecoration(
              color: selected ? color.withValues(alpha: 0.14) : Colors.transparent,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: selected ? color.withValues(alpha: 0.6) : brand.glassBorder),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(label,
                    style: TextStyle(
                        fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                        color: selected ? brand.readable(color) : ConsoleInk.of(context).body)),
                const SizedBox(width: 8),
                Container(
                  constraints: const BoxConstraints(minWidth: 24),
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: selected ? color : brand.muted.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '$count',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: selected ? Colors.white : brand.muted),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One member in a list: who, their package, where it stands, a reminder.
class _DeskRow extends StatelessWidget {
  final DeskMember member;
  final DeskList list;
  final DateTime today;
  final String venueId;
  final String gymName;
  final bool remind;

  /// In a card's details: the dialog closes as the member's page opens.
  final bool inDialog;

  const _DeskRow({
    required this.member,
    required this.list,
    required this.today,
    required this.venueId,
    required this.gymName,
    required this.remind,
    this.inDialog = false,
  });

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    final m = member;
    final latest = m.latest;
    final left = m.daysLeftOn(today);
    final since = m.daysSinceEndOn(today);
    final package = latest == null
        ? 'No package yet'
        : m.isActive
            ? '${latest.planName} · until ${formatShortDate(m.paidUntil!)}'
            : '${latest.planName} · ended ${formatShortDate(latest.endDate!)}';
    final line = [
      if (list == DeskList.joined && m.joinedOn != null) 'Joined ${formatShortDate(m.joinedOn!)}',
      package,
      if (m.phone != null && m.phone!.trim().isNotEmpty) formatPhone(m.phone!),
    ].join(' · ');
    final StatusChip chip;
    if (left != null) {
      chip = StatusChip(
        label: left == 1 ? 'Last day' : (left <= 30 ? '$left days left' : 'Active'),
        color: left <= 3 ? brand.danger : (left <= 7 ? brand.warning : brand.success),
        icon: left <= 7 ? Icons.alarm_rounded : Icons.check_circle_rounded,
      );
    } else if (since != null) {
      chip = StatusChip(
        label: since == 0 ? 'Ended today' : (since == 1 ? 'Ended yesterday' : 'Ended $since days ago'),
        color: since <= 30 ? brand.danger : brand.muted,
        icon: Icons.history_rounded,
      );
    } else {
      chip = StatusChip(label: 'No package', color: brand.muted);
    }
    // A renewal reminder on WhatsApp, for a package ending soon or ended.
    final end = m.paidUntil ?? latest?.endDate;
    final reminder = remind && latest != null && end != null && m.phone != null && (list == DeskList.expiring || list == DeskList.expired)
        ? WhatsAppFollowUpButton(
            venueId: venueId,
            gymMemberId: m.id,
            phone: m.phone!,
            message: renewalMessage(name: m.name, gym: gymName, plan: latest.planName, end: end, today: today),
            kind: MessageKind.renewal,
            compact: true,
          )
        : null;
    return InkWell(
      onTap: () {
        final router = GoRouter.of(context);
        if (inDialog) Navigator.pop(context);
        router.push(GymRoutes.memberFor(venueId, m.id));
      },
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 2),
        child: LayoutBuilder(builder: (context, c) {
          final narrow = c.maxWidth < 460;
          final who = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(m.name,
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w700, color: ink.heading)),
              Text(line, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: brand.muted)),
              if (narrow) ...[const SizedBox(height: 6), chip],
            ],
          );
          return Row(
            children: [
              PersonAvatar(name: m.name, photoUrl: m.photoUrl, radius: 20),
              const SizedBox(width: 12),
              Expanded(child: who),
              if (!narrow) ...[const SizedBox(width: 8), chip],
              if (reminder != null) ...[const SizedBox(width: 4), reminder],
              if (!narrow) Icon(Icons.chevron_right_rounded, color: brand.muted),
            ],
          );
        }),
      ),
    );
  }
}

// ─── Side cards ─────────────────────────────────────────────────────────────

/// Where the members stand: paid up, ending this week, ended, no package, as
/// one bar; ending and ended open their lists.
class _HealthCard extends StatelessWidget {
  final MemberHealth health;
  final ValueChanged<DeskList> onPick;

  const _HealthCard({required this.health, required this.onPick});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    final parts = [
      (brand.success, 'Paid up', health.healthy, null),
      (brand.warning, 'Ending this week', health.endingThisWeek, DeskList.expiring),
      (brand.danger, 'Ended', health.expired, DeskList.expired),
      (brand.muted, 'No package', health.noPackage, null),
    ];
    final total = health.total;
    return ConsoleCard(
      icon: Icons.monitor_heart_outlined,
      title: 'Membership health',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              AnimatedCount(
                value: health.active,
                format: AnimatedCount.whole,
                duration: Motion.of(context, Motion.count),
                style: TextStyle(fontFamily: displayFont, fontSize: 30, fontWeight: FontWeight.w800, color: ink.heading, height: 1),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text('active of $total member${total == 1 ? '' : 's'}', style: TextStyle(color: brand.muted)),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              height: 12,
              child: total == 0
                  ? ColoredBox(color: brand.muted.withValues(alpha: 0.15))
                  : Row(children: [
                      for (final (color, _, n, _) in parts)
                        if (n > 0) Expanded(flex: n, child: ColoredBox(color: color)),
                    ]),
            ),
          ),
          const SizedBox(height: 10),
          for (final (color, label, n, list) in parts)
            InkWell(
              onTap: list == null || n == 0 ? null : () => onPick(list),
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
                    const SizedBox(width: 10),
                    Expanded(child: Text(label, style: TextStyle(color: ink.body, fontWeight: FontWeight.w600))),
                    Text('$n', style: TextStyle(fontWeight: FontWeight.w800, color: ink.heading)),
                    if (list != null && n > 0) Icon(Icons.chevron_right_rounded, size: 18, color: brand.muted),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The packages sold this month (started or renewed), best first; with their
/// takings for those who see income.
class _PackagesCard extends StatelessWidget {
  final List<PackageSales> packages;
  final bool amounts;
  final String venueId;
  final bool canPlans;

  const _PackagesCard({required this.packages, required this.amounts, required this.venueId, required this.canPlans});

  @override
  Widget build(BuildContext context) {
    final sold = packages.fold<int>(0, (n, p) => n + p.sold);
    final taken = packages.fold<int>(0, (n, p) => n + p.amount);
    return ConsoleCard(
      icon: Icons.sell_outlined,
      title: 'Packages sold this month',
      trailing: canPlans ? ConsoleLink(label: 'Packages', onPressed: () => context.push(GymRoutes.plansFor(venueId))) : null,
      child: packages.isEmpty
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 6),
              child: EmptyNote(icon: Icons.sell_outlined, art: Art3D.tickets, message: 'No package sold yet this month.'),
            )
          : Column(
              children: [
                for (final (i, p) in packages.take(5).indexed)
                  ConsoleShareRow(
                    color: chartColor(context, i),
                    label: '${p.name} · ${p.sold} sold',
                    value: amounts ? formatNu(p.amount) : '${p.sold}',
                    share: amounts ? (taken == 0 ? 0 : p.amount / taken) : p.sold / sold,
                  ),
              ],
            ),
    );
  }
}

/// Check-ins today and on each of the last 7 days.
class _DoorCard extends StatelessWidget {
  final List<GymCheckIn> checkIns;
  final DateTime today;
  final int checkInsToday;
  final String venueId;
  final bool canCheckIn;

  const _DoorCard(
      {required this.checkIns, required this.today, required this.checkInsToday, required this.venueId, required this.canCheckIn});

  @override
  Widget build(BuildContext context) {
    final points = visitSeries(checkIns, today, RevenueRange.week);
    final week = points.fold<int>(0, (s, p) => s + p.amount);
    return ConsoleCard(
      icon: Icons.login_rounded,
      title: 'At the door',
      trailing: canCheckIn ? ConsoleLink(label: 'Scan a card', onPressed: () => context.push(GymRoutes.checkInFor(venueId))) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$checkInsToday today · $week in the last 7 days', style: TextStyle(fontSize: 13, color: context.brand.muted)),
          const SizedBox(height: 10),
          ConsoleBarChart(
            name: 'Check-ins, last 7 days',
            height: 130,
            color: BrandColors.blue,
            highlight: points.length - 1,
            points: [for (final p in points) (label: p.label, value: p.amount)],
            format: (v) => '${v.round()}',
          ),
        ],
      ),
    );
  }
}

// ─── Latest sales and activity ───────────────────────────────────────────────

/// The latest payments, memberships and the counter together: who paid, for
/// what, how, and how much; refunded ones struck through.
class _LatestSales extends StatelessWidget {
  final List<Payment> payments;
  final DateTime today;
  final VoidCallback onIncome;

  const _LatestSales({required this.payments, required this.today, required this.onIncome});

  @override
  Widget build(BuildContext context) {
    final ink = ConsoleInk.of(context);
    final brand = context.brand;
    return ConsoleCard(
      icon: Icons.receipt_long_rounded,
      title: 'Latest sales',
      trailing: ConsoleLink(label: 'Payments & income', onPressed: onIncome),
      child: payments.isEmpty
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: EmptyNote(
                icon: Icons.receipt_long_outlined,
                art: Art3D.receipt,
                message: 'No sales yet. Payments taken at the desk, paid online or rung up at the counter show here.',
              ),
            )
          : Column(
              children: [
                for (final p in payments.take(7))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 66,
                          child: Text(
                            BhutanTime.dateOnly(BhutanTime.toBhutan(p.createdAt)) == today
                                ? formatTime(p.createdAt)
                                : formatShortDate(BhutanTime.toBhutan(p.createdAt)),
                            style: TextStyle(fontSize: 12.5, color: brand.muted),
                          ),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                (p.payerName ?? '').trim().isEmpty ? 'Walk-in' : p.payerName!.trim(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontWeight: FontWeight.w700, color: p.isCompleted ? ink.heading : brand.muted),
                              ),
                              Text(
                                [
                                  p.moduleKey == _counterModuleKey ? 'Counter' : 'Membership',
                                  if (p.receiptNo != null) 'Receipt ${p.receiptNo}',
                                  p.method.label,
                                ].join(' · '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 12.5, color: brand.muted),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          formatNu(p.amount),
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: p.isCompleted ? ink.heading : brand.muted,
                            decoration: p.isCompleted ? null : TextDecoration.lineThrough,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}

/// The latest check-ins, requests and memberships started.
class _ActivityCard extends StatelessWidget {
  final List<GymActivity> activity;
  final DateTime today;

  const _ActivityCard({required this.activity, required this.today});

  static const _kinds = {
    GymActivityKind.checkIn: ('Check-in', BrandColors.green),
    GymActivityKind.request: ('Request', BrandColors.amber),
    GymActivityKind.joined: ('New member', BrandColors.blue),
    GymActivityKind.renewed: ('Renewal', Color(0xFF7C4DFF)),
  };

  /// A kind's colour as the theme shows it; in the light a renewal is the
  /// logo's teal, where the dark palette's purple stood apart from the green.
  static Color _tone(BuildContext context, GymActivityKind kind) {
    final color = _kinds[kind]!.$2;
    return kind == GymActivityKind.renewed ? context.brand.pick(LightColors.logoTeal, color) : themeTone(context, color);
  }

  @override
  Widget build(BuildContext context) {
    final ink = ConsoleInk.of(context);
    return ConsoleCard(
      icon: Icons.bolt_rounded,
      title: 'Recent activity',
      child: activity.isEmpty
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: 18),
              child: Text(
                'Nothing yet. Check-ins, requests and new memberships show up here.',
                style: TextStyle(color: context.brand.muted),
              ),
            )
          : Column(
              children: [
                for (final a in activity)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 66,
                          child: Text(
                            BhutanTime.dateOnly(BhutanTime.toBhutan(a.at)) == today
                                ? formatTime(a.at)
                                : formatShortDate(BhutanTime.toBhutan(a.at)),
                            style: TextStyle(fontSize: 12.5, color: context.brand.muted),
                          ),
                        ),
                        Container(
                          width: 9,
                          height: 9,
                          decoration: BoxDecoration(color: _tone(context, a.kind), shape: BoxShape.circle),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            a.text,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 14, color: ink.body, fontWeight: FontWeight.w500),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                          decoration: BoxDecoration(
                            color: _tone(context, a.kind).withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            _kinds[a.kind]!.$1,
                            style: TextStyle(
                                fontSize: 11.5, fontWeight: FontWeight.w700, color: context.brand.readable(_tone(context, a.kind))),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}
