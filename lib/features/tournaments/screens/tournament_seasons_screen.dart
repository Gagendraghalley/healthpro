import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/route_names.dart';
import '../../../core/strings/app_strings.dart';
import '../../../shared/widgets/async_view.dart';
import '../../../shared/widgets/empty_state.dart';
import '../providers/tournament_providers.dart';
import '../widgets/tournament_widgets.dart';

/// A tournament's seasons
/// Purpose: Every season of a tournament played every year, the latest
/// first, with its champions: each opens with its results and stats.
/// Backend: Reads tournament_list for the series.
/// Done when: Last year's winners and tables are a tap away.
class TournamentSeasonsScreen extends ConsumerWidget {
  final String tournamentId;

  const TournamentSeasonsScreen({super.key, required this.tournamentId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final page = ref.watch(tournamentPageProvider(tournamentId));
    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.seasons)),
      body: SafeArea(
        child: AsyncView(
          value: page,
          onRetry: () => ref.invalidate(tournamentPageProvider(tournamentId)),
          data: (page) {
            if (page == null) return const EmptyState(icon: tournamentIcon, message: AppStrings.tournamentNotFound);
            final series = page.tournament.seriesId ?? page.tournament.id;
            return AsyncView(
              value: ref.watch(seasonsProvider(series)),
              onRetry: () => ref.invalidate(seasonsProvider(series)),
              data: (seasons) => ListView.separated(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                itemCount: seasons.length,
                separatorBuilder: (_, __) => const SizedBox(height: 12),
                itemBuilder: (context, i) {
                  final s = seasons[i];
                  return TournamentCard(
                    tournament: s,
                    onTap: () => s.id == tournamentId
                        ? context.pop()
                        : context.push(
                            page.canManage ? Routes.manageTournamentFor(s.id) : Routes.tournamentFor(s.id)),
                  );
                },
              ),
            );
          },
        ),
      ),
    );
  }
}
