import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/constants/dzongkhags.dart';
import '../../../core/router/route_names.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/error_messages.dart';
import '../../../shared/models/opponent_post.dart';
import '../../../shared/widgets/async_view.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/icon_tile.dart';
import '../../../web/web_card_grid.dart';
import '../../../web/web_widgets.dart';
import '../../auth/data/auth_repository.dart';
import '../../customer/providers/search_providers.dart';
import '../../customer/widgets/dzongkhag_selector.dart';
import '../data/opponent_repository.dart';
import '../providers/booking_providers.dart';
import '../providers/opponent_providers.dart';
import '../widgets/contact_row.dart';
import '../widgets/open_match_widgets.dart';
import '../widgets/opponent_manager_sheets.dart' show opponentIcon;
import '../widgets/sport_icon.dart';
import '../widgets/status_pill.dart';

/// Find a match (everyone, logged in or not)
/// Purpose: Teams that have a ground booked but no one to play, in the
/// chosen area, soonest first; "We'll play" asks the ground's manager to be
/// the opponent. Logged in, 'Your requests' follows each one: waiting, chosen
/// or not.
/// Backend: Reads opponent_wanted and my_opponent_replies;
/// reply_to_opponent_post, withdraw_opponent_reply (supabase/updates.sql, section 19).
/// Done when: A team asks to play, and learns whether it plays.
class FindMatchScreen extends ConsumerStatefulWidget {
  final bool showMine; // open on 'Your requests'

  const FindMatchScreen({super.key, this.showMine = false});

  @override
  ConsumerState<FindMatchScreen> createState() => _FindMatchScreenState();
}

class _FindMatchScreenState extends ConsumerState<FindMatchScreen> {
  late bool _mine = widget.showMine;

  @override
  Widget build(BuildContext context) {
    final loggedIn = ref.watch(authRepositoryProvider).isLoggedIn;
    final mine = _mine && loggedIn;
    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.findMatch)),
      body: SafeArea(
        child: Column(
          children: [
            if (loggedIn)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: WebTabs(
                  child: SegmentedButton<bool>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: false, label: Text(AppStrings.openMatches)),
                      ButtonSegment(value: true, label: Text(AppStrings.yourRequests)),
                    ],
                    selected: {mine},
                    onSelectionChanged: (s) => setState(() => _mine = s.single),
                  ),
                ),
              ),
            Expanded(child: mine ? const _MyRequests() : const _OpenMatches()),
          ],
        ),
      ),
    );
  }
}

/// Open matches in the chosen area, which can be changed here.
class _OpenMatches extends ConsumerWidget {
  const _OpenMatches();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final matches = ref.watch(openMatchesProvider);
    final everywhere = ref.watch(selectedDzongkhagProvider).valueOrNull == kAllDzongkhags;
    final area = Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Text(AppStrings.yourArea,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(color: context.palette.muted)),
          const SizedBox(width: 12),
          const Flexible(child: DzongkhagSelector()),
        ],
      ),
    );
    return AsyncView(
      value: matches,
      onRetry: () => ref.invalidate(openMatchesProvider),
      data: (matches) => RefreshIndicator(
        onRefresh: () => ref.refresh(openMatchesProvider.future),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            area,
            if (matches.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 24),
                child: EmptyState(icon: opponentIcon, message: AppStrings.noOpenMatches(everywhere: everywhere)),
              )
            else
              ...webCards(context, [for (final m in matches) OpenMatchCard(key: ValueKey(m.id), match: m)], gap: 10),
            const SizedBox(height: 16),
            const _PostYourGameCard(),
          ],
        ),
      ),
    );
  }
}

/// A team with a ground booked but no one to play: how to post their game
/// (from My bookings), so other teams ask to play them. Visitors and
/// players without a booking: book a ground first.
class _PostYourGameCard extends ConsumerWidget {
  const _PostYourGameCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final loggedIn = ref.watch(authRepositoryProvider).isLoggedIn;
    final booked = loggedIn && (ref.watch(myBookingsProvider).valueOrNull?.any((b) => b.isUpcoming()) ?? false);
    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        leading: const IconTile(icon: Icons.campaign_outlined, size: 44),
        title: const Text(AppStrings.needAnOpponent, style: TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(booked ? AppStrings.postYourGameHint : AppStrings.bookThenPostHint),
        trailing: Icon(Icons.chevron_right_rounded, color: context.palette.muted),
        onTap: () => context.push(booked ? Routes.myBookings : Routes.grounds),
      ),
    );
  }
}

