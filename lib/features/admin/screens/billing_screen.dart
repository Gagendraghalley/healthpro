import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../core/constants/app_constants.dart';
import '../../../core/router/route_names.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/bhutan_time.dart';
import '../../../core/utils/error_messages.dart';
import '../../../core/utils/price_utils.dart';
import '../../../shared/models/subscription.dart';
import '../../../shared/models/venue.dart';
import '../../../shared/widgets/async_view.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/info_note.dart';
import '../../../shared/widgets/section_header.dart';
import '../../../web/web_card_grid.dart';
import '../../../web/web_layout.dart';
import '../../../web/web_widgets.dart';
import '../../grounds/providers/subscription_providers.dart';
import '../../grounds/providers/venue_providers.dart';
import '../../grounds/screens/subscription_screen.dart';
import '../../grounds/data/subscription_repository.dart';
import '../../grounds/widgets/payment_claim_card.dart';
import '../../grounds/widgets/status_pill.dart';
import '../../grounds/widgets/subscription_period_tile.dart';
import '../widgets/billing_settings_sheet.dart';

/// Admin (Settings -> Billing): every ground's subscription and billing in
/// one place.
/// Purpose: Payments managers say they've made, to approve in one tap (with
/// what to look at twice); what's owed now and what came in over the last
/// months; which grounds have to pay (ended, or in their last 7 days), are
/// on free time or are paid, found by name; a payment recorded, or the
/// manager reminded, straight from the list; every payment and free time
/// given, of every ground.
/// Backend: The venues rows (allVenuesProvider), venue_subscription_periods
/// (allSubscriptionPeriodsProvider) and venue_payment_claims
/// (waitingClaimsProvider); remind_subscription_payment. A ground's own
/// Subscription page does the rest: free time, its fee, its history.
/// Done when: An admin sees at a glance who to chase, and a payment is
/// recorded in one tap.
class BillingScreen extends ConsumerStatefulWidget {
  const BillingScreen({super.key});

  @override
  ConsumerState<BillingScreen> createState() => _BillingScreenState();
}

/// Which grounds the list shows. Each ground is in one of the last three.
enum _Filter { all, toPay, free, paid }

