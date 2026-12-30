part of 'gym_welcome_page.dart';

// What's behind each count under the search: the count is the summary, a tap
// opens all of it, and where the count used to lead (every place, the areas,
// the services) is its details' button. Only what the page shows anyway:
// verified places, their kind, dzongkhag and area.

/// Closes the details, then [then] (after the frame, so the page is back).
void _closeThen(BuildContext context, VoidCallback then) {
  Navigator.pop(context);
  WidgetsBinding.instance.addPostFrameCallback((_) => then());
}

/// Closes the details and opens [route].
void _closeTo(BuildContext context, String route) {
  final router = GoRouter.of(context);
  Navigator.pop(context);
  router.push(route);
}

/// [items] counted by [key], the most first (A to Z when even).
List<(String, int)> _tally<T>(Iterable<T> items, String Function(T) key) {
  final counts = <String, int>{};
  for (final item in items) {
    counts[key(item)] = (counts[key(item)] ?? 0) + 1;
  }
  return [for (final e in counts.entries) (e.key, e.value)]
    ..sort((a, b) => a.$2 != b.$2 ? b.$2.compareTo(a.$2) : a.$1.compareTo(b.$1));
}

/// 'Babesa, Motithang and 2 more'; null when [names] is empty.
String? _some(List<String> names, {String lead = ''}) => names.isEmpty
    ? null
    : '$lead${names.take(3).join(', ')}${names.length > 3 ? ' and ${names.length - 3} more' : ''}';

/// The name of a place's kind (its Service type), else its key in words.
String _kindName(_Place p) => p.kind?.name ?? '${p.venue.type[0].toUpperCase()}${p.venue.type.substring(1)}';

/// How many places, dzongkhags and kinds of service: the same three facts
/// atop each count's details.
DetailFacts _placeFacts(List<_Place> places) => DetailFacts([
      ('${places.length}', places.length == 1 ? 'Verified place' : 'Verified places'),
      ('${{for (final p in places) p.dzongkhag}.length}', 'Dzongkhags'),
      ('${{for (final p in places) p.venue.type}.length}', 'Kinds of service'),
    ]);

/// A soft tile with a kind's icon, before a row.
Widget _kindTile(BuildContext context, IconData icon) {
  final brand = context.brand;
  return Container(
    width: 34,
    height: 34,
    decoration: BoxDecoration(color: brand.surfaceAlt, borderRadius: BorderRadius.circular(10)),
    child: Icon(icon, size: 18, color: brand.muted),
  );
}

/// A place: its kind and area, its price; opens its page.
DetailRow _placeRow(BuildContext context, _Place p, {String? note}) => DetailRow(
      leading: _kindTile(context, p.kind?.iconData ?? Icons.spa_rounded),
      title: p.name,
      subtitle: [_kindName(p), if (p.area == p.dzongkhag) p.dzongkhag else '${p.area}, ${p.dzongkhag}', if (note != null) note].join(' · '),
      value: p.priceText,
      onTap: () => _closeTo(context, GymRoutes.gymFor(p.id)),
    );

/// Verified places only: how a place comes to be here, what there is, and
/// the newest.
class _VerifiedDetails extends StatelessWidget {
  final List<_Place> places;
  final VoidCallback onEvery;

  const _VerifiedDetails({required this.places, required this.onEvery});

  @override
  Widget build(BuildContext context) {
    final newest = [...places]..sort((a, b) => b.venue.createdAt.compareTo(a.venue.createdAt));
    final green = themeTone(context, BrandColors.green);
    return DetailsDialog(
      icon: Icons.verified_user_rounded,
      color: BrandColors.green,
      title: 'Verified places only',
      subtitle: 'Every place is checked by the Health Pro team before it shows',
      actions: [FilledButton(onPressed: () => _closeThen(context, onEvery), child: const Text('See every one'))],
      children: [
        _placeFacts(places),
        const DetailHeading('How a place comes to be here'),
        DetailNote(icon: Icons.storefront_rounded, text: 'The organisation registers itself and its branches on Health Pro.', color: green),
        DetailNote(
          icon: Icons.fact_check_rounded,
          text: 'The Health Pro team checks it. Until they approve it, only its own staff can see it.',
          color: green,
        ),
        DetailNote(
          icon: Icons.verified_rounded,
          text: 'Once approved, it shows here, on the map and in Find services.',
          color: green,
        ),
        if (newest.isNotEmpty) ...[
          const DetailHeading('The newest on Health Pro', trailing: 'Latest first'),
          DetailRows([
            for (final p in newest.take(5)) _placeRow(context, p, note: 'joined ${formatShortDate(BhutanTime.toBhutan(p.venue.createdAt))}'),
          ]),
        ],
      ],
    );
  }
}

