import '../../../core/constants/app_constants.dart';

/// Something grounds usually have: its name, kind, the number at which it's
/// running low, and how many a starter set has ([starter]; null: not in it).
/// [sports]: the Sport values it's for (null: every sport).
class CatalogueItem {
  final String name;
  final String category;
  final int? lowAt;
  final int? starter;
  final Set<String>? sports;

  const CatalogueItem(this.name, this.category, {this.lowAt, this.starter, this.sports});

  bool isFor(String? sport) => sports == null || sport == null || sports!.contains(sport);
}

/// What grounds usually have: suggestions while adding an item, and the
/// starter set offered to an empty inventory.
class InventoryCatalogue {
  static const _futsal = {Sport.futsal};
  static const _football = {Sport.football};
  static const _soccer = {Sport.futsal, Sport.football};

  static const items = [
    CatalogueItem('Futsal ball (size 4)', InventoryCategory.ball, lowAt: 2, starter: 6, sports: _futsal),
    CatalogueItem('Football (size 5)', InventoryCategory.ball, lowAt: 2, starter: 6, sports: _football),
    CatalogueItem('Training ball', InventoryCategory.ball, lowAt: 4, starter: 10, sports: _soccer),
    CatalogueItem('Basketball', InventoryCategory.ball, lowAt: 2, starter: 4, sports: {Sport.basketball}),
    CatalogueItem('Shuttlecocks', InventoryCategory.ball, lowAt: 12, starter: 36, sports: {Sport.badminton}),
    CatalogueItem('Bibs, orange', InventoryCategory.bibs, lowAt: 5, starter: 10),
    CatalogueItem('Bibs, green', InventoryCategory.bibs, lowAt: 5, starter: 10),
    CatalogueItem('Goalkeeper gloves', InventoryCategory.bibs, lowAt: 1, sports: _soccer),
    CatalogueItem('Training cones', InventoryCategory.cones, lowAt: 10, starter: 20),
    CatalogueItem('Marker discs', InventoryCategory.cones, lowAt: 10),
    CatalogueItem('Agility ladder', InventoryCategory.cones),
    CatalogueItem('Goal nets', InventoryCategory.goals, lowAt: 1, starter: 2, sports: _soccer),
    CatalogueItem('Corner flags', InventoryCategory.goals, lowAt: 3, starter: 4, sports: _football),
    CatalogueItem('Portable goals', InventoryCategory.goals, sports: _soccer),
    CatalogueItem('First aid kit', InventoryCategory.firstAid, lowAt: 1, starter: 1),
    CatalogueItem('Ice packs', InventoryCategory.firstAid, lowAt: 2, starter: 4),
    CatalogueItem('Cold spray', InventoryCategory.firstAid, lowAt: 1, starter: 2),
    CatalogueItem('Stretcher', InventoryCategory.firstAid),
    CatalogueItem('Ball pump', InventoryCategory.groundCare, lowAt: 1, starter: 1),
    CatalogueItem('Ball needles', InventoryCategory.groundCare, lowAt: 2, starter: 5),
    CatalogueItem('Broom', InventoryCategory.groundCare, lowAt: 1, starter: 2),
    CatalogueItem('Line marking paint', InventoryCategory.groundCare, lowAt: 2, sports: _football),
    CatalogueItem('Lawn mower', InventoryCategory.groundCare, sports: _football),
    CatalogueItem('Whistle', InventoryCategory.other, lowAt: 1, starter: 2),
    CatalogueItem('Stopwatch', InventoryCategory.other),
    CatalogueItem('Scoreboard', InventoryCategory.other),
  ];

  /// A starter set for a ground where [sport] is played (a Sport value).
  static List<CatalogueItem> starterFor(String? sport) =>
      [for (final item in items) if (item.starter != null && item.isFor(sport)) item];

  /// Up to [max] suggestions for what's typed so far ([text]): those whose
  /// name has every word of it, ones for [sport] first; none already in
  /// [taken] (names, any case), and none once it's typed in full.
  static List<CatalogueItem> suggest(String text, {String? sport, Set<String> taken = const {}, int max = 4}) {
    final words = text.toLowerCase().split(RegExp(r'[^a-z0-9]+')).where((w) => w.isNotEmpty).toList();
    if (words.isEmpty) return const [];
    final typed = text.trim().toLowerCase();
    final takenLower = {for (final t in taken) t.toLowerCase()};
    final matches = [
      for (final item in items)
        if (words.every(item.name.toLowerCase().contains) &&
            item.name.toLowerCase() != typed &&
            !takenLower.contains(item.name.toLowerCase()))
          item,
    ]..sort((a, b) => (a.isFor(sport) ? 0 : 1) - (b.isFor(sport) ? 0 : 1));
    return matches.take(max).toList();
  }

  // Words that tell an item's kind, checked in this order: 'ball pump' is
  // ground care, not a ball.
  static const _kindWords = [
    (InventoryCategory.firstAid, ['first aid', 'bandage', 'ice pack', 'spray', 'stretcher', 'plaster', 'medic']),
    (InventoryCategory.groundCare, ['pump', 'needle', 'mower', 'paint', 'broom', 'rake', 'hose', 'brush', 'roller', 'shovel']),
    (InventoryCategory.bibs, ['bib', 'vest', 'pinnie', 'jersey', 'shirt', 'glove']),
    (InventoryCategory.cones, ['cone', 'marker', 'disc', 'disk', 'ladder', 'hurdle', 'pole']),
    (InventoryCategory.goals, ['goal', 'net', 'flag', 'post']),
    (InventoryCategory.ball, ['ball', 'shuttle']),
  ];

  /// The kind an item called [name] most likely is, or null when nothing in
  /// it says.
  static String? guessCategory(String name) {
    final lower = name.toLowerCase();
    if (lower.trim().isEmpty) return null;
    for (final (category, words) in _kindWords) {
      if (words.any(lower.contains)) return category;
    }
    return null;
  }
}