class _BillingScreenState extends ConsumerState<BillingScreen> {
  bool _history = false;
  _Filter _filter = _Filter.all;
  String _query = '';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(AppStrings.billing),
        actions: [
          IconButton(
            tooltip: AppStrings.billingSettings,
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => openBillingSettings(context, ref),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: WebTabs(
                child: SegmentedButton<bool>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: false, label: Text(AppStrings.billingGrounds)),
                    ButtonSegment(value: true, label: Text(AppStrings.billingRecords)),
                  ],
                  selected: {_history},
                  onSelectionChanged: (s) => setState(() => _history = s.single),
                ),
              ),
            ),
            Expanded(
              child: _history
                  ? const _History()
                  : _Grounds(
                      filter: _filter,
                      onFilter: (f) => setState(() => _filter = f),
                      query: _query,
                      onQuery: (q) => setState(() => _query = q),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Every ground, the soonest to end first, with what's due.
class _Grounds extends ConsumerWidget {
  final _Filter filter;
  final ValueChanged<_Filter> onFilter;
  final String query;
  final ValueChanged<String> onQuery;

  const _Grounds({required this.filter, required this.onFilter, required this.query, required this.onQuery});

  /// How many grounds there are before they can be searched.
  static const _searchFrom = 6;

  /// [venue]'s name or its manager's has every word of [query].
  static bool _matches(Venue venue, String query) {
    final words = query.toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    final text = '${venue.name} ${venue.managerName ?? ''}'.toLowerCase();
    return words.every(text.contains);
  }

  static bool _shows(_Filter filter, VenueSubscription s) => switch (filter) {
        _Filter.all => true,
        _Filter.toPay => s.canPayNextMonth(),
        _Filter.free => !s.canPayNextMonth() && s.kind != SubscriptionKind.paid,
        _Filter.paid => !s.canPayNextMonth() && s.kind == SubscriptionKind.paid,
      };

  static String _label(_Filter filter) => switch (filter) {
        _Filter.all => AppStrings.billingAll,
        _Filter.toPay => AppStrings.billingToPay,
        _Filter.free => AppStrings.billingFree,
        _Filter.paid => AppStrings.subscriptionKindLabel(SubscriptionKind.paid),
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final periods = ref.watch(allSubscriptionPeriodsProvider).valueOrNull;
    final claims = ref.watch(waitingClaimsProvider).valueOrNull ?? const <PaymentClaim>[];
    return AsyncView(
      value: ref.watch(allVenuesProvider),
      onRetry: () => ref.invalidate(allVenuesProvider),
      data: (venues) {
        // Grounds from before subscriptions have none until updates.sql runs.
        final subscribed = [
          for (final v in venues)
            if (v.subscription != null) v,
        ]..sort((a, b) => a.subscription!.endsAt.compareTo(b.subscription!.endsAt));
        final shown = [
          for (final v in subscribed)
            if (_shows(filter, v.subscription!) && _matches(v, query)) v,
        ];
        final byId = {for (final v in venues) v.id: v};
        final waitingAt = {for (final c in claims) c.venueId};
        return RefreshIndicator(
          onRefresh: () => Future.wait([
            ref.refresh(allVenuesProvider.future),
            ref.refresh(allSubscriptionPeriodsProvider.future),
            ref.refresh(waitingClaimsProvider.future),
          ]),
          child: venues.isEmpty
              ? ListView(
                  // Scrollable, so pull-to-refresh still works.
                  children: const [
                    SizedBox(height: 80),
                    EmptyState(icon: Icons.stadium_outlined, message: AppStrings.noVenuesAdded),
                  ],
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                  children: [
                    // Payments managers say they've made: the first thing to do.
                    if (claims.isNotEmpty) ...[
                      SectionHeader(AppStrings.withCount(AppStrings.toCheck, claims.length)),
                      const SizedBox(height: 10),
                      ...webCards(context, [
                        for (final c in claims)
                          PaymentClaimCard(
                            claim: c,
                            venueName: byId[c.venueId]?.name ?? '',
                            feeNu: byId[c.venueId]?.subscription?.feeNu,
                            periods: periods ?? const [],
                            claims: claims,
                          ),
                      ]),
                      const SizedBox(height: 20),
                    ],
                    _Summary(
                      hidden: subscribed.where((v) => v.subscription!.isEnded()).length,
                      dueSoon: subscribed.where((v) => v.subscription!.endsSoon()).length,
                      received: periods == null ? null : SubscriptionPeriod.receivedInMonth(periods),
                      toCollect: BillingInsights.of([for (final v in subscribed) v.subscription!], const []),
                    ),
                    const SizedBox(height: 14),
                    // Found by name once there are more than a screenful.
                    if (subscribed.length > _searchFrom || query.isNotEmpty) ...[
                      TextField(
                        decoration: const InputDecoration(
                          hintText: AppStrings.searchBilling,
                          prefixIcon: Icon(Icons.search_rounded),
                        ),
                        textInputAction: TextInputAction.search,
                        onChanged: onQuery,
                      ),
                      const SizedBox(height: 12),
                    ],
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final f in _Filter.values)
                          ChoiceChip(
                            label: Text(AppStrings.withCount(
                                _label(f), subscribed.where((v) => _shows(f, v.subscription!)).length)),
                            selected: filter == f,
                            onSelected: (_) => onFilter(f),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    if (shown.isEmpty)
                      Padding(
                        padding: EdgeInsets.symmetric(vertical: 24),
                        child: Text(AppStrings.noGroundsHere,
                            textAlign: TextAlign.center, style: TextStyle(color: context.palette.muted)),
                      ),
                    ...webCards(context, [
                      for (final venue in shown)
                        _GroundCard(
                          venue: venue,
                          subscription: venue.subscription!,
                          paymentWaiting: waitingAt.contains(venue.id),
                        ),
                    ]),
                    const SizedBox(height: 6),
                    const InfoNote(icon: Icons.touch_app_outlined, text: AppStrings.billingHint),
                  ],
                ),
        );
      },
    );
  }
}

/// How many grounds are hidden and due soon, what came in this month, and
/// what's owed now: the fees of the grounds that can pay.
class _Summary extends StatelessWidget {
  final int hidden;
  final int dueSoon;
  final int? received; // null while the billing history loads
  final BillingInsights toCollect;

  const _Summary({required this.hidden, required this.dueSoon, required this.received, required this.toCollect});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final received = this.received;
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                _Stat(value: '$hidden', label: AppStrings.billingHidden, color: p.danger),
                _Stat(value: '$dueSoon', label: AppStrings.billingDueSoon, color: p.brand),
                _Stat(
                  value: received == null ? '–' : PriceUtils.nu(received),
                  label: AppStrings.receivedIn(BhutanTime.today()),
                  color: p.success,
                ),
              ],
            ),
            if (toCollect.toCollectGrounds > 0) ...[
              const Divider(height: 24),
              Text.rich(
                TextSpan(children: [
                  TextSpan(text: '${AppStrings.toCollect}: ', style: const TextStyle(fontWeight: FontWeight.w700)),
                  TextSpan(
                    text: AppStrings.toCollectLine(
                        toCollect.toCollectNu, toCollect.toCollectGrounds, toCollect.noFeeGrounds),
                  ),
                ]),
                textAlign: TextAlign.center,
                style: TextStyle(color: p.inkSoft),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final String value;
  final String label;
  final Color color;

  const _Stat({required this.value, required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(value,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: color)),
          ),
          const SizedBox(height: 2),
          Text(label,
              textAlign: TextAlign.center, style: TextStyle(color: context.palette.muted, fontSize: 13, height: 1.3)),
        ],
      ),
    );
  }
}

