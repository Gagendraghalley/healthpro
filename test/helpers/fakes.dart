import 'dart:async';
import 'dart:typed_data';

import 'package:sports_services/app.dart';
import 'package:sports_services/core/constants/app_constants.dart';
import 'package:sports_services/core/constants/dzongkhags.dart';
import 'package:sports_services/core/strings/app_strings.dart';
import 'package:sports_services/core/location/location_service.dart';
import 'package:sports_services/core/sharing/file_sharer.dart';
import 'package:sports_services/core/location/my_position.dart';
import 'package:sports_services/core/utils/geo_utils.dart';
import 'package:sports_services/features/admin/data/admin_repository.dart';
import 'package:sports_services/features/auth/data/auth_repository.dart';
import 'package:sports_services/features/customer/data/contact_repository.dart';
import 'package:sports_services/features/customer/data/directory_repository.dart';
import 'package:sports_services/features/customer/data/report_repository.dart';
import 'package:sports_services/features/customer/data/review_repository.dart';
import 'package:sports_services/features/customer/data/saved_workers_repository.dart';
import 'package:sports_services/features/grounds/data/booking_repository.dart';
import 'package:sports_services/features/grounds/data/inventory_repository.dart';
import 'package:sports_services/features/grounds/data/opponent_repository.dart';
import 'package:sports_services/features/grounds/logic/inventory_catalogue.dart';
import 'package:sports_services/features/grounds/data/subscription_repository.dart';
import 'package:sports_services/features/grounds/data/venue_application_repository.dart';
import 'package:sports_services/features/grounds/data/venue_repository.dart';
import 'package:sports_services/features/jobs/data/job_repository.dart';
import 'package:sports_services/features/notifications/data/notification_repository.dart';
import 'package:sports_services/features/notifications/data/push_repository.dart';
import 'package:sports_services/features/profile/data/profile_repository.dart';
import 'package:sports_services/features/tournaments/data/tournament_repository.dart';
import 'package:sports_services/features/worker/data/work_photo_repository.dart';
import 'package:sports_services/features/worker/data/worker_repository.dart';
import 'package:sports_services/core/utils/bhutan_time.dart';
import 'package:sports_services/shared/models/app_notification.dart';
import 'package:sports_services/shared/models/ground.dart';
import 'package:sports_services/shared/models/ground_booking.dart';
import 'package:sports_services/shared/models/contact_activity.dart';
import 'package:sports_services/shared/models/ground_lead.dart';
import 'package:sports_services/shared/models/income.dart';
import 'package:sports_services/shared/models/inventory_item.dart';
import 'package:sports_services/shared/models/job_request.dart';
import 'package:sports_services/shared/models/opponent_post.dart';
import 'package:sports_services/shared/models/profile.dart';
import 'package:sports_services/shared/models/regular_booking.dart';
import 'package:sports_services/shared/models/report.dart';
import 'package:sports_services/shared/models/review.dart';
import 'package:sports_services/shared/models/service_category.dart';
import 'package:sports_services/shared/models/subscription.dart';
import 'package:sports_services/shared/models/tournament.dart';
import 'package:sports_services/shared/models/tournament_extras.dart';
import 'package:sports_services/shared/models/tournament_match.dart';
import 'package:sports_services/shared/models/tournament_team.dart';
import 'package:sports_services/shared/models/venue.dart';
import 'package:sports_services/shared/models/venue_application.dart';
import 'package:sports_services/shared/models/venue_review.dart';
import 'package:sports_services/shared/models/verification.dart';
import 'package:sports_services/shared/models/work_photo.dart';
import 'package:sports_services/shared/models/worker_listing.dart';
import 'package:sports_services/shared/models/worker_profile.dart';
import 'package:sports_services/shared/models/worker_progress.dart';
import 'package:sports_services/shared/models/worker_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart' show GoogleSignInAccount;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthException, FunctionException, OAuthProvider, PostgrestException;

// The whole app with Supabase replaced by in-memory fakes.

/// The logged-in user's ID in every test.
const me = 'user-1';

typedef SentCode = ({String email, String? fullName, String? role});

/// Any code except 000000 logs in; so does [correctPassword]. Only
/// [registeredEmail] has an account already.
class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository({bool loggedIn = false, this.hasPassword = false}) : _loggedIn = loggedIn;

  static const correctPassword = 'druk-2026';
  static const registeredEmail = 'dorji@example.com';

  final _changes = StreamController<void>.broadcast();
  final sentCodes = <SentCode>[];
  final passwordLogIns = <String>[]; // the emails used
  String? savedPassword;
  bool _loggedIn;

  @override
  bool get isLoggedIn => _loggedIn;

  @override
  String? get userId => _loggedIn ? me : null;

  @override
  bool hasPassword;

  @override
  Stream<void> get authChanges => _changes.stream;

  @override
  Future<void> sendOtp({required String email, String? fullName, String? role}) async {
    sentCodes.add((email: email, fullName: fullName, role: role));
  }

  @override
  Future<void> verifyOtp({required String email, required String code}) async {
    if (code == '000000') {
      throw const AuthException('Token has expired or is invalid', code: 'otp_expired');
    }
    _loggedIn = true;
    _changes.add(null);
  }

  @override
  Future<bool> isEmailRegistered(String email) async => email == registeredEmail;

  /// config/dev.json has the Google client IDs, so the button shows.
  @override
  bool canUseGoogle = true;

  @override
  bool usesGoogle = false;

  /// False: the user closes Google's account picker instead of picking one.
  bool googlePicksAccount = true;
  int googleSignIns = 0;

  /// The email of the Google or Apple account picked: by default one that
  /// has an account.
  String? socialEmail = registeredEmail;

  @override
  Future<bool> signInWithGoogle({Future<void> Function(String? email)? beforeSignIn}) async {
    googleSignIns++;
    if (!googlePicksAccount) return false;
    await beforeSignIn?.call(socialEmail);
    _loggedIn = true;
    usesGoogle = true;
    _changes.add(null);
    return true;
  }

  /// iPhones only, so off unless a test turns it on.
  @override
  bool canUseApple = false;

  @override
  bool usesApple = false;

  /// False: the user closes Apple's sheet instead. [appleName] is the name
  /// Apple shares (only on an Apple ID's first sign-in), or null.
  bool applePicksAccount = true;
  String? appleName;
  int appleSignIns = 0;

  @override
  Future<bool> signInWithApple({
    required void Function(String fullName) onName,
    Future<void> Function(String? email)? beforeSignIn,
  }) async {
    appleSignIns++;
    if (!applePicksAccount) return false;
    await beforeSignIn?.call(socialEmail);
    if (appleName != null) onName(appleName!);
    _loggedIn = true;
    usesApple = true;
    _changes.add(null);
    return true;
  }

  /// The website's ways in; these tests run as the phone apps, which never use them.
  @override
  Future<bool> signInOnWeb(OAuthProvider provider) => throw UnsupportedError('Website only');

  @override
  Future<void> get googleReadyOnWeb => throw UnsupportedError('Website only');

  @override
  Stream<GoogleSignInAccount> get googleAccountsOnWeb => throw UnsupportedError('Website only');

  @override
  Future<bool> signInWithGoogleAccount(GoogleSignInAccount account,
          {Future<void> Function(String? email)? beforeSignIn}) =>
      throw UnsupportedError('Website only');

  @override
  Future<void> signInWithPassword({required String email, required String password}) async {
    passwordLogIns.add(email);
    if (email != registeredEmail || password != correctPassword) {
      throw const AuthException('Invalid login credentials',
          statusCode: '400', code: 'invalid_credentials');
    }
    _loggedIn = true;
    _changes.add(null);
  }

  /// Like the real one, authChanges doesn't fire: the user stays logged in.
  @override
  Future<void> setPassword(String password) async {
    savedPassword = password;
    hasPassword = true;
  }

  @override
  Future<void> signOut() async {
    _loggedIn = false;
    _changes.add(null);
  }
}

class FakeProfileRepository implements ProfileRepository {
  FakeProfileRepository(this.profile);

  Profile profile;
  Uint8List? lastPhoto;
  bool deleted = false;

  @override
  Future<Profile?> getMyProfile() async => profile;

  @override
  Future<void> deleteAccount() async => deleted = true;

  @override
  Future<void> ensureMyProfile() async {} // the fake user always has one

  @override
  Future<void> updateProfile({
    required String fullName,
    String? dzongkhag,
    String? town,
    Uint8List? photo,
  }) async {
    lastPhoto = photo;
    profile = Profile(
      id: profile.id,
      fullName: fullName,
      role: profile.role,
      roles: profile.roles,
      email: profile.email,
      avatarUrl: profile.avatarUrl,
      dzongkhag: dzongkhag,
      town: town,
    );
  }

  /// Like the real one: only a profile without a name (as an Apple sign-up
  /// makes it) takes [fullName].
  @override
  Future<void> setMyNameIfEmpty(String fullName) async {
    if (profile.fullName.isNotEmpty) return;
    profile = Profile(
      id: profile.id,
      fullName: fullName,
      role: profile.role,
      roles: profile.roles,
      email: profile.email,
      isActive: profile.isActive,
    );
  }

  /// Like book_ground: a profile with no phone keeps the one booked with.
  void keepPhoneIfNone(String phone) {
    if ((profile.phone ?? '').isNotEmpty) return;
    profile = Profile(
      id: profile.id,
      fullName: profile.fullName,
      role: profile.role,
      roles: profile.roles,
      email: profile.email,
      phone: phone,
      avatarUrl: profile.avatarUrl,
      dzongkhag: profile.dzongkhag,
      town: profile.town,
      isActive: profile.isActive,
      deactivatedReason: profile.deactivatedReason,
    );
  }

  // Like the database, these only change a customer or a worker; never an admin.
  @override
  Future<void> becomeCustomer() async => _switch(from: UserRole.worker, to: UserRole.customer);

  void _switch({required String from, required String to}) {
    if (profile.role != from) return;
    profile = _with(role: to);
  }

  /// The account was made just now (by a Google sign-in), for claimSignUpRole.
  bool isNewAccount = false;
  final claimedRoles = <String>[];

  /// Like claim_signup_role: only a new account that is just a customer
  /// takes the role, and then has only that one.
  @override
  Future<void> claimSignUpRole(String role) async {
    claimedRoles.add(role);
    if (!isNewAccount || profile.role != UserRole.customer || profile.roles.any((r) => r != UserRole.customer)) {
      return;
    }
    profile = Profile(
      id: profile.id,
      fullName: profile.fullName,
      role: role,
      roles: [role],
      email: profile.email,
      isActive: profile.isActive,
    );
  }

  final addedRoles = <String>[];

  /// Like add_my_role: the account keeps its roles and gains [role]; a
  /// player who adds home services becomes a customer.
  @override
  Future<void> addRole(String role) async {
    addedRoles.add(role);
    profile = _with(
      role: role == UserRole.customer && profile.role == UserRole.player ? UserRole.customer : profile.role,
      roles: {...profile.roles, role},
    );
  }

  /// [profile] with another main role, keeping (like the database) the
  /// customer and player roles it had.
  Profile _with({required String role, Iterable<String> roles = const []}) => Profile(
        id: profile.id,
        fullName: profile.fullName,
        role: role,
        roles: {role, ...profile.roles, ...roles}
            .where((r) => r == role || UserRole.addable.contains(r))
            .toList(),
        email: profile.email,
        phone: profile.phone,
        avatarUrl: profile.avatarUrl,
        dzongkhag: profile.dzongkhag,
        town: profile.town,
        isActive: profile.isActive,
        deactivatedReason: profile.deactivatedReason,
      );
}

class FakeWorkerRepository implements WorkerRepository {
  FakeWorkerRepository({this.workerProfile, this.services = const [], this.verification});

  WorkerProfile? workerProfile;
  List<WorkerService> services;
  Verification? verification;
  int verificationsSent = 0;
  int reviewRequests = 0;
  final availabilityChanges = <bool>[];

  @override
  Future<WorkerProgress> getMyProgress() async {
    final worker = workerProfile;
    if (worker == null) return WorkerProgress.notStarted;
    return WorkerProgress(
      hasProfile: true,
      hasServices: services.isNotEmpty,
      hasVerification: verification != null,
      status: worker.verificationStatus,
    );
  }

  @override
  Future<WorkerProfile?> getMyWorkerProfile() async => workerProfile;

  @override
  Future<void> saveWorkerDetails({
    required String whatsappNumber,
    required int yearsExperience,
    String? bio,
  }) async {
    workerProfile = WorkerProfile(
      id: me,
      whatsappNumber: whatsappNumber,
      yearsExperience: yearsExperience,
      bio: bio,
      isAvailable: workerProfile?.isAvailable ?? true,
      verificationStatus: workerProfile?.verificationStatus ?? VerificationStatus.pending,
      adminNotes: workerProfile?.adminNotes,
    );
  }

  @override
  Future<List<WorkerService>> getMyServices() async => services;

  @override
  Future<void> saveServices(Map<String, String?> priceNotes) async {
    services = [
      for (final entry in priceNotes.entries)
        WorkerService(workerId: me, categoryId: entry.key, priceNote: entry.value),
    ];
  }

  @override
  Future<Verification?> getMyVerification() async => verification;

  @override
  Future<void> submitVerification({Uint8List? cid, Uint8List? certificate}) async {
    verificationsSent++;
    verification = Verification(workerId: me, cidPath: '$me/cid.jpg', submittedAt: DateTime.now());
  }

  @override
  Future<void> setAvailability(bool available) async => availabilityChanges.add(available);

  @override
  Future<void> requestReview() async {
    reviewRequests++;
    final worker = workerProfile!;
    workerProfile = WorkerProfile(
      id: worker.id,
      yearsExperience: worker.yearsExperience,
      isAvailable: worker.isAvailable,
      verificationStatus: VerificationStatus.pending,
    );
  }
}

class FakeDirectoryRepository implements DirectoryRepository {
  FakeDirectoryRepository({
    this.categories = const [plumber, electrician],
    this.workers = const [],
    this.services = const {},
  });

  final List<ServiceCategory> categories;
  final List<WorkerListing> workers;
  final Map<String, List<WorkerService>> services; // by worker ID

  @override
  Future<List<ServiceCategory>> getCategories() async => categories;

  @override
  Future<List<WorkerResult>> searchWorkers({
    required String categoryId,
    required String? dzongkhag,
    required WorkerSort sort,
    bool includeUnlisted = false,
  }) async {
    return [
      for (final worker in workers)
        if ((dzongkhag == null || worker.dzongkhag == dzongkhag) &&
            (worker.isApproved || includeUnlisted))
          for (final service in services[worker.id] ?? const <WorkerService>[])
            if (service.categoryId == categoryId) (worker: worker, priceNote: service.priceNote),
    ];
  }

  @override
  Future<List<WorkerListing>> searchByName(String query) async => workers
      .where((w) => w.isApproved && w.fullName.toLowerCase().contains(query.trim().toLowerCase()))
      .toList();

  @override
  Future<WorkerDetails?> getWorker(String id) async {
    final worker = workers.where((w) => w.id == id).firstOrNull;
    return worker == null ? null : (worker: worker, services: services[id] ?? const []);
  }
}

class FakeReviewRepository implements ReviewRepository {
  FakeReviewRepository([List<Review>? reviews]) : reviews = reviews ?? [];

  final List<Review> reviews;

  @override
  Future<List<Review>> getReviews(String workerId) async =>
      reviews.where((r) => r.workerId == workerId).toList();

  @override
  Future<Review?> getMyReview(String workerId) async =>
      reviews.where((r) => r.workerId == workerId && r.customerId == me).firstOrNull;

  @override
  Future<void> saveReview({required String workerId, required int rating, String? comment}) async {
    reviews.removeWhere((r) => r.workerId == workerId && r.customerId == me);
    reviews.insert(
      0,
      Review(
        id: 'review-${reviews.length + 1}',
        workerId: workerId,
        customerId: me,
        rating: rating,
        comment: comment,
        createdAt: DateTime(2026, 9, 28),
      ),
    );
  }

  final replies = <({String reviewId, String reply})>[];

  @override
  Future<void> replyToReview(String reviewId, String reply) async {
    replies.add((reviewId: reviewId, reply: reply));
    final i = reviews.indexWhere((r) => r.id == reviewId);
    final r = reviews[i];
    reviews[i] = Review(
      id: r.id,
      workerId: r.workerId,
      customerId: r.customerId,
      rating: r.rating,
      comment: r.comment,
      createdAt: r.createdAt,
      reply: reply,
      repliedAt: DateTime(2026, 9, 29),
    );
  }
}

/// Approving or deactivating changes [directory] and [users], as the database would.
class FakeAdminRepository implements AdminRepository {
  FakeAdminRepository(this.directory, this.users, [List<Report>? reports, List<GroundLead>? leads])
      : reports = reports ?? [],
        leads = leads ?? [];

