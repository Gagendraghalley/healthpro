import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/dzongkhags.dart';
import '../../../core/router/route_names.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../shared/widgets/async_view.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/worker_card.dart';
import '../../../web/web_card_grid.dart';
import '../../../web/web_layout.dart';
import '../data/directory_repository.dart';
import '../providers/search_providers.dart';
import '../widgets/dzongkhag_selector.dart';
import '../widgets/sort_selector.dart';

/// C2 Worker list
/// Purpose: Show approved workers for a service and location.
/// Layout: where, the order, and 'Available now' as one row of pills; how
/// many workers match; then their cards, the trust signals on each.
/// Backend: worker_services for the category, then worker_directory by dzongkhag.
/// Done when: Only approved workers appear (admins also see ones awaiting approval).
class WorkerListScreen extends ConsumerWidget {
  const WorkerListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final category = ref.watch(selectedCategoryProvider);
    final availableOnly = ref.watch(availableOnlyProvider);
    final results = ref.watch(workerSearchProvider).whenData((results) =>
        availableOnly ? results.where((r) => r.worker.isAvailable).toList() : results);
    final everywhere = ref.watch(selectedDzongkhagProvider).valueOrNull == kAllDzongkhags;
    final service = category?.name ?? '';
    final p = context.palette;

    return Scaffold(
      appBar: AppBar(title: Text(category?.name ?? '')),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.md, Space.xxs, Space.md, Space.sm),
              child: Wrap(
                spacing: Space.xs,
                runSpacing: Space.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const DzongkhagSelector(),
                  const SortSelector(),
                  FilterChip(
                    // The green dot of the 'Available' badge on the cards; a tick once on.
                    avatar: availableOnly
                        ? null
                        : Icon(Icons.circle, size: 10, color: p.status(StatusTone.available).foreground),
                    label: const Text(AppStrings.availableNow),
                    selected: availableOnly,
                    onSelected: (on) => ref.read(availableOnlyProvider.notifier).state = on,
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: p.line),
            Expanded(
              child: AsyncView(
                value: results,
                onRetry: () => ref.invalidate(workerSearchProvider),
                data: (results) => RefreshIndicator(
                  onRefresh: () => ref.refresh(workerSearchProvider.future),
                  child: results.isEmpty
                      // Scrollable, so pull-to-refresh still works.
                      ? LayoutBuilder(
                          builder: (context, constraints) => SingleChildScrollView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            child: SizedBox(
                              height: constraints.maxHeight,
                              child: EmptyState(
                                icon: Icons.person_search_outlined,
                                message: availableOnly
                                    ? AppStrings.noneAvailableNow(service)
                                    : everywhere
                                        ? AppStrings.noWorkersAnywhere(service)
                                        : AppStrings.noWorkersYet(service),
                              ),
                            ),
                          ),
                        )
                      // A wide browser window: the count, then the cards side by side.
                      : WebLayout.isWide(context)
                          ? ListView(
                              padding: const EdgeInsets.fromLTRB(Space.md, 14, Space.md, Space.section),
                              children: [
                                _WorkerCount(results.length),
                                const SizedBox(height: Space.sm),
                                WebCardGrid(children: [for (final result in results) _ResultCard(result)]),
                              ],
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.fromLTRB(Space.md, 14, Space.md, Space.section),
                              // The count first, then a card a worker.
                              itemCount: results.length + 1,
                              separatorBuilder: (_, i) => SizedBox(height: i == 0 ? 10 : Space.sm),
                              itemBuilder: (context, i) =>
                                  i == 0 ? _WorkerCount(results.length) : _ResultCard(results[i - 1]),
                            ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// How many workers were found, read out when it changes.
class _WorkerCount extends StatelessWidget {
  final int count;

  const _WorkerCount(this.count);

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Text(
        AppStrings.workerCount(count),
        style: Theme.of(context).textTheme.labelLarge?.copyWith(color: context.palette.muted),
      ),
    );
  }
}

/// One worker found, opening their page.
class _ResultCard extends StatelessWidget {
  final WorkerResult result;

  const _ResultCard(this.result);

  @override
  Widget build(BuildContext context) {
    return WorkerCard(
      worker: result.worker,
      priceNote: result.priceNote,
      onTap: () => context.push(Routes.workerDetailsFor(result.worker.id)),
    );
  }
}
