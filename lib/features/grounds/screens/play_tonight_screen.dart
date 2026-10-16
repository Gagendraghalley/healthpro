import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/constants/dzongkhags.dart';
import '../../../core/location/my_position.dart';
import '../../../core/router/route_names.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/bhutan_time.dart';
import '../../../core/utils/error_messages.dart';
import '../../../shared/models/ground.dart';
import '../../../shared/models/ground_booking.dart';
import '../../../shared/models/venue.dart';
import '../../../shared/widgets/async_view.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/error_view.dart';
import '../../../shared/widgets/icon_tile.dart';
import '../../../shared/widgets/loading_view.dart';
import '../../../web/web_card_grid.dart';
import '../../customer/providers/search_providers.dart';
import '../../customer/widgets/dzongkhag_selector.dart';
import '../providers/venue_providers.dart';
import '../widgets/sport_icon.dart';
import 'book_ground_screen.dart';

/// The icon for playing tonight.
const playTonightIcon = Icons.nights_stay_outlined;

/// Play tonight (everyone, logged in or not)
/// Purpose: Every time still free today (or tomorrow) at the grounds in the
/// chosen area, by ground, nearest first once the phone's place is known
/// (else the soonest free first), each with its price; one tap opens the
/// booking form with that time chosen.
/// Backend: free_ground_times (supabase/updates.sql, section 21), and
/// venue_directory for the grounds; booking is book_ground, which checks
/// again that the time is free.
/// Done when: A player who wants to play now finds a free time and books it
/// in two taps.
class PlayTonightScreen extends ConsumerStatefulWidget {
  const PlayTonightScreen({super.key});

  @override
  ConsumerState<PlayTonightScreen> createState() => _PlayTonightScreenState();
}

class _PlayTonightScreenState extends ConsumerState<PlayTonightScreen> {
  bool _tomorrow = false;

  DateTime get _day => BhutanTime.today().add(Duration(days: _tomorrow ? 1 : 0));