  final FakeDirectoryRepository directory;
  final List<Profile> users;
  final List<Report> reports;
  final List<GroundLead> leads; // grounds to invite
  final savedLeads = <GroundLead>[];

  @override
  Future<List<GroundLead>> getGroundLeads() async => [...leads];

  @override
  Future<GroundLead?> getGroundLead(String id) async => leads.where((l) => l.id == id).firstOrNull;

  /// Like ground_leads' unique name: another in the dzongkhag with the same
  /// name, spaces and punctuation aside, is refused (23505).
  @override
  Future<GroundLead> saveGroundLead(GroundLead lead) async {
    String key(String name) => name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    if (leads.any((l) => l.id != lead.id && l.dzongkhag == lead.dzongkhag && key(l.name) == key(lead.name))) {
      throw const PostgrestException(
          message: 'duplicate key value violates unique constraint "ground_leads_name_idx"', code: '23505');
    }
    savedLeads.add(lead);
    leads[leads.indexWhere((l) => l.id == lead.id)] = lead;
    return lead;
  }

  /// As saveGroundLead, a name another in the dzongkhag has is refused (23505).
  @override
  Future<GroundLead> addGroundLead(GroundLead lead) async {
    String key(String name) => name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    if (leads.any((l) => l.dzongkhag == lead.dzongkhag && key(l.name) == key(lead.name))) {
      throw const PostgrestException(
          message: 'duplicate key value violates unique constraint "ground_leads_name_idx"', code: '23505');
    }
    final added = GroundLead.fromJson({
      ...lead.toUpdateJson(),
      'id': 'lead-new-${leads.length + 1}',
      'dzongkhag': lead.dzongkhag,
      'status': GroundLeadStatus.fresh,
    });
    leads.add(added);
    return added;
  }

  @override
  Future<void> markGroundLeadJoined(String leadId, String venueId) async => _link(leadId, venueId, joined: true);

  @override
  Future<void> linkGroundLead(String leadId, String venueId) async => _link(leadId, venueId, joined: false);

  void _link(String leadId, String venueId, {required bool joined}) {
    final i = leads.indexWhere((l) => l.id == leadId);
    final l = leads[i];
    leads[i] = GroundLead(
      id: l.id,
      name: l.name,
      kind: l.kind,
      sports: l.sports,
      dzongkhag: l.dzongkhag,
      town: l.town,
      address: l.address,
      phone: l.phone,
      links: l.links,
      isIndoor: l.isIndoor,
      pricePerHourNu: l.pricePerHourNu,
      notes: l.notes,
      sources: l.sources,
      confidence: l.confidence,
      status: joined ? GroundLeadStatus.joined : l.status,
      adminNote: l.adminNote,
      venueId: venueId,
      updatedAt: l.updatedAt,
    );
  }

  final decisions = <({String workerId, String status, String? note})>[];
  final activations = <({String userId, bool active, String? reason})>[];

  @override
  Future<List<Report>> getReports({required String status}) async =>
      reports.where((r) => r.status == status).toList();

  @override
  Future<void> setReportStatus(String reportId, String status) async {
    final i = reports.indexWhere((r) => r.id == reportId);
    final r = reports[i];
    reports[i] = Report(
      id: r.id,
      workerId: r.workerId,
      workerName: r.workerName,
      reporterName: r.reporterName,
      reporterEmail: r.reporterEmail,
      reason: r.reason,
      details: r.details,
      status: status,
      createdAt: r.createdAt,
    );
  }

  @override
  Future<List<WorkerListing>> getPendingWorkers() async =>
      directory.workers.where((w) => w.verificationStatus == VerificationStatus.pending).toList();

  @override
  Future<WorkerDocuments?> getDocuments(String workerId) async => null;

  @override
  Future<void> setVerification(String workerId, String status, {String? note}) async {
    decisions.add((workerId: workerId, status: status, note: note));
    _updateWorker(workerId, status: status);
  }

  @override
  Future<List<Profile>> getUsers({String search = '', String? role}) async => users
      .where((u) =>
          (u.fullName.toLowerCase().contains(search.toLowerCase()) ||
              (u.email ?? '').toLowerCase().contains(search.toLowerCase())) &&
          (role == null || u.allRoles.contains(role)))
      .toList();

  @override
  Future<void> setUserActive(String userId, {required bool active, String? reason}) async {
    activations.add((userId: userId, active: active, reason: reason));
    final i = users.indexWhere((u) => u.id == userId);
    if (i >= 0) {
      final u = users[i];
      users[i] = Profile(
        id: u.id,
        fullName: u.fullName,
        role: u.role,
        email: u.email,
        isActive: active,
        deactivatedReason: active ? null : reason,
      );
    }
    _updateWorker(userId, isActive: active);
  }

  final roleChanges = <({String userId, Set<String> roles})>[];

  /// Like set_user_roles: exactly [roles], and the main role follows.
  @override
  Future<void> setUserRoles(String userId, Set<String> roles) async {
    roleChanges.add((userId: userId, roles: roles));
    final i = users.indexWhere((u) => u.id == userId);
    final u = users[i];
    final main = UserRole.mainOf(roles);
    users[i] = Profile(
      id: u.id,
      fullName: u.fullName,
      role: main,
      roles: [main, ...roles.where((r) => r != main)],
      email: u.email,
      isActive: u.isActive,
      deactivatedReason: u.deactivatedReason,
    );
  }

  final deletedUsers = <String>[];

  /// Like delete-account: the account goes, and a worker leaves the directory.
  @override
  Future<void> deleteUser(String userId) async {
    deletedUsers.add(userId);
    users.removeWhere((u) => u.id == userId);
    directory.workers.removeWhere((w) => w.id == userId);
  }

  void _updateWorker(String id, {String? status, bool? isActive}) {
    final i = directory.workers.indexWhere((w) => w.id == id);
    if (i < 0) return;
    final w = directory.workers[i];
    directory.workers[i] = WorkerListing(
      id: w.id,
      fullName: w.fullName,
      dzongkhag: w.dzongkhag,
      town: w.town,
      bio: w.bio,
      yearsExperience: w.yearsExperience,
      whatsappNumber: w.whatsappNumber,
      isAvailable: w.isAvailable,
      avgRating: w.avgRating,
      reviewCount: w.reviewCount,
      verificationStatus: status ?? w.verificationStatus,
      isActive: isActive ?? w.isActive,
    );
  }
}

class FakeReportRepository implements ReportRepository {
  final reports = <({String workerId, String reason, String? details})>[];

  @override
  Future<void> submitReport({required String workerId, required String reason, String? details}) async {
    reports.add((workerId: workerId, reason: reason, details: details));
  }
}

/// Like Realtime, every change sends the whole list again, newest first.
/// [arrive] is a notification the database has just added.
class FakeNotificationRepository implements NotificationRepository {
  FakeNotificationRepository([List<AppNotification>? notifications])
      : notifications = notifications ?? [];

  final List<AppNotification> notifications;
  final _changes = StreamController<List<AppNotification>>.broadcast();

  void arrive(AppNotification notification) {
    notifications.insert(0, notification);
    _changes.add([...notifications]);
  }

  @override
  Stream<List<AppNotification>> watchMine() async* {
    yield [...notifications];
    yield* _changes.stream;
  }

  @override
  Future<void> markRead(String id) async => _markRead((n) => n.id == id);

  @override
  Future<void> markAllRead() async => _markRead((_) => true);

  void _markRead(bool Function(AppNotification) which) {
    for (final (i, n) in notifications.indexed) {
      if (which(n)) notifications[i] = n.markedRead(DateTime(2026, 9, 29));
    }
    _changes.add([...notifications]);
  }
}

/// Counts registrations; [tap] is the user tapping a push notification.
/// [iconNumber]: what the iPhone's app icon last showed.
class FakePushRepository implements PushRepository {
  int registrations = 0;
  int unregistrations = 0;
  int? iconNumber;
  final _taps = StreamController<Map<String, dynamic>>.broadcast();

  void tap(Map<String, dynamic> data) => _taps.add(data);

  @override
  Future<void> register() async => registrations++;

  @override
  Future<void> unregister() async => unregistrations++;

  @override
  Future<void> showUnread(int count) async => iconNumber = count;

  @override
  Stream<Map<String, dynamic>> get openedNotifications => _taps.stream;
}

/// [contacted]: workers the customer has been in touch with, so may review.
/// [activity]: everyone who got in touch, as admins see them (newest first);
/// managers' counts are made from it.
class FakeContactRepository implements ContactRepository {
  FakeContactRepository(this.contacted, [List<ContactActivity>? activity]) : activity = activity ?? [];

  final Set<String> contacted;
  final List<ContactActivity> activity;
  final recorded = <({String workerId, String method})>[];
  final recordedVenues = <({String venueId, String method, ContactArea? area})>[];

  @override
  Future<void> recordContact(String workerId, String method, {ContactArea? area}) async {
    recorded.add((workerId: workerId, method: method));
    contacted.add(workerId);
  }

  @override
  Future<void> recordVenueContact(String venueId, String method, {ContactArea? area}) async {
    recordedVenues.add((venueId: venueId, method: method, area: area));
  }

  @override
  Future<bool> hasContacted(String workerId) async => contacted.contains(workerId);

  @override
  Future<ContactSummary> getVenueSummary(String venueId, DateTime firstDay, DateTime lastDay) async {
    final from = BhutanTime.at(firstDay, 0), until = BhutanTime.at(lastDay, 24);
    final rows = <String?, Map<String, dynamic>>{};
    for (final a in activity) {
      if (a.venueId != venueId || a.createdAt.isBefore(from) || !a.createdAt.isBefore(until)) continue;
      final row = rows[a.dzongkhag] ??= {'dzongkhag': a.dzongkhag, 'calls': 0, 'whatsapps': 0, 'bookings': 0};
      final key = switch (a.method) {
        ContactMethod.whatsapp => 'whatsapps',
        ContactMethod.booking => 'bookings',
        _ => 'calls',
      };
      row[key] = (row[key] as int) + 1;
    }
    return ContactSummary.fromRows(rows.values);
  }

  @override
  Future<List<ContactActivity>> getActivity({DateTime? since, int limit = 500}) async =>
      activity.where((a) => since == null || !a.createdAt.isBefore(since)).take(limit).toList();
}

/// [saved] holds worker IDs, most recently saved first.
class FakeSavedWorkersRepository implements SavedWorkersRepository {
  FakeSavedWorkersRepository(this.directory, this.saved);

  final FakeDirectoryRepository directory;
  final List<String> saved;

  @override
  Future<List<WorkerListing>> getSavedWorkers() async => [
        for (final id in saved)
          ...directory.workers.where((w) => w.id == id && w.isApproved && w.isActive),
      ];

  @override
  Future<bool> isSaved(String workerId) async => saved.contains(workerId);

  @override
  Future<void> setSaved(String workerId, {required bool saved}) async {
    this.saved.remove(workerId);
    if (saved) this.saved.insert(0, workerId);
  }
}

/// Photos by worker ID. Adding needs the phone's camera, so tests don't.
class FakeWorkPhotoRepository implements WorkPhotoRepository {
  FakeWorkPhotoRepository(this.photos);

  final Map<String, List<WorkPhoto>> photos;

  @override
  Future<List<WorkPhoto>> getPhotos(String workerId) async => [...?photos[workerId]];

  @override
  Future<void> addPhoto(Uint8List photo) async {
    final mine = photos.putIfAbsent(me, () => []);
    mine.insert(0, WorkPhoto(id: 'photo-${mine.length + 1}', workerId: me, path: '$me/new.jpg', url: ''));
  }

  @override
  Future<void> deletePhoto(WorkPhoto photo) async => photos[photo.workerId]?.remove(photo);
}

/// Like the database: one open request per customer and worker, and only
/// allowed status changes. [me] is the customer or the worker.
class FakeJobRepository implements JobRepository {
  FakeJobRepository(this.jobs);

  final List<JobRequest> jobs;
  final photosSent = <Uint8List>[];

  @override
  Future<List<JobRequest>> getMyJobs({required bool asWorker}) async =>
      jobs.where((j) => (asWorker ? j.workerId : j.customerId) == me).toList();

  @override
  Future<void> sendRequest({
    required String workerId,
    String? categoryId,
    required String description,
    String? whenNeeded,
    required String address,
    required String contactPhone,
    Uint8List? photo,
  }) async {
    if (jobs.any((j) => j.customerId == me && j.workerId == workerId && j.isOpen)) {
      throw const PostgrestException(message: 'duplicate key value', code: '23505');
    }
    if (photo != null) photosSent.add(photo);
    jobs.insert(
      0,
      JobRequest(
        id: 'job-${jobs.length + 1}',
        customerId: me,
        workerId: workerId,
        customerName: 'Test',
        description: description,
        whenNeeded: whenNeeded,
        address: address,
        contactPhone: contactPhone,
        status: JobStatus.pending,
        createdAt: DateTime.now(),
      ),
    );
  }

  @override
  Future<void> setStatus(String requestId, String status, {String? note}) async {
    final i = jobs.indexWhere((j) => j.id == requestId);
    final accepting = status == JobStatus.accepted || status == JobStatus.declined;
    jobs[i] = jobs[i].withStatus(status, note: accepting && (note ?? '').isNotEmpty ? note : null);
  }

  @override
  Future<String> photoUrl(String path) async => 'https://example.com/$path';
}

/// Like the database: customers see listed venues (with an active manager,
/// and a ground taking bookings with some timings); their manager ([me]) and
/// admins see any.
/// Free times come from the open [bookings], which FakeBookingRepository shares.
class FakeVenueRepository implements VenueRepository {
  FakeVenueRepository({
    required this.venues,
    required this.grounds,
    required this.reviews,
    required this.bookings,
    this.viewerIsAdmin = false,
  });

  final List<Venue> venues;
  final List<Ground> grounds;
  final List<VenueReview> reviews;
  final List<GroundBooking> bookings;
  final bool viewerIsAdmin;
  final regulars = <RegularBooking>[]; // FakeBookingRepository adds and removes them
  final added = <VenueDraft>[];
  final savedGrounds = <GroundDraft>[];
  final savedSlots = <({String groundId, List<TimeSlot> slots})>[];
  final accounts = <({String email, String fullName, String? phone})>[];
  final managerChanges = <({String venueId, String? managerId})>[];
  bool managerNotAllowed = false; // the email is an admin's or a worker's

  /// Like venue_directory: listed with a ground taking bookings, or shown
  /// before it has a manager with a ground, timings or not.
  bool _listed(Venue v) =>
      (v.isListed && grounds.any((g) => g.venueId == v.id && g.isActive && g.slots.isNotEmpty)) ||
      (v.shownBeforeManager && grounds.any((g) => g.venueId == v.id && g.isActive));

  void _replace(String id, Venue Function(Venue v) change) {
    final i = venues.indexWhere((v) => v.id == id);
    venues[i] = change(venues[i]);
  }

  @override
  Future<List<Venue>> getVenues({String? dzongkhag}) async =>
      venues.where((v) => _listed(v) && (dzongkhag == null || v.dzongkhag == dzongkhag)).toList();

  @override
  Future<List<Venue>> searchVenues(String query) async {
    final term = query.trim().toLowerCase();
    return venues
        .where((v) =>
            _listed(v) &&
            [v.name, v.town ?? '', v.dzongkhag].any((field) => field.toLowerCase().contains(term)))
        .toList();
  }

  @override
  Future<VenueDetails?> getVenue(String id) async {
    final venue = venues.where((v) => v.id == id).firstOrNull;
    if (venue == null || !(_listed(venue) || venue.managerId == me || viewerIsAdmin)) return null;
    return (venue: venue, grounds: grounds.where((g) => g.venueId == id).toList());
  }

  @override
  Future<List<BusyTime>> getAvailability(String groundId, DateTime day) async => [
        for (final r in regulars)
          if (r.groundId == groundId && r.weekday == BhutanTime.weekdayOf(day))
            (start: BhutanTime.at(day, r.startHour), end: BhutanTime.at(day, r.endHour), blocked: false, confirmed: true, regular: true),
        for (final b in bookings)
          if (b.groundId == groundId && b.isOpen && BhutanTime.dayOf(b.startsAt) == day)
            (
              start: b.startsAt,
              end: b.endsAt,
              blocked: b.isBlock,
              confirmed: b.status == BookingStatus.confirmed,
              regular: false,
            ),
      ];