/// The player's requests to play: those still to come first, then the rest.
class _MyRequests extends ConsumerWidget {
  const _MyRequests();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AsyncView(
      value: ref.watch(myOpponentRepliesProvider),
      onRetry: () => ref.invalidate(myOpponentRepliesProvider),
      data: (replies) {
        final now = DateTime.now();
        final upcoming = [for (final r in replies) if (r.isUpcoming(now)) r]
          ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
        final rest = [for (final r in replies) if (!r.isUpcoming(now)) r];
        final shown = [...upcoming, ...rest];
        return RefreshIndicator(
          onRefresh: () => ref.refresh(myOpponentRepliesProvider.future),
          child: shown.isEmpty
              ? ListView(
                  // Scrollable, so pull-to-refresh still works.
                  children: const [
                    SizedBox(height: 80),
                    EmptyState(icon: opponentIcon, message: AppStrings.noMatchRequests),
                  ],
                )
              : WebCardListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  itemCount: shown.length,
                  itemBuilder: (context, i) => _MyRequestCard(key: ValueKey(shown[i].reply.id), request: shown[i]),
                ),
        );
      },
    );
  }
}

/// One request to play: the match, where it stands, and taking it back (or
/// calling the ground, once chosen).
class _MyRequestCard extends ConsumerStatefulWidget {
  final MyOpponentReply request;

  const _MyRequestCard({super.key, required this.request});

  @override
  ConsumerState<_MyRequestCard> createState() => _MyRequestCardState();
}

class _MyRequestCardState extends ConsumerState<_MyRequestCard> {
  bool _saving = false;

  Future<void> _takeBack() async {
    final request = widget.request;
    final chosen = request.reply.isChosen;
    final ok = await confirm(
      context,
      title: AppStrings.takeBackTitle,
      message: chosen ? AppStrings.takeBackChosenMessage : null,
      confirmLabel: AppStrings.takeBack,
      destructive: true,
    );
    if (!ok || !mounted) return;
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(opponentRepositoryProvider).withdrawReply(request.reply.id);
      invalidateOpponents(ref.invalidate, venueId: request.venueId);
      messenger.hideCurrentSnackBar(); // the news now, not after the last message
      messenger.showSnackBar(const SnackBar(content: Text(AppStrings.takenBack)));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(ErrorMessages.from(e))));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final r = widget.request;
    final over = r.hasStarted();
    final status = r.reply.status;
    final upcoming = r.isUpcoming();
    return Card(
      child: InkWell(
        onTap: () => context.push(Routes.venueDetailsFor(r.venueId)),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  IconTile(icon: sportIcon(r.sport), size: 44),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(AppStrings.teamVersus(r.reply.teamName, r.postTeamName),
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                        const SizedBox(height: 2),
                        Text(AppStrings.bookingTime(r.startsAt, r.endsAt), style: TextStyle(color: p.inkSoft)),
                        Text([r.venueName, if (r.venueLocation.isNotEmpty) r.venueLocation].join(' · '),
                            style: TextStyle(color: p.muted)),
                        const SizedBox(height: 8),
                        StatusPill(
                          label: AppStrings.myReplyStatusLabel(status, postStatus: r.postStatus, over: over),
                          color: switch (status) {
                            OpponentReplyStatus.accepted when !over => p.success,
                            OpponentReplyStatus.pending when !over => p.brand,
                            _ => p.disabled,
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (upcoming) ...[
                const SizedBox(height: 12),
                if (_saving)
                  const Center(child: CircularProgressIndicator())
                else ...[
                  // Chosen: talk to the team they play (or, for a game the
                  // manager set up by phone, the ground).
                  if (r.reply.isChosen && r.teamPhone != null) ...[
                    Text(
                      AppStrings.talkTo(AppStrings.teamAndContact(r.postTeamName, r.teamContact)),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    ContactRow(phone: r.teamPhone!, greeting: AppStrings.matchGreeting),
                    const SizedBox(height: 4),
                  ] else if (r.reply.isChosen && r.venuePhone.isNotEmpty) ...[
                    ContactRow(phone: r.venuePhone),
                    const SizedBox(height: 4),
                  ],
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: TextButton.icon(
                      style: TextButton.styleFrom(foregroundColor: p.danger),
                      icon: const Icon(Icons.undo_rounded),
                      label: const Text(AppStrings.takeBack),
                      onPressed: _takeBack,
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}
