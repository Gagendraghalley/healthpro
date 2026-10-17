import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/router/route_names.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/bhutan_time.dart';
import '../../../core/utils/error_messages.dart';
import '../../../core/utils/launcher_utils.dart';
import '../../../core/utils/price_utils.dart';
import '../../../shared/models/tournament.dart';
import '../../../shared/models/tournament_extras.dart';
import '../../../shared/models/tournament_match.dart';
import '../../../shared/models/tournament_team.dart';
import '../../../shared/widgets/async_view.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/icon_tile.dart';
import '../../../shared/widgets/info_note.dart';
import '../../../shared/widgets/loading_view.dart';
import '../../../shared/widgets/section_header.dart';
import '../../../shared/widgets/share_sheet.dart';
import '../../grounds/widgets/contact_row.dart';
import '../../grounds/widgets/fact_row.dart';
import '../data/tournament_repository.dart';
import '../logic/tournament_stats.dart';
import '../providers/tournament_page.dart';
import '../providers/tournament_providers.dart';
import '../widgets/ground_request_widgets.dart';
import '../widgets/tournament_widgets.dart';

/// A tournament's page
/// Purpose: Everything about a tournament, for everyone, logged in or not:
/// what it is, registration (and the player's own team), who organizes it
/// (a player's), announcements, rules, fixtures, tables, teams, results,
/// stats and winners. Its organizer sees it as everyone does, with the way
/// to run it; for a player's, the ground's manager answers its request for
/// the ground here.
/// Layout: its banner on top, folding into the bar as the page scrolls, with
/// the tabs kept in view under it.
/// Backend: Reads tournament_list and the tables under it (section 16).
/// Done when: Teams can register from it, and follow every match to the final.
class TournamentScreen extends ConsumerWidget {
  final String tournamentId;

  const TournamentScreen({super.key, required this.tournamentId});

  static const _tabBarHeight = 48.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(tournamentPageProvider(tournamentId));
    final page = value.valueOrNull;
    if (page == null) {
      return Scaffold(
        appBar: AppBar(),
        body: value.isLoading
            ? const LoadingView()
            : AsyncView(
                value: value,
                onRetry: () => ref.invalidate(tournamentPageProvider(tournamentId)),
                data: (_) => const EmptyState(icon: tournamentIcon, message: AppStrings.tournamentNotFound),
              ),
      );
    }
    final t = page.tournament;
    final p = context.palette;
    final hasTables = t.format != TournamentFormat.knockout || page.matches.any((m) => m.isKnockout);
    final tabs = [
      (AppStrings.overview, _Overview(page: page)),
      (AppStrings.fixtures, _Fixtures(page: page)),
      if (hasTables) (AppStrings.tables, _Tables(page: page)),
      (AppStrings.teams, _Teams(page: page)),
      (AppStrings.stats, _Stats(page: page)),
    ];
    Future<void> refresh() {
      ref.invalidate(myTeamProvider(tournamentId));
      return ref.refresh(tournamentPageProvider(tournamentId).future);
    }

