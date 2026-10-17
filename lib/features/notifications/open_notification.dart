import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_constants.dart';
import '../../core/router/route_names.dart';
import '../../shared/models/app_notification.dart';
import '../admin/providers/admin_providers.dart';
import '../customer/providers/worker_details_providers.dart';
import '../grounds/providers/booking_providers.dart';
import '../grounds/providers/opponent_providers.dart';
import '../grounds/providers/subscription_providers.dart';
import '../grounds/providers/venue_application_providers.dart';
import '../grounds/providers/venue_providers.dart';
import '../jobs/providers/job_providers.dart';
import '../profile/providers/profile_providers.dart';
import '../tournaments/providers/tournament_providers.dart';
import 'data/notification_repository.dart';

/// Marks [n] read (if saving fails it stays unread, and opening it again
/// retries), then opens what it's about. From the Notifications list, and
/// from a push notification the user tapped.
void openNotification(BuildContext context, WidgetRef ref, AppNotification n) {
  if (!n.isRead) ref.read(notificationRepositoryProvider).markRead(n.id).ignore();

  final workerId = n.workerId;
  final venueId = n.venueId;
  final applicationId = n.data['application_id'] as String?;
  switch (n.type) {
    case NotificationTypes.newUser:
      context.push(Routes.users);
    case NotificationTypes.reportNew:
      ref.invalidate(reportsProvider);
      context.push(Routes.reports);
    case NotificationTypes.jobNew ||
          NotificationTypes.jobAccepted ||
          NotificationTypes.jobDeclined ||
          NotificationTypes.jobCancelled ||
          NotificationTypes.jobCompleted:
      ref.invalidate(myJobsProvider);
      context.push(Routes.jobs);
    // The worker's page: the Admin check card for admins, reviews for the
    // worker. Reloaded, as it may have changed since it was last opened.
    case NotificationTypes.workerSubmitted ||
          NotificationTypes.workerResubmitted ||
          NotificationTypes.reviewNew ||
          NotificationTypes.reviewUpdated ||
          NotificationTypes.reviewReply
        when workerId != null:
      ref.invalidate(workerDetailsProvider(workerId));
      ref.invalidate(workerReviewsProvider(workerId));
      context.push(Routes.workerDetailsFor(workerId));
    // The splash (A1) opens the dashboard or the status screen with the note.
    case NotificationTypes.workerApproved || NotificationTypes.workerRejected:
      context.go(Routes.splash);
    // Sports grounds. Managers: their venue's bookings, or its page with the
    // reviews; someone just given a venue starts again on the splash (A1),
    // which now opens their venue. Customers: My bookings.
    case NotificationTypes.venueAssigned:
      ref.invalidate(myProfileProvider); // now a venue manager
      context.go(Routes.splash);
    // A ground sent for approval: admins open it to answer.
    case NotificationTypes.venueApplication when applicationId != null:
      ref.invalidate(venueApplicationProvider(applicationId));
      ref.invalidate(venueApplicationsProvider);
      context.push(Routes.venueApplicationFor(applicationId));
    case NotificationTypes.venueReviewNew || NotificationTypes.venueReviewUpdated when venueId != null:
      ref.invalidate(venueDetailsProvider(venueId));
      ref.invalidate(venueReviewsProvider(venueId));
      context.push(Routes.venueDetailsFor(venueId));
    case NotificationTypes.bookingNew || NotificationTypes.bookingCancelled || NotificationTypes.bookingRequestExpiring
        when venueId != null && (n.type != NotificationTypes.bookingCancelled || n.data['by'] == 'customer'):
      ref.invalidate(venueBookingsProvider(venueId));
      context.push(Routes.venueBookingsFor(venueId));
    case NotificationTypes.bookingConfirmed ||
          NotificationTypes.bookingRejected ||
          NotificationTypes.bookingCancelled ||
          NotificationTypes.bookingExpired ||
          NotificationTypes.bookingCompleted ||
          NotificationTypes.bookingReminder:
      ref.invalidate(myBookingsProvider);
      context.push(Routes.myBookings);
    // Opponents. The manager: the ground's Opponents page. The team that
    // booked: My bookings, where it chooses who to play. A team that asked
    // to play: its requests.
    case NotificationTypes.opponentReply when n.data['to_team'] == true:
      invalidateOpponents(ref.invalidate);
      ref.invalidate(myBookingsProvider);
      context.push(Routes.myBookings);
    case NotificationTypes.opponentRequested || NotificationTypes.opponentReply || NotificationTypes.opponentWithdrawn
        when venueId != null:
      invalidateOpponents(ref.invalidate, venueId: venueId);
      context.push(Routes.venueOpponentsFor(venueId));
    case NotificationTypes.opponentStatus:
      invalidateOpponents(ref.invalidate);
      ref.invalidate(myBookingsProvider);
      context.push(Routes.myBookings);
    case NotificationTypes.opponentAnswer || NotificationTypes.opponentReminder:
      invalidateOpponents(ref.invalidate);
      context.push(Routes.myMatchRequests);
    // Subscriptions: the ground's Subscription page, with its billing
    // details (the manager), or the way to record a payment (admins).
    case NotificationTypes.subscriptionUpdated ||
          NotificationTypes.subscriptionShortened ||
          NotificationTypes.subscriptionEnding ||
          NotificationTypes.subscriptionEnded ||
          NotificationTypes.subscriptionLapsed ||
          NotificationTypes.subscriptionPaid ||
          NotificationTypes.subscriptionDue ||
          NotificationTypes.subscriptionClaim ||
          NotificationTypes.subscriptionClaimRejected ||
          NotificationTypes.subscriptionReminder
        when venueId != null:
      ref.invalidate(venueDetailsProvider(venueId));
      ref.invalidate(subscriptionPeriodsProvider(venueId));
      ref.invalidate(paymentClaimsProvider(venueId));
      context.push(Routes.venueSubscriptionFor(venueId));
    // A player's tournament has gone (cancelled or deleted): the ground's
    // manager sees their venue's tournaments, as the time it held is free.
    case NotificationTypes.tournamentGroundWithdrawn when venueId != null:
      ref.invalidate(venueTournamentsProvider(venueId));
      ref.invalidate(venueBookingsProvider(venueId));
      context.push(Routes.venueTournamentsFor(venueId));
    // Tournaments: an entry or payment opens the team (the manager answers
    // it there; the team sees where it stands), a match its page, the
    // manager's answer about the ground where the player runs it, the rest
    // the tournament (a request for the ground: its manager answers it
    // there). Reloaded, as they have changed.
    case _ when n.type.startsWith('tournament_') && n.tournamentId != null:
      final tournamentId = n.tournamentId!;
      final teamId = n.teamId;
      final matchId = n.matchId;
      ref.invalidate(tournamentPageProvider(tournamentId));
      ref.invalidate(myTeamProvider(tournamentId));
      if (teamId != null) {
        ref.invalidate(teamProvider(teamId));
        ref.invalidate(teamPaymentsProvider(teamId));
      }
      switch (n.type) {
        case NotificationTypes.tournamentMatchChanged ||
                NotificationTypes.tournamentResult ||
                NotificationTypes.tournamentMatchReminder
            when matchId != null:
          context.push(Routes.tournamentMatchFor(tournamentId, matchId));
        case NotificationTypes.tournamentRegistration ||
              NotificationTypes.tournamentTeamWithdrawn ||
              NotificationTypes.tournamentPaymentClaimed ||
              NotificationTypes.tournamentTeamStatus ||
              NotificationTypes.tournamentPayment
            when teamId != null:
          context.push(Routes.tournamentTeamFor(tournamentId, teamId));
        case NotificationTypes.tournamentGroundAnswer:
          ref.invalidate(myTournamentsProvider);
          context.push(Routes.manageTournamentFor(tournamentId));
        case NotificationTypes.tournamentGroundRequest when venueId != null:
          ref.invalidate(venueTournamentsProvider(venueId));
          context.push(Routes.tournamentFor(tournamentId));
        default:
          context.push(Routes.tournamentFor(tournamentId));
      }
  }
}