  /// Like free_ground_times: each listed ground's times on [day] that
  /// haven't started, less those a regular booking or an open booking has
  /// some of.
  @override
  Future<List<FreeTime>> getFreeTimes(DateTime day, {String? dzongkhag}) async {
    final now = DateTime.now();
    final free = <FreeTime>[];
    for (final v in venues.where((v) => _listed(v) && (dzongkhag == null || v.dzongkhag == dzongkhag))) {
      for (final g in grounds.where((g) => g.venueId == v.id && g.isActive)) {
        for (final slot in g.slotsOn(day)) {
          final start = BhutanTime.at(day, slot.startHour);
          final end = BhutanTime.at(day, slot.endHour);
          final taken = regulars.any((r) =>
                  r.groundId == g.id && r.weekday == slot.weekday && r.startHour < slot.endHour && slot.startHour < r.endHour) ||
              bookings.any((b) => b.groundId == g.id && b.isOpen && b.startsAt.isBefore(end) && b.endsAt.isAfter(start));
          if (start.isAfter(now) && !taken) {
            free.add((venueId: v.id, groundId: g.id, sport: g.sport, start: start, end: end, priceNu: g.priceOf(slot)));
          }
        }
      }
    }
    return free..sort((a, b) => a.start.compareTo(b.start));
  }

  @override
  Future<List<VenueReview>> getReviews(String venueId) async => reviews.where((r) => r.venueId == venueId).toList();

  @override
  Future<VenueReview?> getMyReview(String venueId) async =>
      reviews.where((r) => r.venueId == venueId && r.customerId == me).firstOrNull;

  @override
  Future<void> saveReview({required String venueId, required int rating, String? comment}) async {
    reviews.removeWhere((r) => r.venueId == venueId && r.customerId == me);
    reviews.insert(
      0,
      VenueReview(
          id: 'review-${reviews.length + 1}',
          venueId: venueId,
          customerId: me,
          rating: rating,
          comment: comment,
          createdAt: DateTime(2026, 9, 30)),
    );
  }

  @override
  Future<List<Venue>> getMyVenues() async => venues.where((v) => v.managerId == me).toList();

  @override
  Future<void> updateVenue(String venueId, VenueDraft draft, {Uint8List? cover}) async => _replace(venueId,
      (v) => venueFrom(draft, id: venueId, manager: v.managerId, active: v.isActive, subscription: v.subscription));

  @override
  Future<void> setVenueActive(String venueId, bool active) async => _replace(
      venueId,
      (v) => venueFrom(_draftOf(v),
          id: v.id,
          manager: v.managerId,
          active: active,
          subscription: v.subscription,
          subscribed: v.subscription != null,
          coverUrl: v.coverUrl,
          listedBeforeManager: v.listedBeforeManager));

  @override
  Future<void> setListedBeforeManager(String venueId, bool listed) async {
    final v = venues.firstWhere((v) => v.id == venueId);
    // As venues_listed_before_manager_check.
    if (listed && (v.coverUrl == null || v.coordinates == null)) {
      throw const PostgrestException(message: 'violates check constraint', code: '23514');
    }
    _replace(
        venueId,
        (v) => venueFrom(_draftOf(v),
            id: v.id,
            manager: v.managerId,
            active: v.isActive,
            subscription: v.subscription,
            subscribed: v.subscription != null,
            coverUrl: v.coverUrl,
            pendingManagerName: v.pendingManagerName,
            pendingManagerPhone: v.pendingManagerPhone,
            listedBeforeManager: listed));
  }

  /// What section 14's functions do to the venues row (FakeSubscriptionRepository).
  void setSubscription(String venueId, VenueSubscription subscription) => _replace(
      venueId,
      (v) => venueFrom(_draftOf(v),
          id: v.id,
          manager: v.managerId,
          managerName: v.managerName,
          managerEmail: v.managerEmail,
          active: v.isActive,
          subscription: subscription));

  /// Like the grounds row: its type and price; the timings stay.
  @override
  Future<void> saveGround(String venueId, GroundDraft draft) async {
    savedGrounds.add(draft);
    final old = grounds.where((g) => g.id == draft.id).firstOrNull;
    grounds.removeWhere((g) => g.id == draft.id);
    grounds.add(groundFrom(draft, id: draft.id ?? 'ground-new-${savedGrounds.length}', venueId: venueId,
        slots: old?.slots ?? const []));
  }

  @override
  Future<void> saveTimeSlots(String groundId, List<TimeSlot> slots) async {
    savedSlots.add((groundId: groundId, slots: slots));
    final i = grounds.indexWhere((g) => g.id == groundId);
    final g = grounds[i];
    grounds[i] = Ground(
      id: g.id,
      venueId: g.venueId,
      name: g.name,
      sport: g.sport,
      pricePerHourNu: g.pricePerHourNu,
      eveningPriceNu: g.eveningPriceNu,
      eveningFromHour: g.eveningFromHour,
      isActive: g.isActive,
      slots: [...slots.toSet()]..sort(TimeSlot.byTime),
    );
  }

  @override
  Future<List<Venue>> getAllVenues() async => [...venues];

  /// Like add_venue: the venue, its manager and its type and price, or none
  /// of them. Without a manager: who they'll be, whether players see it
  /// meanwhile (with its photo and place on the map), and no free month yet.
  @override
  Future<String> addVenue(
    VenueDraft draft, {
    required String? managerId,
    required GroundDraft ground,
    Uint8List? cover,
    String? pendingManagerName,
    String? pendingManagerPhone,
    bool listedBeforeManager = false,
  }) async {
    if (managerNotAllowed && managerId != null) {
      throw const PostgrestException(message: "This account can't manage a venue", code: '22023');
    }
    final shown = managerId == null && listedBeforeManager;
    if (shown && (cover == null || draft.coordinates == null)) {
      throw const PostgrestException(message: 'violates check constraint', code: '23514');
    }
    added.add(draft);
    final id = 'venue-new-${added.length}';
    final account = managerId == null ? null : accounts.lastOrNull;
    venues.add(venueFrom(draft,
        id: id,
        manager: managerId,
        managerName: account?.fullName,
        managerEmail: account?.email,
        // The photo isn't uploaded anywhere here, so there's no address to load it from.
        pendingManagerName: managerId == null ? pendingManagerName : null,
        pendingManagerPhone: managerId == null ? pendingManagerPhone : null,
        listedBeforeManager: shown,
        // Its free month (start_free_trial), once it has a manager.
        subscribed: managerId != null,
        subscription: _freeMonth()));
    savedGrounds.add(ground);
    grounds.add(groundFrom(ground, id: 'ground-new-${savedGrounds.length}', venueId: id));
    return id;
  }

  @override
  Future<ManagerAccount> createManagerAccount({required String email, required String fullName, String? phone}) async {
    accounts.add((email: email, fullName: fullName, phone: phone));
    return (userId: 'manager-${accounts.length}', created: true);
  }

  final deleted = <String>[]; // venues an admin deleted

  /// Like delete_venue: the venue, and what's its with it.
  @override
  Future<void> deleteVenue(String venueId) async {
    final groundIds = {for (final g in grounds) if (g.venueId == venueId) g.id};
    venues.removeWhere((v) => v.id == venueId);
    grounds.removeWhere((g) => g.venueId == venueId);
    bookings.removeWhere((b) => groundIds.contains(b.groundId));
    deleted.add(venueId);
  }

  @override
  Future<void> setVenueManager(String venueId, String? managerId) async {
    if (managerNotAllowed) {
      throw const PostgrestException(message: "This account can't manage a venue", code: '22023');
    }
    managerChanges.add((venueId: venueId, managerId: managerId));
    final account = managerId == null ? null : accounts.lastOrNull;
    // Its first manager starts its free month, and what was kept before goes.
    _replace(
      venueId,
      (v) => venueFrom(_draftOf(v),
          id: v.id,
          manager: managerId,
          managerName: account?.fullName,
          managerEmail: account?.email,
          active: v.isActive,
          coverUrl: v.coverUrl,
          subscribed: v.subscription != null || managerId != null,
          subscription: v.subscription ?? _freeMonth()),
    );
  }

  static VenueSubscription _freeMonth() =>
      VenueSubscription(endsAt: VenueSubscription.periodEnd(DateTime.now(), months: 1), kind: SubscriptionKind.trial);

  final managerEdits = <({String venueId, String fullName, String phone})>[];

  /// Like update_venue_manager: the manager's name and phone, their email kept.
  @override
  Future<void> updateVenueManager(String venueId, {required String fullName, required String phone}) async {
    managerEdits.add((venueId: venueId, fullName: fullName, phone: phone));
    _replace(
      venueId,
      (v) => venueFrom(_draftOf(v),
          id: v.id,
          manager: v.managerId,
          managerName: fullName,
          managerEmail: v.managerEmail,
          managerPhone: phone,
          active: v.isActive,
          subscription: v.subscription),
    );
  }

  static VenueDraft _draftOf(Venue v) => VenueDraft(
      name: v.name, dzongkhag: v.dzongkhag, phone: v.phone, autoConfirm: v.autoConfirm, coordinates: v.coordinates);
}

/// Like the database (supabase/updates.sql, section 14): the ground's
/// manager and admins read its billing; only admins ([viewerIsAdmin]) change
/// it (42501). Each period follows on from the last; payments are one month
/// at a time, in the last week (KH409).
/// Grounds sent for approval (supabase/updates.sql, section 22), as the
/// database and the review-venue-application Edge Function keep them: one
/// waiting at a time for each email; approving registers the ground (as
/// add_venue) with the account made for its sender, and "emails" their login.
class FakeVenueApplicationRepository implements VenueApplicationRepository {
  FakeVenueApplicationRepository(this.venues, {List<VenueApplication> applications = const []})
      : applications = [...applications];

  static const temporaryPassword = 'Ab3k-Xm9p-Qr7t';

  final FakeVenueRepository venues;
  final List<VenueApplication> applications;
  final sent = <({VenueDraft venue, GroundDraft ground, String name, String email, String phone, int photos})>[];
  String? emailError; // why emails can't go (SMTP isn't set up); null: they do
  bool emailHasAccount = false; // the email has an account already, so no temporary password
  String? refusal; // what the Edge Function says when it won't approve (409)
  bool unreachable = false; // the Edge Function isn't deployed, or refuses the browser (status 0)

  void _save(VenueApplication a) {
    final i = applications.indexWhere((x) => x.id == a.id);
    i == -1 ? applications.add(a) : applications[i] = a;
  }

  VenueApplication _with(VenueApplication a, {required String status, String? adminNote, String? venueId}) =>
      VenueApplication(
        id: a.id,
        status: status,
        venue: a.venue,
        ground: a.ground,
        managerName: a.managerName,
        managerEmail: a.managerEmail,
        managerPhone: a.managerPhone,
        photoPaths: a.photoPaths,
        photoUrls: a.photoUrls,
        adminNote: adminNote,
        venueId: venueId,
        createdAt: a.createdAt,
      );

  @override
  Future<void> submit({
    required VenueDraft venue,
    required GroundDraft ground,
    required String managerName,
    required String managerEmail,
    required String managerPhone,
    required List<Uint8List> photos,
  }) async {
    if (applications.any((a) => a.isPending && a.managerEmail == managerEmail)) {
      throw const PostgrestException(message: 'A ground sent with this email is waiting to be checked already', code: '23505');
    }
    sent.add((venue: venue, ground: ground, name: managerName, email: managerEmail, phone: managerPhone, photos: photos.length));
    final id = 'application-${applications.length + 1}';
    _save(VenueApplication(
      id: id,
      status: VerificationStatus.pending,
      venue: venue,
      ground: ground,
      managerName: managerName,
      managerEmail: managerEmail,
      managerPhone: managerPhone,
      photoPaths: [for (var i = 0; i < photos.length; i++) 'new/$id/photo_$i.jpg'],
      createdAt: DateTime.now(),
    ));
  }

  @override
  Future<List<VenueApplication>> getAll() async {
    final all = [...applications]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return [...all.where((a) => a.isPending).toList().reversed, ...all.where((a) => !a.isPending)];
  }

  @override
  Future<VenueApplication?> getOne(String id) async => applications.where((a) => a.id == id).firstOrNull;

  VenueApplication _waiting(String id) {
    final a = applications.firstWhere((a) => a.id == id);
    if (!a.isPending) {
      throw const FunctionException(
          status: 409, details: {'error': 'answered', 'message': 'This application has been answered already.'});
    }
    return a;
  }

  @override
  Future<GroundApproval> approve(String id) async {
    if (unreachable) throw const FunctionException(status: 0, details: 'ClientException: Failed to fetch');
    final a = _waiting(id);
    if (refusal case final message?) {
      throw FunctionException(status: 409, details: {'error': 'not_allowed', 'message': message});
    }
    final venueId = await venues.addVenue(a.venue, managerId: 'manager-of-$id', ground: a.ground);
    _save(_with(a, status: VerificationStatus.approved, venueId: venueId));
    return (
      venueId: venueId,
      email: a.managerEmail,
      password: emailHasAccount ? null : temporaryPassword,
      emailError: emailError,
    );
  }

  @override
  Future<String?> reject(String id, String note) async {
    _save(_with(_waiting(id), status: VerificationStatus.rejected, adminNote: note));
    return emailError;
  }
}

class FakeSubscriptionRepository implements SubscriptionRepository {
  FakeSubscriptionRepository(this.venues,
      {required this.periods, required this.settings, required this.viewerIsAdmin, List<PaymentClaim> claims = const []})
      : claims = [...claims];

  final FakeVenueRepository venues;
  final List<SubscriptionPeriod> periods; // latest first
  SubscriptionSettings settings;
  final bool viewerIsAdmin;

  VenueSubscription _of(String venueId) => venues.venues.firstWhere((v) => v.id == venueId).subscription!;

  void _adminOnly() {
    if (!viewerIsAdmin) throw const PostgrestException(message: 'Only admins change subscriptions', code: '42501');
  }

  void _add(String venueId, String kind,
      {int months = 0, int days = 0, int? amount, String? method, String? reference, String? note}) {
    final current = _of(venueId);
    final next = current.next(months: months, days: days);
    periods.insert(
      0,
      SubscriptionPeriod(
        id: 'period-${periods.length + 1}',
        venueId: venueId,
        kind: kind,
        startsAt: next.start,
        endsAt: next.end,
        amountNu: amount,
        paymentMethod: method,
        paymentReference: reference,
        note: note,
        createdAt: DateTime.now(),
      ),
    );
    venues.setSubscription(venueId, VenueSubscription(endsAt: next.end, kind: kind, feeNu: current.feeNu));
  }

  @override
  Future<List<SubscriptionPeriod>> getPeriods(String venueId) async =>
      periods.where((p) => p.venueId == venueId).toList();

  @override
  Future<List<SubscriptionPeriod>> getAllPeriods() async =>
      [...periods]..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  @override
  Future<SubscriptionSettings> getSettings() async => settings;

  @override
  Future<void> recordPayment(String venueId,
      {required int amountNu, required String method, String? reference, String? note}) async {
    _adminOnly();
    if (!_of(venueId).canPayNextMonth()) {
      throw const PostgrestException(message: 'Already paid: one month at a time', code: 'KH409');
    }
    _add(venueId, SubscriptionKind.paid,
        months: 1, amount: amountNu, method: method, reference: reference, note: note);
  }

  @override
  Future<void> extendFreePeriod(String venueId, {int months = 0, int days = 0, String? note}) async {
    _adminOnly();
    _add(venueId, SubscriptionKind.free, months: months, days: days, note: note);
  }

  /// As shorten_free_time: periods after the new end go, the one it falls
  /// in ends there; never into a month paid for (KH410).
  @override
  Future<void> shortenFreeTime(String venueId, {required DateTime lastDay, String? note}) async {
    _adminOnly();
    final s = _of(venueId);
    final end = BhutanTime.at(lastDay.add(const Duration(days: 1)), 0);
    if (!end.isAfter(DateTime.now()) || !end.isBefore(s.endsAt)) {
      throw const PostgrestException(message: 'Not a day it can end on', code: '22023');
    }
    final mine = periods.where((p) => p.venueId == venueId);
    if (mine.any((p) => p.kind == SubscriptionKind.paid && p.endsAt.isAfter(end))) {
      throw const PostgrestException(message: 'Months paid for stay', code: 'KH410');
    }
    periods.removeWhere((p) => p.venueId == venueId && !p.startsAt.isBefore(end));
    final i = periods.indexWhere((p) => p.venueId == venueId && p.endsAt.isAfter(end));
    if (i >= 0) {
      final p = periods[i];
      periods[i] = SubscriptionPeriod(
        id: p.id,
        venueId: p.venueId,
        kind: p.kind,
        startsAt: p.startsAt,
        endsAt: end,
        note: p.note == null ? note : (note == null ? p.note : '${p.note} · $note'),
        createdAt: p.createdAt,
      );
    }
    final latest = periods.where((p) => p.venueId == venueId).firstOrNull;
    venues.setSubscription(venueId, VenueSubscription(endsAt: end, kind: latest?.kind ?? s.kind, feeNu: s.feeNu));
  }

  /// Whether invoice emails are set up (README), and the payments whose
  /// invoices admins asked to email.
  bool invoiceEmailsOn = true;
  final emailedInvoices = <String>[];
  final _invoiceRequestedAt = <String, DateTime>{};

