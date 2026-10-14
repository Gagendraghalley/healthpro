import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../core/constants/app_constants.dart';
import '../../../core/router/route_names.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/error_messages.dart';
import '../../../core/utils/launcher_utils.dart';
import '../../../core/utils/price_utils.dart';
import '../../../shared/widgets/async_view.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/icon_tile.dart';
import '../../../shared/widgets/section_header.dart';
import '../data/tournament_repository.dart';
import '../providers/tournament_page.dart';
import '../providers/tournament_providers.dart';
import '../widgets/manage_sheets.dart';
import '../widgets/tournament_widgets.dart';

/// Running a tournament (its ground's manager, and admins)
/// Purpose: Everything about one tournament in one place: publishing it,
/// its entries and payments, groups and the draw, fixtures, results,
/// winners, officials, announcements, documents, exports and the next
/// season.
/// Backend: set_tournament_status, delete_tournament, post_announcement,
/// add_tournament_document, start_next_season; the rest on their screens.
/// Done when: A manager runs a tournament from start to finish from here.
class TournamentManageScreen extends ConsumerWidget {
  final String tournamentId;

  const TournamentManageScreen({super.key, required this.tournamentId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final page = ref.watch(tournamentPageProvider(tournamentId));
    return Scaffold(
      appBar: AppBar(title: Text(page.valueOrNull?.tournament.name ?? AppStrings.tournaments)),
      body: SafeArea(
        child: AsyncView(
          value: page,
          onRetry: () => ref.invalidate(tournamentPageProvider(tournamentId)),
          data: (page) => page == null || !page.canManage
              ? const EmptyState(icon: tournamentIcon, message: AppStrings.tournamentNotFound)
              : RefreshIndicator(
                  onRefresh: () => ref.refresh(tournamentPageProvider(tournamentId).future),
                  child: _Hub(page: page),
                ),
        ),
      ),
    );
  }
}

class _Hub extends ConsumerStatefulWidget {
  final TournamentPage page;

  const _Hub({required this.page});

  @override
  ConsumerState<_Hub> createState() => _HubState();
}

class _HubState extends ConsumerState<_Hub> {
  bool _saving = false;

  void _refresh() {
    final t = widget.page.tournament;
    ref.invalidate(tournamentPageProvider(t.id));
    ref.invalidate(venueTournamentsProvider(t.venueId));
    ref.invalidate(tournamentsProvider);
  }