/// What came in each of the last 6 months, as bars to compare them, this
/// month's in full colour.
class _Trend extends StatelessWidget {
  final BillingInsights insights;

  const _Trend({required this.insights});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final most = insights.months.fold(0, (m, x) => x.nu > m ? x.nu : m);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(AppStrings.lastSixMonths, style: TextStyle(color: p.muted, fontSize: 13)),
            const SizedBox(height: 8),
            SizedBox(
              height: 96,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final (i, m) in insights.months.indexed) ...[
                    if (i > 0) const SizedBox(width: 8),
                    Expanded(
                      child: Semantics(
                        label: '${AppStrings.monthShort(m.month)}: ${PriceUtils.nu(m.nu)}',
                        excludeSemantics: true,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Flexible(
                              child: FractionallySizedBox(
                                heightFactor: most == 0 ? 0.02 : (m.nu / most).clamp(0.02, 1.0),
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: i == insights.months.length - 1 ? p.brand : p.brand.withValues(alpha: 0.35),
                                    borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(AppStrings.monthShort(m.month), style: TextStyle(color: p.muted, fontSize: 12)),
                          ],
                        ),
                      ),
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

/// A ground: its manager and fee, until when it's listed, and the next
/// payment once it's due: recorded here, or the manager reminded to pay.
/// A payment the manager says they've made shows above, under To check.
/// Tap for its Subscription page.
class _GroundCard extends StatelessWidget {
  final Venue venue;
  final VenueSubscription subscription;
  final bool paymentWaiting;

  const _GroundCard({required this.venue, required this.subscription, required this.paymentWaiting});

  @override
  Widget build(BuildContext context) {
    final s = subscription;
    final fee = s.feeNu;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push(Routes.venueSubscriptionFor(venue.id)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(venue.name,
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                  ),
                  Icon(Icons.chevron_right_rounded, color: context.palette.muted),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                [
                  if (venue.managerName case final name? when name.trim().isNotEmpty) name,
                  fee == null ? '${AppStrings.monthlyFee}: ${AppStrings.feeNotSet}' : AppStrings.feePerMonth(fee),
                ].join(' · '),
                style: TextStyle(color: context.palette.inkSoft),
              ),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerLeft,
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    SubscriptionPill(subscription: s),
                    if (paymentWaiting) StatusPill(label: AppStrings.paymentToCheck, color: context.palette.accent),
                  ],
                ),
              ),
              if (s.canPayNextMonth() && !paymentWaiting) ...[
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          icon: const Icon(Icons.payments_outlined),
                          label: const Text(AppStrings.recordPayment),
                          onPressed: () => showRecordPaymentSheet(context, venue.id, s),
                        ),
                      ),
                      if (venue.hasManager) ...[
                        const SizedBox(width: 8),
                        _RemindButton(venueId: venue.id),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Reminds the ground's manager to pay (once a day at most).
class _RemindButton extends ConsumerStatefulWidget {
  final String venueId;

  const _RemindButton({required this.venueId});

  @override
  ConsumerState<_RemindButton> createState() => _RemindButtonState();
}

class _RemindButtonState extends ConsumerState<_RemindButton> {
  bool _sending = false;

  Future<void> _remind() async {
    setState(() => _sending = true);
    final messenger = ScaffoldMessenger.of(context);
    String message;
    try {
      await ref.read(subscriptionRepositoryProvider).remind(widget.venueId);
      message = AppStrings.reminded;
    } on PostgrestException catch (e) {
      message = e.code == 'KH429' ? AppStrings.remindedToday : ErrorMessages.from(e);
      if (e.code == '22023') ref.invalidate(waitingClaimsProvider); // they've said they paid since
    } catch (e) {
      message = ErrorMessages.from(e);
    }
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
    if (mounted) setState(() => _sending = false);
  }

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      icon: _sending
          ? const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
          : const Icon(Icons.notifications_active_outlined),
      label: const Text(AppStrings.remind),
      onPressed: _sending ? null : _remind,
    );
  }
}

