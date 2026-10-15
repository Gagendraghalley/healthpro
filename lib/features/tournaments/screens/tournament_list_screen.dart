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
import '../../../web/web_layout.dart';
import '../../../web/web_widgets.dart';
import '../providers/tournament_providers.dart';
import '../widgets/tournament_widgets.dart';

/// Tournaments
/// Purpose: Every published football and futsal tournament, for everyone,
/// logged in or not: those being played, those coming up (registration
/// open first), then finished ones.
/// Backend: Reads tournament_list (supabase/updates.sql, section 16).
/// Done when: A tournament opens on its page.
class TournamentListScreen extends ConsumerWidget {
  const TournamentListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // A wide browser window: the page opens on the website's night panel
    // rather than a bar.
    final wide = WebLayout.isWide(context);
    final hero = [
      const WebReveal(child: WebHero(title: AppStrings.tournaments, subtitle: AppStrings.tournamentsCardHint)),
      const SizedBox(height: 16),
    ];
    return Scaffold(
      appBar: wide ? null : AppBar(title: const Text(AppStrings.tournaments)),
      body: SafeArea(
        child: AsyncView(
          value: ref.watch(tournamentsProvider),
          onRetry: () => ref.invalidate(tournamentsProvider),
          data: (tournaments) {
            if (tournaments.isEmpty) {
              const empty = EmptyState(icon: tournamentIcon, message: AppStrings.noTournaments);
              if (!wide) return empty;
              return ListView(
                padding: const EdgeInsets.fromLTRB(20, 28, 20, 48),
                children: [...hero, const SizedBox(height: 48), empty],
              );
            }
            final on = [for (final t in tournaments) if (t.isOn()) t];
            final coming = [for (final t in tournaments) if (!t.isOn() && !t.isPast()) t]
              ..sort((a, b) {
                final open = (b.registrationOpen() ? 1 : 0) - (a.registrationOpen() ? 1 : 0);
                return open != 0 ? open : a.startsOn.compareTo(b.startsOn);
              });
            final past = [for (final t in tournaments) if (!t.isOn() && t.isPast()) t];
            return RefreshIndicator(
              onRefresh: () => ref.refresh(tournamentsProvider.future),
              child: ListView(
                padding: wide ? const EdgeInsets.fromLTRB(20, 28, 20, 48) : const EdgeInsets.fromLTRB(20, 8, 20, 28),
                children: [
                  if (wide) ...hero,
                  for (final (title, list) in [
                    (AppStrings.tournamentsOnNow, on),
                    (AppStrings.tournamentsComingUp, coming),
                    (AppStrings.tournamentsFinished, past),
                  ])
                    if (list.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      SectionHeader(title),
                      const SizedBox(height: 10),
                      // A wide browser window: side by side.
                      if (wide) ...[
                        WebCardGrid(minItemWidth: 360, maxColumns: 3, children: [for (final t in list) _Card(tournament: t)]),
                        const SizedBox(height: 12),
                      ] else
                        for (final t in list) ...[
                          _Card(tournament: t),
                          const SizedBox(height: 12),
                        ],
                    ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _Card extends StatelessWidget {
  final Tournament tournament;

  const _Card({required this.tournament});

  @override
  Widget build(BuildContext context) =>
      TournamentCard(tournament: tournament, onTap: () => context.push(Routes.tournamentFor(tournament.id)));
}