    return DefaultTabController(
      length: tabs.length,
      child: Scaffold(
        body: NestedScrollView(
          headerSliverBuilder: (context, _) => [
            SliverOverlapAbsorber(
              handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context),
              sliver: SliverAppBar(
                pinned: true,
                expandedHeight: 330,
                foregroundColor: Colors.white,
                backgroundColor: p.bar,
                systemOverlayStyle: SystemUiOverlayStyle.light,
                actions: [
                  // Teams hear of it from each other: on WhatsApp, or anywhere.
                  if (!t.isDraft)
                    IconButton(
                      tooltip: AppStrings.share,
                      icon: const Icon(Icons.share_outlined),
                      onPressed: () => shareMessage(
                        context,
                        ShareMessages.tournament(
                            id: t.id, name: t.name, venueName: t.venueName, startsOn: t.startsOn, endsOn: t.endsOn),
                      ),
                    ),
                  if (page.canManage)
                    IconButton(
                      tooltip: AppStrings.runTournament,
                      icon: const Icon(Icons.tune_rounded),
                      onPressed: () => context.push(Routes.manageTournamentFor(t.id)),
                    ),
                ],
                flexibleSpace: _CollapsingHero(tournament: t, bottomHeight: _tabBarHeight),
                bottom: PreferredSize(
                  preferredSize: const Size.fromHeight(_tabBarHeight),
                  child: Material(
                    color: p.surface,
                    child: TabBar(
                      isScrollable: true,
                      tabAlignment: TabAlignment.start,
                      labelColor: p.brand,
                      unselectedLabelColor: p.muted,
                      labelStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
                      unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5),
                      indicatorColor: p.brand,
                      indicatorWeight: 3,
                      dividerColor: p.line,
                      tabs: [for (final (label, _) in tabs) Tab(text: label)],
                    ),
                  ),
                ),
              ),
            ),
          ],
          body: TabBarView(
            children: [
              for (final (label, tab) in tabs)
                Builder(
                  builder: (context) => RefreshIndicator(
                    onRefresh: refresh,
                    child: _TabList(storageKey: label, child: tab),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The banner and title, folding into a slim bar with the name as the
/// page scrolls.
class _CollapsingHero extends StatelessWidget {
  final Tournament tournament;
  final double bottomHeight;

  const _CollapsingHero({required this.tournament, required this.bottomHeight});

  @override
  Widget build(BuildContext context) {
    final settings = context.dependOnInheritedWidgetOfExactType<FlexibleSpaceBarSettings>();
    final range = settings == null ? 0.0 : settings.maxExtent - settings.minExtent;
    // 1 fully open, 0 folded into the bar.
    final open = settings == null || range <= 0
        ? 1.0
        : ((settings.currentExtent - settings.minExtent) / range).clamp(0.0, 1.0);
    final top = MediaQuery.paddingOf(context).top;
    return Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(decoration: BoxDecoration(gradient: context.palette.hero)),
        Padding(
          padding: EdgeInsets.only(bottom: bottomHeight),
          child: Opacity(
            opacity: Curves.easeIn.transform(open),
            child: TournamentHero(
              tournament: tournament,
              padding: EdgeInsets.fromLTRB(20, top + kToolbarHeight, 20, 18),
            ),
          ),
        ),
        Positioned(
          top: top,
          left: 56,
          right: 56,
          height: kToolbarHeight,
          child: IgnorePointer(
            child: Opacity(
              opacity: (1 - open * 2.5).clamp(0.0, 1.0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  tournament.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 18),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// A tab's scrolling list, under the folded banner and tabs.
class _TabList extends StatelessWidget {
  final String storageKey;
  final Widget child; // a _Section: its children make the list

  const _TabList({required this.storageKey, required this.child});

  @override
  Widget build(BuildContext context) {
    final section = child as _Section;
    return CustomScrollView(
      key: PageStorageKey(storageKey),
      slivers: [
        SliverOverlapInjector(handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context)),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 36),
          sliver: SliverList(delegate: SliverChildListDelegate(section.items(context))),
        ),
      ],
    );
  }
}

/// A tab: the widgets of its list.
abstract class _Section extends StatelessWidget {
  const _Section();

  List<Widget> items(BuildContext context);

  @override
  Widget build(BuildContext context) => Column(children: items(context));
}

class _Overview extends _Section {
  final TournamentPage page;

  const _Overview({required this.page});

  @override
  List<Widget> items(BuildContext context) {
    final t = page.tournament;
    final p = context.palette;
    final text = Theme.of(context).textTheme;
    final about = t.description?.trim() ?? '';
    final played = page.matches.where((m) => m.isCompleted).length;

    return [
      // A player's tournament, for its ground's manager: the request to answer.
      if (page.isGroundManager) ...[
        GroundRequestReviewCard(page: page),
        const SizedBox(height: 16),
      ],
      if (page.canManage) ...[
        if (t.isDraft) ...[
          InfoNote(
            icon: Icons.visibility_off_outlined,
            text: t.isPlayerRun ? AppStrings.draftYouAndGround : AppStrings.draftOnlyYou,
          ),
          const SizedBox(height: 12),
        ],
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          icon: const Icon(Icons.tune_rounded),
          label: const Text(AppStrings.runTournament),
          onPressed: () => context.push(Routes.manageTournamentFor(t.id)),
        ),
        const SizedBox(height: 16),
      ],
      Row(
        children: [
          Expanded(
            child: StatTile(
              icon: Icons.groups_rounded,
              label: AppStrings.teams,
              value: '${t.teamCount}/${t.maxTeams}',
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: StatTile(
              icon: Icons.event_available_rounded,
              label: AppStrings.daysLabel,
              value: '${t.days.length}',
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: StatTile(
              icon: Icons.sports_soccer_rounded,
              label: AppStrings.matchesLabel,
              value: page.matches.isEmpty ? '–' : '$played/${page.matches.length}',
            ),
          ),
        ],
      ),
      if (page.awards.isNotEmpty) ...[
        const SizedBox(height: 16),
        _Winners(page: page),
      ],
      if (!t.isCancelled && !t.isCompleted && !t.isDraft) ...[
        const SizedBox(height: 16),
        _Registration(page: page),
      ],
      // A player runs it: teams reach them, not the ground.
      if (t.isPlayerRun && !t.isDraft && !page.canManage && !page.isGroundManager) ...[
        const SizedBox(height: 16),
        _OrganizerCard(tournament: t),
      ],
      if (t.isCancelled) ...[
        const SizedBox(height: 16),
        InfoNote(icon: Icons.event_busy_outlined, iconColor: p.danger, text: AppStrings.tournamentCancelledNote),
      ],
      if (page.announcements.isNotEmpty) ...[
        const SizedBox(height: Space.section),
        const SectionHeader(AppStrings.announcements),
        const SizedBox(height: 10),
        for (final a in page.announcements) _AnnouncementCard(page: page, announcement: a),
      ],
      if (about.isNotEmpty) ...[
        const SizedBox(height: Space.section),
        const SectionHeader(AppStrings.about),
        const SizedBox(height: 10),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Text(about, style: text.bodyLarge?.copyWith(color: p.inkSoft, height: 1.5)),
          ),
        ),
      ],
      const SizedBox(height: Space.section),
      const SectionHeader(AppStrings.howItsPlayed),
      const SizedBox(height: 10),
      Card(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
          child: Column(
            children: [
              FactRow(
                icon: Icons.stadium_outlined,
                label: AppStrings.whereLabel,
                value: [
                  [for (final pitch in t.pitches) pitch.groundName].join(', '),
                  t.location,
                ].where((s) => s.isNotEmpty).join(' · '),
              ),
              FactRow(icon: Icons.account_tree_outlined, label: AppStrings.formatLabel, value: AppStrings.formatSummary(t)),
              FactRow(icon: Icons.timer_outlined, label: AppStrings.matchesLabel, value: AppStrings.matchLengthSummary(t)),
              FactRow(
                icon: Icons.schedule_rounded,
                label: AppStrings.dailyTimes,
                value: '${AppStrings.minuteOfDay(t.dayStartMinute)} – ${AppStrings.minuteOfDay(t.dayEndMinute)}',
              ),
              FactRow(icon: Icons.groups_outlined, label: AppStrings.teams, value: AppStrings.teamsSummary(t)),
              FactRow(icon: Icons.style_outlined, label: AppStrings.cardsLabel, value: AppStrings.disciplineSummary(t)),
            ],
          ),
        ),
      ),
      if (t.hasFees) ...[
        const SizedBox(height: Space.section),
        const SectionHeader(AppStrings.fees),
        const SizedBox(height: 10),
        _FeesCard(tournament: t),
      ],
      for (final (title, body) in [(AppStrings.rules, t.rules), (AppStrings.termsAndConditions, t.terms)])
        if ((body ?? '').trim().isNotEmpty) ...[
          const SizedBox(height: 12),
          Card(
            clipBehavior: Clip.antiAlias,
            child: Theme(
              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                // Its own place to remember being open: the tab's list keeps its scroll there.
                key: PageStorageKey<String>('expanded-$title'),
                leading: const IconTile(icon: Icons.gavel_rounded),
                title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                expandedAlignment: Alignment.centerLeft,
                children: [Text(body!.trim(), style: TextStyle(color: p.inkSoft, height: 1.5))],
              ),
            ),
          ),
        ],
      if (page.documents.isNotEmpty) ...[
        const SizedBox(height: Space.section),
        const SectionHeader(AppStrings.documents),
        const SizedBox(height: 10),
        Card(
          child: Column(
            children: [
              for (final (i, d) in page.documents.indexed) ...[
                if (i > 0) const Divider(indent: 70, endIndent: 16),
                ListTile(
                  leading: IconTile(icon: documentIcon(d.fileType)),
                  title: Text(d.title, style: const TextStyle(fontWeight: FontWeight.w600)),
                  trailing: Icon(Icons.open_in_new_rounded, color: p.muted, size: 20),
                  onTap: () => LauncherUtils.openLink(d.url),
                ),
              ],
            ],
          ),
        ),
      ],
      if (t.seriesId != null || t.isRecurring) ...[
        const SizedBox(height: 16),
        Card(
          child: ListTile(
            leading: const IconTile(icon: Icons.history_rounded),
            title: const Text(AppStrings.seasons, style: TextStyle(fontWeight: FontWeight.w700)),
            subtitle: const Text(AppStrings.seasonsHint),
            trailing: Icon(Icons.chevron_right_rounded, color: p.muted),
            onTap: () => context.push(Routes.tournamentSeasonsFor(t.id)),
          ),
        ),
      ],
    ];
  }
}

/// Who runs a player's tournament, and the way to call or message them.
class _OrganizerCard extends StatelessWidget {
  final Tournament tournament;

  const _OrganizerCard({required this.tournament});

  @override
  Widget build(BuildContext context) {
    final phone = tournament.organizerPhone;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const IconTile(icon: Icons.person_outline_rounded, size: 44),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(AppStrings.organizer, style: TextStyle(color: context.palette.muted, fontSize: 13)),
                      Text(AppStrings.organizedBy(tournament.organizerName),
                          style: const TextStyle(fontWeight: FontWeight.w800)),
                    ],
                  ),
                ),
              ],
            ),
            if (phone != null) ...[
              const SizedBox(height: 12),
              ContactRow(phone: phone, greeting: AppStrings.aboutYourTournament(tournament.name)),
            ],
          ],
        ),
      ),
    );
  }
}