/// Every ground's free months, free time and payments, latest recorded
/// first. Tap one for its ground's Subscription page.
class _History extends ConsumerWidget {
  const _History();

  /// What came in over the last months, then every period: lazily on a
  /// phone, as a grid in a wide browser window.
  static Widget _historyList(BuildContext context, List<SubscriptionPeriod> periods, Map<String, String> names) {
    const padding = EdgeInsets.fromLTRB(16, 4, 16, 28);
    final trend = _Trend(insights: BillingInsights.of(const [], periods));
    Widget card(SubscriptionPeriod p) => Card(
          clipBehavior: Clip.antiAlias,
          child: SubscriptionPeriodTile(
            period: p,
            venueName: names[p.venueId],
            onTap: () => context.push(Routes.venueSubscriptionFor(p.venueId)),
          ),
        );
    if (WebLayout.isWide(context)) {
      return ListView(
        padding: padding,
        children: [trend, const SizedBox(height: 12), ...webCards(context, [for (final p in periods) card(p)], gap: 8)],
      );
    }
    return ListView.separated(
      padding: padding,
      itemCount: periods.length + 1,
      separatorBuilder: (_, i) => SizedBox(height: i == 0 ? 12 : 8),
      itemBuilder: (_, i) => i == 0 ? trend : card(periods[i - 1]),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final names = {for (final v in ref.watch(allVenuesProvider).valueOrNull ?? const <Venue>[]) v.id: v.name};
    return AsyncView(
      value: ref.watch(allSubscriptionPeriodsProvider),
      onRetry: () => ref.invalidate(allSubscriptionPeriodsProvider),
      data: (periods) => RefreshIndicator(
        onRefresh: () => ref.refresh(allSubscriptionPeriodsProvider.future),
        child: periods.isEmpty
            ? ListView(
                children: const [
                  SizedBox(height: 80),
                  EmptyState(icon: Icons.receipt_long_outlined, message: AppStrings.noBillingRecords),
                ],
              )
            : _historyList(context, periods, names),
      ),
    );
  }
}