  Future<void> _setStatus(String status) async {
    final t = widget.page.tournament;
    final (title, message, label, destructive) = switch (status) {
      TournamentStatus.published when t.isDraft =>
        (AppStrings.publishTitle, AppStrings.publishMessage, AppStrings.publish, false),
      TournamentStatus.published => (AppStrings.reopenTitle, AppStrings.reopenMessage, AppStrings.reopen, false),
      TournamentStatus.completed => (
          AppStrings.finishTitle,
          widget.page.award(AwardKind.champion) == null ? AppStrings.finishNoWinnerMessage : AppStrings.finishMessage,
          AppStrings.finish,
          false
        ),
      TournamentStatus.cancelled => (AppStrings.cancelTitle, AppStrings.cancelMessage, AppStrings.cancelTournament, true),
      _ => (AppStrings.unpublishTitle, AppStrings.unpublishMessage, AppStrings.unpublish, false),
    };
    final ok = await confirm(context, title: title, message: message, confirmLabel: label, destructive: destructive);
    if (!ok || !mounted) return;
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(tournamentRepositoryProvider).setStatus(t.id, status);
      _refresh();
      messenger.showSnackBar(SnackBar(content: Text(AppStrings.tournamentStatusSaved(status))));
    } catch (e) {
      messenger.showSnackBar(SnackBar(
        content: Text(switch (e) {
          PostgrestException(code: 'KH402') => AppStrings.subscriptionEndedPublish,
          PostgrestException(code: 'KH409', :final message) => message,
          PostgrestException(code: 'KH426') => AppStrings.finishNeedsResults,
          _ => ErrorMessages.from(e),
        }),
      ));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    final t = widget.page.tournament;
    final ok = await confirm(
      context,
      title: AppStrings.deleteDraftTitle,
      message: AppStrings.deleteDraftMessage,
      confirmLabel: AppStrings.delete,
      destructive: true,
    );
    if (!ok || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    try {
      await ref.read(tournamentRepositoryProvider).deleteTournament(t.id);
      ref.invalidate(venueTournamentsProvider(t.venueId));
      router.pop();
      messenger.showSnackBar(const SnackBar(content: Text(AppStrings.draftDeleted)));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(ErrorMessages.from(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final page = widget.page;
    final t = page.tournament;
    final p = context.palette;
    final waiting = page.teams.where((x) => x.isPending).length;
    final confirmed = page.confirmedTeams.length;
    final owed = page.teams.where((x) => x.isApproved).fold(0, (sum, x) => sum + x.owedNu);
    final played = page.playedCount;

    Widget link(IconData icon, String title, String? subtitle, VoidCallback onTap) => ListTile(
          leading: IconTile(icon: icon),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: subtitle == null ? null : Text(subtitle),
          trailing: Icon(Icons.chevron_right_rounded, color: p.muted),
          onTap: onTap,
        );
    const divider = Divider(indent: 70, endIndent: 16);

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(Radii.xl),
          child: Stack(
            children: [
              Positioned.fill(child: TournamentCover(url: t.bannerUrl, scrim: true, showTrophy: false)),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: Colors.white, width: 2.5),
                          ),
                          child: TournamentLogo(url: t.logoUrl, size: 52, onDark: true),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                AppStrings.tournamentDates(t.startsOn, t.endsOn),
                                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: 6),
                              TournamentStatusPill(tournament: t),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      AppStrings.tournamentStatusHint(t),
                      style: TextStyle(color: Colors.white.withValues(alpha: 0.86), height: 1.35),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        for (final (i, (icon, label, value)) in [
                          (Icons.groups_rounded, AppStrings.teamsConfirmed, '$confirmed/${t.maxTeams}'),
                          (Icons.sports_soccer_rounded, AppStrings.matchesPlayed, '$played/${page.matches.length}'),
                          if (t.hasFees) (Icons.payments_rounded, AppStrings.stillOwed, PriceUtils.nu(owed)),
                        ].indexed) ...[
                          if (i > 0) const SizedBox(width: 10),
                          Expanded(child: StatTile(onHero: true, icon: icon, label: label, value: value)),
                        ],
                      ],
                    ),
                    if (t.isDraft) ...[
                      const SizedBox(height: 14),
                      if (_saving)
                        const Center(child: CircularProgressIndicator(color: Colors.white))
                      else
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: p.brand,
                            minimumSize: const Size.fromHeight(50),
                          ),
                          icon: const Icon(Icons.public_rounded),
                          label: const Text(AppStrings.publish),
                          onPressed: () => _setStatus(TournamentStatus.published),
                        ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _TileGrid(
          tiles: [
            _HubTile(
              icon: Icons.groups_rounded,
              title: AppStrings.teamsAndEntries,
              subtitle: AppStrings.entriesWaiting(waiting),
              badge: waiting,
              onTap: () => context.push(Routes.tournamentEntriesFor(t.id)),
            ),
            if (t.hasGroups)
              _HubTile(
                icon: Icons.grid_view_rounded,
                title: AppStrings.groupsAndDraw,
                subtitle: page.groups.isEmpty ? AppStrings.notDrawnYet : AppStrings.groupsCount(page.groups.length),
                onTap: () => context.push(Routes.tournamentGroupsFor(t.id)),
              ),
            _HubTile(
              icon: Icons.event_note_rounded,
              title: AppStrings.fixturesAndResults,
              subtitle: page.matches.isEmpty ? AppStrings.fixturesNotMadeYet : AppStrings.matchesCount(page.matches.length),
              onTap: () => context.push(Routes.tournamentFixturesFor(t.id)),
            ),
            _HubTile(
              icon: Icons.emoji_events_rounded,
              title: AppStrings.winnersAndAwards,
              // Declared from the results, once every match has one.
              subtitle: !page.allPlayed
                  ? AppStrings.awardsAfterLastMatch
                  : page.awards.isEmpty
                      ? AppStrings.notDeclaredYet
                      : AppStrings.awardsCount(page.awards.length),
              onTap: () => context.push(Routes.tournamentAwardsFor(t.id)),
            ),
            _HubTile(
              icon: Icons.sports_rounded,
              title: AppStrings.officials,
              subtitle: AppStrings.officialsCount(page.officials.length),
              onTap: () => context.push(Routes.tournamentOfficialsFor(t.id)),
            ),
          ],
        ),
        const SizedBox(height: Space.section),
        SectionHeader(
          AppStrings.announcements,
          action: TextButton.icon(
            icon: const Icon(Icons.campaign_outlined),
            label: const Text(AppStrings.post),
            onPressed: () async {
              final done = await showAnnouncementSheet(context, tournamentId: t.id);
              if (done == true) _refresh();
            },
          ),
        ),
        const SizedBox(height: 6),
        Text(
          page.announcements.isEmpty ? AppStrings.noAnnouncementsYet : AppStrings.announcementsCount(page.announcements.length),
          style: TextStyle(color: p.muted),
        ),
        const SizedBox(height: Space.section),
        SectionHeader(
          AppStrings.documents,
          action: TextButton.icon(
            icon: const Icon(Icons.upload_file_rounded),
            label: const Text(AppStrings.add),
            onPressed: () async {
              final done = await showDocumentSheet(context, tournamentId: t.id);
              if (done == true) _refresh();
            },
          ),
        ),
        const SizedBox(height: 6),
        if (page.documents.isEmpty)
          Text(AppStrings.noTournamentDocuments, style: TextStyle(color: p.muted))
        else
          Card(
            child: Column(
              children: [
                for (final d in page.documents)
                  ListTile(
                    leading: IconTile(icon: documentIcon(d.fileType)),
                    title: Text(d.title),
                    onTap: () => LauncherUtils.openLink(d.url),
                    trailing: IconButton(
                      tooltip: AppStrings.remove,
                      icon: const Icon(Icons.delete_outline_rounded),
                      onPressed: () async {
                        final ok = await confirm(context,
                            title: AppStrings.removeDocumentTitle, confirmLabel: AppStrings.remove, destructive: true);
                        if (!ok) return;
                        try {
                          await ref.read(tournamentRepositoryProvider).removeDocument(d.id);
                          _refresh();
                        } catch (e) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ErrorMessages.from(e))));
                          }
                        }
                      },
                    ),
                  ),
              ],
            ),
          ),
        const SizedBox(height: Space.section),
        Card(
          child: Column(
            children: [
              link(Icons.download_rounded, AppStrings.export, AppStrings.exportHint, () => showExportSheet(context, page: page)),
              divider,
              link(Icons.edit_outlined, AppStrings.editTournament, null, () => context.push(Routes.editTournamentFor(t.id))),
              divider,
              link(Icons.visibility_outlined, AppStrings.seePublicPage, null, () => context.push(Routes.tournamentFor(t.id))),
              if (t.isRecurring || t.isCompleted) ...[
                divider,
                link(Icons.replay_rounded, AppStrings.nextSeason, AppStrings.nextSeasonHint, () async {
                  final id = await showNextSeasonSheet(context, tournament: t);
                  if (id != null && context.mounted) {
                    _refresh();
                    context.push(Routes.manageTournamentFor(id));
                  }
                }),
              ],
              if (t.seriesId != null) ...[
                divider,
                link(Icons.history_rounded, AppStrings.seasons, null, () => context.push(Routes.tournamentSeasonsFor(t.id))),
              ],
            ],
          ),
        ),
        const SizedBox(height: Space.section),
        const SectionHeader(AppStrings.tournamentStatusTitle),
        const SizedBox(height: 10),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    TournamentStatusPill(tournament: t),
                    const Spacer(),
                    if (_saving) const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2.5)),
                  ],
                ),
                if (t.isDraft) ...[
                  const SizedBox(height: 10),
                  Text(AppStrings.draftOnlyYou, style: TextStyle(color: p.inkSoft)),
                  const SizedBox(height: 4),
                  TextButton.icon(
                    style: TextButton.styleFrom(foregroundColor: p.danger),
                    icon: const Icon(Icons.delete_outline_rounded),
                    label: const Text(AppStrings.deleteDraft),
                    onPressed: _saving ? null : _delete,
                  ),
                ],
                if (t.isPublished) ...[
                  const SizedBox(height: 12),
                  // Only once every match has its result (KH426).
                  FilledButton.icon(
                    icon: const Icon(Icons.emoji_events_outlined),
                    label: const Text(AppStrings.finish),
                    onPressed: _saving || !page.allPlayed ? null : () => _setStatus(TournamentStatus.completed),
                  ),
                  if (!page.allPlayed) ...[
                    const SizedBox(height: 6),
                    Text(
                      AppStrings.finishAfterResults(played, page.matches.length),
                      style: TextStyle(color: p.muted, fontSize: 13),
                    ),
                  ],
                  if (!page.teams.any((x) => !x.addedByManager && x.isActive))
                    TextButton(
                      onPressed: _saving ? null : () => _setStatus(TournamentStatus.draft),
                      child: const Text(AppStrings.unpublish),
                    ),
                  TextButton.icon(
                    style: TextButton.styleFrom(foregroundColor: p.danger),
                    icon: const Icon(Icons.event_busy_outlined),
                    label: const Text(AppStrings.cancelTournament),
                    onPressed: _saving ? null : () => _setStatus(TournamentStatus.cancelled),
                  ),
                ],
                if (t.isCompleted) ...[
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.lock_open_rounded),
                    label: const Text(AppStrings.reopen),
                    onPressed: _saving ? null : () => _setStatus(TournamentStatus.published),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// The hub's tools, two to a row, each row as tall as its taller tile.
