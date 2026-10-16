import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/route_names.dart';
import '../../core/strings/app_strings.dart';
import '../../core/theme/app_tokens.dart';
import '../../features/grounds/providers/booking_providers.dart';
import '../../features/grounds/providers/opponent_providers.dart';
import '../../features/grounds/providers/venue_providers.dart';
import '../../features/grounds/screens/venue_list_screen.dart';
import '../../features/grounds/widgets/sport_icon.dart';
import '../../features/profile/providers/profile_providers.dart';
import '../../features/tournaments/providers/tournament_providers.dart';
import '../web_strings.dart';
import '../web_widgets.dart';

/// Player's home in a wide browser window, and on the website everyone's
/// but a venue manager's (WebLayout.sportsOnly): the greeting and search,
/// their bookings, the tournaments and the teams needing an opponent at a
/// glance, then every ground near them.
class WebPlayerHome extends ConsumerWidget {
  const WebPlayerHome({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final profile = ref.watch(myProfileProvider).valueOrNull;
    final upcoming = ref.watch(myBookingsProvider).valueOrNull?.where((b) => b.isUpcoming()).length;
    final openCups = ref.watch(tournamentsProvider).valueOrNull?.where((t) => t.registrationOpen()).length;
    final venues = ref.watch(venuesProvider).valueOrNull?.length;
    final openMatches = ref.watch(openMatchesProvider).valueOrNull?.where((m) => !m.isMine).length;

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: () => refreshSportsGrounds(ref),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(Space.lg, 28, Space.lg, 48),
          children: [
            WebReveal(
              child: WebHero(
                title: WebStrings.greeting(DateTime.now(), profile?.fullName),
                subtitle: WebStrings.playerHint,
                child: WebSearchField(
                  hint: AppStrings.searchGrounds,
                  onTap: () => context.push(Routes.searchGrounds),
                ),
              ),
            ),
            const SizedBox(height: Space.lg),
            WebRow(children: [
              WebReveal(
                delay: const Duration(milliseconds: 90),
                child: WebStatTile(
                  icon: Icons.event_available_rounded,
                  color: p.success,
                  label: WebStrings.upcomingBookings,
                  value: '${upcoming ?? '–'}',
                  onTap: () => context.go(Routes.myBookings),
                ),
              ),
              WebReveal(
                delay: const Duration(milliseconds: 150),
                child: WebStatTile(
                  icon: anySportIcon,
                  label: AppStrings.sportsGrounds,
                  value: '${venues ?? '–'}',
                  onTap: () => context.go(Routes.grounds),
                ),
              ),
              WebReveal(
                delay: const Duration(milliseconds: 210),
                child: WebStatTile(
                  icon: Icons.emoji_events_rounded,
                  color: p.gold,
                  label: WebStrings.openTournaments,
                  value: '${openCups ?? '–'}',
                  onTap: () => context.go(Routes.tournaments),
                ),
              ),
              WebReveal(
                delay: const Duration(milliseconds: 270),
                child: WebStatTile(
                  icon: Icons.handshake_rounded,
                  label: AppStrings.findMatch,
                  value: '${openMatches ?? '–'}',
                  onTap: () => context.go(Routes.findMatch),
                ),
              ),
            ]),
            const SizedBox(height: 36),
            const SportsGroundsSection(),
          ],
        ),
      ),
    );
  }
}