  @override
  Widget build(BuildContext context) {
    final day = _day;
    final times = ref.watch(freeTimesProvider(day));
    final everywhere = ref.watch(selectedDzongkhagProvider).valueOrNull == kAllDzongkhags;

    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.playTonight)),
      body: SafeArea(
        child: AsyncView(
          value: times,
          onRetry: () => ref.invalidate(freeTimesProvider(day)),
          data: (times) {
            // The grounds' names and places, loaded with the list of grounds.
            final listed = ref.watch(venuesProvider);
            if (!listed.hasValue) {
              return listed.hasError
                  ? ErrorView(message: ErrorMessages.from(listed.error!), onRetry: () => ref.invalidate(venuesProvider))
                  : const LoadingView();
            }
            final venues = {for (final v in listed.requireValue) v.id: v};
            final here = ref.watch(myPositionProvider).valueOrNull;
            final sport = ref.watch(sportFilterProvider);
            // Only the sports with free times, in the usual order.
            final sports = [for (final s in Sport.all) if (times.any((t) => t.sport == s)) s];
            final shown = [for (final t in times) if ((sport == null || t.sport == sport) && venues.containsKey(t.venueId)) t];

            // By ground, the soonest free first; nearest first once the phone's place is known.
            final byVenue = <String, List<FreeTime>>{};
            for (final t in shown) {
              byVenue.putIfAbsent(t.venueId, () => []).add(t);
            }
            double? distanceTo(Venue v) => switch ((here, v.coordinates)) {
                  (final from?, final to?) => from.distanceKm(to),
                  _ => null,
                };
            final order = byVenue.keys.toList();
            if (here != null) {
              order.sort((a, b) => (distanceTo(venues[a]!) ?? double.infinity)
                  .compareTo(distanceTo(venues[b]!) ?? double.infinity));
            }

            void select(String? choice) => ref.read(sportFilterProvider.notifier).state = choice;

            final children = <Widget>[
              Row(
                children: [
                  Text(AppStrings.yourArea,
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(color: context.palette.muted)),
                  const SizedBox(width: 12),
                  const Flexible(child: DzongkhagSelector()),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text(AppStrings.today),
                    selected: !_tomorrow,
                    onSelected: (_) => setState(() => _tomorrow = false),
                  ),
                  ChoiceChip(
                    label: const Text(AppStrings.tomorrow),
                    selected: _tomorrow,
                    onSelected: (_) => setState(() => _tomorrow = true),
                  ),
                  if (sports.length > 1 || sport != null)
                    for (final s in {...sports, if (sport != null) sport})
                      FilterChip(
                        avatar: Icon(sportIcon(s), size: 18),
                        label: Text(AppStrings.sportLabel(s)),
                        selected: sport == s,
                        onSelected: (_) => select(sport == s ? null : s),
                      ),
                ],
              ),
              const SizedBox(height: 16),
              if (shown.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: EmptyState(
                    icon: playTonightIcon,
                    message: AppStrings.nothingFree(today: !_tomorrow, everywhere: everywhere),
                    actionLabel: _tomorrow ? null : AppStrings.seeTomorrow,
                    onAction: () => setState(() => _tomorrow = true),
                  ),
                )
              else ...[
                Text(AppStrings.freeTimesSummary(shown.length, order.length),
                    style: TextStyle(color: context.palette.inkSoft)),
                const SizedBox(height: 12),
                ...webCards(context, [
                  for (final id in order)
                    _FreeGroundCard(
                      key: ValueKey(id),
                      venue: venues[id]!,
                      times: byVenue[id]!,
                      distanceKm: distanceTo(venues[id]!),
                    ),
                ], gap: 12),
              ],
            ];
            return RefreshIndicator(
              onRefresh: () => Future.wait([
                ref.refresh(freeTimesProvider(day).future),
                ref.refresh(venuesProvider.future),
              ]),
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: children),
            );
          },
        ),
      ),
    );
  }
}

/// One ground's free times: its name, where it is and how far, then each
/// time with its price, a tap from booking. Tapping its name opens its page.
class _FreeGroundCard extends ConsumerWidget {
  final Venue venue;
  final List<FreeTime> times;
  final double? distanceKm;

  const _FreeGroundCard({super.key, required this.venue, required this.times, this.distanceKm});

  /// Opens the booking form with [t] chosen; it checks again that it's free.
  void _book(BuildContext context, WidgetRef ref, FreeTime t) {
    final day = BhutanTime.dayOf(t.start);
    final startHour = BhutanTime.of(t.start).hour;
    ref.read(chosenTimeProvider.notifier).state = (
      groundId: t.groundId,
      day: day,
      slot: TimeSlot(
          weekday: BhutanTime.weekdayOf(day), startHour: startHour, endHour: startHour + t.end.difference(t.start).inHours),
    );
    context.push(Routes.bookGroundFor(t.venueId, t.groundId));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final distance = distanceKm;
    final place = [
      if (venue.location.isNotEmpty) venue.location,
      if (distance != null) AppStrings.distanceAway(distance),
    ].join(' · ');
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: IconTile(icon: sportIcon(times.first.sport), size: 44),
              title: Text(venue.name, style: const TextStyle(fontWeight: FontWeight.w800)),
              subtitle: place.isEmpty ? null : Text(place),
              trailing: Icon(Icons.chevron_right_rounded, color: p.muted),
              onTap: () => context.push(Routes.venueDetailsFor(venue.id)),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final t in times)
                  ActionChip(
                    avatar: Icon(Icons.event_available_rounded, size: 18, color: p.brand),
                    label: Text(AppStrings.freeTimeLabel(
                        BhutanTime.of(t.start).hour,
                        BhutanTime.of(t.start).hour + t.end.difference(t.start).inHours,
                        t.priceNu)),
                    onPressed: () => _book(context, ref, t),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