/// Registration: open until when, how many places are taken, the fee, and
/// the way to register; or the player's own team and where it stands.
class _Registration extends ConsumerWidget {
  final TournamentPage page;

  const _Registration({required this.page});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = page.tournament;
    final p = context.palette;
    final mine = page.canManage ? null : ref.watch(myTeamProvider(t.id)).valueOrNull;
    final open = t.registrationOpen();

    if (mine != null && mine.status != TeamStatus.withdrawn) {
      return Card(
        color: p.highlight,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.xl),
          side: BorderSide(color: p.accent.withValues(alpha: 0.35)),
        ),
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          leading: TeamLogo(team: mine, size: 48),
          title: Text(AppStrings.yourTeam(mine.name), style: const TextStyle(fontWeight: FontWeight.w800)),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TeamStatusPill(team: mine, tournament: t),
                if (mine.feeDueNu > 0) ...[
                  const SizedBox(height: 6),
                  Text(AppStrings.paidOf(mine.paidNu, mine.feeDueNu)),
                ],
              ],
            ),
          ),
          trailing: Icon(Icons.chevron_right_rounded, color: p.muted),
          onTap: () => context.push(Routes.tournamentTeamFor(t.id, mine.id)),
        ),
      );
    }

    final places = t.maxTeams - t.teamCount;
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.xl),
        side: BorderSide(color: open ? p.success.withValues(alpha: 0.45) : p.line),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                IconTile(icon: Icons.how_to_reg_rounded, color: open ? p.success : p.muted, size: 44),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        open
                            ? AppStrings.registrationOpenUntil(t.registrationCloses)
                            : t.registrationNotYetOpen()
                                ? AppStrings.registrationOpensOn(t.registrationOpensAt!)
                                : AppStrings.registrationClosed,
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        [
                          AppStrings.placesTaken(t.teamCount, t.maxTeams),
                          t.hasFees ? AppStrings.entryFeeLine(t.feeFor(const {})) : AppStrings.freeEntry,
                        ].join(' · '),
                        style: TextStyle(color: p.inkSoft),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            ClipRRect(
              borderRadius: BorderRadius.circular(Radii.pill),
              child: LinearProgressIndicator(
                value: t.maxTeams == 0 ? 0 : (t.teamCount / t.maxTeams).clamp(0.0, 1.0),
                minHeight: 8,
                color: places > 0 ? p.success : p.brand,
                backgroundColor: p.surfaceSunken,
              ),
            ),
            if (open) ...[
              const SizedBox(height: 16),
              FilledButton.icon(
                icon: const Icon(Icons.group_add_rounded),
                label: Text(places > 0 ? AppStrings.registerTeam : AppStrings.registerForWaitlist),
                onPressed: () => context.push(Routes.registerTeamFor(t.id)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The winners on a podium, and the individual awards under it.
class _Winners extends StatelessWidget {
  final TournamentPage page;

  const _Winners({required this.page});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final podium = {for (final kind in AwardKind.winners) kind: page.award(kind)?.teamId};
    final others = [for (final a in page.awards) if (!AwardKind.winners.contains(a.kind)) a];

    return Card(
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.xl),
        side: BorderSide(color: p.gold.withValues(alpha: 0.55)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [p.gold.withValues(alpha: p.isDark ? 0.16 : 0.14), p.surface],
              ),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    IconTile(icon: Icons.emoji_events_rounded, color: p.gold),
                    const SizedBox(width: 12),
                    const Expanded(child: SectionHeader(AppStrings.winners)),
                  ],
                ),
                if (podium.values.any((team) => team != null)) ...[
                  const SizedBox(height: 16),
                  WinnersPodium(page: page, teamIds: podium),
                ],
              ],
            ),
          ),
          if (others.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
              child: Column(
                children: [
                  for (final a in others)
                    ListTile(
                      dense: true,
                      leading: IconTile(icon: awardIcon(a.kind), color: p.gold, size: 34),
                      title: Text(AppStrings.awardLabel(a.kind, title: a.title),
                          style: TextStyle(color: p.muted, fontWeight: FontWeight.w600)),
                      subtitle: Text(
                        AppStrings.awardWinner(
                          team: a.teamId == null ? null : page.teamName(a.teamId),
                          player: a.playerName,
                          note: a.note,
                        ),
                        style: TextStyle(color: p.ink, fontWeight: FontWeight.w800, fontSize: 14.5),
                      ),
                    ),
                ],
              ),
            )
          else
            const SizedBox(height: 16),
        ],
      ),
    );
  }
}

