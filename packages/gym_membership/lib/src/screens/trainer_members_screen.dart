import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:health_pro_core/health_pro_core.dart';

import '../data/coaching.dart';
import '../gym_routes.dart';
import '../widgets/coaching_widgets.dart';
import '../widgets/gym_widgets.dart';

/// A trainer's members, gym by gym: their package, latest weight and plans;
/// each opens to their progress and plans, by its key too: 1 to 9 for those
/// shown of the first gym, with Shift for the second.
class TrainerMembersScreen extends ConsumerStatefulWidget {
  const TrainerMembersScreen({super.key});

  @override
  ConsumerState<TrainerMembersScreen> createState() => _TrainerMembersScreenState();
}

class _TrainerMembersScreenState extends ConsumerState<TrainerMembersScreen> {
  final _search = TextEditingController();
  final _searchFocus = FocusNode();

  @override
  void dispose() {
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  /// By name, member code or phone, however the number is spaced.
  bool _matches(TrainerMember m) {
    final q = _search.text.trim().toLowerCase();
    final number = q.replaceAll(RegExp(r'[\s+-]'), '');
    return m.fullName.toLowerCase().contains(q) ||
        m.code.toLowerCase().contains(q) ||
        (number.isNotEmpty && m.phone.replaceAll(RegExp(r'[\s+-]'), '').contains(number));
  }

  @override
  Widget build(BuildContext context) {
    return AppPage(
      title: 'My members',
      body: AsyncValueView<List<TrainerMember>>(
        value: ref.watch(trainerMembersProvider),
        onRetry: () => ref.invalidate(trainerMembersProvider),
        data: (members) {
          if (members.isEmpty) {
            return const EmptyState(
              icon: Icons.groups_outlined,
              title: 'No members yet',
              message: 'Members choose you as their trainer on My service, or the front desk gives you to them. '
                  'They show here, with their progress and plans.',
            );
          }
          final today = BhutanTime.today();
          final gyms = <String, List<TrainerMember>>{};
          for (final m in members.where(_matches)) {
            gyms.putIfAbsent(m.venueName, () => []).add(m);
          }
          final brand = context.brand;
          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(trainerMembersProvider),
            child: ListView(
              // The second gym is there from the start: its keys work from the top.
              cacheExtent: 5000,
              padding: pagePadding(context),
              children: [
                Text('${members.length} ${members.length == 1 ? 'member' : 'members'} you train: record their progress and '
                    'give them workout and diet plans.', style: TextStyle(color: brand.muted)),
                const SizedBox(height: 14),
                PageShortcuts(
                  group: PageShortcuts.ownPage,
                  shortcuts: [PageShortcut(gymFindKey, 'Find a member', _searchFocus.requestFocus)],
                  child: PosFinder(
                    search: _search,
                    hint: 'Name, member code or phone',
                    focus: _searchFocus,
                    shortcut: gymFindKey.label,
                    onSearch: () => setState(() {}),
                    tabs: const [],
                  ),
                ),
                if (gyms.isEmpty)
                  EmptyState(
                    icon: Icons.search_off_rounded,
                    title: 'No member found',
                    message: 'None of your members matches "${_search.text.trim()}".',
                    actionLabel: 'Clear the search',
                    onAction: () => setState(_search.clear),
                  ),
                for (final (g, gym) in gyms.entries.indexed) ...[
                  SectionTitle(gym.key),
                  SectionCard(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: PagedList(
                      key: ValueKey(gym.key),
                      items: gym.value.indexed.toList(),
                      builder: (context, page) {
                        ShortcutKeys? keysAt(int row) => g > 1 ? null : TabKeys.keysAt(row, second: g == 1);
                        void open(TrainerMember m) => context.push(GymRoutes.trainerMemberFor(m.gymMemberId));
                        return PageShortcuts(
                          group: PageShortcuts.ownPage,
                          shortcuts: [
                            for (final (row, (_, m)) in page.indexed)
                              if (keysAt(row) case final keys?) PageShortcut(keys, 'Open ${m.fullName}', () => open(m)),
                          ],
                          child: Column(
                            children: [
                              for (final (row, (i, m)) in page.indexed)
                                SerialRow(serial: i + 1, child: ListTile(
                                  onTap: () => open(m),
                                  leading: CircleAvatar(
                                    backgroundColor: brand.highlight.withValues(alpha: 0.12),
                                    child: Text(m.fullName.characters.first.toUpperCase(),
                                        style: TextStyle(color: brand.readable(brand.highlight), fontWeight: FontWeight.w800)),
                                  ),
                                  title: Text(m.fullName, style: const TextStyle(fontWeight: FontWeight.w700)),
                                  subtitle: Text([
                                    m.code,
                                    m.paidUntil == null || m.paidUntil!.isBefore(today)
                                        ? 'no package now'
                                        : 'until ${formatShortDate(m.paidUntil!)}',
                                    if (m.latestWeight != null) kgText(m.latestWeight!),
                                    m.activePlans == 0 ? 'no plan' : '${m.activePlans} ${m.activePlans == 1 ? 'plan' : 'plans'}',
                                  ].join(' · ')),
                                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                                    if (keysAt(row) case final keys?) ShortcutHint(keys.label),
                                    const SizedBox(width: 8),
                                    Icon(Icons.chevron_right_rounded, color: brand.muted),
                                  ]),
                                )),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

/// One of a trainer's members: how to reach them, their progress and their
/// plans, which the trainer records and writes.
class TrainerMemberScreen extends ConsumerWidget {
  final String gymMemberId;

  const TrainerMemberScreen({super.key, required this.gymMemberId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AsyncValueView<List<TrainerMember>>(
      value: ref.watch(trainerMembersProvider),
      onRetry: () => ref.invalidate(trainerMembersProvider),
      data: (members) {
        final m = members.where((x) => x.gymMemberId == gymMemberId).firstOrNull;
        if (m == null) {
          return const AppPage(
            title: 'Member',
            body: EmptyState(
              icon: Icons.person_off_outlined,
              title: 'You don\'t train this member now',
              message: 'They may have chosen another trainer.',
            ),
          );
        }
        final brand = context.brand;
        return AppPage(
          title: m.fullName,
          body: ListView(
            // All of it is there from the start: its keys work from the top.
            cacheExtent: 5000,
            padding: pagePadding(context),
            children: [
              SectionCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(m.fullName, style: context.text.headlineSmall),
                    Text('${m.code} · ${m.venueName} · yours since ${formatShortDate(BhutanTime.toBhutan(m.since))}',
                        style: TextStyle(color: brand.muted)),
                    const SizedBox(height: 12),
                    PageShortcuts(
                      group: PageShortcuts.ownPage,
                      shortcuts: [
                        PageShortcut(gymCallKey, 'Call', () => callPhone(context, m.phone)),
                        PageShortcut(WindowKeys.whatsApp, 'WhatsApp', () => openWhatsApp(context, m.phone)),
                      ],
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          OutlinedButton.icon(
                            onPressed: () => callPhone(context, m.phone),
                            icon: const Icon(Icons.call_outlined),
                            label: ShortcutLabel(m.phone, gymCallKey.label),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => openWhatsApp(context, m.phone),
                            icon: const Icon(Icons.chat_outlined),
                            label: ShortcutLabel('WhatsApp', WindowKeys.whatsApp.label),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SectionTitle('Progress'),
              MemberProgress(gymMemberId: m.gymMemberId, coach: true),
              const SectionTitle('Workout & diet plans'),
              MemberPlans(gymMemberId: m.gymMemberId, venueId: m.venueId, coach: true),
            ],
          ),
        );
      },
    );
  }
}