  @override
  Future<bool> emailInvoice(String periodId) async {
    _adminOnly();
    final period = periods.where((p) => p.id == periodId && p.kind == SubscriptionKind.paid).firstOrNull;
    if (period == null) {
      throw const PostgrestException(message: 'No payment with this ID', code: 'P0002');
    }
    // Not again within 10 minutes of the last time it was asked for or sent.
    final times = [_invoiceRequestedAt[periodId], period.invoiceSentAt].nonNulls;
    if (times.any((t) => DateTime.now().difference(t) < const Duration(minutes: 10))) {
      throw const PostgrestException(message: 'This invoice was emailed less than 10 minutes ago', code: 'KH429');
    }
    if (!invoiceEmailsOn) {
      throw const PostgrestException(
          message: "Invoice emails aren't set up yet: Vault has no kuzu_project_url secret.", code: 'KH503');
    }
    _invoiceRequestedAt[periodId] = DateTime.now();
    emailedInvoices.add(periodId);
    return true;
  }

  @override
  Future<void> setFee(String venueId, int? feeNu) async {
    _adminOnly();
    final s = _of(venueId);
    venues.setSubscription(venueId, VenueSubscription(endsAt: s.endsAt, kind: s.kind, feeNu: feeNu));
  }

  @override
  Future<void> saveSettings(SubscriptionSettings settings) async {
    _adminOnly();
    this.settings = settings;
  }

  // Managers say they've paid (section 18), as the database checks it.

  /// Every claim, latest first; the receipts' photos sent; reminders sent.
  final List<PaymentClaim> claims;
  final proofs = <String, Uint8List>{};
  final reminded = <String>[];

  PaymentClaim _decide(PaymentClaim c, String status, {String? adminNote}) => PaymentClaim(
        id: c.id,
        venueId: c.venueId,
        amountNu: c.amountNu,
        paymentMethod: c.paymentMethod,
        paymentReference: c.paymentReference,
        note: c.note,
        proofPath: c.proofPath,
        status: status,
        adminNote: adminNote,
        createdAt: c.createdAt,
        decidedAt: DateTime.now(),
      );

  PaymentClaim _waiting(String claimId) =>
      claims.where((c) => c.id == claimId && c.isPending).firstOrNull ??
      (throw const PostgrestException(message: 'No payment waiting with this ID', code: 'P0002'));

  void _replace(PaymentClaim c) => claims[claims.indexWhere((x) => x.id == c.id)] = c;

  @override
  Future<List<PaymentClaim>> getClaims(String venueId) async => [
        for (final c in claims)
          if (c.venueId == venueId) c,
      ];

  @override
  Future<List<PaymentClaim>> getWaitingClaims() async => [
        for (final c in claims.reversed)
          if (c.isPending) c,
      ];

  @override
  Future<void> claimPayment(String venueId,
      {required int amountNu, required String method, String? reference, String? note, Uint8List? proof}) async {
    if (viewerIsAdmin) throw const PostgrestException(message: "Only the ground's manager", code: '42501');
    if (reference == null && {BillingMethod.mbob, BillingMethod.mpay, BillingMethod.bank}.contains(method)) {
      throw const PostgrestException(message: 'Enter the journal number', code: '22023');
    }
    if (!_of(venueId).canPayNextMonth()) {
      throw const PostgrestException(message: 'Paid more than a week ahead', code: 'KH409');
    }
    if (claims.any((c) => c.venueId == venueId && c.isPending)) {
      throw const PostgrestException(message: 'A payment is already waiting', code: 'KH412');
    }
    final id = 'claim-${claims.length + 1}';
    if (proof != null) proofs['$me/$id.jpg'] = proof;
    claims.insert(
      0,
      PaymentClaim(
        id: id,
        venueId: venueId,
        amountNu: amountNu,
        paymentMethod: method,
        paymentReference: reference,
        note: note,
        proofPath: proof == null ? null : '$me/$id.jpg',
        createdAt: DateTime.now(),
      ),
    );
  }

  @override
  Future<void> withdrawClaim(String claimId) async => _replace(_decide(_waiting(claimId), ClaimStatus.withdrawn));

  @override
  Future<String> proofUrl(String path) async => 'https://example.com/$path';

  @override
  Future<void> approveClaim(String claimId, {int? amountNu}) async {
    _adminOnly();
    final c = _waiting(claimId);
    await recordPayment(c.venueId,
        amountNu: amountNu ?? c.amountNu, method: c.paymentMethod, reference: c.paymentReference, note: c.note);
    _replace(_decide(c, ClaimStatus.approved));
  }

  @override
  Future<void> rejectClaim(String claimId, String reason) async {
    _adminOnly();
    if (reason.trim().isEmpty) throw const PostgrestException(message: 'Say why', code: '22023');
    _replace(_decide(_waiting(claimId), ClaimStatus.rejected, adminNote: reason.trim()));
  }

  @override
  Future<void> remind(String venueId) async {
    _adminOnly();
    if (reminded.contains(venueId)) {
      throw const PostgrestException(message: 'They were reminded today already', code: 'KH429');
    }
    reminded.add(venueId);
  }
}

/// Tournaments (supabase/updates.sql, section 16), kept in memory with the
/// database's rules that the screens rely on: who sees drafts and teams'
/// contacts, registration dates, one entry per player, squad sizes,
/// places, fees and confirmation, and knockout places from results.
class FakeTournamentRepository implements TournamentRepository {
  FakeTournamentRepository(
    this.venues, {
    required this.userId,
    required this.viewerIsAdmin,
    List<Tournament> tournaments = const [],
    List<TournamentTeam> teams = const [],
    List<TournamentMatch> matches = const [],
    Map<String, List<TournamentGroup>> groups = const {},
    List<BusySpan> busy = const [],
  })  : tournaments = [...tournaments],
        teams = [...teams],
        matches = [...matches],
        groups = {for (final e in groups.entries) e.key: [...e.value]},
        busy = [...busy];

  final FakeVenueRepository venues;
  final String? Function() userId; // the logged-in user, if any
  final bool viewerIsAdmin;
  final List<Tournament> tournaments;
  final List<TournamentTeam> teams;
  final List<TournamentMatch> matches;
  final Map<String, List<TournamentGroup>> groups;
  final List<BusySpan> busy;
  final awards = <String, List<TournamentAward>>{};
  final announcements = <String, List<TournamentAnnouncement>>{};
  final documents = <String, List<TournamentDocument>>{};
  final officials = <String, List<TournamentOfficial>>{};
  final payments = <TeamPayment>[];
  final savedDrafts = <TournamentDraft>[];
  final statusChanges = <({String tournamentId, String status})>[];
  final teamDrafts = <TeamDraft>[];
  final answers = <({String teamId, String status, String? note})>[];
  final savedFixtures = <List<TournamentMatch>>[];
  final results = <({String matchId, MatchResult result, List<MatchFill> fills})>[];
  final uploads = <String>[];
  // Players' requests for grounds (tournament_ground_requests), and the managers' answers.
  final groundRequests = <String, GroundRequest>{};
  final groundAnswers = <({String tournamentId, bool approve, String? note, int? priceNu})>[];
  int _next = 0;

  String _id(String kind) => '$kind-new-${++_next}';

  /// The logged-in user runs [t]'s venue.
  bool _runsVenue(Tournament t) => venues.venues.any((v) => v.id == t.venueId && v.managerId == userId());

  /// Whoever runs it: the player who organizes it, or the venue's manager; or an admin.
  bool _manages(String tournamentId) {
    final t = tournaments.where((x) => x.id == tournamentId).firstOrNull;
    if (t == null || userId() == null) return false;
    return viewerIsAdmin || (t.isPlayerRun ? t.organizerId == userId() : _runsVenue(t));
  }

  Tournament _shown(Tournament t) {
    final venue = venues.venues.where((v) => v.id == t.venueId).firstOrNull;
    return tournamentCopy(
      t,
      venueName: venue?.name,
      venueManagerId: venue?.managerId,
      teamCount: teams.where((x) => x.tournamentId == t.id && x.isConfirmed(t)).length,
    );
  }

  // A player's draft (its request) shows to its ground's manager too.
  bool _visible(Tournament t) => !t.isDraft || _manages(t.id) || (userId() != null && _runsVenue(t));

  Tournament _tournament(String id) => tournaments.firstWhere((t) => t.id == id);

  void _replaceTeam(String id, TournamentTeam Function(TournamentTeam t) change) {
    final i = teams.indexWhere((t) => t.id == id);
    teams[i] = change(teams[i]);
  }

  void _replaceMatch(String id, TournamentMatch Function(TournamentMatch m) change) {
    final i = matches.indexWhere((m) => m.id == id);
    matches[i] = change(matches[i]);
  }

  void _setTournament(String id, Tournament Function(Tournament t) change) {
    final i = tournaments.indexWhere((t) => t.id == id);
    tournaments[i] = change(tournaments[i]);
  }

  @override
  Future<List<Tournament>> getTournaments() async =>
      [for (final t in tournaments) if (!t.isDraft) _shown(t)]..sort((a, b) => b.startsOn.compareTo(a.startsOn));

  @override
  Future<Tournament?> getTournament(String id) async {
    final t = tournaments.where((x) => x.id == id).firstOrNull;
    return t == null || !_visible(t) ? null : _shown(t);
  }

  @override
  Future<List<Tournament>> getSeasons(String seriesId) async => [
        for (final t in tournaments)
          if ((t.seriesId == seriesId || t.id == seriesId) && _visible(t)) _shown(t),
      ]..sort((a, b) => b.startsOn.compareTo(a.startsOn));

  @override
  Future<List<TournamentTeam>> getTeams(String tournamentId) async {
    final t = _tournament(tournamentId);
    return [
      for (final x in teams)
        if (x.tournamentId == tournamentId &&
            (x.isConfirmed(t) || matches.any((m) => m.tournamentId == tournamentId && m.involves(x.id))))
          TournamentTeam(
            id: x.id,
            tournamentId: x.tournamentId,
            name: x.name,
            logoUrl: x.logoUrl,
            status: x.status,
            groupId: x.groupId,
            seed: x.seed,
            createdAt: x.createdAt,
            confirmedFlag: x.isConfirmed(t),
          ),
    ];
  }

  @override
  Future<List<TournamentPlayer>> getPlayers(String teamId) async =>
      teams.where((t) => t.id == teamId).firstOrNull?.players ?? const [];

  @override
  Future<List<TournamentGroup>> getGroups(String tournamentId) async => [...?groups[tournamentId]];

  @override
  Future<List<TournamentMatch>> getMatches(String tournamentId) async =>
      [for (final m in matches) if (m.tournamentId == tournamentId) m]..sort(TournamentMatch.byTime);

  @override
  Future<List<TournamentOfficial>> getOfficials(String tournamentId, {bool withPhones = false}) async => [
        for (final o in officials[tournamentId] ?? const <TournamentOfficial>[])
          withPhones ? o : TournamentOfficial(id: o.id, name: o.name, role: o.role),
      ];

  @override
  Future<List<TournamentAward>> getAwards(String tournamentId) async => [...?awards[tournamentId]];

  @override
  Future<List<TournamentAnnouncement>> getAnnouncements(String tournamentId) async =>
      [...?announcements[tournamentId]];

  @override
  Future<List<TournamentDocument>> getDocuments(String tournamentId) async => [...?documents[tournamentId]];

  @override
  Future<TournamentTeam?> getMyTeam(String tournamentId) async {
    final mine = [for (final t in teams) if (t.tournamentId == tournamentId && t.registeredBy == userId()) t];
    return mine.isEmpty ? null : mine.last;
  }

  @override
  Future<TournamentTeam?> getTeam(String teamId) async {
    final t = teams.where((x) => x.id == teamId).firstOrNull;
    if (t == null || userId() == null) return null;
    return t.registeredBy == userId() || _manages(t.tournamentId) ? t : null;
  }

  @override
  Future<List<TeamPayment>> getPayments(String teamId) async => [for (final p in payments) if (p.teamId == teamId) p];

  @override
  Future<String> saveTeam({String? teamId, required String tournamentId, required TeamDraft draft}) async {
    teamDrafts.add(draft);
    final t = _tournament(tournamentId);
    final manager = _manages(tournamentId);
    final existing = teamId == null ? null : teams.firstWhere((x) => x.id == teamId);
    if (!manager) {
      if (!t.registrationOpen()) {
        throw const PostgrestException(message: 'Registration for this tournament is closed', code: 'KH423');
      }
      if (existing == null && teams.any((x) => x.tournamentId == tournamentId && x.registeredBy == userId() && x.isActive)) {
        throw const PostgrestException(message: 'You have already registered a team for this tournament', code: '23505');
      }
      if (draft.players.length < t.squadMin || draft.players.length > t.squadMax) {
        throw PostgrestException(message: 'A squad is ${t.squadMin} to ${t.squadMax} players', code: '22023');
      }
    }
    if (teams.any((x) =>
        x.tournamentId == tournamentId &&
        x.id != teamId &&
        x.isActive &&
        x.name.toLowerCase() == draft.name.trim().toLowerCase())) {
      throw const PostgrestException(message: 'Another team has this name', code: '23505');
    }
    final full = teams.where((x) => x.tournamentId == tournamentId && x.isApproved).length >= t.maxTeams;
    final id = teamId ?? _id('team');
    final team = TournamentTeam(
      id: id,
      tournamentId: tournamentId,
      name: draft.name,
      logoUrl: draft.logoUrl,
      captainName: draft.captainName,
      captainPhone: draft.captainPhone,
      captainEmail: draft.captainEmail,
      registeredBy: existing?.registeredBy ?? (manager ? null : userId()),
      status: existing?.status ?? (manager ? (full ? TeamStatus.waitlisted : TeamStatus.approved) : TeamStatus.pending),
      statusNote: existing?.statusNote,
      seed: existing?.seed,
      groupId: existing?.groupId,
      paymentReference: manager ? existing?.paymentReference : draft.paymentReference,
      feeDueNu: t.feeFor(draft.feeIds),
      paidNu: existing?.paidNu ?? 0,
      createdAt: existing?.createdAt ?? DateTime.now(),
      players: [
        for (final (i, p) in draft.players.indexed)
          TournamentPlayer(
              id: p.id ?? '$id-player-${i + 1}', teamId: id, name: p.name, shirtNumber: p.shirtNumber, isGoalkeeper: p.isGoalkeeper),
      ],
      feeIds: draft.feeIds,
    );
    if (existing == null) {
      teams.add(team);
    } else {
      _replaceTeam(id, (_) => team);
    }
    return id;
  }

  @override
  Future<void> setTeamStatus(String teamId, String status, {String? note}) async {
    final team = teams.firstWhere((x) => x.id == teamId);
    final t = _tournament(team.tournamentId);
    if (status == TeamStatus.approved &&
        teams.where((x) => x.tournamentId == t.id && x.isApproved && x.id != teamId).length >= t.maxTeams) {
      throw const PostgrestException(message: 'The tournament has all its teams', code: 'KH409');
    }
    answers.add((teamId: teamId, status: status, note: note));
    _replaceTeam(teamId, (x) => teamCopy(x, status: status, statusNote: (note ?? '').isEmpty ? null : note));
  }

  @override
  Future<void> setPaymentReference(String teamId, String? reference) async =>
      _replaceTeam(teamId, (x) => teamCopy(x, paymentReference: reference));

  @override
  Future<String> uploadFile(Uint8List bytes, {String extension = 'jpg', String contentType = 'image/jpeg'}) async {
    final url = 'https://example.com/tournament_${uploads.length + 1}.$extension';
    uploads.add(url);
    return url;
  }

  @override
  Future<List<Tournament>> getVenueTournaments(String venueId) async =>
      [for (final t in tournaments) if (t.venueId == venueId && _visible(t)) _shown(t)]
        ..sort((a, b) => b.startsOn.compareTo(a.startsOn));

  @override
  Future<List<TournamentTeam>> getManagedTeams(String tournamentId) async =>
      _manages(tournamentId) ? [for (final t in teams) if (t.tournamentId == tournamentId) t] : const [];