class _FeesCard extends StatelessWidget {
  final Tournament tournament;

  const _FeesCard({required this.tournament});

  @override
  Widget build(BuildContext context) {
    final t = tournament;
    final p = context.palette;
    final info = t.paymentInfo?.trim() ?? '';
    Widget line(String label, String amount, {bool total = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(
            children: [
              Expanded(
                  child: Text(label,
                      style: TextStyle(fontWeight: total ? FontWeight.w800 : FontWeight.w500, color: p.inkSoft))),
              Text(amount, style: TextStyle(fontWeight: FontWeight.w800, fontSize: total ? 16 : 14.5)),
            ],
          ),
        );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            line(AppStrings.entryFee, PriceUtils.nu(t.entryFeeNu)),
            for (final f in t.fees) line(f.optional ? AppStrings.optionalFee(f.name) : f.name, PriceUtils.nu(f.amountNu)),
            if (t.feeRequired) ...[
              const SizedBox(height: 8),
              InfoNote(icon: Icons.verified_outlined, iconColor: p.success, text: AppStrings.feeRequiredNote),
            ],
            if (info.isNotEmpty) ...[
              const SizedBox(height: 10),
              MessageBox(title: AppStrings.howToPay, message: info),
            ],
          ],
        ),
      ),
    );
  }
}

