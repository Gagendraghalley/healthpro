import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/route_names.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../shared/models/tournament.dart';
import '../../../shared/widgets/async_view.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/icon_tile.dart';
import '../../../shared/widgets/section_header.dart';
import '../../../web/web_card_grid.dart';
import '../../../web/web_layout.dart';
import '../../../web/web_widgets.dart';
import '../providers/tournament_providers.dart';
import '../widgets/ground_request_widgets.dart';
import '../widgets/tournament_widgets.dart';

/// Tournaments
/// Purpose: Every published football and futsal tournament, for everyone,
/// logged in or not: those being played, those coming up (registration
/// open first). Finished ones (and cancelled ones) aren't public: only those
/// who took part or run them see them, last. And organizing one: any player
/// runs a tournament at a ground whose manager lets them have it; theirs are
/// on top.
/// Backend: Reads tournament_list (supabase/updates.sql, section 16), which
/// leaves out what this user can't see (can_see_tournament).
/// Done when: A tournament opens on its page, and a player can start their own.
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
    final mine = ref.watch(myTournamentsProvider).valueOrNull ?? const <Tournament>[];
    final top = [
      if (wide) ...hero,
      const SizedBox(height: 8),
      const _OrganizeCard(),
      if (mine.isNotEmpty) ...[
        const SizedBox(height: 12),
        const SectionHeader(AppStrings.yourTournaments),
        const SizedBox(height: 10),
        ..._cards(wide, [
          for (final t in mine)
            TournamentCard(tournament: t, onTap: () => context.push(Routes.manageTournamentFor(t.id))),
        ]),
      ],
    ];
    final padding = wide ? const EdgeInsets.fromLTRB(20, 28, 20, 48) : const EdgeInsets.fromLTRB(20, 8, 20, 28);
    return Scaffold(
      appBar: wide ? null : AppBar(title: const Text(AppStrings.tournaments)),
      body: SafeArea(
        child: AsyncView(
          value: ref.watch(tournamentsProvider),
          onRetry: () => ref.invalidate(tournamentsProvider),
          data: (all) {
            // A player's own are in Your tournaments.
            final tournaments = [for (final t in all) if (!mine.any((m) => m.id == t.id)) t];
            final on = [for (final t in tournaments) if (t.isOn()) t];
            final coming = [for (final t in tournaments) if (!t.isOn() && !t.isPast()) t]
              ..sort((a, b) {
                final open = (b.registrationOpen() ? 1 : 0) - (a.registrationOpen() ? 1 : 0);
                return open != 0 ? open : a.startsOn.compareTo(b.startsOn);
              });
            final past = [for (final t in tournaments) if (!t.isOn() && t.isPast()) t];
            return RefreshIndicator(
              onRefresh: () {
                ref.invalidate(myTournamentsProvider);
                return ref.refresh(tournamentsProvider.future);
              },
              child: ListView(
                padding: padding,
                children: [
                  ...top,
                  if (tournaments.isEmpty && mine.isEmpty) ...[
                    const SizedBox(height: 32),
                    const EmptyState(icon: tournamentIcon, message: AppStrings.noTournaments),
                  ],
                  for (final (title, list) in [
                    (AppStrings.tournamentsOnNow, on),
                    (AppStrings.tournamentsComingUp, coming),
                    (AppStrings.tournamentsFinished, past),
                  ])
                    if (list.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      SectionHeader(title),
                      const SizedBox(height: 10),
                      ..._cards(wide, [for (final t in list) _Card(tournament: t)]),
                    ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  /// [cards] one under another; in a wide browser window, side by side.
  List<Widget> _cards(bool wide, List<Widget> cards) => wide
      ? [WebCardGrid(minItemWidth: 360, maxColumns: 3, children: cards), const SizedBox(height: 12)]
      : [
          for (final c in cards) ...[c, const SizedBox(height: 12)],
        ];
}

class _Card extends StatelessWidget {
  final Tournament tournament;

  const _Card({required this.tournament});

  @override
  Widget build(BuildContext context) =>
      TournamentCard(tournament: tournament, onTap: () => context.push(Routes.tournamentFor(tournament.id)));
}

/// Organize a tournament: choose a ground, then fill it in.
class _OrganizeCard extends ConsumerWidget {
  const _OrganizeCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    return Card(
      color: p.brandTint,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: p.brand.withValues(alpha: 0.3)),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        leading: const IconTile(icon: Icons.add_circle_outline_rounded, size: 44),
        title: const Text(AppStrings.organizeTournament, style: TextStyle(fontWeight: FontWeight.w800)),
        subtitle: const Text(AppStrings.organizeTournamentHint),
        trailing: Icon(Icons.chevron_right_rounded, color: p.brand),
        onTap: () => startOrganizing(context, ref, returnTo: Routes.tournaments),
      ),
    );
  }
}
