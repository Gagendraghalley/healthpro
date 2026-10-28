import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/router/route_names.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../shared/models/ground_lead.dart';
import '../../../shared/widgets/async_view.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../web/web_card_grid.dart';
import '../../grounds/widgets/status_pill.dart';
import '../providers/admin_providers.dart';

/// Admin (Sports grounds -> Grounds to invite): the grounds found on the web
/// before their managers are on Kuzu Help (scripts/ground_leads.ts), to call
/// and invite to Register your ground. Those not called yet show first, the
/// surest first; the chips show one dzongkhag's (once there are more than
/// one), the others by where the team is with them, and every kind of ground
/// once 'Private grounds only' is off. Tapping one
/// opens it, to call it, note how it went, or put its details right.
class GroundLeadsScreen extends ConsumerStatefulWidget {
  const GroundLeadsScreen({super.key});

  @override
  ConsumerState<GroundLeadsScreen> createState() => _GroundLeadsScreenState();
}

class _GroundLeadsScreenState extends ConsumerState<GroundLeadsScreen> {
  late final _search = TextEditingController(text: ref.read(groundLeadSearchProvider));

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  /// [lead] has [term] in its name, area, address or phone.
  static bool _matches(GroundLead lead, String term) {
    final t = term.trim().toLowerCase();
    if (t.isEmpty) return true;
    final digits = t.replaceAll(RegExp(r'[^0-9]'), '');
    return [lead.name, lead.town, lead.address].any((s) => (s ?? '').toLowerCase().contains(t)) ||
        (digits.length >= 3 && (lead.phone ?? '').contains(digits));
  }

  /// The surest first (worth calling first), then by name.
  static int _surestFirst(GroundLead a, GroundLead b) {
    int rank(GroundLead l) => switch (l.confidence) {
          GroundLeadConfidence.high => 0,
          GroundLeadConfidence.medium => 1,
          _ => 2,
        };
    final byRank = rank(a).compareTo(rank(b));
    return byRank != 0 ? byRank : a.name.toLowerCase().compareTo(b.name.toLowerCase());
  }

