import 'package:flutter/material.dart';

import '../../core/constants/app_constants.dart';
import '../../core/strings/app_strings.dart';
import '../../core/theme/app_tokens.dart';

/// Blue 'Verified', the seal customers learn to look for. Admins also see
/// workers who aren't approved: for them it says 'Awaiting approval' or 'Not
/// approved'.
class VerifiedBadge extends StatelessWidget {
  final String status;
  final bool large;

  const VerifiedBadge({super.key, this.status = VerificationStatus.approved, this.large = false});

  @override
  Widget build(BuildContext context) {
    return switch (status) {
      VerificationStatus.approved => StatusBadge(
          tone: StatusTone.verified,
          icon: Icons.verified_rounded,
          label: AppStrings.verified,
          large: large,
        ),
      VerificationStatus.rejected => StatusBadge(
          tone: StatusTone.rejected,
          icon: Icons.block_rounded,
          label: AppStrings.notApproved,
          large: large,
        ),
      _ => StatusBadge(
          tone: StatusTone.pending,
          icon: Icons.hourglass_top_rounded,
          label: AppStrings.awaitingApproval,
          large: large,
        ),
    };
  }
}

/// Red 'Deactivated': admins only ever see deactivated users.
class DeactivatedBadge extends StatelessWidget {
  final bool large;

  const DeactivatedBadge({super.key, this.large = false});

  @override
  Widget build(BuildContext context) => StatusBadge(
        tone: StatusTone.rejected,
        icon: Icons.block_rounded,
        label: AppStrings.deactivated,
        large: large,
      );
}

/// Green 'Available' with a dot, or grey 'Not available' (worker cards, C3).
class AvailabilityLabel extends StatelessWidget {
  final bool isAvailable;
  final bool large;

  const AvailabilityLabel({super.key, required this.isAvailable, this.large = false});

  @override
  Widget build(BuildContext context) {
    return StatusBadge(
      tone: isAvailable ? StatusTone.available : StatusTone.unavailable,
      icon: Icons.circle,
      iconSize: large ? 9 : 8,
      label: isAvailable ? AppStrings.available : AppStrings.notAvailable,
      large: large,
    );
  }
}

/// A status as a small tag: [icon] and [label] in the colours of [tone]
/// (app_tokens.dart), the same everywhere a status shows. [large] for the
/// top of a profile.
class StatusBadge extends StatelessWidget {
  final StatusTone tone;
  final IconData icon;
  final String label;
  final double? iconSize;
  final bool large;

  const StatusBadge({
    super.key,
    required this.tone,
    required this.icon,
    required this.label,
    this.iconSize,
    this.large = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.palette.status(tone);
    return Container(
      padding: large
          ? const EdgeInsets.symmetric(horizontal: Space.sm, vertical: 7)
          : const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: colors.background,
        borderRadius: BorderRadius.circular(Radii.pill),
        border: Border.all(color: colors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: iconSize ?? (large ? 18 : 15), color: colors.foreground),
          SizedBox(width: large ? 7 : 6),
          // Wraps rather than overflowing on narrow cards or with large text.
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                color: colors.foreground,
                fontWeight: FontWeight.w700,
                fontSize: large ? 14.5 : 13.5,
                height: 1.2,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
