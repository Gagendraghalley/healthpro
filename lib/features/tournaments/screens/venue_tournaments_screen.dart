import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/route_names.dart';
import '../../../core/strings/app_strings.dart';
import '../../../shared/models/tournament.dart';
import '../../../shared/widgets/async_view.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/section_header.dart';
import '../../../web/web_card_grid.dart';
import '../providers/tournament_providers.dart';
import '../widgets/tournament_widgets.dart';

/// A venue's tournaments (its manager, and admins)
/// Purpose: The tournaments a ground's manager runs there, drafts too, the
/// latest first, and the way to start a new one. Players' tournaments at the
/// ground too: those asking for it first, to agree or decline.
/// Backend: Reads tournament_list for the venue.
/// Done when: A new tournament is one tap away, each of theirs opens to be
/// run, and a player's opens on its page with its request.
class VenueTournamentsScreen extends ConsumerWidget {
  final String venueId;

  const VenueTournamentsScreen({super.key, required this.venueId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // A player's opens on its page (the manager answers its request there);
    // the manager's own opens to be run.
    Widget card(Tournament t) => TournamentCard(
          tournament: t,
          forGround: true,
          onTap: () => context.push(t.isPlayerRun ? Routes.tournamentFor(t.id) : Routes.manageTournamentFor(t.id)),
        );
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
          data: (tournaments) {
            if (tournaments.isEmpty) {
              return EmptyState(
                icon: tournamentIcon,
                message: AppStrings.noVenueTournaments,
                actionLabel: AppStrings.newTournament,
                onAction: () => context.push(Routes.addTournamentFor(venueId)),
              );
            }
            final asking = [for (final t in tournaments) if (t.groundPending && !t.isCancelled) t];
            final rest = [for (final t in tournaments) if (!asking.contains(t)) t];
            return RefreshIndicator(
              onRefresh: () => ref.refresh(venueTournamentsProvider(venueId).future),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 96),
                children: [
                  if (asking.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    const SectionHeader(AppStrings.playersAskingTitle),
                    const SizedBox(height: 10),
                    WebCardGrid(minItemWidth: 360, maxColumns: 3, children: [for (final t in asking) card(t)]),
                    const SizedBox(height: 16),
                    if (rest.isNotEmpty) ...[
                      const SectionHeader(AppStrings.tournaments),
                      const SizedBox(height: 10),
                    ],
                  ],
                  WebCardGrid(minItemWidth: 360, maxColumns: 3, children: [for (final t in rest) card(t)]),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
