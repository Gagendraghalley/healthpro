import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../access/access.dart';
import '../access/permission_gate.dart';
import '../app_reviews/app_reviews.dart';
import '../app_reviews/review_health_pro_card.dart';
import '../theme/brand.dart';
import '../utils/formatters.dart';
import '../widgets/app_page.dart';
import '../widgets/common.dart';
import '../widgets/dashboard_kit.dart';
import '../widgets/feedback.dart';
import '../widgets/page_actions.dart';
import '../widgets/shortcuts.dart';

/// Admin -> Health Pro reviews: members' reviews of Health Pro itself, those
/// waiting first, then the newest. Show one on the welcome page, or hide it;
/// a member's change waits here again. Who wrote each is for the team only:
/// the welcome page names them by first name and initial.
class AdminAppReviewsScreen extends ConsumerWidget {
  const AdminAppReviewsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PermissionGate(
      title: 'Health Pro reviews',
      permission: PlatformPermission.reviews,
      builder: (context, _) => AppPage(
        title: 'Health Pro reviews',
        body: AsyncValueView<List<AppReview>>(
          value: ref.watch(allAppReviewsProvider),
          onRetry: () => ref.invalidate(allAppReviewsProvider),
          data: (reviews) {
            final sorted = [...reviews]..sort((a, b) =>
                a.status.index != b.status.index ? a.status.index.compareTo(b.status.index) : b.createdAt.compareTo(a.createdAt));
            return ListView(
              padding: pagePadding(context),
              children: [
                PageActions(
                  text: "Members' reviews of Health Pro. Show one to put it on the welcome page (with the member's "
                      'first name and initial), or hide it. A review the member changes waits here again.',
                  bottom: 12,
                  children: [
                    ButtonShortcut(
                      'R',
                      label: 'Refresh',
                      child: OutlinedButton.icon(
                        onPressed: () => ref.invalidate(allAppReviewsProvider),
                        style: OutlinedButton.styleFrom(minimumSize: PageActions.buttonSize),
                        icon: const Icon(Icons.refresh_rounded, size: 20),
                        label: ShortcutLabel('Refresh', 'R'),
                      ),
                    ),
                  ],
                ),
                if (sorted.isEmpty)
                  const EmptyState(
                    icon: Icons.reviews_outlined,
                    title: 'No reviews yet',
                    message: 'Members can review Health Pro from My dashboard.',
                  )
                else
                  for (final review in sorted) Padding(padding: const EdgeInsets.only(bottom: 12), child: _ReviewRow(review: review)),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// One review: who wrote it (and how the welcome page names them), when,
/// where it stands, the stars and words, and Show / Hide.
class _ReviewRow extends ConsumerWidget {
  final AppReview review;

  const _ReviewRow({required this.review});

  Future<void> _set(BuildContext context, WidgetRef ref, AppReviewStatus status) async {
    final ok = await runAction(
      context,
      () => ref.read(appReviewRepositoryProvider).setStatus(review.id, status),
      success: status == AppReviewStatus.shown ? 'Shown on the welcome page' : 'Hidden',
    );
    if (ok) {
      ref.invalidate(allAppReviewsProvider);
      ref.invalidate(shownAppReviewsProvider);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ink = ConsoleInk.of(context);
    final brand = context.brand;
    final (String label, Color color) = switch (review.status) {
      AppReviewStatus.waiting => ('Waiting', brand.warning),
      AppReviewStatus.shown => ('On the welcome page', brand.success),
      AppReviewStatus.hidden => ('Hidden', ink.body),
    };
    final writer = review.writer?.isNotEmpty == true ? review.writer! : review.shortName;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: ink.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: brand.glassBorder),
        boxShadow: ink.shadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(writer, style: TextStyle(color: ink.heading, fontSize: 15, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text(
                      [
                        // The "(Test)" samples have no member behind them.
                        if (review.writer == null) 'sample, no member',
                        if (review.email != null) review.email!,
                        'shown as ${review.shortName}',
                        formatDate(review.createdAt),
                      ].join(' · '),
                      style: TextStyle(color: ink.body, fontSize: 12.5),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(999)),
                child: Text(label, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w700)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ReviewStars(rating: review.rating),
          const SizedBox(height: 6),
          Text(review.comment, style: TextStyle(color: ink.heading, fontSize: 14, height: 1.5)),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              if (review.status != AppReviewStatus.shown)
                FilledButton.icon(
                  onPressed: () => _set(context, ref, AppReviewStatus.shown),
                  icon: const Icon(Icons.public_rounded, size: 18),
                  label: const Text('Show on welcome page'),
                ),
              if (review.status != AppReviewStatus.hidden)
                OutlinedButton.icon(
                  onPressed: () => _set(context, ref, AppReviewStatus.hidden),
                  icon: const Icon(Icons.visibility_off_outlined, size: 18),
                  label: const Text('Hide'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
