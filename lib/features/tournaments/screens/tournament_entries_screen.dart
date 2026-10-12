import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/router/route_names.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../shared/models/tournament_team.dart';
import '../../../shared/widgets/async_view.dart';
import '../../../shared/widgets/empty_state.dart';
import '../providers/tournament_page.dart';
import '../providers/tournament_providers.dart';
import '../widgets/tournament_widgets.dart';

/// A tournament's teams and entries (the manager)
/// Purpose: Every entry, those waiting for an answer first: approved,
/// waitlisted, and rejected or withdrawn, each with where it stands with
/// its fee; and the way to add a team by hand.
/// Backend: Reads tournament_teams; each entry is answered on its team's page.
/// Done when: The manager sees who's in, who's waiting and who owes money.
class TournamentEntriesScreen extends ConsumerStatefulWidget {
  final String tournamentId;

  const TournamentEntriesScreen({super.key, required this.tournamentId});

  @override
  ConsumerState<TournamentEntriesScreen> createState() => _TournamentEntriesScreenState();
}

class _TournamentEntriesScreenState extends ConsumerState<TournamentEntriesScreen> {
  String? _filter; // a TeamStatus value; null: waiting ones if any, else approved

  @override
  Widget build(BuildContext context) {
    final id = widget.tournamentId;
    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.teamsAndEntries)),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.group_add_outlined),
        label: const Text(AppStrings.addTeam),
        onPressed: () => context.push(Routes.registerTeamFor(id)),
      ),
      body: SafeArea(
        child: AsyncView(
          value: ref.watch(tournamentPageProvider(id)),
          onRetry: () => ref.invalidate(tournamentPageProvider(id)),
          data: (page) {
            if (page == null || !page.canManage) {
              return const EmptyState(icon: tournamentIcon, message: AppStrings.tournamentNotFound);
            }
            final groups = <String, List<TournamentTeam>>{
              TeamStatus.pending: [],
              TeamStatus.approved: [],
              TeamStatus.waitlisted: [],
              TeamStatus.rejected: [], // and withdrawn
            };
            for (final t in page.teams) {
              groups[t.status == TeamStatus.withdrawn ? TeamStatus.rejected : t.status]!.add(t);
            }
            final filter = _filter ?? (groups[TeamStatus.pending]!.isNotEmpty ? TeamStatus.pending : TeamStatus.approved);
            final shown = groups[filter]!;
            return RefreshIndicator(
              onRefresh: () => ref.refresh(tournamentPageProvider(id).future),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 96),
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final MapEntry(key: status, value: teams) in groups.entries)
                        ChoiceChip(
                          label: Text(AppStrings.entriesFilter(status, teams.length)),
                          selected: filter == status,
                          onSelected: (_) => setState(() => _filter = status),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (shown.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 24),
                      child: Text(AppStrings.noEntriesHere, textAlign: TextAlign.center, style: TextStyle(color: context.palette.muted)),
                    )
                  else
                    for (final team in shown) ...[
                      _EntryTile(page: page, team: team),
                      const SizedBox(height: 10),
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

class _EntryTile extends StatelessWidget {
  final TournamentPage page;
  final TournamentTeam team;

  const _EntryTile({required this.page, required this.team});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
        leading: TeamLogo(team: team, size: 44),
        title: Text(team.name, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              TeamStatusPill(team: team, tournament: page.tournament),
              if (team.feeDueNu > 0) TeamMoneyLine(team: team),
              Text(
                [
                  team.captainName ?? '',
                  AppStrings.playerCount(team.players.length),
                  if (team.addedByManager) AppStrings.addedByOrganiser,
                ].where((s) => s.isNotEmpty).join(' · '),
                style: TextStyle(color: p.muted, fontSize: 13),
              ),
            ],
          ),
        ),
        trailing: Icon(Icons.chevron_right_rounded, color: p.muted),
        onTap: () => context.push(Routes.tournamentTeamFor(page.tournament.id, team.id)),
      ),
    );
  }
}