  @override
  Future<String> saveTournament(String? id, TournamentDraft draft) async {
    savedDrafts.add(draft);
    final tid = id ?? _id('tournament');
    final before = id == null ? null : _tournament(id);
    // A player's: one at a venue they don't run asks its manager for the ground (as save_tournament).
    final organizer = before != null
        ? before.organizerId
        : !viewerIsAdmin && !venues.venues.any((v) => v.id == draft.venueId && v.managerId == userId())
            ? userId()
            : null;
    var request = before?.groundRequest;
    if (organizer != null) {
      final changed = before == null ||
          before.startsOn != draft.startsOn ||
          before.endsOn != draft.endsOn ||
          before.dayStartMinute != draft.dayStartMinute ||
          before.dayEndMinute != draft.dayEndMinute ||
          before.pitches.length != draft.pitchIds.length ||
          !before.pitches.every((p) => draft.pitchIds.contains(p.groundId));
      if (changed && before != null && !before.isDraft) {
        throw const PostgrestException(message: "Its days stay as the ground's manager agreed", code: 'KH409');
      }
      if (changed || before.groundDeclined) {
        request = GroundRequestStatus.pending;
        final message = draft.groundMessage ?? '';
        groundRequests[tid] = GroundRequest(message: message.isEmpty ? null : message, askedAt: DateTime.now());
      }
    }
    final made = tournamentFromDraft(
      draft,
      id: tid,
      status: before?.status ?? TournamentStatus.draft,
      pitches: [
        for (final g in draft.pitchIds)
          TournamentPitch(groundId: g, groundName: venues.grounds.firstWhere((x) => x.id == g).name),
      ],
      seriesId: before?.seriesId,
      organizerId: organizer,
      organizerName: organizer == null ? null : before?.organizerName ?? 'Test',
      organizerPhone: organizer == null ? null : draft.organizerPhone,
      groundRequest: request,
    );
    if (before == null) {
      tournaments.add(made);
    } else {
      _setTournament(tid, (_) => made);
    }
    return tid;
  }

  @override
  Future<List<Tournament>> getMyTournaments() async =>
      [for (final t in tournaments) if (t.organizerId != null && t.organizerId == userId()) _shown(t)]
        ..sort((a, b) => b.startsOn.compareTo(a.startsOn));

  @override
  Future<GroundRequest?> getGroundRequest(String tournamentId) async {
    final t = _tournament(tournamentId);
    return _manages(tournamentId) || _runsVenue(t) ? groundRequests[tournamentId] : null;
  }

  @override
  Future<void> answerGroundRequest(String tournamentId, {required bool approve, String? note, int? priceNu}) async {
    final t = _tournament(tournamentId);
    if (!t.groundPending) throw const PostgrestException(message: 'This request has been answered already', code: 'KH409');
    groundAnswers.add((tournamentId: tournamentId, approve: approve, note: note, priceNu: priceNu));
    groundRequests[tournamentId] = GroundRequest(
      message: groundRequests[tournamentId]?.message,
      note: note,
      priceNu: approve ? priceNu : null,
      answeredAt: DateTime.now(),
    );
    _setTournament(tournamentId,
        (x) => tournamentCopy(x, groundRequest: approve ? GroundRequestStatus.approved : GroundRequestStatus.declined));
  }

  @override
  Future<void> setStatus(String id, String status) async {
    if (status == TournamentStatus.published && !_tournament(id).canPublish) {
      throw const PostgrestException(message: "You can publish it once the ground's manager agrees", code: 'KH409');
    }
    if (status == TournamentStatus.completed) _checkAllPlayed(id);
    statusChanges.add((tournamentId: id, status: status));
    _setTournament(id, (t) => tournamentCopy(t, status: status));
  }

  @override
  Future<void> deleteTournament(String id) async => tournaments.removeWhere((t) => t.id == id);

  @override
  Future<String> recordPayment(
    String teamId, {
    required int amountNu,
    required String method,
    String? reference,
    String? note,
    Set<String> extraFeeIds = const {},
  }) async {
    final team = teams.firstWhere((x) => x.id == teamId);
    final fees = _tournament(team.tournamentId).fees;
    final added = {
      for (final f in fees)
        if (f.optional && extraFeeIds.contains(f.id) && !team.feeIds.contains(f.id)) f.id!: f.amountNu,
    };
    final due = team.feeDueNu + added.values.fold<int>(0, (sum, nu) => sum + nu);
    if (amountNu > due - team.paidNu) {
      throw PostgrestException(message: "That's more than the team owes", code: 'KH413');
    }
    final id = _id('payment');
    payments.add(TeamPayment(
        id: id, teamId: teamId, amountNu: amountNu, method: method, reference: reference, note: note, createdAt: DateTime.now()));
    _replaceTeam(teamId,
        (x) => teamCopy(x, paidNu: x.paidNu + amountNu, feeDueNu: due, feeIds: {...x.feeIds, ...added.keys}));
    return id;
  }

  @override
  Future<void> setTeamLogo(String teamId, String? logoUrl) async =>
      _replaceTeam(teamId, (x) => teamCopy(x, logoUrl: logoUrl, clearLogo: logoUrl == null));

  @override
  Future<void> removePayment(String paymentId) async {
    final p = payments.firstWhere((x) => x.id == paymentId);
    payments.remove(p);
    _replaceTeam(p.teamId, (x) => teamCopy(x, paidNu: x.paidNu - p.amountNu));
  }

  @override
  Future<void> saveGroups(String tournamentId, List<TournamentGroup> groupList, Map<String, int?> seeds) async {
    final saved = [
      for (final (i, g) in groupList.indexed) TournamentGroup(id: g.id ?? 'group-${i + 1}', name: g.name, teamIds: g.teamIds),
    ];
    groups[tournamentId] = saved;
    for (final t in [...teams.where((x) => x.tournamentId == tournamentId)]) {
      final group = saved.where((g) => g.teamIds.contains(t.id)).firstOrNull;
      _replaceTeam(t.id, (x) => teamCopy(x, groupId: group?.id, clearGroup: group == null, seed: seeds[t.id], clearSeed: seeds[t.id] == null));
    }
  }

  @override
  Future<List<BusySpan>> getBusyTimes(String tournamentId, DateTime firstDay, DateTime lastDay) async => busy;

  @override
  Future<int> saveFixtures(String tournamentId, List<TournamentMatch> fixtures) async {
    savedFixtures.add(fixtures);
    matches.removeWhere((m) => m.tournamentId == tournamentId);
    for (final m in fixtures) {
      matches.add(TournamentMatch(
        id: 'match-${m.number}',
        tournamentId: tournamentId,
        number: m.number,
        stage: m.stage,
        round: m.round,
        groupId: m.groupId,
        homeTeamId: m.homeTeamId,
        awayTeamId: m.awayTeamId,
        homeSource: m.homeSource,
        awaySource: m.awaySource,
        groundId: m.groundId,
        startsAt: m.startsAt,
        endsAt: m.endsAt,
        status: m.startsAt == null ? MatchStatus.postponed : MatchStatus.scheduled,
      ));
    }
    _setTournament(tournamentId, (t) => tournamentCopy(t, fixturesPublishedAt: DateTime.now()));
    return fixtures.length;
  }

  @override
  Future<void> updateMatch(
    String matchId, {
    bool moveTo = false,
    String? groundId,
    DateTime? startsAt,
    DateTime? endsAt,
    bool setTeams = false,
    String? homeTeamId,
    String? awayTeamId,
    String? notes,
    List<String>? officialIds,
  }) async {
    final m = matches.firstWhere((x) => x.id == matchId);
    _replaceMatch(
      matchId,
      (_) => TournamentMatch(
        id: m.id,
        tournamentId: m.tournamentId,
        number: m.number,
        stage: m.stage,
        round: m.round,
        groupId: m.groupId,
        homeTeamId: setTeams ? homeTeamId : m.homeTeamId,
        awayTeamId: setTeams ? awayTeamId : m.awayTeamId,
        homeSource: m.homeSource,
        awaySource: m.awaySource,
        groundId: moveTo ? groundId : m.groundId,
        startsAt: moveTo ? startsAt : m.startsAt,
        endsAt: moveTo ? endsAt : m.endsAt,
        status: m.isCompleted
            ? m.status
            : (moveTo ? startsAt : m.startsAt) == null
                ? MatchStatus.postponed
                : MatchStatus.scheduled,
        notes: notes ?? m.notes,
        officialIds: officialIds ?? m.officialIds,
      ),
    );
  }

  @override
  Future<void> swapMatches(String a, String b) async {
    final x = matches.firstWhere((m) => m.id == a), y = matches.firstWhere((m) => m.id == b);
    _replaceMatch(a, (m) => m.copyWith(groundId: y.groundId, startsAt: y.startsAt, endsAt: y.endsAt));
    _replaceMatch(b, (m) => m.copyWith(groundId: x.groundId, startsAt: x.startsAt, endsAt: x.endsAt));
  }

  void _fill(List<MatchFill> fills) {
    for (final f in fills) {
      final m = matches.firstWhere((x) => x.id == f.matchId);
      _replaceMatch(
        f.matchId,
        (_) => TournamentMatch(
          id: m.id,
          tournamentId: m.tournamentId,
          number: m.number,
          stage: m.stage,
          round: m.round,
          groupId: m.groupId,
          homeTeamId: f.setHome ? f.homeTeamId : m.homeTeamId,
          awayTeamId: f.setAway ? f.awayTeamId : m.awayTeamId,
          homeSource: m.homeSource,
          awaySource: m.awaySource,
          groundId: m.groundId,
          startsAt: m.startsAt,
          endsAt: m.endsAt,
          status: m.status,
        ),
      );
    }
  }

  @override
  Future<void> saveResult(String matchId, MatchResult result, {List<MatchFill> fills = const []}) async {
    final m = matches.firstWhere((x) => x.id == matchId);
    if (!m.hasStarted()) {
      throw const PostgrestException(message: "The match hasn't kicked off yet", code: 'KH425');
    }
    // The goals listed are no more than the score (own goals count for the other team).
    var home = 0, away = 0;
    for (final e in result.events.where((e) => e.isGoal)) {
      (e.teamId == m.homeTeamId) != (e.kind == MatchEventKind.ownGoal) ? home++ : away++;
    }
    if (home > result.homeScore || away > result.awayScore) {
      throw const PostgrestException(message: 'The goals listed add up to more than the score', code: 'KH422');
    }
    results.add((matchId: matchId, result: result, fills: fills));
    _replaceMatch(
      matchId,
      (m) => m.copyWith(
        status: MatchStatus.completed,
        homeScore: result.homeScore,
        awayScore: result.awayScore,
        extraTime: result.extraTime,
        homePenalties: result.homePenalties,
        awayPenalties: result.awayPenalties,
        events: result.events,
      ),
    );
    _fill(fills);
  }

  @override
  Future<void> clearResult(String matchId, {List<MatchFill> fills = const []}) async {
    _replaceMatch(matchId, (m) => m.copyWith(status: MatchStatus.scheduled, clearResult: true));
    _fill(fills);
  }

  @override
  Future<void> saveOfficials(String tournamentId, List<TournamentOfficial> list) async => officials[tournamentId] = [
        for (final (i, o) in list.indexed)
          TournamentOfficial(id: o.id ?? 'official-${i + 1}', name: o.name, phone: o.phone, role: o.role),
      ];

  /// Every match of [tournamentId] has its result (KH426 otherwise).
  void _checkAllPlayed(String tournamentId) {
    final its = matches.where((m) => m.tournamentId == tournamentId);
    if (its.isEmpty || its.any((m) => !m.isCompleted)) {
      throw const PostgrestException(message: 'Not every match has its result', code: 'KH426');
    }
  }

  @override
  Future<void> saveAwards(String tournamentId, List<TournamentAward> list) async {
    if (list.isNotEmpty) _checkAllPlayed(tournamentId);
    awards[tournamentId] = [...list];
  }

  @override
  Future<void> postAnnouncement(String tournamentId, {required String title, String? body}) async =>
      (announcements[tournamentId] ??= []).insert(
          0, TournamentAnnouncement(id: _id('announcement'), title: title, body: body, createdAt: DateTime.now()));

  @override
  Future<void> deleteAnnouncement(String id) async {
    for (final list in announcements.values) {
      list.removeWhere((a) => a.id == id);
    }
  }

  @override
  Future<void> addDocument(String tournamentId, {required String title, required String url, required String fileType}) async =>
      (documents[tournamentId] ??= [])
          .add(TournamentDocument(id: _id('document'), title: title, url: url, fileType: fileType));

  @override
  Future<void> removeDocument(String id) async {
    for (final list in documents.values) {
      list.removeWhere((d) => d.id == id);
    }
  }

  @override
  Future<String> startNextSeason(String id, {required DateTime firstDay, required DateTime lastDay, String? season}) async {
    final t = _tournament(id);
    final series = t.seriesId ?? t.id;
    _setTournament(id, (x) => tournamentCopy(x, seriesId: series, isRecurring: true));
    final next = _id('tournament');
    tournaments.add(tournamentCopy(t,
        id: next,
        seriesId: series,
        season: season,
        status: TournamentStatus.draft,
        startsOn: firstDay,
        endsOn: lastDay,
        isRecurring: true));
    return next;
  }
}

/// [t] with some of its fields changed.
Tournament tournamentCopy(
  Tournament t, {
  String? id,
  String? status,
  String? venueName,
  String? venueManagerId,
  int? teamCount,
  String? seriesId,
  String? season,
  bool? isRecurring,
  DateTime? startsOn,
  DateTime? endsOn,
  DateTime? fixturesPublishedAt,
  String? groundRequest,
}) =>
    Tournament(
      id: id ?? t.id,
      venueId: t.venueId,
      venueName: venueName ?? t.venueName,
      venueTown: t.venueTown,
      venueDzongkhag: t.venueDzongkhag,
      venueManagerId: venueManagerId ?? t.venueManagerId,
      seriesId: seriesId ?? t.seriesId,
      season: season ?? t.season,
      isRecurring: isRecurring ?? t.isRecurring,
      name: t.name,
      sport: t.sport,
      description: t.description,
      bannerUrl: t.bannerUrl,
      logoUrl: t.logoUrl,
      status: status ?? t.status,
      format: t.format,
      startsOn: startsOn ?? t.startsOn,
      endsOn: endsOn ?? t.endsOn,
      dayStartMinute: t.dayStartMinute,
      dayEndMinute: t.dayEndMinute,
      halfMinutes: t.halfMinutes,
      halfTimeMinutes: t.halfTimeMinutes,
      breakMinutes: t.breakMinutes,
      restMinutes: t.restMinutes,
      extraTimeMinutes: t.extraTimeMinutes,
      maxTeams: t.maxTeams,
      squadMin: t.squadMin,
      squadMax: t.squadMax,
      groupCount: t.groupCount,
      advancePerGroup: t.advancePerGroup,
      leagueRounds: t.leagueRounds,
      thirdPlaceMatch: t.thirdPlaceMatch,
      registrationOpensAt: t.registrationOpensAt,
      registrationClosesAt: t.registrationClosesAt,
      entryFeeNu: t.entryFeeNu,
      feeRequired: t.feeRequired,
      paymentInfo: t.paymentInfo,
      terms: t.terms,
      rules: t.rules,
      yellowCardLimit: t.yellowCardLimit,
      redCardBan: t.redCardBan,
      fixturesPublishedAt: fixturesPublishedAt ?? t.fixturesPublishedAt,
      teamCount: teamCount ?? t.teamCount,
      organizerId: t.organizerId,
      organizerName: t.organizerName,
      organizerPhone: t.organizerPhone,
      groundRequest: groundRequest ?? t.groundRequest,
      pitches: t.pitches,
      fees: t.fees,
    );

/// A tournament made from what its organizer filled in.
Tournament tournamentFromDraft(
  TournamentDraft d, {
  required String id,
  String status = TournamentStatus.draft,
  List<TournamentPitch> pitches = const [],
  String? seriesId,
  String? organizerId,
  String? organizerName,
  String? organizerPhone,
  String? groundRequest,
}) =>
    Tournament(
      id: id,
      venueId: d.venueId,
      organizerId: organizerId,
      organizerName: organizerName,
      organizerPhone: organizerPhone,
      groundRequest: groundRequest,
      seriesId: seriesId,
      season: d.season,
      isRecurring: d.isRecurring,
      name: d.name,
      sport: d.sport,
      description: d.description,
      bannerUrl: d.bannerUrl,
      logoUrl: d.logoUrl,
      status: status,
      format: d.format,
      startsOn: d.startsOn,
      endsOn: d.endsOn,
      dayStartMinute: d.dayStartMinute,
      dayEndMinute: d.dayEndMinute,
      halfMinutes: d.halfMinutes,
      halfTimeMinutes: d.halfTimeMinutes,
      breakMinutes: d.breakMinutes,
      restMinutes: d.restMinutes,
      extraTimeMinutes: d.extraTimeMinutes,
      maxTeams: d.maxTeams,
      squadMin: d.squadMin,
      squadMax: d.squadMax,
      groupCount: d.groupCount,
      advancePerGroup: d.advancePerGroup,
      leagueRounds: d.leagueRounds,
      thirdPlaceMatch: d.thirdPlaceMatch,
      registrationOpensAt: d.registrationOpensAt,
      registrationClosesAt: d.registrationClosesAt,
      entryFeeNu: d.entryFeeNu,
      feeRequired: d.feeRequired,
      paymentInfo: d.paymentInfo,
      terms: d.terms,
      rules: d.rules,
      yellowCardLimit: d.yellowCardLimit,
      redCardBan: d.redCardBan,
      pitches: pitches,
      fees: [for (final (i, f) in d.fees.indexed) TournamentFee(id: f.id ?? 'fee-${i + 1}', name: f.name, amountNu: f.amountNu, optional: f.optional)],
    );