/// Organisations: every verified place by its kind, then each, A to Z.
class _OrganisationsDetails extends StatelessWidget {
  final List<_Place> places;
  final VoidCallback onEvery;

  const _OrganisationsDetails({required this.places, required this.onEvery});

  @override
  Widget build(BuildContext context) {
    final green = themeTone(context, BrandColors.green);
    final icons = {for (final p in places) _kindName(p): p.kind?.iconData ?? Icons.spa_rounded};
    final byName = [...places]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return DetailsDialog(
      icon: Icons.groups_rounded,
      color: BrandColors.green,
      title: 'Organisations',
      subtitle: 'Every verified place on Health Pro',
      actions: [FilledButton(onPressed: () => _closeThen(context, onEvery), child: const Text('See every one'))],
      children: [
        _placeFacts(places),
        const DetailHeading('By kind of service'),
        for (final (kind, n) in _tally(places, _kindName))
          DetailShare(
            icon: icons[kind]!,
            label: kind,
            value: detailCount(n, 'place'),
            share: DetailShare.of(n, places.length),
            color: green,
            percent: false,
          ),
        DetailHeading('Every organisation', trailing: 'A to Z'),
        DetailRows([for (final p in byName) _placeRow(context, p)]),
      ],
    );
  }
}

/// Dzongkhags: the places in each and their areas, the most first; a tap goes
/// to that dzongkhag on the map.
class _DzongkhagsDetails extends StatelessWidget {
  final List<_Place> places;
  final ValueChanged<ServicesArea> onArea;
  final VoidCallback onAreas;

  const _DzongkhagsDetails({required this.places, required this.onArea, required this.onAreas});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final towns = {for (final p in places) if (venueArea(p.venue) case final town?) '${p.dzongkhag}/$town'}.length;
    return DetailsDialog(
      icon: Icons.place_rounded,
      color: BrandColors.blue,
      title: 'Dzongkhags',
      subtitle: 'Where the verified places are',
      actions: [FilledButton(onPressed: () => _closeThen(context, onAreas), child: const Text('Choose a dzongkhag or area'))],
      children: [
        _placeFacts(places),
        if (towns > 0) DetailNote(icon: Icons.location_city_rounded, text: 'In ${detailCount(towns, 'town or area', 'towns and areas')}.', color: brand.muted),
        const DetailHeading('Places in each dzongkhag', trailing: 'Most first'),
        DetailRows([
          for (final (dzongkhag, n) in _tally(places, (p) => p.dzongkhag))
            DetailRow(
              leading: _kindTile(context, Icons.place_outlined),
              title: dzongkhag,
              subtitle: _some(
                ({for (final p in places) if (p.dzongkhag == dzongkhag) if (venueArea(p.venue) case final town?) town}.toList()..sort()),
              ),
              value: detailCount(n, 'place'),
              onTap: () => _closeThen(context, () => onArea((dzongkhag: dzongkhag, town: null))),
            ),
        ]),
      ],
    );
  }
}

/// Kinds of service: each kind and where it is, the most places first; a tap
/// finds that kind.
class _KindsDetails extends StatelessWidget {
  final List<_Place> places;
  final VoidCallback onExplore;

  const _KindsDetails({required this.places, required this.onExplore});

  @override
  Widget build(BuildContext context) {
    final first = <String, _Place>{for (final p in places.reversed) _kindName(p): p};
    return DetailsDialog(
      icon: Icons.spa_rounded,
      color: BrandColors.green,
      title: 'Kinds of service',
      subtitle: 'What you can find on Health Pro',
      actions: [FilledButton(onPressed: () => _closeThen(context, onExplore), child: const Text('Explore the services'))],
      children: [
        _placeFacts(places),
        const DetailHeading('Each kind', trailing: 'Most places first'),
        DetailRows([
          for (final (kind, n) in _tally(places, _kindName))
            DetailRow(
              leading: _kindTile(context, first[kind]!.kind?.iconData ?? Icons.spa_rounded),
              title: kind,
              subtitle: _some([for (final (d, _) in _tally(places.where((p) => _kindName(p) == kind), (p) => p.dzongkhag)) d], lead: 'In '),
              value: detailCount(n, 'place'),
              onTap: () => _closeTo(context, '${GymRoutes.gyms}?type=${first[kind]!.venue.type}'),
            ),
        ]),
      ],
    );
  }
}