class _AnnouncementCard extends ConsumerWidget {
  final TournamentPage page;
  final TournamentAnnouncement announcement;

  const _AnnouncementCard({required this.page, required this.announcement});

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final ok = await confirm(
      context,
      title: AppStrings.deleteAnnouncementTitle,
      confirmLabel: AppStrings.delete,
      destructive: true,
    );
    if (!ok || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(tournamentRepositoryProvider).deleteAnnouncement(announcement.id);
      ref.invalidate(tournamentPageProvider(page.tournament.id));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(ErrorMessages.from(e))));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = announcement;
    final p = context.palette;
    final body = (a.body ?? '').trim();
    return Card(
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 4, color: p.accent),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    IconTile(icon: Icons.campaign_rounded, size: 36, color: p.accent),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(a.title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                          if (body.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(body, style: TextStyle(color: p.inkSoft, height: 1.45)),
                          ],
                          const SizedBox(height: 6),
                          Text(AppStrings.timeAgo(a.createdAt), style: TextStyle(color: p.muted, fontSize: 12.5)),
                        ],
                      ),
                    ),
                    if (page.canManage)
                      IconButton(
                        tooltip: AppStrings.delete,
                        icon: Icon(Icons.delete_outline_rounded, color: p.muted),
                        onPressed: () => _delete(context, ref),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Every match by day, with a strip to show one day; those without a time last.
class _Fixtures extends _Section {
  final TournamentPage page;

  const _Fixtures({required this.page});

  @override
  List<Widget> items(BuildContext context) => [_FixtureDays(page: page)];
}

class _FixtureDays extends StatefulWidget {
  final TournamentPage page;

  const _FixtureDays({required this.page});

  @override
  State<_FixtureDays> createState() => _FixtureDaysState();
}

class _FixtureDaysState extends State<_FixtureDays> {
  DateTime? _only; // one day; null: all of them

  @override
  Widget build(BuildContext context) {
    final page = widget.page;
    if (page.matches.isEmpty) {
      return const InfoNote(icon: Icons.event_note_outlined, text: AppStrings.noFixturesYet);
    }
    final byDay = <DateTime?, List<TournamentMatch>>{};
    for (final m in page.matches) {
      byDay.putIfAbsent(m.startsAt == null ? null : BhutanTime.dayOf(m.startsAt!), () => []).add(m);
    }
    final days = [for (final d in byDay.keys) if (d != null) d];
    final today = BhutanTime.today();
    final shown = [
      for (final e in byDay.entries)
        if (_only == null || e.key == _only) e,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (days.length > 1) ...[
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ChoiceChip(
                  label: const Text(AppStrings.allDays),
                  selected: _only == null,
                  onSelected: (_) => setState(() => _only = null),
                ),
                for (final d in days) ...[
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: Text(d == today ? AppStrings.today : AppStrings.dayLabel(d)),
                    selected: _only == d,
                    onSelected: (_) => setState(() => _only = d),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 18),
        ],
        for (final MapEntry(key: day, value: matches) in shown) ...[
          DayHeader(
            label: day == null
                ? AppStrings.timeToBeConfirmed
                : day == today
                    ? '${AppStrings.today} · ${AppStrings.dayLabel(day)}'
                    : AppStrings.dayLabel(day),
            count: matches.length,
            today: day == today,
          ),
          const SizedBox(height: 10),
          for (final m in matches) ...[
            MatchTile(
              page: page,
              match: m,
              onTap: () => context.push(Routes.tournamentMatchFor(page.tournament.id, m.id)),
            ),
            const SizedBox(height: 10),
          ],
          const SizedBox(height: 14),
        ],
      ],
    );
  }
}

