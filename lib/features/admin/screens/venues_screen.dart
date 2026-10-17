import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/router/route_names.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../shared/models/venue.dart';
import '../../../shared/widgets/async_view.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/icon_tile.dart';
import '../../../web/web_card_grid.dart';
import '../../../web/web_layout.dart';
import '../../grounds/providers/venue_application_providers.dart';
import '../../grounds/providers/venue_providers.dart';
import '../../grounds/widgets/status_pill.dart';
import '../../grounds/widgets/venue_card.dart';
import '../providers/admin_providers.dart';
import '../widgets/billing_settings_sheet.dart';

/// Admin: every sports venue, with who runs it and its subscription. Admins
/// register a venue together with its manager; tapping one opens it to run
/// like its manager does, with the manager's card on top. Billing settings
/// (the app bar) holds the fee for new grounds and how managers pay. On
/// top: the grounds their managers sent for approval, and the grounds found
/// on the web to invite.
class AdminVenuesScreen extends ConsumerWidget {
  const AdminVenuesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final venues = ref.watch(allVenuesProvider);
    Widget card(Venue venue) => VenueCard(
          venue: venue,
          status: Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              VenueStatusPill(venue: venue),
              if (venue.subscription case final subscription?) SubscriptionPill(subscription: subscription),
              if (venue.managerName case final name? when name.trim().isNotEmpty)
                Text(name, style: TextStyle(color: context.palette.inkSoft, fontWeight: FontWeight.w600)),
            ],
          ),
          onTap: () => context.push(Routes.venueManageFor(venue.id)),
        );

    return Scaffold(
      appBar: AppBar(
        title: const Text(AppStrings.sportsVenues),
        actions: [
          IconButton(
            tooltip: AppStrings.billingSettings,
            icon: const Icon(Icons.receipt_long_outlined),
            onPressed: () => openBillingSettings(context, ref),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add_rounded),
        label: const Text(AppStrings.addVenue),
        onPressed: () => context.push(Routes.addVenue),
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(padding: EdgeInsets.fromLTRB(16, 8, 16, 0), child: _ApplicationsTile()),
            const Padding(padding: EdgeInsets.fromLTRB(16, 8, 16, 0), child: _LeadsTile()),
            Expanded(
              child: AsyncView(
                value: venues,
                onRetry: () => ref.invalidate(allVenuesProvider),
                data: (venues) => RefreshIndicator(
                  onRefresh: () {
                    ref.invalidate(venueApplicationsProvider);
                    ref.invalidate(groundLeadsProvider);
                    return ref.refresh(allVenuesProvider.future);
                  },
                  child: venues.isEmpty
                      ? ListView(
                          // Scrollable, so pull-to-refresh still works.
                          children: const [
                            SizedBox(height: 120),
                            EmptyState(icon: Icons.stadium_outlined, message: AppStrings.noVenuesAdded),
                          ],
                        )
                      // A wide browser window: side by side.
                      : WebLayout.isWide(context)
                          ? ListView(
                              padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                              children: [
                                WebCardGrid(children: [for (final venue in venues) card(venue)])
                              ],
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                              itemCount: venues.length,
                              separatorBuilder: (_, __) => const SizedBox(height: 12),
                              itemBuilder: (context, i) => card(venues[i]),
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

/// Grounds sent for approval by the people who run them (Register your
/// ground): how many are waiting, and the way to them.
class _ApplicationsTile extends ConsumerWidget {
  const _ApplicationsTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final waiting = ref.watch(venueApplicationsProvider).valueOrNull?.where((a) => a.isPending).length;
    return Card(
      child: ListTile(
        leading: const IconTile(icon: Icons.add_business_outlined),
        title: const Text(AppStrings.groundApplications, style: TextStyle(fontWeight: FontWeight.w700)),
        subtitle: waiting == null ? null : Text(AppStrings.applicationsWaiting(waiting)),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (waiting != null && waiting > 0) Badge(label: Text('$waiting')),
            const SizedBox(width: 4),
            Icon(Icons.chevron_right_rounded, color: p.muted),
          ],
        ),
        onTap: () => context.push(Routes.venueApplications),
      ),
    );
  }
}

/// Grounds found on the web whose managers aren't on Kuzu Help yet: how many
/// private ones are still to call, and the way to them.
class _LeadsTile extends ConsumerWidget {
  const _LeadsTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final toCall = ref
        .watch(groundLeadsProvider)
        .valueOrNull
        ?.where((l) => l.kind == GroundLeadKind.business && l.status == GroundLeadStatus.fresh)
        .length;
    return Card(
      child: ListTile(
        leading: const IconTile(icon: Icons.travel_explore_outlined),
        title: const Text(AppStrings.groundLeads, style: TextStyle(fontWeight: FontWeight.w700)),
        subtitle: toCall == null ? null : Text(AppStrings.groundLeadsToCall(toCall)),
        trailing: Icon(Icons.chevron_right_rounded, color: context.palette.muted),
        onTap: () => context.push(Routes.groundLeads),
      ),
    );
  }
}
