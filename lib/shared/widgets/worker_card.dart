import 'package:flutter/material.dart';

import '../../core/strings/app_strings.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/price_utils.dart';
import '../models/worker_listing.dart';
import 'avatar_image.dart';
import 'verified_badge.dart';

/// Card: photo, name, rating and years, town, verified and availability
/// badges, and the price for the service searched for. What earns trust comes
/// first (rating, Verified); the price sits in its own footer so cards are
/// easy to compare down the list.
class WorkerCard extends StatelessWidget {
  final WorkerListing worker;
  final String? priceNote;
  final VoidCallback onTap;

  const WorkerCard({super.key, required this.worker, required this.onTap, this.priceNote});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final text = Theme.of(context).textTheme;
    final priceNote = PriceUtils.display(this.priceNote);
    final hasPrice = priceNote != null && priceNote.isNotEmpty;

    return Card(
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.md, Space.md, Space.sm, Space.md),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AvatarImage(url: worker.avatarUrl, name: worker.fullName, size: 64),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(worker.fullName, style: text.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                        const SizedBox(height: 3),
                        _RatingLine(worker: worker),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            Icon(Icons.location_on_outlined, size: 17, color: p.muted),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(worker.location, style: TextStyle(color: p.muted, fontSize: 14.5)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            if (!worker.isActive) const DeactivatedBadge(),
                            VerifiedBadge(status: worker.verificationStatus),
                            AvailabilityLabel(isAvailable: worker.isAvailable),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (!hasPrice) ...[
                    const SizedBox(width: 4),
                    Padding(
                      padding: const EdgeInsets.only(top: 20),
                      child: Icon(Icons.chevron_right_rounded, color: p.muted),
                    ),
                  ],
                ],
              ),
            ),
            if (hasPrice)
              DecoratedBox(
                decoration: BoxDecoration(border: Border(top: BorderSide(color: p.line))),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(Space.md, 10, Space.sm, 10),
                  child: Row(
                    children: [
                      Icon(Icons.sell_outlined, size: 18, color: p.onBrandTint),
                      const SizedBox(width: Space.xs),
                      Expanded(
                        child: Text(
                          priceNote,
                          style: TextStyle(color: p.onBrandTint, fontWeight: FontWeight.w700, fontSize: 15),
                        ),
                      ),
                      Icon(Icons.chevron_right_rounded, color: p.muted),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// '★ 4.8 (12 reviews) · 6 years', or 'No reviews yet · 6 years': the
/// number customers decide on is the boldest thing after the name.
class _RatingLine extends StatelessWidget {
  final WorkerListing worker;

  const _RatingLine({required this.worker});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final soft = TextStyle(color: p.muted, fontWeight: FontWeight.w500);
    final years = ' · ${AppStrings.years(worker.yearsExperience)}';
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(Icons.star_rounded, size: 19, color: p.gold),
        ),
        const SizedBox(width: 4),
        Expanded(
          child: Text.rich(
            worker.reviewCount == 0
                ? TextSpan(children: [
                    TextSpan(text: AppStrings.noReviewsShort, style: TextStyle(color: p.inkSoft)),
                    TextSpan(text: years, style: soft),
                  ])
                : TextSpan(children: [
                    TextSpan(
                      text: worker.avgRating.toStringAsFixed(1),
                      style: TextStyle(color: p.ink, fontWeight: FontWeight.w800),
                    ),
                    TextSpan(text: ' (${AppStrings.reviewCount(worker.reviewCount)})', style: soft),
                    TextSpan(text: years, style: soft),
                  ]),
            style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}
