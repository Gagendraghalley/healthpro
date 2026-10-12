import 'dart:math';

/// A team in the draw, with its seed (1 = the strongest) if it has one.
typedef DrawTeam = ({String id, int? seed});

/// The draw, made on the manager's phone and then saved (save_groups).
class TournamentDraw {
  /// 'A', 'B' ... 'Z'.
  static String groupName(int index) => String.fromCharCode(65 + index % 26);

  /// [teams] into [groupCount] groups: seeded teams first, by seed, one per
  /// group in turn (seed 1 in A, 2 in B...); then the others at random, each
  /// into a group with the fewest teams, so groups differ by one at most.
  /// Each group lists its seeded teams first.
  static List<List<String>> groups(List<DrawTeam> teams, int groupCount, {Random? random}) {
    final rng = random ?? Random();
    final count = groupCount.clamp(1, teams.isEmpty ? 1 : teams.length);
    final groups = [for (var i = 0; i < count; i++) <String>[]];
    final seeded = [for (final t in teams) if (t.seed != null) t]..sort((a, b) => a.seed!.compareTo(b.seed!));
    final others = [for (final t in teams) if (t.seed == null) t.id]..shuffle(rng);
    for (final (i, t) in seeded.indexed) {
      groups[i % count].add(t.id);
    }
    for (final id in others) {
      final fewest = groups.map((g) => g.length).reduce(min);
      final open = [for (final (i, g) in groups.indexed) if (g.length == fewest) i];
      groups[open[rng.nextInt(open.length)]].add(id);
    }
    return groups;
  }

  /// The order of a knockout bracket: seeded teams by seed, then the others
  /// at random.
  static List<String> knockoutOrder(List<DrawTeam> teams, {Random? random}) {
    final seeded = [for (final t in teams) if (t.seed != null) t]..sort((a, b) => a.seed!.compareTo(b.seed!));
    final others = [for (final t in teams) if (t.seed == null) t.id]..shuffle(random ?? Random());
    return [for (final t in seeded) t.id, ...others];
  }
}
