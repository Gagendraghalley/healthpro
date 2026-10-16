/// Every upload must go inside a folder named with the user's ID.
/// Storage security rules reject uploads anywhere else.
class StoragePaths {
  static String avatar(String userId) =>
      '$userId/avatar_${DateTime.now().millisecondsSinceEpoch}.jpg';

  static String cid(String userId) => '$userId/cid.jpg';

  static String certificate(String userId) => '$userId/certificate.jpg';

  static String workPhoto(String userId) => '$userId/work_${DateTime.now().millisecondsSinceEpoch}.jpg';

  static String jobPhoto(String userId) => '$userId/job_${DateTime.now().millisecondsSinceEpoch}.jpg';

  static String venueCover(String userId) => '$userId/venue_${DateTime.now().millisecondsSinceEpoch}.jpg';

  /// A photo of a ground sent for approval (private venue-applications),
  /// sent by someone with no account: under [folder], a random ID for that
  /// one application, as the upload rule expects (supabase/updates.sql,
  /// section 22). [index]: 0 to 4.
  static String venueApplicationPhoto(String folder, int index) => 'new/$folder/photo_$index.jpg';

  /// A photo of a receipt for a ground's subscription (private).
  static String paymentProof(String userId) => '$userId/receipt_${DateTime.now().millisecondsSinceEpoch}.jpg';

  /// A tournament's banner, logo or document, or a team's logo ([extension]: jpg, pdf...).
  static String tournamentFile(String userId, String extension) =>
      '$userId/tournament_${DateTime.now().millisecondsSinceEpoch}.$extension';
}
