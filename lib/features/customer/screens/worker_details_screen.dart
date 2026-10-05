import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/route_names.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/error_messages.dart';
import '../../../core/utils/price_utils.dart';
import '../../../shared/models/worker_listing.dart';
import '../../../shared/models/worker_service.dart';
import '../../../shared/widgets/async_view.dart';
import '../../../shared/widgets/avatar_image.dart';
import '../../../shared/widgets/brand_pattern.dart';
import '../../../shared/widgets/category_icon.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/info_note.dart';
import '../../../shared/widgets/photo_viewer.dart';
import '../../../shared/widgets/review_tile.dart';
import '../../../shared/widgets/section_header.dart';
import '../../../shared/widgets/verified_badge.dart';
import '../../../shared/widgets/worker_stats.dart';
import '../../admin/providers/admin_providers.dart';
import '../../admin/widgets/admin_review_card.dart';
import '../../auth/data/auth_repository.dart';
import '../../jobs/providers/job_providers.dart';
import '../../worker/providers/worker_providers.dart';
import '../data/directory_repository.dart';
import '../data/review_repository.dart';
import '../data/saved_workers_repository.dart';
import '../providers/worker_details_providers.dart';
import '../widgets/contact_buttons.dart';

/// C3 Worker details
/// Purpose: Give customers enough information to decide and make contact.
/// Layout: one trust card at the top (photo, name, town, Verified and
/// Available, rating, reviews and years, and what Verified means), then
/// about, photos of work, services and prices, and reviews. Every way to get
/// in touch (Call, WhatsApp, Request a job) stays in one bar at the foot,
/// always in reach of the thumb.
/// Backend: Reads worker_directory, worker_services, work_photos and reviews.
/// Done when: Call and WhatsApp buttons work on a real phone.
/// Customers can also save the worker, send a job request, and review them
/// once they've been in touch. Workers also open their own page from B5,
/// without contact, review or report, and reply to reviews there. Admins can
/// open workers awaiting approval too (from C2 or Settings), and approve or
/// reject them in the 'Admin check' card.
class WorkerDetailsScreen extends ConsumerWidget {
  final String workerId;

  const WorkerDetailsScreen({super.key, required this.workerId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final details = ref.watch(workerDetailsProvider(workerId));
    final isMe = ref.watch(authRepositoryProvider).userId == workerId;
    final worker = details.valueOrNull?.worker;

    return Scaffold(
      appBar: AppBar(
        actions: [if (!isMe && worker != null) _SaveButton(workerId: workerId)],
      ),
      body: AsyncView(
        value: details,
        onRetry: () => ref.invalidate(workerDetailsProvider(workerId)),
        data: (details) => details == null
            ? const EmptyState(icon: Icons.person_off_outlined, message: AppStrings.workerNotListed)
            : _Details(details: details, isMe: isMe),
      ),
      bottomNavigationBar: worker == null || isMe ? null : _ContactBar(worker: worker),
    );
  }
}

/// The heart: save the worker to call again.
class _SaveButton extends ConsumerStatefulWidget {
  final String workerId;

  const _SaveButton({required this.workerId});

  @override
  ConsumerState<_SaveButton> createState() => _SaveButtonState();
}

class _SaveButtonState extends ConsumerState<_SaveButton> {
  bool _saving = false;

  Future<void> _toggle(bool saved) async {
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(savedWorkersRepositoryProvider).setSaved(widget.workerId, saved: !saved);
      ref.invalidate(isSavedProvider(widget.workerId));
      ref.invalidate(savedWorkersProvider);
      messenger.showSnackBar(SnackBar(content: Text(saved ? AppStrings.workerUnsaved : AppStrings.workerSaved)));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(ErrorMessages.from(e))));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final saved = ref.watch(isSavedProvider(widget.workerId)).valueOrNull;
    return IconButton(
      tooltip: saved == true ? AppStrings.unsaveWorker : AppStrings.saveWorker,
      icon: Icon(saved == true ? Icons.favorite_rounded : Icons.favorite_border_rounded,
          color: saved == true ? context.palette.heart : null),
      onPressed: saved == null || _saving ? null : () => _toggle(saved),
    );
  }
}

/// Every way to reach the worker, pinned to the foot of the page: Call and
/// WhatsApp side by side, the quickest; under them 'Request a job', or the
/// customer's open request to them (only one is allowed at a time). Job
/// requests are only for listed workers taking work.
class _ContactBar extends ConsumerWidget {
  final WorkerListing worker;

  const _ContactBar({required this.worker});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final phone = worker.whatsappNumber;
    final listed = worker.isApproved && worker.isActive;
    final hasOpenJob = listed && ref.watch(openJobWithProvider(worker.id)) != null;
    final canRequest = listed && (hasOpenJob || worker.isAvailable);
    if (phone == null && !canRequest) return const SizedBox.shrink();

