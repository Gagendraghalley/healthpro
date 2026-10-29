import 'package:flutter/material.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../shared/models/ground_booking.dart';
import '../../../shared/models/subscription.dart';
import '../../../shared/models/venue.dart';

/// A short status on a small tag of [color], like a scoreboard's FT or
/// LIVE: a booking's, a venue's.
class StatusPill extends StatelessWidget {
  final String label;
  final Color color;

  const StatusPill({super.key, required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: Color.alphaBlend(color.withValues(alpha: 0.12), context.palette.surface),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 13),
      ),
    );
  }
}

/// A booking's status: green once confirmed or played, orange while waiting,
/// grey when it didn't happen. Blocked time says so.
class BookingStatusChip extends StatelessWidget {
  final GroundBooking booking;

  const BookingStatusChip({super.key, required this.booking});

  @override
  Widget build(BuildContext context) {
    if (booking.isBlock) {
      return StatusPill(
        label: AppStrings.blockedFor(null),
        color: booking.isOpen ? context.palette.heading : context.palette.disabled,
      );
    }
    final status = booking.status;
    return StatusPill(
      label: AppStrings.bookingStatusLabel(status,
          expired: status == BookingStatus.cancelled && booking.cancelledBy == null),
      color: switch (status) {
        BookingStatus.confirmed || BookingStatus.completed => context.palette.success,
        BookingStatus.pending => context.palette.brand,
        _ => context.palette.disabled,
      },
    );
  }
}

/// A venue's status for its manager and admins: taking bookings, paused,
/// hidden (its subscription has ended), or no manager yet (so nobody can
/// book it), shown to players with WhatsApp only or not.
class VenueStatusPill extends StatelessWidget {
  final Venue venue;

  const VenueStatusPill({super.key, required this.venue});

  @override
  Widget build(BuildContext context) {
    return StatusPill(
      label: AppStrings.venueStatusLabel(
          active: venue.isActive,
          hasManager: venue.hasManager,
          subscriptionEnded: venue.subscriptionEnded,
          shown: venue.shownBeforeManager),
      color: venue.shownBeforeManager
          ? context.palette.brand
          : !venue.hasManager || venue.subscriptionEnded
              ? context.palette.danger
              : venue.isActive
                  ? context.palette.success
                  : context.palette.disabled,
    );
  }
}

/// A ground's subscription for its manager and admins: green while it has
/// time, orange in its last days (pay for the next month), red once it has
/// ended (players can't find it).
class SubscriptionPill extends StatelessWidget {
  final VenueSubscription subscription;

  const SubscriptionPill({super.key, required this.subscription});

  @override
  Widget build(BuildContext context) {
    final s = subscription;
    if (s.isEnded()) return StatusPill(label: AppStrings.subscriptionEnded, color: context.palette.danger);
    if (s.endsSoon()) {
      return StatusPill(label: AppStrings.subscriptionDaysLeft(s.kind, s.daysLeft()), color: context.palette.brand);
    }
    return StatusPill(label: AppStrings.subscriptionUntil(s.kind, s.lastDay), color: context.palette.success);
  }
}