/// The group tables or the league table, then the knockouts round by round.
class _Tables extends _Section {
  final TournamentPage page;

  const _Tables({required this.page});

  @override
  List<Widget> items(BuildContext context) {
    final t = page.tournament;
    final p = context.palette;
    final knockouts = [for (final m in page.matches) if (m.isKnockout) m]
      ..sort((a, b) => a.round != b.round ? a.round - b.round : TournamentMatch.byTime(a, b));
    final rounds = <String, List<TournamentMatch>>{};
    for (final m in knockouts) {
      rounds.putIfAbsent(page.stageLabel(m), () => []).add(m);
    }
    final children = <Widget>[
      if (t.format == TournamentFormat.league && page.matches.isNotEmpty)
        StandingsTable(page: page, title: AppStrings.leagueTable, rows: page.leagueTable),
      if (t.hasGroups)
        for (final g in page.groups)
          if (g.teamIds.isNotEmpty) ...[
            StandingsTable(
              page: page,
              title: AppStrings.groupName(g.name),
              rows: page.groupTable(g),
              qualify: t.advancePerGroup,
            ),
            const SizedBox(height: 14),
          ],
      if (rounds.isNotEmpty) ...[
        const SizedBox(height: 10),
        const SectionHeader(AppStrings.knockouts),
        const SizedBox(height: 12),
        for (final MapEntry(key: label, value: matches) in rounds.entries) ...[
          Row(
            children: [
              Container(width: 4, height: 18, decoration: BoxDecoration(color: p.brand, borderRadius: BorderRadius.circular(2))),
              const SizedBox(width: 8),
              Text(label, style: TextStyle(color: p.heading, fontWeight: FontWeight.w800, fontSize: 15)),
            ],
          ),
          const SizedBox(height: 10),
          for (final m in matches) ...[
            MatchTile(
              page: page,
              match: m,
              showDay: true,
              onTap: () => context.push(Routes.tournamentMatchFor(t.id, m.id)),
            ),
            const SizedBox(height: 10),
          ],
          const SizedBox(height: 10),
        ],
      ],
    ];
    return children.isEmpty
        ? const [InfoNote(icon: Icons.table_chart_outlined, text: AppStrings.noTablesYet)]
        : children;
  }
}