/// [t] with some of its fields changed.
TournamentTeam teamCopy(
  TournamentTeam t, {
  String? status,
  String? statusNote,
  String? paymentReference,
  int? paidNu,
  int? feeDueNu,
  Set<String>? feeIds,
  String? logoUrl,
  bool clearLogo = false,
  String? groupId,
  bool clearGroup = false,
  int? seed,
  bool clearSeed = false,
}) =>
    TournamentTeam(
      id: t.id,
      tournamentId: t.tournamentId,
      name: t.name,
      logoUrl: clearLogo ? null : logoUrl ?? t.logoUrl,
      captainName: t.captainName,
      captainPhone: t.captainPhone,
      captainEmail: t.captainEmail,
      registeredBy: t.registeredBy,
      status: status ?? t.status,
      statusNote: statusNote ?? (status == null ? t.statusNote : null),
      seed: clearSeed ? null : seed ?? t.seed,
      groupId: clearGroup ? null : groupId ?? t.groupId,
      acceptedTermsAt: t.acceptedTermsAt,
      paymentReference: paymentReference ?? t.paymentReference,
      feeDueNu: feeDueNu ?? t.feeDueNu,
      paidNu: paidNu ?? t.paidNu,
      createdAt: t.createdAt,
      players: t.players,
      feeIds: feeIds ?? t.feeIds,
    );

/// The Thimphu Futsal Cup at [venue] ('venue-1', run by 'tashi' unless the
/// test makes [me] its manager), two weeks from now over two days, on its
/// ground: groups and knockouts, registration open, squads of 2 to 8,
/// Nu. 1,000 entry plus Nu. 500 for jerseys if a team wants them.
Tournament cup({
  String id = 'cup',
  String name = 'Thimphu Futsal Cup',
  String status = TournamentStatus.published,
  String format = TournamentFormat.groupsKnockout,
  int maxTeams = 8,
  int groupCount = 2,
  bool feeRequired = false,
  DateTime? registrationClosesAt,
  String? seriesId,
  bool isRecurring = false,
  int startsInDays = 14,
  String? organizerId, // a player's, asking for the ground ([groundRequest])
  String? groundRequest,
}) =>
    Tournament(
      id: id,
      venueId: 'venue-1',
      organizerId: organizerId,
      organizerName: organizerId == null ? null : 'Karma Dorji',
      organizerPhone: organizerId == null ? null : '+97517123456',
      groundRequest: groundRequest,
      name: name,
      sport: TournamentSport.futsal,
      status: status,
      format: format,
      seriesId: seriesId,
      season: '2026',
      isRecurring: isRecurring,
      startsOn: BhutanTime.today().add(Duration(days: startsInDays)),
      endsOn: BhutanTime.today().add(Duration(days: startsInDays + 1)),
      maxTeams: maxTeams,
      squadMin: 2,
      squadMax: 8,
      groupCount: groupCount,
      entryFeeNu: 1000,
      feeRequired: feeRequired,
      paymentInfo: 'mBoB 200123456',
      terms: 'Play fair and respect the referee.',
      registrationClosesAt: registrationClosesAt,
      pitches: const [TournamentPitch(groundId: 'ground-1', groundName: 'Changli Futsal')],
      fees: const [TournamentFee(id: 'fee-jerseys', name: 'Jerseys', amountNu: 500, optional: true)],
    );

/// An approved team in [tournament], with two players, registered by
/// [registeredBy] (null: added by the manager), paid in full unless [paid] is false.
TournamentTeam cupTeam(
  String name, {
  String? id,
  String tournament = 'cup',
  String status = TeamStatus.approved,
  String? registeredBy,
  bool paid = true,
  String? groupId,
}) {
  final teamId = id ?? 'team-${name.toLowerCase().replaceAll(' ', '-')}';
  return TournamentTeam(
    id: teamId,
    tournamentId: tournament,
    name: name,
    captainName: '$name captain',
    captainPhone: '+97517222222',
    captainEmail: 'captain@example.com',
    registeredBy: registeredBy,
    status: status,
    feeDueNu: 1000,
    paidNu: paid ? 1000 : 0,
    groupId: groupId,
    createdAt: DateTime.now().subtract(const Duration(days: 2)),
    players: [
      TournamentPlayer(id: '$teamId-p1', teamId: teamId, name: '$name Striker', shirtNumber: 9),
      TournamentPlayer(id: '$teamId-p2', teamId: teamId, name: '$name Keeper', shirtNumber: 1, isGoalkeeper: true),
    ],
  );
}

/// The share sheet: every file the app handed it.
class FakeFileSharer implements FileSharer {
  final shared = <({Uint8List bytes, String fileName, String mimeType})>[];
  final messages = <String>[]; // shared to More apps

  @override
  Future<void> share(Uint8List bytes, {required String fileName, required String mimeType, Rect? origin}) async =>
      shared.add((bytes: bytes, fileName: fileName, mimeType: mimeType));

  @override
  Future<void> shareText(String text, {Rect? origin}) async => messages.add(text);
}

/// A ground's inventory (supabase/updates.sql, section 17), as the
/// database keeps it: counts never below what's lent out, damaged ones at
/// most the rest, only what's on the shelf can be lent (KH451), and nothing
/// lent out can be removed (KH452). Every change goes in [events].
class FakeInventoryRepository implements InventoryRepository {
  FakeInventoryRepository(List<InventoryItem> items, {List<InventoryLoan> loans = const []})
      : items = [...items],
        loans = [...loans];

  final List<InventoryItem> items; // as the database has them: without what's lent out
  final List<InventoryLoan> loans; // open ones, and those in [returned]
  final returned = <String, ({int damaged, int lost})>{};
  final events = <InventoryEvent>[];
  var _next = 1;

  static const _short = PostgrestException(message: 'Not that many on the shelf', code: 'KH451');
  static const _lent = PostgrestException(message: 'Some of them are lent out', code: 'KH452');

  InventoryItem item(String id) => items.firstWhere((i) => i.id == id);
  List<InventoryLoan> get openLoans => [for (final l in loans) if (!returned.containsKey(l.id)) l];
  int _out(String itemId) => openLoans.where((l) => l.itemId == itemId).fold(0, (n, l) => n + l.quantity);

  void _put(InventoryItem i, {int? quantity, int? damaged}) {
    final updated = InventoryItem(
      id: i.id,
      venueId: i.venueId,
      name: i.name,
      category: i.category,
      quantity: quantity ?? i.quantity,
      damaged: damaged ?? i.damaged,
      lowAt: i.lowAt,
      note: i.note,
    );
    final at = items.indexWhere((x) => x.id == i.id);
    at < 0 ? items.add(updated) : items[at] = updated;
  }

  void _log(String itemId, String kind, int amount, [String? detail]) {
    final i = item(itemId);
    events.add(InventoryEvent(
      id: 'event-${_next++}',
      itemId: i.id,
      itemName: i.name,
      kind: kind,
      amount: amount,
      detail: detail,
      quantity: i.quantity,
      damaged: i.damaged,
      byName: 'Test',
      createdAt: DateTime.now(),
    ));
  }

  @override
  Future<Inventory> getInventory(String venueId) async => Inventory.from(
        [for (final i in items) if (i.venueId == venueId) i]..sort((a, b) => a.name.compareTo(b.name)),
        [
          for (final l in openLoans)
            if (items.any((i) => i.id == l.itemId && i.venueId == venueId)) l,
        ],
      );

  @override
  Future<Map<String, int>> getPeaks(String venueId) async => RestockLine.peaksFrom(
      [for (final e in events) (itemId: e.itemId, quantity: e.quantity, damaged: e.damaged)]);

  @override
  Future<List<InventoryEvent>> getHistory(String venueId, {String? itemId, int max = 100}) async => [
        for (final e in events.reversed)
          if (itemId == null || e.itemId == itemId) e,
      ].take(max).toList();

  @override
  Future<void> saveItem(String venueId, InventoryItem draft) async {
    if (draft.id.isEmpty) {
      final id = 'item-${_next++}';
      items.add(InventoryItem(
        id: id,
        venueId: venueId,
        name: draft.name,
        category: draft.category,
        quantity: draft.quantity,
        damaged: draft.damaged,
        lowAt: draft.lowAt,
        note: draft.note,
      ));
      _log(id, InventoryEventKind.added, draft.quantity);
      return;
    }
    if (draft.quantity < draft.damaged + _out(draft.id)) throw _lent;
    final before = item(draft.id).quantity;
    items[items.indexWhere((x) => x.id == draft.id)] = InventoryItem(
      id: draft.id,
      venueId: item(draft.id).venueId,
      name: draft.name,
      category: draft.category,
      quantity: draft.quantity,
      damaged: draft.damaged,
      lowAt: draft.lowAt,
      note: draft.note,
    );
    _log(draft.id, InventoryEventKind.edited, draft.quantity - before);
  }

  @override
  Future<void> addItems(String venueId, List<({CatalogueItem item, int quantity})> chosen) async {
    for (final (:item, :quantity) in chosen) {
      await saveItem(
          venueId,
          InventoryItem(
              id: '', venueId: venueId, name: item.name, category: item.category, quantity: quantity, lowAt: item.lowAt));
    }
  }

  @override
  Future<void> removeItem(String itemId) async {
    if (_out(itemId) > 0) throw _lent;
    items.removeWhere((i) => i.id == itemId);
    events.removeWhere((e) => e.itemId == itemId);
    loans.removeWhere((l) => l.itemId == itemId);
  }

  @override
  Future<int> adjust(String itemId, int change) async {
    final i = item(itemId);
    final out = _out(itemId);
    final count = (i.quantity + change).clamp(out, 100000);
    if (count == i.quantity) return count;
    _put(i, quantity: count, damaged: i.damaged.clamp(0, count - out));
    _log(itemId, InventoryEventKind.adjusted, count - i.quantity);
    return count;
  }

  @override
  Future<void> setDamage(String itemId, String action, int amount) async {
    final i = item(itemId);
    switch (action) {
      case InventoryEventKind.damaged:
        if (amount > i.quantity - i.damaged - _out(itemId)) throw _short;
        _put(i, damaged: i.damaged + amount);
      case InventoryEventKind.repaired:
        _put(i, damaged: i.damaged - amount);
      case InventoryEventKind.discarded:
        _put(i, quantity: i.quantity - amount, damaged: i.damaged - amount);
    }
    _log(itemId, action, amount);
  }

  @override
  Future<void> lend({
    required String venueId,
    required List<({String itemId, int quantity})> items,
    required String borrower,
    String? phone,
    String? bookingId,
    DateTime? dueAt,
    String? note,
  }) async {
    for (final (:itemId, :quantity) in items) {
      final i = item(itemId);
      if (quantity > i.quantity - i.damaged - _out(itemId)) throw _short;
    }
    final group = 'group-${_next++}';
    for (final (:itemId, :quantity) in items) {
      loans.add(InventoryLoan(
        id: 'loan-${_next++}',
        groupId: group,
        itemId: itemId,
        quantity: quantity,
        borrower: borrower,
        phone: phone,
        bookingId: bookingId,
        dueAt: dueAt,
        lentAt: DateTime.now(),
        note: note,
      ));
      _log(itemId, InventoryEventKind.lent, quantity, borrower);
    }
  }

  @override
  Future<void> markReturned(String groupId, Map<String, ({int damaged, int lost})> problems) async {
    for (final loan in openLoans.where((l) => l.groupId == groupId)) {
      final (:damaged, :lost) = problems[loan.id] ?? (damaged: 0, lost: 0);
      returned[loan.id] = (damaged: damaged, lost: lost);
      final i = item(loan.itemId);
      _put(i, quantity: i.quantity - lost, damaged: i.damaged + damaged);
      _log(loan.itemId, InventoryEventKind.returned, loan.quantity - lost, loan.borrower);
      if (damaged > 0) _log(loan.itemId, InventoryEventKind.damaged, damaged, loan.borrower);
      if (lost > 0) _log(loan.itemId, InventoryEventKind.lost, lost, loan.borrower);
    }
  }
}

/// The phone's location: [position], once the app may use it ([allowed]).
/// Asking ([current]) allows it, unless [problem] says what goes wrong.
/// [links]: short Google Maps links and where they lead; other text is read
/// as the app reads it.
class FakeLocationService implements LocationService {
  FakeLocationService({this.position, this.allowed = false});

  GeoPoint? position;
  bool allowed;
  LocationProblem? problem;
  int asked = 0;
  final links = <String, GeoPoint>{};
  final settingsOpened = <LocationProblem>[];

  @override
  Future<GeoPoint?> currentIfAllowed() async => allowed ? position : null;

  @override
  Future<GeoPoint> current({bool precise = false}) async {
    asked++;
    final problem = this.problem;
    if (problem != null) throw LocationUnavailable(problem);
    allowed = true;
    return position ?? (throw const LocationUnavailable(LocationProblem.unavailable));
  }

  @override
  Future<void> openSettings(LocationProblem problem) async => settingsOpened.add(problem);

  @override
  Future<GeoPoint?> resolveMapsLink(String text) async => links[text.trim()] ?? MapsLink.parse(text);

  /// OpenStreetMap, as tests set it: the places of its pages, and what a
  /// search by name finds (each search asked is kept in [searches]).
  final osmPlaces = <String, GeoPoint>{};
  final places = <String, List<FoundPlace>>{};
  final searches = <String>[];

  @override
  Future<GeoPoint?> osmPlace(String link) async => osmPlaces[link];

  @override
  Future<List<FoundPlace>> searchPlaces(String query) async {
    searches.add(query);
    return places[query] ?? const [];
  }
}

/// Like the database: bookings of one ground can't overlap (23P01), and
/// cancelling records who did it. [takeNextBooking]: someone else books the
/// time just before the customer does.
class FakeBookingRepository implements BookingRepository {
  FakeBookingRepository(this.bookings, this.venues);

  final List<GroundBooking> bookings;
  final FakeVenueRepository venues;
  final booked = <({String groundId, DateTime start, int hours, String phone, String? team, String payment})>[];

  /// The phone a booking was made with, for the profile to keep (as book_ground does).
  void Function(String phone)? onPhoneUsed;
  final blocks = <({String groundId, DateTime start, DateTime end, String? reason})>[];
  bool takeNextBooking = false;

  void _replace(String id, GroundBooking Function(GroundBooking b) change) {
    final i = bookings.indexWhere((b) => b.id == id);
    bookings[i] = change(bookings[i]);
  }

  bool _overlaps(String groundId, DateTime start, DateTime end) =>
      bookings.any((b) => b.groundId == groundId && b.isOpen && b.startsAt.isBefore(end) && b.endsAt.isAfter(start));

  @override
  Future<List<GroundBooking>> getMyBookings() async =>
      bookings.where((b) => b.bookedBy == me && !b.isBlock).toList()..sort((a, b) => b.startsAt.compareTo(a.startsAt));

  @override
  Future<List<GroundBooking>> getVenueBookings(String venueId) async =>
      bookings.where((b) => b.venueId == venueId).toList();

  @override
  Future<String> book({
    required String groundId,
    required DateTime start,
    required int hours,
    required String phone,
    String? team,
    int? players,
    String payment = PaymentMethod.payAtVenue,
    String? paymentRef,
    String? note,
  }) async {
    final end = start.add(Duration(hours: hours));
    if (takeNextBooking || _overlaps(groundId, start, end)) {
      takeNextBooking = false;
      throw const PostgrestException(message: 'Someone else has just booked this time', code: '23P01');
    }
    // Like book_ground: one booking of a ground at a time, until it's over.
    if (bookings.any((b) => b.groundId == groundId && b.bookedBy == me && b.keepsGroundBooked())) {
      throw const PostgrestException(message: "You have a booking at this ground that isn't over yet", code: '23505');
    }
    booked.add((groundId: groundId, start: start, hours: hours, phone: phone, team: team, payment: payment));
    onPhoneUsed?.call(phone);
    final ground = venues.grounds.firstWhere((g) => g.id == groundId);
    final venue = venues.venues.firstWhere((v) => v.id == ground.venueId);
    final id = 'booking-new-${booked.length}';
    bookings.add(groundBooking(
      id: id,
      venue: venue,
      ground: ground,
      start: start,
      hours: hours,
      status: venue.autoConfirm ? BookingStatus.confirmed : BookingStatus.pending,
      team: team,
    ));
    return id;
  }

  @override
  Future<void> setStatus(String bookingId, String status, {String? note}) async => _replace(
        bookingId,
        (b) => b.copyWith(
          status: status,
          ownerNote: b.bookedBy != me && (note ?? '').isNotEmpty ? note : null,
          cancelledBy: status == BookingStatus.cancelled ? me : null,
        ),
      );

  @override
  Future<List<GroundBooking>> getBookingRecords(String venueId) async =>
      bookings.where((b) => b.venueId == venueId && !b.isBlock).toList()
        ..sort((a, b) => b.startsAt.compareTo(a.startsAt));

