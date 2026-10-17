import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/app_constants.dart';
import '../../core/strings/app_strings.dart';
import '../../shared/models/app_notification.dart';
import '../grounds/providers/booking_providers.dart';
import '../grounds/providers/venue_providers.dart';
import '../tournaments/providers/tournament_providers.dart';
import 'open_notification.dart';

/// While the app is open, as new notifications arrive (NotificationsButton,
/// on every home screen, passes the list [before] and [after] each change):
/// the bookings they're about load again by themselves, so a ground's
/// manager sees a new booking without pulling the list down, and a player
/// sees their booking's answer. A manager's new booking or cancellation,
/// the answer to a player's booking, and a player's tournament asking for a
/// ground (and its answer) also show at the foot of whatever screen is
/// open, with View to open it. The website has no push notifications, so
/// this is how it hears; phones hear by push as well.
void announceNewNotifications(
  BuildContext context,
  WidgetRef ref,
  List<AppNotification>? before,
  List<AppNotification> after,
) {
  if (before == null) return; // the first list: nothing new, only what was there
  final seen = {for (final n in before) n.id};
  final recent = DateTime.now().subtract(const Duration(minutes: 10));
  // Newest first, as the list is.
  final arrived = after.where((n) => !seen.contains(n.id) && n.createdAt.isAfter(recent)).toList();
  if (arrived.isEmpty) return;

  AppNotification? toShow;
  for (final n in arrived) {
    final forManager = _isForManager(n);
    final aboutGround = _isAboutTournamentGround(n);
    if (forManager) {
      if (n.venueId case final venueId?) ref.invalidate(venueBookingsProvider(venueId));
      ref.invalidate(dayBookingsProvider); // today's on the manager's home
      ref.invalidate(availabilityProvider); // the time is taken, or free again
    } else if (_isForPlayer(n)) {
      ref.invalidate(myBookingsProvider);
    } else if (aboutGround) {
      if (n.venueId case final venueId?) ref.invalidate(venueTournamentsProvider(venueId));
      if (n.tournamentId case final tournamentId?) ref.invalidate(tournamentPageProvider(tournamentId));
      ref.invalidate(myTournamentsProvider);
    }
    if (toShow == null &&
        (forManager || _isForPlayer(n) || aboutGround) &&
        n.type != NotificationTypes.bookingRequestExpiring) {
      toShow = n;
    }
  }

  final show = toShow;
  if (show == null) return;
  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(SnackBar(
    duration: const Duration(seconds: 8),
    content: Text(AppStrings.notificationTitle(show.type, show.data)),
    action: SnackBarAction(
      label: AppStrings.viewIt,
      onPressed: () {
        if (context.mounted) openNotification(context, ref, show);
      },
    ),
  ));
}

/// About the bookings at the manager's ground: a new one, one a customer
/// cancelled, or a request about to lapse unanswered.
bool _isForManager(AppNotification n) => switch (n.type) {
      NotificationTypes.bookingNew || NotificationTypes.bookingRequestExpiring => true,
      NotificationTypes.bookingCancelled => n.data['by'] == 'customer',
      _ => false,
    };

/// A player's tournament and a ground: the manager hears of a request (or
/// that it's gone), the player of the answer.
bool _isAboutTournamentGround(AppNotification n) => switch (n.type) {
      NotificationTypes.tournamentGroundRequest ||
      NotificationTypes.tournamentGroundAnswer ||
      NotificationTypes.tournamentGroundWithdrawn =>
        true,
      _ => false,
    };

/// The answer to a player's own booking: confirmed, rejected, cancelled by
/// the ground, or lapsed unanswered.
bool _isForPlayer(AppNotification n) => switch (n.type) {
      NotificationTypes.bookingConfirmed || NotificationTypes.bookingRejected || NotificationTypes.bookingExpired =>
        true,
      NotificationTypes.bookingCancelled => n.data['by'] != 'customer',
      _ => false,
    };