/// The confirmed teams, two to a row.
class _Teams extends _Section {
  final TournamentPage page;

  const _Teams({required this.page});

  @override
  List<Widget> items(BuildContext context) {
    final teams = page.confirmedTeams;
    if (teams.isEmpty) return const [InfoNote(icon: Icons.groups_outlined, text: AppStrings.noTeamsYet)];
    return [
      LayoutBuilder(
        builder: (context, constraints) {
          final width = (constraints.maxWidth - 12) / 2;
          return Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [for (final team in teams) SizedBox(width: width, child: _TeamCard(page: page, team: team))],
          );
        },
      ),
    ];
  }
}

class _TeamCard extends StatelessWidget {
  final TournamentPage page;
  final TournamentTeam team;

  const _TeamCard({required this.page, required this.team});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final group = page.group(team.groupId);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push(Routes.tournamentTeamFor(page.tournament.id, team.id)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 18, 12, 16),
          child: Column(
            children: [
              TeamLogo(team: team, size: 56),
              const SizedBox(height: 10),
              Text(
                team.name,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
              ),
              const SizedBox(height: 4),
              Text(
                group == null ? AppStrings.matchesCount(page.matchesOf(team.id).length) : AppStrings.groupName(group.name),
                style: TextStyle(color: p.muted, fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Stats extends _Section {
  final TournamentPage page;

  const _Stats({required this.page});

  @override
  List<Widget> items(BuildContext context) {
    final p = context.palette;
    final played = page.matches.where((m) => m.isCompleted).toList();
    if (played.isEmpty) return const [InfoNote(icon: Icons.insights_outlined, text: AppStrings.noStatsYet)];
    final goals = TournamentStats.totalGoals(played);
    final scorers = TournamentStats.topScorers(played).take(10).toList();
    final cards = TournamentStats.playerCards(played).take(10).toList();
    final fair = TournamentStats.fairPlay(played, [for (final t in page.confirmedTeams) t.id]);
    final yellows = cards.fold(0, (sum, c) => sum + c.yellows);
    final reds = cards.fold(0, (sum, c) => sum + c.reds);

    Widget rank(int i) {
      final medal = switch (i) { 0 => p.gold, 1 => medalSilver, 2 => medalBronze, _ => null };
      return Container(
        width: 30,
        height: 30,
        alignment: Alignment.center,
        decoration: BoxDecoration(shape: BoxShape.circle, color: medal ?? p.surfaceSunken),
        child: Text('${i + 1}',
            style: TextStyle(fontWeight: FontWeight.w800, color: medal == null ? p.muted : Colors.white)),
      );
    }

    return [
      Row(
        children: [
          Expanded(child: StatTile(icon: Icons.sports_soccer_rounded, label: AppStrings.matchesPlayed, value: '${played.length}')),
          const SizedBox(width: 10),
          Expanded(child: StatTile(icon: Icons.sports_score_rounded, label: AppStrings.goals, value: '$goals')),
          const SizedBox(width: 10),
          Expanded(
            child: StatTile(
              icon: Icons.trending_up_rounded,
              label: AppStrings.goalsPerMatch,
              value: (goals / played.length).toStringAsFixed(1),
            ),
          ),
        ],
      ),
      const SizedBox(height: Space.section),
      const SectionHeader(AppStrings.topScorers),
      const SizedBox(height: 10),
      Card(
        child: scorers.isEmpty
            ? const ListTile(title: Text(AppStrings.noScorersYet))
            : Column(
                children: [
                  for (final (i, s) in scorers.indexed) ...[
                    if (i > 0) const Divider(indent: 64, endIndent: 16),
                    ListTile(
                      leading: rank(i),
                      title: Text(s.playerName, style: const TextStyle(fontWeight: FontWeight.w800)),
                      subtitle: Text(page.teamName(s.teamId)),
                      trailing: Text('${s.goals}',
                          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 20, color: i == 0 ? p.brand : p.ink)),
                    ),
                  ],
                ],
              ),
      ),
      if (cards.isNotEmpty) ...[
        const SizedBox(height: Space.section),
        SectionHeader(AppStrings.cardsLabel,
            action: Text(AppStrings.cardCount(yellows, reds), style: TextStyle(color: p.muted, fontWeight: FontWeight.w600))),
        const SizedBox(height: 10),
        Card(
          child: Column(
            children: [
              for (final (i, c) in cards.indexed) ...[
                if (i > 0) const Divider(indent: 16, endIndent: 16),
                ListTile(
                  title: Text(c.playerName, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(page.teamName(c.teamId)),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (c.yellows > 0) _CardChip(count: c.yellows, color: p.gold),
                      if (c.reds > 0) ...[
                        const SizedBox(width: 6),
                        _CardChip(count: c.reds, color: p.danger),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
      if (fair.isNotEmpty) ...[
        const SizedBox(height: Space.section),
        const SectionHeader(AppStrings.fairPlay),
        const SizedBox(height: 4),
        Text(AppStrings.fairPlayHint, style: TextStyle(color: p.muted)),
        const SizedBox(height: 10),
        Card(
          child: Column(
            children: [
              for (final (i, f) in fair.indexed) ...[
                if (i > 0) const Divider(indent: 16, endIndent: 16),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  child: Row(
                    children: [
                      rank(i),
                      const SizedBox(width: 12),
                      TeamLogo(team: page.team(f.teamId), size: 36),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              page.teamName(f.teamId),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 4),
                            // The cards as small cards; the words for screen readers.
                            Semantics(
                              label: AppStrings.cardCount(f.yellows, f.reds),
                              excludeSemantics: true,
                              child: f.yellows == 0 && f.reds == 0
                                  ? Text(AppStrings.cardCount(0, 0), style: TextStyle(color: p.muted, fontSize: 13))
                                  : Row(
                                      children: [
                                        if (f.yellows > 0) _CardChip(count: f.yellows, color: p.gold, small: true),
                                        if (f.yellows > 0 && f.reds > 0) const SizedBox(width: 6),
                                        if (f.reds > 0) _CardChip(count: f.reds, color: p.danger, small: true),
                                      ],
                                    ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      _FairPlayScore(cardPoints: f.points, fairest: i == 0),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    ];
  }
}

/// A count of cards on a card-shaped chip ([small]: in a line of text).
class _CardChip extends StatelessWidget {
  final int count;
  final Color color;
  final bool small;

  const _CardChip({required this.count, required this.color, this.small = false});

  @override
  Widget build(BuildContext context) => Container(
        width: small ? 16 : 22,
        height: small ? 21 : 28,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(small ? 3 : 4),
          boxShadow: [BoxShadow(color: color.withValues(alpha: 0.3), blurRadius: 4, offset: const Offset(0, 1.5))],
        ),
        child: Text(
          '$count',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: small ? 11.5 : 14),
        ),
      );
}

/// A team's fair-play score on a pill: green for the fairest, red once cards
/// have cost it points, plain at 0.
class _FairPlayScore extends StatelessWidget {
  final int cardPoints;
  final bool fairest;

  const _FairPlayScore({required this.cardPoints, required this.fairest});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final tone = fairest
        ? p.status(StatusTone.approved)
        : cardPoints > 0
            ? p.status(StatusTone.rejected)
            : p.status(StatusTone.unavailable);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: tone.background,
        borderRadius: BorderRadius.circular(Radii.pill),
        border: Border.all(color: tone.border),
      ),
      child: Text(
        AppStrings.fairPlayScore(cardPoints),
        style: TextStyle(color: tone.foreground, fontWeight: FontWeight.w800, fontSize: 13.5),
      ),
    );
  }
}
