import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../shared/models/opponent_post.dart';
import '../../../shared/widgets/app_sheet.dart';
import '../../../shared/widgets/async_view.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/icon_tile.dart';
import '../../../shared/widgets/info_note.dart';
import '../../../shared/widgets/section_header.dart';
import '../../../web/web_card_grid.dart';
import '../../../web/web_widgets.dart';
import '../providers/opponent_providers.dart';
import '../providers/venue_providers.dart';
import '../widgets/opponent_manager_sheets.dart';

/// Opponents (a ground's manager, and admins)
/// Purpose: Teams that have the ground but no one to play: the ones that
/// asked for an opponent (to post or turn down), the games looking for one
/// (with the teams that asked to play), and those matched; posting another.
/// Backend: Reads opponent_posts and opponent_replies; post_opponent_wanted,
/// publish_opponent_post, choose_opponent, set_opponent,
/// reopen_opponent_post, close_opponent_post (supabase/updates.sql, section 19).
/// Done when: A team with no opponent is matched with one, and both are told.
class OpponentsScreen extends ConsumerStatefulWidget {
  final String venueId;

  const OpponentsScreen({super.key, required this.venueId});

  @override
  ConsumerState<OpponentsScreen> createState() => _OpponentsScreenState();
}

class _OpponentsScreenState extends ConsumerState<OpponentsScreen> {
  bool _upcoming = true;

  @override
  Widget build(BuildContext context) {
    final posts = ref.watch(venueOpponentPostsProvider(widget.venueId));
    final ground = ref.watch(venueDetailsProvider(widget.venueId)).valueOrNull?.grounds.firstOrNull;

    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.opponents)),
      floatingActionButton: ground == null
          ? null
          : FloatingActionButton.extended(
              icon: const Icon(opponentIcon),
              label: const Text(AppStrings.findOpponent),
              onPressed: () => showAppSheet<void>(
                context: context,
                showDragHandle: true,
                isScrollControlled: true,
                useSafeArea: true,
                builder: (_) => FindOpponentSheet(venueId: widget.venueId, ground: ground),
              ),
            ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: WebTabs(
                child: SegmentedButton<bool>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: true, label: Text(AppStrings.upcoming)),
                    ButtonSegment(value: false, label: Text(AppStrings.past)),
                  ],
                  selected: {_upcoming},
                  onSelectionChanged: (s) => setState(() => _upcoming = s.single),
                ),
              ),
            ),
            Expanded(
              child: AsyncView(
                value: posts,
                onRetry: () => ref.invalidate(venueOpponentPostsProvider(widget.venueId)),
                data: (posts) {
                  final now = DateTime.now();
                  final upcoming = [for (final p in posts) if (p.isUpcoming(now)) p];
                  // The past: latest first.
                  final past = [for (final p in posts.reversed) if (!p.isUpcoming(now)) p];
                  List<Widget> section(String title, String status) {
                    final shown = [for (final p in upcoming) if (p.status == status) p];
                    if (shown.isEmpty) return const [];
                    return [
                      const SizedBox(height: 16),
                      SectionHeader(title),
                      const SizedBox(height: 8),
                      ...webCards(context, [
                        for (final p in shown) _PostTile(key: ValueKey(p.id), venueId: widget.venueId, post: p),
                      ], gap: 8),
                    ];
                  }

                  final shown = _upcoming ? upcoming : past;
                  final children = <Widget>[
                    const InfoNote(icon: opponentIcon, text: AppStrings.opponentsInfo),
                    if (shown.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 24),
                        child: EmptyState(icon: opponentIcon, message: AppStrings.noOpponentPosts(upcoming: _upcoming)),
                      )
                    else if (_upcoming) ...[
                      ...section(AppStrings.teamsAsking, OpponentStatus.requested),
                      ...section(AppStrings.lookingForOpponent, OpponentStatus.open),
                      ...section(AppStrings.matchedGames, OpponentStatus.matched),
                    ] else ...[
                      const SizedBox(height: 16),
                      ...webCards(context, [
                        for (final p in past) _PostTile(key: ValueKey(p.id), venueId: widget.venueId, post: p),
                      ], gap: 8),
                    ],
                  ];
                  return RefreshIndicator(
                    onRefresh: () => ref.refresh(venueOpponentPostsProvider(widget.venueId).future),
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 96), // room for the add button
                      children: children,
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One search: the team (and its opponent, once matched), when, where it
/// stands and how many teams wait for an answer. Tap it for the rest.
class _PostTile extends StatelessWidget {
  final String venueId;
  final OpponentPost post;

  const _PostTile({super.key, required this.venueId, required this.post});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final urgent = post.needsManager();
    final muted = TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 13.5);
    return Card(
      color: urgent ? p.highlight : null,
      shape: urgent
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: p.accent.withValues(alpha: 0.35)),
            )
          : null,
      child: ListTile(
        contentPadding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
        leading: Badge(
          isLabelVisible: post.isOpen && post.waitingCount > 0 && post.isUpcoming(),
          label: Text('${post.waitingCount}'),
          child: const IconTile(icon: opponentIcon, size: 48),
        ),
        title: Text(
          post.isMatched && post.opponentTeam != null
              ? AppStrings.teamVersus(post.teamName, post.opponentTeam!)
              : post.teamName,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 2),
            Text(AppStrings.bookingTime(post.startsAt, post.endsAt), style: TextStyle(color: p.inkSoft)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                OpponentStatusPill(post: post),
                if (post.isOpen && post.isUpcoming()) Text(AppStrings.teamsWantToPlay(post.waitingCount), style: muted),
                if (post.isRequested && post.isUpcoming()) Text(AppStrings.askedInApp, style: muted),
              ],
            ),
          ],
        ),
        trailing: Icon(Icons.chevron_right_rounded, color: p.muted),
        onTap: () => showOpponentPost(context, venueId, post),
      ),
    );
  }
}