    return DecoratedBox(
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(Radii.xl + 4)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: p.isDark ? 0.4 : 0.08),
            blurRadius: 24,
            offset: const Offset(0, -6),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Space.md, 14, Space.md, Space.sm),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (phone != null) ContactButtons(workerId: worker.id, phone: phone),
              if (phone != null && canRequest) const SizedBox(height: 10),
              if (canRequest)
                hasOpenJob
                    ? OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                        icon: const Icon(Icons.assignment_outlined),
                        label: const Text(AppStrings.seeYourRequest),
                        onPressed: () => context.push(Routes.jobs),
                      )
                    : phone == null
                        // The only way in: as strong as Call would be.
                        ? FilledButton.icon(
                            icon: const Icon(Icons.assignment_add),
                            label: const Text(AppStrings.requestJob),
                            onPressed: () => context.push(Routes.requestJobFor(worker.id)),
                          )
                        : OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size.fromHeight(50),
                              side: BorderSide(color: p.brand, width: 1.4),
                            ),
                            icon: const Icon(Icons.assignment_add),
                            label: const Text(AppStrings.requestJob),
                            onPressed: () => context.push(Routes.requestJobFor(worker.id)),
                          ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Details extends ConsumerWidget {
  final WorkerDetails details;
  final bool isMe;

  const _Details({required this.details, required this.isMe});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final worker = details.worker;
    final bio = worker.bio?.trim() ?? '';
    final text = Theme.of(context).textTheme;
    final listed = worker.isApproved && worker.isActive;

    return RefreshIndicator(
      onRefresh: () => Future.wait([
        ref.refresh(workerDetailsProvider(worker.id).future),
        ref.refresh(workerReviewsProvider(worker.id).future),
        ref.refresh(workPhotosProvider(worker.id).future),
      ]),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(Space.lg, Space.xs, Space.lg, Space.xxl),
        children: [
          if (isMe) ...[
            const InfoNote(icon: Icons.visibility_outlined, text: AppStrings.yourPublicProfile),
            const SizedBox(height: Space.md),
          ] else if (ref.watch(isAdminProvider)) ...[
            AdminReviewCard(worker: worker),
            const SizedBox(height: Space.md),
          ],
          _TrustCard(worker: worker),
          if (!worker.isAvailable) ...[
            const SizedBox(height: Space.sm),
            const InfoNote(icon: Icons.schedule, text: AppStrings.notAvailableNow),
          ],
          if (bio.isNotEmpty) ...[
            const SizedBox(height: Space.section),
            const SectionHeader(AppStrings.about),
            const SizedBox(height: 10),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(Space.md),
                child: Text(bio, style: text.bodyLarge?.copyWith(color: p.inkSoft)),
              ),
            ),
          ],
          _WorkPhotos(workerId: worker.id),
          const SizedBox(height: Space.section),
          const SectionHeader(AppStrings.servicesAndPrices),
          const SizedBox(height: 10),
          _ServiceList(services: details.services),
          const SizedBox(height: Space.section),
          // Only workers customers can see can be reviewed or reported.
          _Reviews(workerId: worker.id, count: worker.reviewCount, isMe: isMe, canReview: !isMe && listed),
          if (!isMe && listed) ...[
            const SizedBox(height: Space.md),
            Center(
              child: TextButton.icon(
                icon: const Icon(Icons.flag_outlined),
                label: const Text(AppStrings.reportWorker),
                style: TextButton.styleFrom(foregroundColor: p.muted),
                onPressed: () => context.push(Routes.reportWorkerFor(worker.id)),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Everything a customer checks before getting in touch, in one card: the
/// photo (sealed when verified) on a strip of the brand's roof, name and
/// town, the Verified and Available badges, rating, reviews and years, and
/// for verified workers what was checked.
class _TrustCard extends StatelessWidget {
  final WorkerListing worker;

  const _TrustCard({required this.worker});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final text = Theme.of(context).textTheme;
    final verified = p.status(StatusTone.verified);

    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Stack(
            children: [
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: 88,
                child: DecoratedBox(
                  decoration: BoxDecoration(gradient: p.hero),
                  child: const DiamondLattice(opacity: 0.08),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(Space.lg, 30, Space.lg, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(child: _SealedAvatar(worker: worker)),
                    const SizedBox(height: Space.sm),
                    Text(worker.fullName, textAlign: TextAlign.center, style: text.headlineSmall),
                    const SizedBox(height: Space.xxs),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.location_on_outlined, size: 18, color: p.muted),
                        const SizedBox(width: Space.xxs),
                        Flexible(child: Text(worker.location, style: TextStyle(color: p.muted))),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: Space.xs,
                      runSpacing: Space.xs,
                      children: [
                        if (!worker.isActive) const DeactivatedBadge(large: true),
                        VerifiedBadge(status: worker.verificationStatus, large: true),
                        AvailabilityLabel(isAvailable: worker.isAvailable, large: true),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          Divider(height: 1, color: p.line),
          WorkerStats(worker: worker, framed: false),
          // What 'Verified' means, for people new to the app.
          if (worker.isApproved)
            ColoredBox(
              color: verified.background,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.sm),
                child: Row(
                  children: [
                    Icon(Icons.verified_user_rounded, size: 20, color: verified.foreground),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        AppStrings.verifiedExplainer,
                        style: TextStyle(color: verified.foreground, fontWeight: FontWeight.w600, fontSize: 14.5),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The photo, ringed, with the blue verified seal on its edge once approved.
/// The seal repeats the badge below it, so screen readers skip it.
class _SealedAvatar extends StatelessWidget {
  final WorkerListing worker;

  const _SealedAvatar({required this.worker});

  static const size = 108.0;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SizedBox.square(
      dimension: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          AvatarImage(url: worker.avatarUrl, name: worker.fullName, size: size, ring: true),
          if (worker.isApproved)
            Positioned(
              right: 2,
              bottom: 2,
              child: Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(color: p.surface, shape: BoxShape.circle),
                child: Icon(Icons.verified_rounded, size: 28, color: p.status(StatusTone.verified).foreground),
              ),
            ),
        ],
      ),
    );
  }
}

/// Photos of past work, when there are any: large, since they're proof of
/// the work. Tap one to see it full size.
class _WorkPhotos extends ConsumerWidget {
  final String workerId;

  const _WorkPhotos({required this.workerId});

  static const size = 148.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final photos = ref.watch(workPhotosProvider(workerId)).valueOrNull ?? const [];
    if (photos.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: Space.section),
        const SectionHeader(AppStrings.workPhotos),
        const SizedBox(height: 10),
        SizedBox(
          height: size,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: photos.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (context, i) => PhotoThumb(url: photos[i].url, size: size),
          ),
        ),
      ],
    );
  }
}

/// What the worker does, each with its price (in the brand's colour) or
/// 'Ask for the price'.
class _ServiceList extends StatelessWidget {
  final List<WorkerService> services;

  const _ServiceList({required this.services});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Card(
      child: Column(
        children: [
          for (final (i, service) in services.indexed) ...[
            if (i > 0) const Divider(indent: 72, endIndent: Space.md),
            ListTile(
              leading: CategoryIcon(name: service.categoryIcon, size: 44),
              title: Text(service.categoryName ?? '', style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(
                PriceUtils.display(service.priceNote) ?? AppStrings.askForPrice,
                style: TextStyle(
                  color: service.priceNote == null ? p.muted : p.onBrandTint,
                  fontWeight: service.priceNote == null ? FontWeight.w400 : FontWeight.w700,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Reviews extends ConsumerWidget {
  final String workerId;
  final int count;
  final bool isMe; // the worker: can reply
  final bool canReview; // a customer, and the worker is listed

  const _Reviews({required this.workerId, required this.count, required this.isMe, required this.canReview});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final reviews = ref.watch(workerReviewsProvider(workerId));
    final contacted = canReview && ref.watch(hasContactedProvider(workerId)).valueOrNull == true;
    final hasMyReview = contacted && ref.watch(myReviewProvider(workerId)).valueOrNull != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          '${AppStrings.reviews} ($count)',
          action: contacted
              ? TextButton.icon(
                  icon: const Icon(Icons.rate_review_outlined),
                  label: Text(hasMyReview ? AppStrings.editReview : AppStrings.writeReview),
                  onPressed: () => context.push(Routes.writeReviewFor(workerId)),
                )
              : null,
        ),
        if (canReview && !contacted) ...[
          const SizedBox(height: Space.xs),
          const InfoNote(icon: Icons.rate_review_outlined, text: AppStrings.reviewAfterContact),
        ],
        const SizedBox(height: 10),
        reviews.when(
          loading: () => const Padding(
            padding: EdgeInsets.all(Space.md),
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (_, __) => Row(
            children: [
              const Expanded(child: Text(AppStrings.genericError)),
              TextButton(
                onPressed: () => ref.invalidate(workerReviewsProvider(workerId)),
                child: const Text(AppStrings.retry),
              ),
            ],
          ),
          data: (reviews) => reviews.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: Space.xs),
                  child: Text(
                    canReview ? AppStrings.noReviewsYet : AppStrings.noReviewsForWorker,
                    style: TextStyle(color: p.muted),
                  ),
                )
              : Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Space.md),
                    child: Column(
                      children: [
                        for (final (i, review) in reviews.indexed) ...[
                          if (i > 0) const Divider(),
                          ReviewTile(
                            review: review,
                            onReply: isMe
                                ? () async {
                                    final saved = await replyToReview(context, review,
                                        (reply) => ref.read(reviewRepositoryProvider).replyToReview(review.id, reply));
                                    if (saved) ref.invalidate(workerReviewsProvider(workerId));
                                  }
                                : null,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
        ),
      ],
    );
  }
}
