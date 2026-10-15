import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/models/subscription.dart';
import '../data/subscription_repository.dart';
import 'venue_providers.dart';

// Riverpod providers: a ground's billing history, and what admins set for
// every ground. Screens watch these; these call the repositories in ../data/.
// The ground's current subscription comes with it (venueDetailsProvider).

/// A ground's billing history. Invalidate after a payment or free time.
final subscriptionPeriodsProvider = FutureProvider.autoDispose.family<List<SubscriptionPeriod>, String>(
    (ref, venueId) => ref.watch(subscriptionRepositoryProvider).getPeriods(venueId));

/// Admins (Billing): every ground's billing history, latest recorded first.
/// Invalidate with subscriptionPeriodsProvider.
final allSubscriptionPeriodsProvider = FutureProvider.autoDispose<List<SubscriptionPeriod>>(
    (ref) => ref.watch(subscriptionRepositoryProvider).getAllPeriods());

/// How managers pay, and the fee new grounds get. Invalidate after saving them.
final subscriptionSettingsProvider =
    FutureProvider.autoDispose<SubscriptionSettings>((ref) => ref.watch(subscriptionRepositoryProvider).getSettings());

/// A ground's 'I've paid' claims, latest first. Invalidate after sending,
/// withdrawing, approving or rejecting one.
final paymentClaimsProvider = FutureProvider.autoDispose.family<List<PaymentClaim>, String>(
    (ref, venueId) => ref.watch(subscriptionRepositoryProvider).getClaims(venueId));

/// Admins (Billing): every claim waiting to be checked. Invalidate with
/// paymentClaimsProvider.
final waitingClaimsProvider = FutureProvider.autoDispose<List<PaymentClaim>>(
    (ref) => ref.watch(subscriptionRepositoryProvider).getWaitingClaims());

/// A link to a receipt's photo, by its path.
final proofUrlProvider = FutureProvider.autoDispose.family<String, String>(
    (ref, path) => ref.watch(subscriptionRepositoryProvider).proofUrl(path));

/// After a ground's subscription changes (a payment, free time, a claim
/// sent, approved or rejected): everything that shows it.
void refreshSubscription(WidgetRef ref, String venueId) {
  ref.invalidate(venueDetailsProvider(venueId));
  ref.invalidate(subscriptionPeriodsProvider(venueId));
  ref.invalidate(allSubscriptionPeriodsProvider);
  ref.invalidate(paymentClaimsProvider(venueId));
  ref.invalidate(waitingClaimsProvider);
  ref.invalidate(allVenuesProvider);
  ref.invalidate(myVenuesProvider);
}