class _TileGrid extends StatelessWidget {
  final List<Widget> tiles;

  const _TileGrid({required this.tiles});

  @override
  Widget build(BuildContext context) => Column(
        children: [
          for (var i = 0; i < tiles.length; i += 2) ...[
            if (i > 0) const SizedBox(height: 10),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: tiles[i]),
                  const SizedBox(width: 10),
                  Expanded(child: i + 1 < tiles.length ? tiles[i + 1] : const SizedBox()),
                ],
              ),
            ),
          ],
        ],
      );
}

/// One of the hub's tools: what it is, where it stands, and a count of
/// what's waiting on the manager.
class _HubTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final int badge;
  final VoidCallback onTap;

  const _HubTile({required this.icon, required this.title, required this.subtitle, this.badge = 0, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Material(
      color: p.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.lg),
        side: BorderSide(color: badge > 0 ? p.accent.withValues(alpha: 0.5) : p.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Badge(isLabelVisible: badge > 0, label: Text('$badge'), child: IconTile(icon: icon, size: 38)),
                  const Spacer(),
                  Icon(Icons.arrow_forward_rounded, size: 18, color: p.muted),
                ],
              ),
              const SizedBox(height: 12),
              Text(title, style: const TextStyle(fontWeight: FontWeight.w800, height: 1.2)),
              const SizedBox(height: 3),
              Text(subtitle, style: TextStyle(color: p.muted, fontSize: 12.5, height: 1.25)),
            ],
          ),
        ),
      ),
    );
  }
}