  @override
  Future<List<RegularBooking>> getRegularBookings(String groundId) async =>
      venues.regulars.where((r) => r.groundId == groundId).toList();

  /// Like add_regular_bookings: all or none, and two can't share any time on
  /// the same day.
  @override
  Future<List<String>> addRegularBookings({
    required String groundId,
    required List<TimeSlot> slots,
    required String name,
    String? phone,
    String? team,
  }) async {
    final added = <RegularBooking>[];
    for (final slot in slots) {
      if ([...venues.regulars, ...added].any((r) =>
          r.groundId == groundId && r.weekday == slot.weekday && r.startHour < slot.endHour && slot.startHour < r.endHour)) {
        throw const PostgrestException(message: 'Another regular booking has this time', code: '23P01');
      }
      added.add(RegularBooking(
        id: 'regular-${venues.regulars.length + added.length + 1}',
        groundId: groundId,
        weekday: slot.weekday,
        startHour: slot.startHour,
        endHour: slot.endHour,
        name: name,
        phone: phone,
        teamName: team,
      ));
    }
    venues.regulars.addAll(added);
    return [for (final r in added) r.id];
  }

  /// Like update_regular_booking: it can't move onto another one's time.
  @override
  Future<void> updateRegularBooking({
    required String regularId,
    required TimeSlot slot,
    required String name,
    String? phone,
    String? team,
  }) async {
    final i = venues.regulars.indexWhere((r) => r.id == regularId);
    final old = venues.regulars[i];
    if (venues.regulars.any((r) =>
        r.id != regularId &&
        r.groundId == old.groundId &&
        r.weekday == slot.weekday &&
        r.startHour < slot.endHour &&
        slot.startHour < r.endHour)) {
      throw const PostgrestException(message: 'Another regular booking has this time', code: '23P01');
    }
    venues.regulars[i] = RegularBooking(
      id: regularId,
      groundId: old.groundId,
      weekday: slot.weekday,
      startHour: slot.startHour,
      endHour: slot.endHour,
      name: name,
      phone: phone,
      teamName: team,
    );
  }

  /// Like make_booking_regular: the booking's day and time, for the same person.
  @override
  Future<String> makeRegular(String bookingId) async {
    final b = bookings.firstWhere((b) => b.id == bookingId);
    final ids = await addRegularBookings(
        groundId: b.groundId, slots: [b.weeklyTime], name: b.contactName, phone: b.contactPhone, team: b.teamName);
    return ids.single;
  }

  @override
  Future<void> removeRegularBooking(String regularId) async => venues.regulars.removeWhere((r) => r.id == regularId);

  final phoneBookings = <({DateTime start, int hours, String name, String? phone})>[];

  /// Like book_by_phone: confirmed at once, unless the time is taken.
  @override
  Future<String> bookByPhone({
    required String groundId,
    required DateTime start,
    required int hours,
    required String name,
    String? phone,
    String? team,
  }) async {
    if (_overlaps(groundId, start, start.add(Duration(hours: hours)))) {
      throw const PostgrestException(message: 'This time is already booked', code: '23P01');
    }
    phoneBookings.add((start: start, hours: hours, name: name, phone: phone));
    final ground = venues.grounds.firstWhere((g) => g.id == groundId);
    final venue = venues.venues.firstWhere((v) => v.id == ground.venueId);
    final id = 'phone-booking-${phoneBookings.length}';
    bookings.add(groundBooking(
      id: id,
      venue: venue,
      ground: ground,
      start: start,
      hours: hours,
      kind: BookingKind.phone,
      contactName: name,
      contactPhone: phone,
      status: BookingStatus.confirmed,
      team: team,
    ));
    return id;
  }

  @override
  Future<void> blockTime({required String groundId, required DateTime start, required DateTime end, String? reason}) async {
    if (_overlaps(groundId, start, end)) {
      throw const PostgrestException(message: 'A booking already has some of this time', code: '23P01');
    }
    blocks.add((groundId: groundId, start: start, end: end, reason: reason));
  }

  @override
  Future<void> setPaymentRef(String bookingId, String? reference) async => _replace(bookingId,
      (b) => b.copyWith(paymentReference: reference, paymentStatus: PaymentStatus.depositClaimed));

  @override
  Future<void> setPaid(String bookingId, bool paid) async => _replace(
      bookingId, (b) => b.copyWith(paymentStatus: paid ? PaymentStatus.paid : PaymentStatus.unpaid));

  /// Like venue_income: the venue's bookings added up by the Bhutan day they're played.
  @override
  Future<Map<DateTime, Income>> getIncome(String venueId, DateTime firstDay, DateTime lastDay) async {
    final byDay = <DateTime, List<GroundBooking>>{};
    for (final b in bookings) {
      final day = BhutanTime.dayOf(b.startsAt);
      if (b.venueId == venueId && b.countsAsIncome && !day.isBefore(firstDay) && !day.isAfter(lastDay)) {
        byDay.putIfAbsent(day, () => []).add(b);
      }
    }
    return {for (final e in byDay.entries) e.key: Income.of(e.value)};
  }

  @override
  Future<List<GroundBooking>> getBookingsOn(String venueId, DateTime day) async => bookings
      .where((b) => b.venueId == venueId && !b.isBlock && BhutanTime.dayOf(b.startsAt) == day)
      .toList()
    ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
}

/// Like section 19 of updates.sql: one search at a time for each game
/// (23P01), one request to play each per player (23505), and only open
/// matches still to come take requests (KH431). [replyUsers]: who sent each
/// request to play (anyone but the test user unless set).
class FakeOpponentRepository implements OpponentRepository {
  FakeOpponentRepository(this.bookings, this.venues, {required this.userId, List<OpponentPost> posts = const []})
      : posts = [...posts];

  final List<GroundBooking> bookings; // the booking fake's
  final FakeVenueRepository venues;
  final String? Function() userId;
  final List<OpponentPost> posts; // with every request to play them
  final replyUsers = <String, String>{};
  var _next = 1;

  static const _over = PostgrestException(message: "This match isn't looking for an opponent any more", code: 'KH431');
  static const _taken = PostgrestException(message: 'This game is looking for an opponent already', code: '23P01');

  OpponentPost byId(String id) => posts.firstWhere((p) => p.id == id);
  void _put(OpponentPost p) => posts[posts.indexWhere((x) => x.id == p.id)] = p;

  bool _overlaps(String groundId, DateTime start, DateTime end) => posts.any((p) =>
      p.groundId == groundId && OpponentStatus.isLive(p.status) && p.startsAt.isBefore(end) && p.endsAt.isAfter(start));

  /// Every request still waiting or chosen turned down, apart from [kept].
  List<OpponentReply> _endReplies(OpponentPost p, {String? kept}) => [
        for (final r in p.replies)
          r.id != kept && OpponentReplyStatus.isActive(r.status) ? r.withStatus(OpponentReplyStatus.declined) : r,
      ];

  GroundBooking? _booking(String? id) => id == null ? null : bookings.where((b) => b.id == id).firstOrNull;

  /// The player whose game it is: who asked, or whose booking it is.
  String? _teamOf(OpponentPost p) => p.requestedBy ?? switch (_booking(p.bookingId)) {
        final b? when b.kind == BookingKind.customer => b.bookedBy,
        _ => null,
      };

  @override
  Future<List<OpenMatch>> getOpenMatches({String? dzongkhag, String? venueId}) async {
    final me = userId();
    return [
      for (final p in posts..sort((a, b) => a.startsAt.compareTo(b.startsAt)))
        if (p.isOpen && !p.hasStarted() && (venueId == null || p.venueId == venueId))
          if (venues.venues.firstWhere((v) => v.id == p.venueId) case final v
              when dzongkhag == null || v.dzongkhag == dzongkhag)
            OpenMatch(
              id: p.id,
              venueId: p.venueId,
              groundId: p.groundId,
              startsAt: p.startsAt,
              endsAt: p.endsAt,
              teamName: p.teamName,
              note: p.note,
              groundName: venues.grounds.firstWhere((g) => g.id == p.groundId).name,
              venueName: v.name,
              venueDzongkhag: v.dzongkhag,
              replyCount: p.waiting.length,
              myReplyId: p.replies
                  .where((r) => replyUsers[r.id] == me && OpponentReplyStatus.isActive(r.status))
                  .firstOrNull
                  ?.id,
              myReplyStatus: p.replies
                  .where((r) => replyUsers[r.id] == me && OpponentReplyStatus.isActive(r.status))
                  .firstOrNull
                  ?.status,
              isMine: me != null && (_teamOf(p) == me || v.managerId == me),
            ),
    ];
  }

  @override
  Future<String> reply({required String postId, required String team, required String phone, String? note}) async {
    final p = byId(postId);
    final me = userId()!;
    if (!p.isOpen || p.hasStarted()) throw _over;
    if (_teamOf(p) == me) throw const PostgrestException(message: 'This is your own game', code: '22023');
    if (p.replies.any((r) => replyUsers[r.id] == me && OpponentReplyStatus.isActive(r.status))) {
      throw const PostgrestException(message: 'You have asked to play this match already', code: '23505');
    }
    final id = 'reply-${_next++}';
    replyUsers[id] = me;
    _put(p.copyWith(replies: [
      ...p.replies,
      OpponentReply(
          id: id, postId: postId, teamName: team, contactName: 'Test', phone: phone, note: note, createdAt: DateTime.now()),
    ]));
    return id;
  }

  @override
  Future<void> withdrawReply(String replyId) async {
    final p = posts.firstWhere((p) => p.replies.any((r) => r.id == replyId));
    final r = p.replies.firstWhere((r) => r.id == replyId);
    final replies = [for (final x in p.replies) x.id == replyId ? x.withStatus(OpponentReplyStatus.withdrawn) : x];
    _put(r.isChosen && p.isMatched
        ? p.copyWith(status: OpponentStatus.open, replies: replies, clearOpponent: true)
        : p.copyWith(replies: replies));
  }

  @override
  Future<List<MyOpponentReply>> getMyReplies() async {
    final me = userId();
    return [
      for (final p in posts)
        for (final r in p.replies)
          if (replyUsers[r.id] == me)
            MyOpponentReply(
              reply: r,
              postStatus: p.status,
              startsAt: p.startsAt,
              endsAt: p.endsAt,
              postTeamName: p.teamName,
              venueId: p.venueId,
              venueName: venues.venues.firstWhere((v) => v.id == p.venueId).name,
              venuePhone: venues.venues.firstWhere((v) => v.id == p.venueId).phone,
              // Like my_opponent_replies: who to call in the team they play, once chosen.
              teamContact: r.isChosen ? p.contactName : null,
              teamPhone: r.isChosen ? p.contactPhone : null,
            ),
    ];
  }

  /// Like my_opponent_posts and my_opponent_post_replies: the teams that
  /// asked, each one's number only once it's chosen.
  @override
  Future<List<OpponentPost>> getMyBookingPosts() async {
    final me = userId();
    return [
      for (final p in posts.reversed)
        if (_booking(p.bookingId) case final b? when b.bookedBy == me && b.kind == BookingKind.customer)
          p.copyWith(replies: [
            for (final r in p.replies)
              r.isChosen
                  ? r
                  : OpponentReply(
                      id: r.id,
                      postId: r.postId,
                      teamName: r.teamName,
                      contactName: r.contactName,
                      phone: '',
                      note: r.note,
                      status: r.status,
                      createdAt: r.createdAt,
                    ),
          ]),
    ];
  }

  @override
  Future<String> askForOpponent({required String bookingId, required String team, String? note}) async {
    final b = _booking(bookingId)!;
    if (!b.isOpen || b.hasStarted()) throw _over;
    if (_overlaps(b.groundId, b.startsAt, b.endsAt)) throw _taken;
    final id = 'post-${_next++}';
    posts.add(OpponentPost(
      id: id,
      venueId: b.venueId,
      groundId: b.groundId,
      bookingId: b.id,
      startsAt: b.startsAt,
      endsAt: b.endsAt,
      teamName: team,
      contactName: b.contactName,
      contactPhone: b.contactPhone,
      note: note,
      requestedBy: userId(), // open at once, as ask_for_opponent posts it
      createdAt: DateTime.now(),
    ));
    return id;
  }

  @override
  Future<void> withdrawRequest(String postId) async {
    final p = byId(postId);
    _put(p.copyWith(status: OpponentStatus.closed, replies: _endReplies(p)));
  }

  @override
  Future<List<OpponentPost>> getVenuePosts(String venueId) async =>
      [for (final p in posts) if (p.venueId == venueId) p]..sort((a, b) => a.startsAt.compareTo(b.startsAt));

  @override
  Future<String> post({
    required String groundId,
    required DateTime start,
    required DateTime end,
    required String team,
    String? note,
    String? bookingId,
    String? contact,
    String? phone,
  }) async {
    final b = _booking(bookingId);
    final (from, to) = b == null ? (start, end) : (b.startsAt, b.endsAt);
    if (!from.isAfter(DateTime.now())) throw _over;
    if (_overlaps(groundId, from, to)) throw _taken;
    final id = 'post-${_next++}';
    posts.add(OpponentPost(
      id: id,
      venueId: venues.grounds.firstWhere((g) => g.id == groundId).venueId,
      groundId: groundId,
      bookingId: bookingId,
      startsAt: from,
      endsAt: to,
      teamName: team,
      contactName: contact ?? b?.contactName,
      contactPhone: phone ?? b?.contactPhone,
      note: note,
      createdAt: DateTime.now(),
    ));
    return id;
  }

  @override
  Future<void> publish(String postId, {required String team, String? note}) async {
    final p = byId(postId);
    if (!(p.isRequested || p.isOpen) || p.hasStarted()) throw _over;
    _put(OpponentPost(
      id: p.id,
      venueId: p.venueId,
      groundId: p.groundId,
      bookingId: p.bookingId,
      startsAt: p.startsAt,
      endsAt: p.endsAt,
      teamName: team,
      contactName: p.contactName,
      contactPhone: p.contactPhone,
      note: note,
      status: OpponentStatus.open,
      requestedBy: p.requestedBy,
      createdAt: p.createdAt,
      replies: p.replies,
    ));
  }

  @override
  Future<void> choose(String postId, String replyId) async {
    final p = byId(postId);
    if (!p.isOpen || p.hasStarted()) throw _over;
    final r = p.replies.firstWhere((r) => r.id == replyId);
    _put(p.copyWith(
      status: OpponentStatus.matched,
      opponentReplyId: r.id,
      opponentTeam: r.teamName,
      opponentName: r.contactName,
      opponentPhone: r.phone,
      replies: [
        for (final x in _endReplies(p, kept: replyId)) x.id == replyId ? x.withStatus(OpponentReplyStatus.accepted) : x,
      ],
    ));
  }

  @override
  Future<void> setOpponent(String postId, {required String team, String? contact, String? phone}) async {
    final p = byId(postId);
    if (!(p.isRequested || p.isOpen) || p.hasStarted()) throw _over;
    _put(p.copyWith(
      status: OpponentStatus.matched,
      opponentTeam: team,
      opponentName: contact,
      opponentPhone: phone,
      replies: _endReplies(p),
    ));
  }

  @override
  Future<void> reopen(String postId) async {
    final p = byId(postId);
    if (!p.isMatched || p.hasStarted()) throw _over;
    _put(p.copyWith(status: OpponentStatus.open, clearOpponent: true, replies: _endReplies(p)));
  }

  @override
  Future<void> close(String postId, {String? reason}) async {
    final p = byId(postId);
    _put(p.copyWith(status: OpponentStatus.closed, managerNote: reason, replies: _endReplies(p)));
  }
}

// Test data.

const plumber = ServiceCategory(id: 'cat-plumber', name: 'Plumber', icon: 'plumber', isActive: true);
const electrician =
    ServiceCategory(id: 'cat-electrician', name: 'Electrician', icon: 'electrician', isActive: true);

WorkerListing listing({
  required String id,
  required String name,
  String dzongkhag = 'Thimphu',
  String? town,
  double rating = 4.5,
  int reviewCount = 2,
  int years = 5,
  bool available = true,
  String status = VerificationStatus.approved,
}) =>
    WorkerListing(
      verificationStatus: status,
      id: id,
      fullName: name,
      dzongkhag: dzongkhag,
      town: town,
      bio: 'I fix taps and pipes.',
      yearsExperience: years,
      whatsappNumber: '+97517123456',
      isAvailable: available,
      avgRating: rating,
      reviewCount: reviewCount,
    );

AppNotification notice(
  String type, {
  String? id,
  Map<String, dynamic> data = const {},
  bool read = false,
}) =>
    AppNotification(
      id: id ?? type,
      type: type,
      data: data,
      createdAt: DateTime.now().subtract(const Duration(minutes: 5)),
      readAt: read ? DateTime(2026, 9, 28) : null,
    );