  @override
  Widget build(BuildContext context) {
    final status = ref.watch(groundLeadStatusFilterProvider);
    final dzongkhag = ref.watch(groundLeadDzongkhagProvider);
    final businessesOnly = ref.watch(groundLeadBusinessesOnlyProvider);
    final term = ref.watch(groundLeadSearchProvider);

    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.groundLeads)),
      // One the research missed.
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add_rounded),
        label: const Text(AppStrings.addGroundLead),
        onPressed: () => context.push(Routes.addGroundLead),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: TextField(
                controller: _search,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: AppStrings.searchGroundLeads,
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.clear),
                    tooltip: AppStrings.cancel,
                    onPressed: () {
                      _search.clear();
                      ref.read(groundLeadSearchProvider.notifier).state = '';
                    },
                  ),
                ),
                // They're all here already, so the list follows as it's typed.
                onChanged: (text) => ref.read(groundLeadSearchProvider.notifier).state = text,
              ),
            ),
            Expanded(
              child: AsyncView(
                value: ref.watch(groundLeadsProvider),
                onRetry: () => ref.invalidate(groundLeadsProvider),
                data: (all) {
                  final dzongkhags = {for (final l in all) l.dzongkhag}.where((d) => d.isNotEmpty).toList()..sort();
                  final searched = all
                      .where((l) => !businessesOnly || l.kind == GroundLeadKind.business)
                      .where((l) => _matches(l, term))
                      .toList();
                  final candidates = searched.where((l) => dzongkhag == null || l.dzongkhag == dzongkhag).toList();
                  int count(String s) => candidates.where((l) => l.status == s).length;
                  // What each dzongkhag's chip would show, with the status chosen.
                  int countIn(String? d) =>
                      searched.where((l) => (d == null || l.dzongkhag == d) && (status == null || l.status == status)).length;
                  final shown = candidates.where((l) => status == null || l.status == status).toList()
                    ..sort(_surestFirst);
                  void show(String? s) => ref.read(groundLeadStatusFilterProvider.notifier).state = s;

                  return Column(
                    children: [
                      if (dzongkhags.length > 1)
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                          child: Row(
                            children: [
                              for (final d in <String?>[null, ...dzongkhags]) ...[
                                ChoiceChip(
                                  label: Text('${d ?? AppStrings.allDzongkhags} (${countIn(d)})'),
                                  selected: dzongkhag == d,
                                  onSelected: (_) => ref.read(groundLeadDzongkhagProvider.notifier).state = d,
                                ),
                                const SizedBox(width: 8),
                              ],
                            ],
                          ),
                        ),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                        child: Row(
                          children: [
                            FilterChip(
                              label: const Text(AppStrings.privateGroundsOnly),
                              selected: businessesOnly,
                              onSelected: (on) => ref.read(groundLeadBusinessesOnlyProvider.notifier).state = on,
                            ),
                            const SizedBox(width: 8),
                            for (final s in GroundLeadStatus.all) ...[
                              ChoiceChip(
                                label: Text('${AppStrings.groundLeadStatusLabel(s)} (${count(s)})'),
                                selected: status == s,
                                onSelected: (_) => show(s),
                              ),
                              const SizedBox(width: 8),
                            ],
                            ChoiceChip(
                              label: Text('${AppStrings.allStatuses} (${candidates.length})'),
                              selected: status == null,
                              onSelected: (_) => show(null),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: RefreshIndicator(
                          onRefresh: () => ref.refresh(groundLeadsProvider.future),
                          child: shown.isEmpty
                              ? ListView(
                                  // Scrollable, so pull-to-refresh still works.
                                  children: [
                                    const SizedBox(height: 120),
                                    EmptyState(
                                      icon: Icons.travel_explore_outlined,
                                      message: all.isEmpty ? AppStrings.noGroundLeads : AppStrings.noGroundLeadsHere,
                                    ),
                                  ],
                                )
                              : WebCardListView(
                                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                                  itemCount: shown.length,
                                  itemBuilder: (context, i) => _LeadCard(lead: shown[i]),
                                ),
                        ),
                      ),
                    ],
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

class _LeadCard extends StatelessWidget {
  final GroundLead lead;

  const _LeadCard({required this.lead});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final about = [
      lead.location,
      if (lead.sports.isNotEmpty) lead.sports.map(AppStrings.sportLabel).join(', '),
    ].where((s) => s.isNotEmpty).join(' · ');
    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        title: Text(lead.name, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (about.isNotEmpty) Text(about),
            Text(lead.phone ?? AppStrings.noLeadPhone, style: TextStyle(color: lead.phone == null ? p.muted : null)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                GroundLeadStatusPill(status: lead.status),
                if (lead.kind != GroundLeadKind.business)
                  Text(AppStrings.groundLeadKindLabel(lead.kind), style: TextStyle(color: p.muted)),
                if (lead.isUnconfirmed) Text(AppStrings.unconfirmed, style: TextStyle(color: p.muted)),
              ],
            ),
          ],
        ),
        trailing: Icon(Icons.chevron_right_rounded, color: p.muted),
        onTap: () => context.push(Routes.groundLeadFor(lead.id)),
      ),
    );
  }
}

/// Where the team is with a ground to invite: to call, called, interested,
/// joined, said no, or wrong.
class GroundLeadStatusPill extends StatelessWidget {
  final String status; // a GroundLeadStatus value

  const GroundLeadStatusPill({super.key, required this.status});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return StatusPill(
      label: AppStrings.groundLeadStatusLabel(status),
      color: switch (status) {
        GroundLeadStatus.interested || GroundLeadStatus.joined => p.success,
        GroundLeadStatus.declined => p.danger,
        GroundLeadStatus.wrong => p.muted,
        GroundLeadStatus.called => p.brand,
        _ => p.status(StatusTone.pending).foreground,
      },
    );
  }
}
