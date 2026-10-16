import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/utils/bhutan_time.dart';
import '../../../core/utils/error_messages.dart';
import '../../../shared/models/ground_booking.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../../../shared/widgets/text_dialog.dart';
import '../data/booking_repository.dart';
import '../providers/booking_providers.dart';
import '../providers/opponent_providers.dart';
import '../providers/venue_providers.dart';

// What the venue does with a booking, from wherever it's shown: its
// details, a card's quick answer on Bookings, or Income's 'Mark paid'.

/// Runs [action] on [booking], loads again everything that shows it, and
/// says [done]. True once done; [error] words a failure when the usual
/// message won't do.
Future<bool> runBookingAction(
  BuildContext context,
  WidgetRef ref,
  GroundBooking booking,
  Future<void> Function(BookingRepository repo) action,
  String done, {
  String? Function(Object e)? error,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await action(ref.read(bookingRepositoryProvider));
    ref.invalidate(venueBookingsProvider(booking.venueId));
    ref.invalidate(dayBookingsProvider); // what was collected that day
    ref.invalidate(incomeReportProvider);
    ref.invalidate(venueOpponentPostsProvider(booking.venueId)); // cancelling or rejecting stops its search
    ref.invalidate(availabilityProvider((groundId: booking.groundId, day: BhutanTime.dayOf(booking.startsAt))));
    messenger.hideCurrentSnackBar(); // the news now, not after the last message
    messenger.showSnackBar(SnackBar(content: Text(done)));
    return true;
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(error?.call(e) ?? ErrorMessages.from(e))));
    return false;
  }
}

/// Marks [booking] paid (or not paid after all). [onBusy] says when it's
/// saving, and when it's done (either way).
Future<bool> setBookingPaid(BuildContext context, WidgetRef ref, GroundBooking booking, bool paid,
    {void Function(bool busy)? onBusy}) async {
  onBusy?.call(true);
  final done = await runBookingAction(
      context, ref, booking, (repo) => repo.setPaid(booking.id, paid), AppStrings.paymentChanged(paid: paid));
  onBusy?.call(false);
  return done;
}

/// Changes [booking]'s status, as the venue: confirming, rejecting and
/// cancelling ask for an optional message to the customer; the rest ask to
/// make sure. False when they think again, or it fails. [onBusy] says when
/// it's saving, and when it's done (either way).
Future<bool> changeBookingStatus(BuildContext context, WidgetRef ref, GroundBooking booking, String status,
    {void Function(bool busy)? onBusy}) async {
  Future<bool> run(String done, {String? note}) async {
    onBusy?.call(true);
    final ok = await runBookingAction(context, ref, booking, (repo) => repo.setStatus(booking.id, status, note: note), done);
    onBusy?.call(false);
    return ok;
  }

  if (booking.isBlock) {
    final ok = await confirm(context,
        title: AppStrings.removeBlockTitle, confirmLabel: AppStrings.removeBlock, destructive: true);
    if (!ok || !context.mounted) return false;
    return run(AppStrings.blockRemoved);
  }
  // Taken by phone: nobody to send a message to in the app.
  if (booking.isPhone && status == BookingStatus.cancelled) {
    final ok = await confirm(context,
        title: AppStrings.cancelBookingTitle,
        message: AppStrings.cancelPhoneBookingMessage,
        confirmLabel: AppStrings.cancelBooking,
        destructive: true);
    if (!ok || !context.mounted) return false;
    return run(AppStrings.phoneBookingCancelled);
  }
  String? note;
  switch (status) {
    case BookingStatus.confirmed || BookingStatus.rejected || BookingStatus.cancelled:
      note = await showTextDialog(
        context,
        title: switch (status) {
          BookingStatus.confirmed => AppStrings.confirmBookingTitle,
          BookingStatus.rejected => AppStrings.rejectBookingTitle,
          _ => AppStrings.cancelBookingTitle,
        },
        hint: switch (status) {
          BookingStatus.confirmed => AppStrings.confirmBookingHint,
          BookingStatus.rejected => AppStrings.rejectBookingHint,
          _ => AppStrings.cancelBookingVenueHint,
        },
        confirmLabel: switch (status) {
          BookingStatus.confirmed => AppStrings.confirmBooking,
          BookingStatus.rejected => AppStrings.rejectBooking,
          _ => AppStrings.cancelBooking,
        },
      );
      if (note == null) return false;
    default:
      final ok = await confirm(
        context,
        title: status == BookingStatus.completed ? AppStrings.markPlayed : AppStrings.markNoShow,
        confirmLabel: status == BookingStatus.completed ? AppStrings.markPlayed : AppStrings.markNoShow,
      );
      if (!ok) return false;
  }
  if (!context.mounted) return false;
  return run(AppStrings.bookingStatusChanged(status, byOwner: true), note: note);
}