/// A subscription whose last day is [daysLeft] days from today (Bhutan):
/// 0 is today, negative once it has ended. Nu. 1,500 a month unless [feeNu]
/// says otherwise.
VenueSubscription subscriptionFor({int daysLeft = 21, String kind = SubscriptionKind.trial, int? feeNu = 1500}) =>
    VenueSubscription(
      endsAt: BhutanTime.at(BhutanTime.today().add(Duration(days: daysLeft + 1)), 0),
      kind: kind,
      feeNu: feeNu,
    );

/// A venue made from what was filled in, run by [manager] (none: null), on
/// [subscription] (a free trial with 21 days left).
Venue venueFrom(
  VenueDraft draft, {
  required String id,
  required String? manager,
  String? managerName,
  String? managerEmail,
  String? managerPhone,
  bool active = true,
  VenueSubscription? subscription,
  bool subscribed = true, // false: none yet (no manager has run it)
  List<String> sports = const [Sport.futsal],
  String? coverUrl,
  String? pendingManagerName,
  String? pendingManagerPhone,
  bool listedBeforeManager = false,
}) =>
    Venue(
      id: id,
      managerId: manager,
      managerName: manager == null ? null : managerName ?? 'Tashi Dorji',
      managerEmail: manager == null ? null : managerEmail ?? 'tashi@example.com',
      managerPhone: manager == null ? null : managerPhone,
      name: draft.name,
      dzongkhag: draft.dzongkhag,
      phone: draft.phone,
      whatsappNumber: draft.whatsappNumber,
      coverUrl: coverUrl,
      autoConfirm: draft.autoConfirm,
      coordinates: draft.coordinates,
      isActive: active,
      sports: sports,
      groundCount: 1,
      fromPriceNu: 1000,
      pendingManagerName: pendingManagerName,
      pendingManagerPhone: pendingManagerPhone,
      listedBeforeManager: listedBeforeManager,
      subscription: subscribed ? subscription ?? subscriptionFor() : null,
    );

/// A futsal venue (unless [sports] says otherwise) run by 'tashi' unless
/// [manager] says otherwise (null: no manager yet); taking bookings, on a
/// free trial with 21 days left unless [subscription] says otherwise.
Venue venue({
  String id = 'venue-1',
  String? manager = 'tashi',
  String name = 'Changli Futsal',
  String dzongkhag = 'Thimphu',
  bool autoConfirm = false,
  GeoPoint? coordinates,
  String? whatsapp, // a number for WhatsApp, besides its phone
  VenueSubscription? subscription,
  List<String> sports = const [Sport.futsal],
  String? coverUrl,
  bool listedBeforeManager = false, // with no manager: shown to players, WhatsApp only
}) =>
    venueFrom(
      VenueDraft(
          name: name,
          dzongkhag: dzongkhag,
          phone: '+97517111111',
          whatsappNumber: whatsapp,
          autoConfirm: autoConfirm,
          coordinates: coordinates),
      id: id,
      manager: manager,
      subscription: subscription,
      sports: sports,
      coverUrl: coverUrl,
      listedBeforeManager: listedBeforeManager,
    );

/// Every day's times at the test ground: 8-10 am, 4-6 pm, 6-8 pm, 7-9 pm
/// (running into the ones either side) and 8-10 pm.
final everyDaySlots = [
  for (var day = 0; day < 7; day++)
    for (final (start, end) in const [(8, 10), (16, 18), (18, 20), (19, 21), (20, 22)])
      TimeSlot(weekday: day, startHour: start, endHour: end),
];

/// Nu 1,000 an hour, Nu 1,500 from 5 pm; [everyDaySlots] unless [slots] says otherwise.
Ground ground({String id = 'ground-1', String venueId = 'venue-1', List<TimeSlot>? slots}) => Ground(
      id: id,
      venueId: venueId,
      name: 'Changli Futsal',
      pricePerHourNu: 1000,
      eveningPriceNu: 1500,
      eveningFromHour: 17,
      slots: slots ?? everyDaySlots,
    );

/// A ground made from what was filled in.
Ground groundFrom(GroundDraft draft, {required String id, required String venueId, List<TimeSlot> slots = const []}) =>
    Ground(
      id: id,
      venueId: venueId,
      name: draft.name,
      sport: draft.sport,
      pricePerHourNu: draft.pricePerHourNu,
      eveningPriceNu: draft.eveningPriceNu,
      eveningFromHour: draft.eveningFromHour,
      slots: slots,
    );

/// Tomorrow (Bhutan time) at [hour] o'clock.
DateTime tomorrowAt(int hour) => BhutanTime.at(BhutanTime.today().add(const Duration(days: 1)), hour);

GroundBooking groundBooking({
  String id = 'booking-1',
  required Venue venue,
  required Ground ground,
  required DateTime start,
  int hours = 1,
  String bookedBy = me,
  String kind = BookingKind.customer,
  String contactName = 'Test',
  String? contactPhone = '+97517999999',
  String status = BookingStatus.pending,
  String paymentStatus = PaymentStatus.unpaid,
  String? team,
}) =>
    GroundBooking(
      id: id,
      groundId: ground.id,
      bookedBy: bookedBy,
      kind: kind,
      startsAt: start,
      endsAt: start.add(Duration(hours: hours)),
      status: status,
      priceNu: ground.priceFor(BhutanTime.of(start).hour, hours),
      teamName: team,
      contactName: contactName,
      contactPhone: contactPhone,
      paymentStatus: paymentStatus,
      createdAt: DateTime.now().subtract(const Duration(hours: 1)),
      groundName: ground.name,
      venueId: venue.id,
      managerId: venue.managerId,
      venueName: venue.name,
      venueDzongkhag: venue.dzongkhag,
      venuePhone: venue.phone,
      freeCancelHours: venue.freeCancelHours,
    );

/// [team] looking for an opponent for [booking]'s game (or, without one,
/// tomorrow 6-8 pm at the test ground), posted by its manager unless
/// [status] says otherwise; [replies] are other teams asking to play.
OpponentPost opponentPost({
  String id = 'post-1',
  GroundBooking? booking,
  String team = 'Karma FC',
  String status = OpponentStatus.open,
  String? requestedBy,
  String? note,
  String? opponentTeam,
  List<OpponentReply> replies = const [],
}) =>
    OpponentPost(
      id: id,
      venueId: booking?.venueId ?? 'venue-1',
      groundId: booking?.groundId ?? 'ground-1',
      bookingId: booking?.id,
      startsAt: booking?.startsAt ?? tomorrowAt(18),
      endsAt: booking?.endsAt ?? tomorrowAt(20),
      teamName: team,
      contactName: booking?.contactName ?? 'Karma',
      contactPhone: booking?.contactPhone ?? '+97517555555',
      note: note,
      status: status,
      requestedBy: requestedBy,
      opponentTeam: opponentTeam,
      createdAt: DateTime.now().subtract(const Duration(hours: 1)),
      replies: replies,
    );

/// [team] asking to play [postId]'s match.
OpponentReply opponentReply(String id, String team, {String postId = 'post-1', String phone = '+97577123456', String? note}) =>
    OpponentReply(
      id: id,
      postId: postId,
      teamName: team,
      contactName: 'Pema',
      phone: phone,
      note: note,
      createdAt: DateTime.now().subtract(const Duration(minutes: 30)),
    );

WorkerService offers(String workerId, ServiceCategory category, {String? price}) => WorkerService(
      workerId: workerId,
      categoryId: category.id,
      priceNote: price,
      categoryName: category.name,
      categoryIcon: category.icon,
    );

/// Every fake, for checking what the app did.
class Fakes {
  Fakes({
    required this.auth,
    required this.profile,
    required this.worker,
    required this.directory,
    required this.reviews,
    required this.reports,
    required this.admin,
    required this.notifications,
    required this.contacts,
    required this.saved,
    required this.workPhotos,
    required this.jobs,
    required this.push,
    required this.venues,
    required this.venueApplications,
    required this.bookings,
    required this.subscriptions,
    required this.location,
    required this.files,
    required this.tournaments,
    required this.inventory,
    required this.opponents,
  });

  final FakeAuthRepository auth;
  final FakeProfileRepository profile;
  final FakeWorkerRepository worker;
  final FakeDirectoryRepository directory;
  final FakeReviewRepository reviews;
  final FakeReportRepository reports;
  final FakeAdminRepository admin;
  final FakeNotificationRepository notifications;
  final FakeContactRepository contacts;
  final FakeSavedWorkersRepository saved;
  final FakeWorkPhotoRepository workPhotos;
  final FakeJobRepository jobs;
  final FakePushRepository push;
  final FakeVenueRepository venues;
  final FakeVenueApplicationRepository venueApplications;
  final FakeBookingRepository bookings;
  final FakeSubscriptionRepository subscriptions;
  final FakeLocationService location;
  final FakeFileSharer files;
  final FakeTournamentRepository tournaments;
  final FakeInventoryRepository inventory;
  final FakeOpponentRepository opponents;
}

Future<Fakes> pumpApp(
  WidgetTester tester, {
  String role = UserRole.customer,
  List<String> roles = const [], // other roles the account has (profiles.roles)
  bool loggedIn = false,
  bool hasPassword = false,
  FakeWorkerRepository? worker,
  FakeDirectoryRepository? directory,
  FakeReviewRepository? reviews,
  Map<String, Object> savedSettings = const {},
  bool active = true,
  String? deactivatedReason,
  List<Profile> users = const [], // what an admin sees under Users
  List<AppNotification> notifications = const [],
  List<Report> reports = const [], // what an admin sees under Reports
  Set<String> contacted = const {}, // workers the customer may review
  List<String> saved = const [],
  Map<String, List<WorkPhoto>> workPhotos = const {},
  List<JobRequest> jobs = const [],
  List<Venue> venues = const [],
  List<Ground> grounds = const [],
  List<GroundBooking> bookings = const [],
  List<VenueReview> venueReviews = const [],
  List<SubscriptionPeriod> subscriptionPeriods = const [], // grounds' billing history, latest first
  SubscriptionSettings subscriptionSettings =
      const SubscriptionSettings(defaultFeeNu: 1500, paymentInfo: 'mBoB 200123456 (Kuzu Help)'),
  GeoPoint? myPosition, // where the phone is
  bool locationAllowed = false, // the app may already use it
  bool locationAskedBefore = true, // false: first launch, when the app asks once by itself
  List<Tournament> tournaments = const [],
  List<TournamentTeam> tournamentTeams = const [],
  List<TournamentMatch> tournamentMatches = const [],
  Map<String, List<TournamentGroup>> tournamentGroups = const {},
  List<BusySpan> busy = const [], // taken times on tournaments' grounds
  List<InventoryItem> inventory = const [], // grounds' equipment
  List<InventoryLoan> inventoryLoans = const [], // and what's lent out
  List<PaymentClaim> paymentClaims = const [], // managers' 'I've paid', latest first
  List<OpponentPost> opponentPosts = const [], // games looking for an opponent, with their requests to play
  List<RegularBooking> regularBookings = const [], // times held every week
  List<VenueApplication> venueApplications = const [], // grounds sent for approval
  List<GroundLead> groundLeads = const [], // grounds found on the web, to invite (admins)
  List<ContactActivity> contactActivity = const [], // who got in touch, newest first (admins; managers count them)
  Widget? app, // what to show with the fakes, if not the whole app (e.g. one web page)
}) async {
  // A phone-sized screen (iPhone 16).
  tester.view.physicalSize = const Size(1179, 2556);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({
    if (locationAskedBefore) MyPosition.askedKey: true,
    ...savedSettings,
  });

  directory ??= FakeDirectoryRepository();
  final auth = FakeAuthRepository(loggedIn: loggedIn, hasPassword: hasPassword);
  final venueFake = FakeVenueRepository(
    venues: [...venues],
    grounds: [...grounds],
    reviews: [...venueReviews],
    bookings: [...bookings],
    viewerIsAdmin: role == UserRole.admin,
  )..regulars.addAll(regularBookings);
  final profile = FakeProfileRepository(Profile(
    id: me,
    fullName: 'Test',
    role: role,
    roles: {role, ...roles}.toList(),
    email: 'test@example.com',
    isActive: active,
    deactivatedReason: deactivatedReason,
  ));
  final fakes = Fakes(
    auth: auth,
    profile: profile,
    worker: worker ?? FakeWorkerRepository(),
    directory: directory,
    reviews: reviews ?? FakeReviewRepository(),
    reports: FakeReportRepository(),
    admin: FakeAdminRepository(directory, [...users], [...reports], [...groundLeads]),
    notifications: FakeNotificationRepository([...notifications]),
    contacts: FakeContactRepository({...contacted}, [...contactActivity]),
    saved: FakeSavedWorkersRepository(directory, [...saved]),
    workPhotos: FakeWorkPhotoRepository({for (final e in workPhotos.entries) e.key: [...e.value]}),
    jobs: FakeJobRepository([...jobs]),
    push: FakePushRepository(),
    venues: venueFake,
    venueApplications: FakeVenueApplicationRepository(venueFake, applications: venueApplications),
    bookings: FakeBookingRepository(venueFake.bookings, venueFake)..onPhoneUsed = profile.keepPhoneIfNone,
    subscriptions: FakeSubscriptionRepository(
      venueFake,
      periods: [...subscriptionPeriods],
      settings: subscriptionSettings,
      viewerIsAdmin: role == UserRole.admin,
      claims: paymentClaims,
    ),
    location: FakeLocationService(position: myPosition, allowed: locationAllowed),
    files: FakeFileSharer(),
    tournaments: FakeTournamentRepository(
      venueFake,
      userId: () => auth.userId,
      viewerIsAdmin: role == UserRole.admin,
      tournaments: tournaments,
      teams: tournamentTeams,
      matches: tournamentMatches,
      groups: tournamentGroups,
      busy: busy,
    ),
    inventory: FakeInventoryRepository(inventory, loans: inventoryLoans),
    opponents: FakeOpponentRepository(venueFake.bookings, venueFake, userId: () => auth.userId, posts: opponentPosts),
  );
  await tester.pumpWidget(ProviderScope(
    overrides: [
      authRepositoryProvider.overrideWithValue(fakes.auth),
      profileRepositoryProvider.overrideWithValue(fakes.profile),
      workerRepositoryProvider.overrideWithValue(fakes.worker),
      directoryRepositoryProvider.overrideWithValue(fakes.directory),
      reviewRepositoryProvider.overrideWithValue(fakes.reviews),
      reportRepositoryProvider.overrideWithValue(fakes.reports),
      adminRepositoryProvider.overrideWithValue(fakes.admin),
      notificationRepositoryProvider.overrideWithValue(fakes.notifications),
      contactRepositoryProvider.overrideWithValue(fakes.contacts),
      savedWorkersRepositoryProvider.overrideWithValue(fakes.saved),
      workPhotoRepositoryProvider.overrideWithValue(fakes.workPhotos),
      jobRepositoryProvider.overrideWithValue(fakes.jobs),
      pushRepositoryProvider.overrideWithValue(fakes.push),
      venueRepositoryProvider.overrideWithValue(fakes.venues),
      venueApplicationRepositoryProvider.overrideWithValue(fakes.venueApplications),
      bookingRepositoryProvider.overrideWithValue(fakes.bookings),
      subscriptionRepositoryProvider.overrideWithValue(fakes.subscriptions),
      locationServiceProvider.overrideWithValue(fakes.location),
      fileSharerProvider.overrideWithValue(fakes.files),
      tournamentRepositoryProvider.overrideWithValue(fakes.tournaments),
      inventoryRepositoryProvider.overrideWithValue(fakes.inventory),
      opponentRepositoryProvider.overrideWithValue(fakes.opponents),
    ],
    child: app ?? const BhutanServicesApp(),
  ));
  // The website's pages keep moving (their lights drift), so never settle: a frame is enough.
  app == null ? await tester.pumpAndSettle() : await tester.pump(const Duration(seconds: 1));
  return fakes;
}

/// The booking form's phone field, as its label shows: required.
const bookingPhone = '${AppStrings.jobPhone} *';

Future<void> enterField(WidgetTester tester, String label, String value) =>
    tester.enterText(find.widgetWithText(TextFormField, label), value);

Future<void> tapAndSettle(WidgetTester tester, String text) async {
  await tester.tap(find.text(text));
  await tester.pumpAndSettle();
}

/// Scrolls the screen's list until [finder] shows, then taps it.
Future<void> scrollAndTap(WidgetTester tester, Finder finder) async {
  await tester.dragUntilVisible(finder, find.byType(Scrollable).first, const Offset(0, -250));
  await tester.pumpAndSettle(); // let the drag's fling stop, so the tap lands where the widget is
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// For the rest of this test, every dzongkhag is open, not only those in
/// kLiveDzongkhags: for how picking and searching work across dzongkhags.
void openAllDzongkhags() {
  debugOpenDzongkhags(kDzongkhags.toSet());
  addTearDown(() => debugOpenDzongkhags(null));
}
