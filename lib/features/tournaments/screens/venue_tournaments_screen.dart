import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/route_names.dart';
import '../../../core/strings/app_strings.dart';
import '../../../shared/widgets/async_view.dart';
import '../../../shared/widgets/empty_state.dart';
import '../providers/tournament_providers.dart';
import '../widgets/tournament_widgets.dart';

/// A venue's tournaments (its manager, and admins)
/// Purpose: The tournaments a ground's manager runs there, drafts too, the
/// latest first, and the way to start a new one.
/// Backend: Reads tournament_list for the venue.
/// Done when: A new tournament is one tap away, and each opens to be run.
class VenueTournamentsScreen extends ConsumerWidget {
  final String venueId;

  const VenueTournamentsScreen({super.key, required this.venueId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.tournaments)),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add_rounded),
        label: const Text(AppStrings.newTournament),
        onPressed: () => context.push(Routes.addTournamentFor(venueId)),
      ),
      body: SafeArea(
        child: AsyncView(
          value: ref.watch(venueTournamentsProvider(venueId)),
          onRetry: () => ref.invalidate(venueTournamentsProvider(venueId)),
          data: (tournaments) => tournaments.isEmpty
              ? EmptyState(
                  icon: tournamentIcon,
                  message: AppStrings.noVenueTournaments,
                  actionLabel: AppStrings.newTournament,
                  onAction: () => context.push(Routes.addTournamentFor(venueId)),
                )
              : RefreshIndicator(
                  onRefresh: () => ref.refresh(venueTournamentsProvider(venueId).future),
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 96),
                    itemCount: tournaments.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (context, i) => TournamentCard(
                      tournament: tournaments[i],
                      onTap: () => context.push(Routes.manageTournamentFor(tournaments[i].id)),
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}
