import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../theme/brand.dart';
import '../widgets/dashboard_kit.dart';
import '../widgets/feedback.dart';
import '../widgets/shortcuts.dart';
import 'app_reviews.dart';

/// [rating] of five as stars, the logo's gold ([color] when given).
class ReviewStars extends StatelessWidget {
  final int rating;
  final double size;
  final Color? color;

  const ReviewStars({super.key, required this.rating, this.size = 18, this.color});

  @override
  Widget build(BuildContext context) {
    final gold = color ?? context.brand.pick(LightColors.logoGold, WelcomeColors.goldLight);
    return Semantics(
      label: '$rating out of 5 stars',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 1; i <= 5; i++) Icon(i <= rating ? Icons.star_rounded : Icons.star_outline_rounded, size: size, color: gold),
        ],
      ),
    );
  }
}

/// On My dashboard, for members only (a package at a place, now or before):
/// their review of Health Pro itself, stars and words. Until they have one,
/// a form; then what they wrote, where it stands (waiting for the Health Pro
/// team, on the welcome page, or hidden), and Change or Delete. A change
/// waits for the team again.
class ReviewHealthProCard extends ConsumerStatefulWidget {
  const ReviewHealthProCard({super.key});

  @override
  ConsumerState<ReviewHealthProCard> createState() => _ReviewHealthProCardState();
}

class _ReviewHealthProCardState extends ConsumerState<ReviewHealthProCard> {
  final _words = TextEditingController();
  int _stars = 0;
  bool _editing = false;
  bool _saving = false;

  /// The characters a review may have (as save_app_review checks).
  static const _least = 10, _most = 500;

  @override
  void dispose() {
    _words.dispose();
    super.dispose();
  }

  void _change(AppReview review) => setState(() {
        _editing = true;
        _stars = review.rating;
        _words.text = review.comment;
      });

  Future<void> _save() async {
    final words = _words.text.trim();
    // What's missing, in place of any message still showing.
    void missing(String message) {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      showFeedback(context, message, problem: true);
    }

    if (_stars == 0) return missing('Choose 1 to 5 stars');
    if (words.length < _least) return missing('Write at least $_least characters');
    setState(() => _saving = true);
    final ok = await runAction(
      context,
      () => ref.read(appReviewRepositoryProvider).save(_stars, words),
      success: 'Thank you! The Health Pro team will read it soon.',
    );
    if (!mounted) return;
    setState(() {
      _saving = false;
      if (ok) _editing = false;
    });
    if (ok) ref.invalidate(myAppReviewProvider);
  }

  Future<void> _delete() async {
    final sure = await confirmAction(
      context,
      title: 'Delete your review?',
      message: 'It comes off the welcome page too.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!sure || !mounted) return;
    final ok = await runAction(context, () => ref.read(appReviewRepositoryProvider).deleteMine(), success: 'Review deleted');
    if (ok) ref.invalidate(myAppReviewProvider);
  }

  @override
  Widget build(BuildContext context) {
    // Members only; nothing while it's still finding out.
    if (ref.watch(canReviewAppProvider).valueOrNull != true) return const SizedBox.shrink();
    final mine = ref.watch(myAppReviewProvider);
    if (!mine.hasValue) return const SizedBox.shrink();
    final review = mine.value;
    return ConsoleCard(
      icon: Icons.rate_review_outlined,
      title: 'Review Health Pro',
      child: _editing || review == null ? _form(context, review) : _summary(context, review),
    );
  }

  Widget _form(BuildContext context, AppReview? review) {
    final ink = ConsoleInk.of(context);
    final gold = context.brand.pick(LightColors.logoGold, WelcomeColors.goldLight);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Tell others what Health Pro is like for you. The Health Pro team reads each review before it shows on '
          'the welcome page, with your first name and initial.',
          style: TextStyle(color: ink.body, fontSize: 13.5, height: 1.45),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            for (var i = 1; i <= 5; i++)
              IconButton(
                tooltip: i == 1 ? '1 star' : '$i stars',
                onPressed: _saving ? null : () => setState(() => _stars = i),
                visualDensity: VisualDensity.compact,
                icon: Icon(i <= _stars ? Icons.star_rounded : Icons.star_outline_rounded, size: 30, color: gold),
              ),
          ],
        ),
        const SizedBox(height: 6),
        TextField(
          controller: _words,
          enabled: !_saving,
          minLines: 3,
          maxLines: 6,
          maxLength: _most,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(hintText: 'What do you like about Health Pro?'),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            SubmitButton(
              review == null ? 'Send review' : 'Save changes',
              icon: const Icon(Icons.send_rounded, size: 18),
              onPressed: _saving ? null : _save,
            ),
            if (review != null)
              TextButton(onPressed: _saving ? null : () => setState(() => _editing = false), child: const Text('Cancel')),
          ],
        ),
      ],
    );
  }

  Widget _summary(BuildContext context, AppReview review) {
    final ink = ConsoleInk.of(context);
    final brand = context.brand;
    final (IconData icon, String where, Color color) = switch (review.status) {
      AppReviewStatus.waiting => (Icons.hourglass_top_rounded, 'Waiting for the Health Pro team to read it', brand.warning),
      AppReviewStatus.shown => (Icons.public_rounded, 'On the welcome page, as ${review.shortName}', brand.success),
      AppReviewStatus.hidden => (Icons.visibility_off_outlined, 'Hidden by the Health Pro team', ink.body),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ReviewStars(rating: review.rating, size: 20),
        const SizedBox(height: 8),
        Text('“${review.comment}”', style: TextStyle(color: ink.heading, fontSize: 14.5, height: 1.5)),
        const SizedBox(height: 10),
        Row(
          children: [
            Icon(icon, size: 17, color: color),
            const SizedBox(width: 6),
            Expanded(child: Text(where, style: TextStyle(color: ink.body, fontSize: 13, fontWeight: FontWeight.w600))),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: () => _change(review),
              icon: const Icon(Icons.edit_outlined, size: 18),
              label: const Text('Change'),
            ),
            TextButton.icon(
              onPressed: _delete,
              style: TextButton.styleFrom(foregroundColor: brand.danger),
              icon: const Icon(Icons.delete_outline_rounded, size: 18),
              label: const Text('Delete'),
            ),
          ],
        ),
      ],
    );
  }
}
