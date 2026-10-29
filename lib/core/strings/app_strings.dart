import 'dart:math' as math;

import '../../shared/models/income.dart';
import '../../shared/models/opponent_post.dart';
import '../../shared/models/tournament.dart';
import '../../shared/models/tournament_match.dart';
import '../../shared/models/tournament_team.dart';
import '../constants/app_constants.dart';
import '../constants/dzongkhags.dart';
import '../location/location_service.dart';
import '../utils/bhutan_time.dart';
import '../utils/price_utils.dart';

/// ALL display text lives here so Dzongkha can be added later
/// without rewriting screens.
class AppStrings {
  static const appName = 'Kuzu Help';

  // Welcome (A2). Sports lead: grounds and tournaments first, home services after.
  static const welcomeTitle = 'Book a ground.\nPlay your game.';
  static const tagline = 'Sports grounds, tournaments and trusted home services, all in one app.';
  static const trustVerified = 'Verified';
  static const trustReviews = 'Real reviews';
  static const trustNearby = 'Near you';
  static const whatToDo = 'What would you like to do?';
  // Each service with one plain sentence on what it is, so people know
  // before they choose. Grounds are for every sport, not only football.
  static const browseGrounds = 'Book a sports ground';
  static const browseGroundsInfo = 'See free times at grounds near you and book by the hour.';
  static String sportGrounds(String sport) => '${sportLabel(sport)} grounds';
  static const tournamentsInfo = 'Football and futsal fixtures, tables and results. Register your team.';
  static const moreFromKuzuHelp = 'More from Kuzu Help';
  static const homeServicesInfo = 'Find verified plumbers, electricians, carpenters and more, or join as a worker.';
  // Home services, split in two once chosen.
  static const homeServicesQuestion = 'Are you looking for help, or offering it?';
  static const needService = 'Find a service';
  static const needServiceWho = 'I need help at home';
  static const needServiceInfo = 'Compare verified workers near you, then call, WhatsApp or send a job request.';
  static const offerService = 'Offer your services';
  static const offerServiceWho = 'I am a worker';
  static const offerServiceInfo = 'Add your services and prices. Once our team checks your CID, customers can find you.';
  static const alreadyHaveAccount = 'Already have an account?';

  // Login (A3, A4, A5)
  static const signUpTitle = 'Create your account';
  static const logInTitle = 'Log in';
  static const codeByEmail =
      "We'll email you a 6-digit code to confirm your email. Then you'll choose a password.";
  static const logInHint = 'Use your email and the password you created.';
  static const name = 'Full name';
  static const email = 'Email';
  static const phone = 'Phone number';
  static const password = 'Password';
  static const confirmPassword = 'Confirm password';
  static const showPassword = 'Show password';
  static const hidePassword = 'Hide password';
  static const enterName = 'Please enter your name';
  static const invalidEmail = 'Please enter a valid email address';
  static const enterPassword = 'Please enter your password';
  static const sendCode = 'Send code';
  static const logIn = 'Log in';
  static const forgotPassword = 'Forgot password?';
  static const sendingCode = 'Sending code…';
  static const wrongPassword =
      "Wrong email or password. If you haven't set a password yet, tap 'Forgot password?'.";
  static String signingUpAs(String role) => switch (role) {
        UserRole.worker => 'You are signing up to offer your services.',
        UserRole.player => 'You are signing up to book sports grounds.',
        _ => 'You are signing up to find workers.',
      };
  static const newHereCreateAccount = 'New to Kuzu Help? Create an account';
  static const continueWithGoogle = 'Continue with Google';
  static const orUseEmail = 'or use your email';
  static const googleSignInFailed =
      "Couldn't sign in with Google. Please try again, or use your email.";
  static const continueWithApple = 'Continue with Apple';
  static const appleSignInFailed =
      "Couldn't sign in with Apple. Please try again, or use your email.";
  static const signInMethodOff = "This way of signing in isn't available yet. Please use your email.";
  static const alreadyRegisteredTitle = 'This email is already registered';
  static const alreadyRegisteredHelp = 'Log in with this email and your password instead. '
      "Forgot your password? Tap 'Forgot password?' on the log in screen.";
  static const alreadyRegisteredWorkerTip =
      'To offer your services, sign up with another email, or ask our team to add it to this account.';
  static const logInInstead = 'Log in instead';
  static const createPasswordTitle = 'Create a password';
  static const newPasswordTitle = 'Choose a new password';
  static const createPasswordHint = "You'll use it with your email to log in next time.";
  static String passwordHint(int min) => 'At least $min characters';
  static String passwordTooShort(int min) => 'Please use at least $min characters';
  static const passwordsDontMatch = "The passwords don't match";
  static const weakPassword = 'Please choose a stronger password, with letters and numbers.';
  static const savePassword = 'Save password';
  static const changePassword = 'Change password';
  static const changePasswordHint = 'Use it with your email the next time you log in.';
  static const strongPassword = 'A strong password';
  static String passwordCheckLength(int n) => 'At least $n characters';
  static const passwordCheckMatch = 'Both boxes match';
  static const passwordTipMix = 'Mix letters, numbers and a symbol';
  static const passwordTipOwn = "Don't reuse one from another site or app";
  static const profilePreview = 'How others see you';
  static const profilePreviewInfo = 'Your name and photo show where others meet you in Kuzu Help, '
      'such as your bookings and reviews.';
  static const newPassword = 'New password';
  static const confirmNewPassword = 'Confirm new password';
  static const passwordChanged = 'Your password is changed';
  static const reauthenticationNeeded =
      "For your safety, please log out and use 'Forgot password?' to change your password.";
  static const noAccountFound =
      'No account uses this email yet. Go back and choose '
      '"$needService" or "$offerService" to sign up.';
  static const verifyTitle = 'Check your email';
  static String codeSentTo(String email) => 'Enter the 6-digit code we sent to $email';
  static const enterCode = 'Enter the 6-digit code';
  static const verify = 'Verify';
  static const resendCode = 'Resend code';
  static String resendIn(int seconds) => 'Resend code in ${seconds}s';
  static const codeResent = 'A new code is on its way.';
  static const wrongCode = 'That code is wrong or has expired. Please try again.';
  static const tooManyAttempts = 'Too many attempts. Please wait a minute and try again.';

  // Worker (B)
  static const pendingMessage =
      'Your profile is being checked. This usually takes 1–2 days.';
  static const availableForWork = 'Available for work';
  static const notAvailable = 'Not available';
  static const cidExplanation =
      'We need a photo of your CID to confirm who you are. '
      'It stays private and is only seen by our team.';
  static String setupStep(int step, int of) => 'Step $step of $of';

  // B1 Profile setup
  static const workerProfileTitle = 'Your worker profile';
  static const workerProfileHint = 'This is what customers see. Clear details get more calls.';
  static const photoHint = 'A clear photo of your face helps customers trust you.';
  static const addPhoto = 'Add photo';
  static const changePhoto = 'Change photo';
  static const takePhoto = 'Take a photo';
  static const chooseFromGallery = 'Choose from gallery';
  static const photoAccessDenied =
      'Could not open the camera or photos. Please allow access in your phone settings.';
  static const photoNotUsable = "That photo couldn't be used. Please try another one (a JPG or PNG).";
  static const mobileNumber = 'Mobile number (calls and WhatsApp)';
  static const mobileHint = '17XXXXXX or 77XXXXXX';
  static const invalidMobile = 'Please enter an 8-digit number starting with 17 or 77';
  static const dzongkhag = 'Dzongkhag';
  static const chooseDzongkhag = 'Please choose your dzongkhag';
  static const town = 'Town or village (optional)';
  static const yearsExperience = 'Years of experience';
  static const invalidYears = 'Please enter a number from 0 to 60';
  static const bio = 'About you (optional)';
  static const bioHint = 'e.g. I have fixed taps, pipes and water tanks in Thimphu for 8 years.';
  static const saveAndContinue = 'Save and continue';
  static const save = 'Save';
  static const saved = 'Saved';

  // B2 Services and prices
  static const servicesTitle = 'Your services';
  static const servicesHint =
      'Tick the work you do. A price is optional, but customers find it helpful.';
  static const priceNote = 'Price (optional)';
  static const priceNoteHint = 'e.g. Nu 500 per visit';
  static const chooseOneService = 'Please choose at least one service';

  // B3 Verification
  static const verificationTitle = 'Confirm who you are';
  static const cidPhoto = 'CID card photo';
  static const certificatePhoto = 'Training certificate (optional)';
  static const certificateHint = 'If you have one, it shows our team you are trained.';
  static const tapToAddPhoto = 'Tap to take or choose a photo';
  static const photoReady = 'Photo ready to send. Tap to change.';
  static const alreadySent = 'Already sent. Tap to replace.';
  static const addCidPhoto = 'Please add a photo of your CID card';
  static const consent =
      'I agree that the Kuzu Help team may look at these documents to confirm who I am.';
  static const consentNeeded = 'Please tick the box to agree';
  static const sendForChecking = 'Send for checking';

  // B4 Pending approval
  static const pendingTitle = 'Thanks! We have your details';
  static const rejectedTitle = 'Your profile needs changes';
  static const rejectedMessage = 'Please fix the details below, then send them for checking again.';
  static const approvedTitle = "You're approved!";
  static const approvedMessage = 'Customers can now find you and call you.';
  static const adminNoteLabel = 'Message from our team';
  static const stepProfile = 'Profile';
  static const stepServices = 'Services';
  static const stepDocuments = 'Documents';
  static const stepTeamCheck = 'Checked by our team';
  static const stepDone = 'Done';
  static const stepWaiting = 'Waiting';
  static const needChanges = 'Need to change something?';
  static const editProfile = 'Edit profile';
  static const editServices = 'Edit services';
  static const updateDocuments = 'Update documents';
  static const sendAgain = 'Send for checking again';
  static const checkAgain = 'Check again';
  static const goToDashboard = 'Go to my dashboard';

  // B5 Worker dashboard
  static const availableHint = 'Customers can see you are taking work.';
  static const notAvailableHint = 'Customers see that you are busy right now.';
  static const yourServices = 'Your services';
  static const edit = 'Edit';
  static const seePublicProfile = 'View my public profile';
  static const recentReviews = 'Recent reviews';
  static const noReviewsForWorker = 'No reviews yet. Reviews from your customers will show here.';
  static const notListedNow = "Customers can't see your profile right now.";
  static const seeMyStatus = 'See my status';

  // Customer (C)
  static const call = 'Call';
  static const whatsapp = 'WhatsApp';
  static const writeReview = 'Write a review';
  static const reportWorker = 'Report this worker';
  static const verified = 'Verified';
  static const available = 'Available';
  static String noWorkersYet(String service) =>
      'No ${service.toLowerCase()}s in this area yet – check back soon';
  static String noWorkersAnywhere(String service) =>
      'No ${service.toLowerCase()}s yet – check back soon';
  static const allDzongkhags = 'All dzongkhags';
  static const awaitingApproval = 'Awaiting approval';
  static const notApproved = 'Not approved';

  // Admin (Phase 5): approving workers
  static const adminCheck = 'Admin check';
  static const adminPendingHint =
      "Customers can't see this worker until you approve them. Check their details and CID first.";
  static const adminApprovedHint = 'Approved: customers can find and call this worker.';
  static const adminRejectedHint =
      'Rejected: the worker sees your note and can send their details again.';
  static const cid = 'CID';
  static const certificate = 'Certificate';
  static const noDocumentsYet = "They haven't sent their documents yet.";
  static const approve = 'Approve';
  static const reject = 'Reject';
  static String workerApproved(String name) => '$name is approved. Customers can now see them.';
  static String workerRejected(String name) => '$name is rejected. They will see your note.';
  static const rejectTitle = 'What should they fix?';
  static const rejectHint = 'e.g. Your CID photo is blurry. Please take it again in good light.';
  static const rejectNoteNeeded = 'Please tell the worker what to fix';
  static const workersAwaitingApproval = 'Workers awaiting approval';
  static const noneAwaitingApproval = 'No workers are waiting for approval.';
  static const close = 'Close';
  static const databaseUpdateNeeded =
      'The database needs an update: run supabase/updates.sql in the Supabase SQL Editor.';

  // Admin: deactivating (blacklisting) users
  static const users = 'Users';
  static const searchUsers = 'Search by name or email';
  static const allUsers = 'All users';
  static const noUsersFound = 'No users found.';
  static const deactivated = 'Deactivated';
  static const deactivateAccount = 'Deactivate account';
  static const reactivateAccount = 'Reactivate account';
  static const deactivateTitle = 'Deactivate this account?';
  static const deactivateHint = 'Reason (they will see it), e.g. Several reports of not showing up.';
  static const deactivate = 'Deactivate';
  static const deactivatedWorkerHint =
      "Deactivated: customers can't see this worker, and they can't use the app.";
  static String userDeactivated(String name) => '$name is deactivated.';
  static String userReactivated(String name) => '$name can use the app again.';
  static const adminsCantBeDeactivated = "Admins can't be deactivated or deleted.";
  static String deleteUserTitle(String name) => "Delete $name's account?";
  static String deleteUserMessage(String role) => [
        'Their profile, photos, reviews, reports, job requests and bookings are deleted for good.',
        if (role == UserRole.worker) 'Their worker profile and documents too.',
        if (role == UserRole.groundManager)
          "Their venues stay, without a manager, and can't be booked until you choose another. "
              'Bookings they took by phone, and time they blocked, are deleted.',
        "This can't be undone, and they could sign up again with the same email. "
            'To keep someone out, deactivate them instead.',
      ].join('\n\n');
  static String userDeleted(String name) => "$name's account is deleted.";
  static const editRoles = 'Edit roles';
  static String rolesTitle(String name) => 'Roles for $name';
  static String roleHint(String role) => switch (role) {
        UserRole.worker => 'Offers services. Our team checks them before customers see them.',
        UserRole.groundManager => 'Chosen from Sports venues, with the venue they run.',
        UserRole.player => 'Sports grounds: books grounds.',
        _ => 'Home services: finds and contacts workers.',
      };
  static const workerNotWithManager = "A ground manager can't be a worker too.";
  static String mainRoleNote(String role) => 'Main role: ${roleLabel(role)}. It decides the screen they start on.';
  static const pickARole = 'Choose at least one role.';
  static String rolesSaved(String name) => 'Roles saved for $name.';
  static const userDeletionNeedsUpdate =
      'Deleting users needs the latest delete-account function: deploy '
      'supabase/functions/delete-account in Supabase again.';
  static const openWorkerPage = 'Open worker page';

  // Admin: reports from customers (C5)
  static const reports = 'Reports';
  static String reportStatusLabel(String status) => switch (status) {
        ReportStatus.reviewed => 'Reviewed',
        ReportStatus.closed => 'Closed',
        _ => 'Open',
      };
  static String noReports(String status) => 'No ${reportStatusLabel(status).toLowerCase()} reports.';
  static String reportedBy(String name) => 'Reported by ${name.isEmpty ? 'a customer' : name}';
  static const reportHandlingHint = "Check the worker's page, and deactivate them there if needed. "
      'The customer who sent the report is told when you mark it reviewed or closed.';
  static const markReviewed = 'Mark as reviewed';
  static const closeReport = 'Close report';
  static const reopenReport = 'Open again';
  static String reportStatusChanged(String status) => switch (status) {
        ReportStatus.reviewed => 'Marked as reviewed. The customer who sent it is told.',
        ReportStatus.closed => 'Report closed. The customer who sent it is told.',
        _ => 'The report is open again.',
      };

  // Shown to a deactivated user
  static const deactivatedTitle = 'Your account is deactivated';
  static const deactivatedMessage = "You can't use Kuzu Help with this account. "
      'If you think this is a mistake, please contact the Kuzu Help team.';
  static const whatsappGreeting =
      'Kuzuzangpo! I found you on Kuzu Help and would like to ask about your work.';
  /// A ground's WhatsApp, from its page.
  static String venueGreeting(String venue) =>
      'Kuzuzangpo! I found $venue on Kuzu Help and would like to ask about booking a time.';
  /// A ground's WhatsApp, from a booking on My bookings.
  static String bookingGreeting(String venue) => "Kuzuzangpo! I'm writing about my booking at $venue on Kuzu Help.";

  // C1 Customer home
  static String greeting(String? name) =>
      name == null || name.isEmpty ? 'Kuzuzangpo!' : 'Kuzuzangpo, $name';
  static const whatDoYouNeed = 'What do you need help with?';
  static const yourArea = 'Your area';
  static const chooseArea = 'Choose your dzongkhag';
  static const searchDzongkhags = 'Type a dzongkhag or town';
  static const dzongkhagComingSoon = 'Coming soon'; // beside a dzongkhag not open yet (kLiveDzongkhags)
  static String nothingMatches(String typed) => 'Nothing matches "$typed".';
  static const trustNote = 'Every worker is checked by our team before they appear here.';
  static const tapAService = 'Tap a service to see trusted workers near you.';
  static const noServicesYet = 'No services are listed yet – check back soon.';

  // C2 Worker list
  static const sortBy = 'Sort by';
  static String sortLabel(WorkerSort sort) => switch (sort) {
        WorkerSort.rating => 'Highest rated',
        WorkerSort.reviews => 'Most reviews',
        WorkerSort.experience => 'Most experienced',
      };
  static String reviewCount(int n) => n == 1 ? '1 review' : '$n reviews';
  static String years(int n) => n == 1 ? '1 year' : '$n years';
  static const noReviewsShort = 'No reviews yet';
  static String workerCount(int n) => n == 1 ? '1 worker' : '$n workers';

  // C3 Worker details
  static const rating = 'Rating';
  static const reviews = 'Reviews';
  static const yearsLabel = 'Years of work';
  static const newWorker = 'New';
  static const about = 'About';
  static const services = 'Services';
  static const servicesAndPrices = 'Services and prices';
  static const verifiedExplainer = 'Kuzu Help has checked their CID and certificate.';
  static const askForPrice = 'Ask for the price';
  static const editReview = 'Edit your review';
  static const noReviewsYet = 'No reviews yet. Be the first to share how the work went.';
  static const workerNotListed = 'This worker is not listed any more.';
  static const notAvailableNow = 'Not taking new work right now. You can still call to ask.';
  static const yourPublicProfile = 'This is how customers see your profile.';
  static const cannotOpenPhone = 'Could not open the phone app on this device.';
  static const cannotOpenWhatsapp = 'Could not open WhatsApp. Is it installed?';

  // C4 Write a review
  static const howWasTheWork = 'How was the work?';
  static String ratingWord(int stars) =>
      const ['', 'Poor', 'Fair', 'Good', 'Very good', 'Excellent'][stars];
  static String starsLabel(int n) => n == 1 ? '1 star' : '$n stars';
  static String ratedOutOf5(double rating) => 'Rated ${rating.toStringAsFixed(1)} out of 5';
  static const chooseRating = 'Please tap the stars to give a rating';
  static const reviewComment = 'Tell others about the work (optional)';
  static const reviewCommentHint = 'Was it on time? Was the price fair? Would you call again?';
  static const postReview = 'Post review';
  static const updateReview = 'Update review';
  static const reviewSaved = 'Thank you for your review!';

  // C5 Report a worker
  static const reportIntro =
      'Tell us what went wrong. Our team reads every report, '
      'and the worker is not told who reported them.';
  static const whatHappened = 'What happened?';
  static String reportReason(String code) => switch (code) {
        'did_not_show_up' => 'Did not show up',
        'poor_work' => 'Poor quality work',
        'overcharged' => 'Charged too much',
        'rude_or_unsafe' => 'Rude or unsafe behaviour',
        _ => 'Something else',
      };
  static const chooseReason = 'Please choose what happened';
  static const reportDetails = 'Details';
  static const reportDetailsOptional = 'Details (optional)';
  static const reportDetailsHint = 'What happened, and when?';
  static const reportDetailsNeeded = 'Please tell us what happened';
  static const sendReport = 'Send report';
  static const reportSent = 'Thank you. Our team will look into it.';

  // Reviews only after getting in touch; workers' replies
  static const reviewAfterContact =
      'You can review this worker after you call, message or send them a job request.';
  static const reply = 'Reply';
  static const editReply = 'Edit reply';
  static const replyTitle = 'Reply to this review';
  static const replyHint = 'e.g. Thank you! Sorry I was late, the road was closed.';
  static const replyNeeded = 'Please write your reply';
  static const replyFromWorker = 'Reply from the worker';
  static const replySaved = 'Your reply is saved. The customer is told.';

  // Photos of past work
  static const workPhotos = 'Photos of work';
  static const yourWorkPhotos = 'Photos of your work';
  static String workPhotosHint(int max) =>
      'Show customers jobs you have finished. They see these on your page. Up to $max photos.';
  static const noWorkPhotos = 'No photos yet. Add photos of jobs you have finished.';
  static String workPhotosFull(int max) => 'You have $max photos. Remove one to add another.';
  static const removePhotoTitle = 'Remove this photo?';
  static const remove = 'Remove';
  static const photoAdded = 'Photo added. Customers can see it now.';

  // Search and saved workers
  static const searchWorkers = 'Search workers by name';
  static const typeToSearch = 'Type at least 2 letters of a name.';
  static String noWorkersNamed(String name) => 'No workers called "$name" yet.';
  static const availableNow = 'Available now';
  static String noneAvailableNow(String service) =>
      'No ${service.toLowerCase()}s are available right now. Turn off "$availableNow" to see everyone.';
  static const savedWorkers = 'Saved workers';
  static const saveWorker = 'Save worker';
  static const unsaveWorker = 'Remove from saved workers';
  static const workerSaved = 'Saved. Find them under Saved workers.';
  static const workerUnsaved = 'Removed from saved workers.';
  static const noSavedWorkers = "No saved workers yet. Tap the heart on a worker's page to save them.";

  // Job requests
  static const requestJob = 'Request a job';
  static const myJobRequests = 'My job requests';
  static const jobRequests = 'Job requests';
  static String jobRequestIntro(String name) =>
      "Tell $name what you need. They'll answer here, and can call you on your number.";
  static const jobService = 'Service';
  static const jobDescription = 'What needs doing?';
  static const jobDescriptionHint = 'e.g. The kitchen tap drips and the pipe under the sink leaks.';
  static const describeJob = 'Please describe the job';
  static const jobWhen = 'When do you need it? (optional)';
  static const jobWhenHint = 'e.g. Tomorrow morning, or any weekday';
  static const jobAddress = 'Where is the job?';
  static const jobAddressHint = 'e.g. Changzamtog, near the school';
  static const enterAddress = 'Please say where the job is';
  static const jobPhone = 'Your phone number';
  static const jobPhoto = 'Photo of the job (optional)';
  static const jobPhotoHint = "A photo helps the worker see what's needed.";
  static const sendRequest = 'Send request';
  static const jobRequestSent = "Request sent. We'll let you know when they answer.";
  static const jobAlreadyOpen = 'You already have an open request with this worker.';
  static const seeYourRequest = 'See your job request';
  static const workerNotTakingWork = "This worker isn't taking new work right now.";
  static String jobStatusLabel(String status) => switch (status) {
        JobStatus.accepted => 'Accepted',
        JobStatus.declined => 'Declined',
        JobStatus.cancelled => 'Cancelled',
        JobStatus.completed => 'Done',
        _ => 'Waiting for answer',
      };
  static const activeJobs = 'Active';
  static const pastJobs = 'Past';
  static String noJobs({required bool active, required bool asWorker}) => active
      ? asWorker
          ? 'No job requests right now. New ones show here and under the bell.'
          : 'No open requests. Find a worker and tap "$requestJob".'
      : 'Nothing here yet.';
  static String newJobRequests(int n) =>
      n == 0 ? 'No new requests' : n == 1 ? '1 new request' : '$n new requests';
  static String jobFrom(String name) => 'From ${name.isEmpty ? 'a customer' : name}';
  static String jobTo(String name) => 'To ${name.isEmpty ? 'a worker' : name}';
  static const jobWhenLabel = 'When';
  static const jobWhereLabel = 'Where';
  static const jobPhoneLabel = 'Phone';
  static const messageFromWorker = 'Message from the worker';
  static const acceptJob = 'Accept';
  static const declineJob = 'Decline';
  static const markDone = 'Mark as done';
  static const cancelRequest = 'Cancel request';
  static const acceptJobTitle = 'Accept this job?';
  static const acceptJobHint = 'Message for the customer (optional), e.g. I can come at 9am.';
  static const declineJobTitle = 'Decline this job?';
  static const declineJobHint = 'Reason (optional), e.g. I am fully booked this week.';
  static const cancelRequestTitle = 'Cancel this request?';
  static const markDoneTitle = 'Mark this job as done?';
  static const keepIt = 'Keep it';
  static String jobStatusChanged(String status) => switch (status) {
        JobStatus.accepted => 'Accepted. The customer is told.',
        JobStatus.declined => 'Declined. The customer is told.',
        JobStatus.cancelled => 'Request cancelled.',
        _ => 'Marked as done.',
      };

  // C1 Customer home: the three services
  static const homeServices = 'Home services';
  static const sportsGrounds = 'Sports grounds';
  static const partyDining = 'Party & dining';
  static const comingSoon = 'Soon';
  static const bookAGround = 'Book a ground for any sport near you';
  static const planAParty = 'Plan a farewell, birthday or office party';
  static const partyComingSoon = 'Coming soon: book restaurants and bars for farewells, birthdays, '
      'office parties and more, right here in Kuzu Help.';

  // Sports grounds: finding one
  static const allSports = 'All sports';
  static String sportLabel(String sport) => switch (sport) {
        Sport.futsal => 'Futsal',
        Sport.football => 'Football',
        Sport.basketball => 'Basketball',
        Sport.badminton => 'Badminton',
        _ => 'Other',
      };
  static String noVenuesYet({required bool everywhere}) => everywhere
      ? 'No sports grounds yet – check back soon'
      : 'No sports grounds in this area yet – check back soon';
  static String noVenuesForSport(String sport) =>
      'No ${sportLabel(sport).toLowerCase()} grounds here yet. Try "$allSports".';
  static const searchGrounds = 'Search grounds by name or place';
  static const typeToSearchGrounds = 'Type at least 2 letters of a ground\'s name, town or dzongkhag.';
  static String noVenuesNamed(String query) => 'No sports grounds match "$query" yet.';
  static String fromPricePerHour(int price) => 'From ${PriceUtils.nu(price)} an hour'; // read aloud
  static const priceFrom = 'From';
  static const perHour = '/hour';
  static const instantBooking = 'Instant booking';
  static const myBookings = 'My bookings';
  static const venuesCheckedNote = 'Every ground is checked by our team before it appears here.';

  // Play tonight (supabase/updates.sql, section 21): every free time left
  // today (or tomorrow) at the grounds in the chosen area, a tap from booking.
  static const playTonight = 'Play tonight';
  static const playTonightHint = 'Every free time left today, a tap from booking';
  /// On the grounds' list: '6 free times left today'.
  // The shortcuts above the grounds: Play tonight, Find a match, Tournaments.
  static String playTonightShort(int n) => n == 0 ? "See what's free" : '$n free today';
  static String findMatchShort(int n) => switch (n) {
        0 => 'Play another team',
        1 => '1 team waiting',
        _ => '$n teams waiting',
      };
  static const tournamentsShort = 'Join or organize';
  static const needAnOpponent = 'Need an opponent yourself?';
  static const postYourGameHint = 'Open your booking in My bookings and post your game: teams ask to play you.';
  static const bookThenPostHint = 'Book a ground, then post your game from My bookings: teams ask to play you.';
  static String nextBooking(String when, String venue) => 'Next: $when · $venue';

  static String freeTimesToday(int n) => switch (n) {
        0 => playTonightHint,
        1 => '1 free time left today',
        _ => '$n free times left today',
      };
  /// Over the list: '6 free times at 3 grounds · Tap a time to book it.'
  static String freeTimesSummary(int times, int grounds) =>
      '${times == 1 ? '1 free time' : '$times free times'} at ${grounds == 1 ? '1 ground' : '$grounds grounds'}. '
      'Tap a time to book it.';
  static String nothingFree({required bool today, required bool everywhere}) => [
        today ? 'No free times left today' : 'No free times tomorrow',
        everywhere ? '.' : offersAllDzongkhags ? ' in this area. Try "$allDzongkhags".' : ' in this area.',
      ].join();
  static const seeTomorrow = 'See tomorrow';
  /// A free time, ready to book: '6 – 8 pm · Nu. 3,000'.
  static String freeTimeLabel(int startHour, int endHour, int priceNu) =>
      '${hoursShort(startHour, endHour)} · ${PriceUtils.nu(priceNu)}';

  // Sports grounds: how far away, and directions
  static const nearestFirst = 'Nearest first';
  static const showDistance = 'How far is it from me?';
  static const distancePrompt = 'See how far each ground is';
  static const distancePromptHint = 'Tap to use your location';
  static String distanceAway(double km) => '${_distance(km)} away';
  static String distanceFromYou(double km) => 'About ${_distance(km)} from you in a straight line';
  static String _distance(double km) {
    final metres = (km * 20).round() * 50; // to the nearest 50 m
    if (metres < 1000) return '${metres < 50 ? 50 : metres} m';
    return km < 10 ? '${km.toStringAsFixed(1)} km' : '${km.round()} km';
  }
  static const directions = 'Directions in Google Maps';
  static const directionsShort = 'Directions';
  static const cannotOpenMaps = 'Could not open Google Maps on this device.';
  static String locationProblem(LocationProblem problem) => switch (problem) {
        LocationProblem.serviceOff => 'Location is off on this phone. Turn it on, then try again.',
        LocationProblem.denied => 'Allow Kuzu Help to use your location, then try again.',
        LocationProblem.deniedForever => 'Kuzu Help may not use your location. Allow it in Settings.',
        LocationProblem.unavailable => 'Could not find where you are. Please try again in a moment.',
        LocationProblem.outsideBhutan => "You don't seem to be in Bhutan, so distances to grounds aren't shown.",
      };
  static const openSettings = 'Settings';

  // Sports grounds: a venue's page
  static const venueNotListed = 'This ground is not taking bookings right now.';
  static String smallCoverPhoto(int width) => 'This photo is only $width pixels wide, so it looks blurry on '
      "computers. One straight from a phone's camera looks sharp; photos saved from Google or Facebook are "
      'usually too small.';
  static const back = 'Back';
  static const allGrounds = 'All grounds';
  static const book = 'Book';
  static String groundPrice(int price, {int? eveningPrice, required int eveningFrom}) => [
        '${PriceUtils.nu(price)}$perHour',
        if (eveningPrice != null) '${PriceUtils.nu(eveningPrice)}$perHour at night, from ${hourLabel(eveningFrom)}',
      ].join(' · ');
  static const dayPrice = 'Day';
  static String nightPriceFrom(int hour) => 'Night, from ${hourLabel(hour)}';
  static const everyDay = 'Every day';
  /// 'Mon', or 'Mon – Fri' (0 = Sunday).
  static String weekdays(int from, int to) =>
      from == to ? weekdayName(from) : '${weekdayName(from)} – ${weekdayName(to)}';
  static String hoursRange(int openHour, int closeHour) => '${hourLabel(openHour)} – ${hourLabel(closeHour)}';

  /// A time on the timetable, as short as reads clearly: '6 – 8 pm',
  /// '12 – 2 pm', but '10 pm – 12 am' and '11 am – 1 pm'.
  static String hoursShort(int startHour, int endHour) {
    final start = hourLabel(startHour);
    final end = hourLabel(endHour);
    final sameHalf = start.endsWith(end.substring(end.length - 2));
    return sameHalf ? '${start.substring(0, start.length - 3)} – $end' : '$start – $end';
  }
  static const indoor = 'Indoor';
  static const outdoor = 'Outdoor';
  static const floodlights = 'Floodlights';
  static const cancelling = 'Cancelling';
  static String freeCancelNote(int hours) => hours == 0
      ? 'You can cancel for free until your booking starts.'
      : 'You can cancel for free up to ${hours == 1 ? '1 hour' : '$hours hours'} before your booking starts.';
  static const confirmedAtOnce = 'This ground confirms bookings at once.';
  static const confirmedByVenue = 'The ground manager confirms each booking, usually within a few hours. '
      "Requests they don't answer in 12 hours are cancelled, so the time is free again.";
  static const yourPublicVenue = 'This is how customers see your ground.';
  static const reviewVenueAfterPlaying = 'You can review this ground after you have played there.';
  static const noVenueReviews = 'No reviews yet.';
  static const howWasTheGround = 'How was the ground?';
  static const venueReviewCommentHint = 'Was the ground good? Was it ready on time? Would you play there again?';

  // Sports grounds: booking
  static const bookGround = 'Book a time';
  static const chooseDay = 'Choose a day';
  static const chosenTimeTaken = 'Someone has just booked the time you chose. Please choose another.';
  static const bookUpToAWeek = 'You can book up to one week ahead.';
  static const today = 'Today';
  static const tomorrow = 'Tomorrow';
  static const chooseTime = 'Choose a time';
  static const closedThisDay = 'The ground has no times on this day. Please choose another.';
  static const noFreeTimes = 'No free times left on this day. Please choose another day.';
  /// A time someone has: '6 pm – 8 pm · Booked' once the ground manager has
  /// confirmed it, '· On hold' while it waits for their answer, '· Not
  /// available' when it runs into another booking or the manager closed it.
  static String takenSlot(int startHour, int endHour, {required bool exact, required bool confirmed, bool regular = false}) =>
      '${hoursRange(startHour, endHour)} · '
      '${!exact ? 'Not available' : regular ? regularBooking : confirmed ? 'Booked' : 'On hold'}';
  static const takenTimesNote = 'Booked: confirmed by the ground manager. Regular booking: the same team plays '
      "then every week. On hold: someone has asked for it and is waiting for the manager's answer. Not "
      'available: it runs into a booked time, or the manager has closed it.';
  static const createAccountToBook = 'Create a free account to book';
  static const logInToBook = 'I have an account: log in';
  static const logInToBookNote = 'First time here? Create a free account with your name and email: we send a '
      "code to your email, then you choose a password. You'll come straight back here to book.";
  static const chooseATime = 'Please choose a time';
  static const yourBooking = 'Your booking';
  static const bookingPhoneHint =
      "The ground's manager calls you on it if anything changes. It's kept for your next booking.";
  static const teamName = 'Team name (optional)';
  static const teamNameHint = 'e.g. Changzamtog FC';
  static const playersCount = 'Number of players (optional)';
  static const invalidPlayers = 'Please enter a number from 1 to 30';
  static const howWillYouPay = 'How will you pay?';
  static String paymentLabel(String method) => switch (method) {
        PaymentMethod.mbob => 'mBoB transfer',
        PaymentMethod.mpay => 'mPay transfer',
        _ => 'Pay at the ground',
      };
  static const howToPayVenue = 'How to pay this ground';
  static const askVenueHowToPay = 'Ask the ground manager where to send the money.';
  static const journalNumber = 'Journal number (optional)';
  static const journalNumberHint = 'From your receipt, once you have paid';
  static const bookingNote = 'Message for the ground manager (optional)';
  static const bookingNoteHint = 'e.g. We need bibs for 10 players.';
  static const sendBookingRequest = 'Send booking request';
  static String bookFor(int price) => 'Book for ${PriceUtils.nu(price)}';
  // Once it's booked: what happened, and what they might do next
  static String bookingDoneTitle({required bool confirmed}) => confirmed ? "You're booked!" : 'Request sent';
  static const bookingRequestSent = "We'll let you know as soon as the ground manager answers.";
  static const bookedNow = 'See you at the ground. You can find it under My bookings.';
  static const whatsNext = "What's next";
  static const tellYourTeam = 'Tell your team';
  static const tellYourTeamHint = 'Send them the time and place on WhatsApp';
  static const needOpponentHint = 'No one to play? Other teams can ask to play you';
  static const seeMyBookingsHint = 'Call the ground, pay, or cancel from there';
  /// What a player sends their team once they've booked.
  static String shareBookingMessage({required String venue, required String when, required String link}) =>
      "We're playing at $venue, $when. See you there!\nBook your own games on Kuzu Help:\n$link";
  static const slotTaken = 'Sorry, someone has just booked this time. Please choose another.';
  static const tooManyWaiting =
      'You have 3 bookings waiting for an answer. Wait for a ground to reply, or cancel one, then book again.';
  static const groundNotBookable = "This ground isn't taking bookings right now.";
  static String alreadyBookedHere(String when) =>
      'You have booked this ground for $when. You can book it again once that time is over. '
      'Other grounds you can book now.';
  static const alreadyBookedHereShort =
      'You already have a booking at this ground. You can book it again once that time is over.';
  static const timeNotBookable = "This time can't be booked. Please choose another.";
  static const ownGround = 'This is your own ground. Block the time from your bookings instead.';

  // Sports grounds: My bookings (customers)
  static const upcoming = 'Upcoming';
  static const past = 'Past';
  static String noBookings({required bool upcoming}) =>
      upcoming ? 'No bookings yet. Choose a sports ground and book a time.' : 'Nothing here yet.';
  /// [expired]: cancelled because the ground manager didn't answer in time.
  static String bookingStatusLabel(String status, {bool expired = false}) => switch (status) {
        BookingStatus.confirmed => 'Confirmed',
        BookingStatus.rejected => 'Not accepted',
        BookingStatus.cancelled when expired => 'Expired',
        BookingStatus.cancelled => 'Cancelled',
        BookingStatus.completed => 'Played',
        BookingStatus.noShow => 'No-show',
        _ => 'Waiting for the ground',
      };
  static String paymentStatusLabel(String status) => switch (status) {
        PaymentStatus.depositClaimed => 'Advance sent',
        PaymentStatus.paid => 'Paid',
        _ => 'Not paid yet',
      };
  static const messageFromVenue = 'Message from the ground';
  static const whenLabel = 'When';
  static const whereLabel = 'Where';
  static const priceLabel = 'Price';
  static const paymentTitle = 'Payment';
  static const teamLabel = 'Team';
  static const playersLabel = 'Players';
  static const noteLabel = 'Note';
  static const cancelBooking = 'Cancel booking';
  static const cancelBookingTitle = 'Cancel this booking?';
  static String lateCancelWarning(int hours) =>
      'Free cancellation ended ${hours == 1 ? '1 hour' : '$hours hours'} before the start. '
      'The ground may still ask you to pay.';
  static const addJournalNumber = 'Add journal number';
  static const journalNumberTitle = 'Journal number of your payment';
  static const journalNumberSaved = 'Saved. The ground manager can see it.';
  static const enterJournalNumber = 'Please enter the journal number';
  static const openVenuePage = 'Open ground page';

  // Sports grounds: running a venue (its manager, and admins)
  static const myVenues = 'My grounds';
  static const noVenueToManage =
      "You don't run a ground at the moment. The Kuzu Help team adds you to the ground you run.";
  static const addVenue = 'Register a ground';
  static const registerVenue = 'Register ground';
  static const editVenue = 'Edit ground';
  static const venueName = 'Ground name';
  static const venueNameHint = 'e.g. Changlimithang Futsal Arena';
  static const enterVenueName = 'Please enter the name of the ground';
  static const venueAddress = 'Address or landmark (optional)';
  static const venueAddressHint = 'e.g. Behind the Changlimithang stadium';
  static const mapLocation = 'Location on the map (optional)';
  static const mapLocationHint = 'Customers see how far away the ground is and get directions. Stand at the '
      'ground and use your location, or paste its link from Google Maps (Share, then Copy link).';
  static const mapLocationHintComputer = 'Customers see how far away the ground is and get directions. In '
      'Google Maps on this computer, right-click the ground and click the numbers at the top of the menu (its '
      'coordinates) to copy them, then paste them with Paste a Google Maps link.';
  static const shortLinkOnComputer = "A short link (maps.app.goo.gl) can't be opened on a computer. In Google "
      'Maps, right-click the ground and click the numbers at the top of the menu to copy its coordinates, then '
      'paste those.';
  static const notOnMapYet = 'Not on the map yet';
  static const onTheMap = 'On the map';
  static const useMyLocation = 'Use my current location';
  static const pasteMapsLink = 'Paste a Google Maps link';
  static const mapsLinkTitle = 'Google Maps link';
  static const mapsLinkHint = 'https://maps.app.goo.gl/... or 27.4728, 89.6390';
  static const useLink = 'Use this link';
  static const pasteLinkFirst = 'Paste the link from Google Maps here.';
  static const mapsLinkNoPlace = "That link doesn't show a place. In Google Maps, drop a pin on the ground, "
      'tap Share, then Copy link.';
  static const notInBhutan = "That place isn't in Bhutan. Check the link, or stand at the ground and use your "
      'location.';
  static const checkOnMap = 'Check on Google Maps';
  static const removeFromMap = 'Take off the map';
  // Admins: the ground's place from what OpenStreetMap knows (LocationService).
  static const findOnMap = 'Find it on the map';
  static const nameGroundFirst = "Enter the ground's name first, to look it up.";
  static const notFoundOnMap = "The map doesn't know this ground by its name. Paste its link from Google Maps, "
      'or stand at the ground and use your location.';
  static const placesFound = 'Places found';
  static const placesFoundHint = 'From OpenStreetMap, by its name. Check one on Google Maps first, then tap it.';
  static const fromGroundLeadPlace = 'Where Grounds to invite found it';
  static const venuePhone = 'Phone for bookings';
  static const venueWhatsapp = 'WhatsApp number (optional)';
  static const venueAbout = 'About the ground (optional)';
  static const venueAboutHint = 'e.g. Two covered futsal courts, with changing rooms and parking.';
  static const coverPhoto = 'Cover photo (optional)';
  static const coverPhotoHint = 'A clear photo of your ground helps customers choose it.';
  static const autoConfirm = 'Confirm bookings automatically';
  static const autoConfirmHint = 'Customers are booked at once. Turn off to accept or reject each request.';
  static const freeCancellation = 'Free cancellation';
  static String freeCancelOption(int hours) =>
      hours == 0 ? 'Until the booking starts' : 'Up to ${hours == 1 ? '1 hour' : '$hours hours'} before';
  static const cancellationRules = 'Cancellation rules (optional)';
  static const cancellationRulesHint = 'e.g. Late cancellations pay half the price.';
  static const paymentInfo = 'How to pay an advance (optional)';
  static const paymentInfoHint = 'e.g. mBoB 200123456 (Tashi Futsal)';
  static String venueRegistered(String venue, String manager, String email, {required bool created}) => created
      ? '$venue is registered, and $manager runs it. They log in with $email and "$forgotPassword" the first time.'
      : '$venue is registered, and $manager runs it. They are told in the app.';
  static const venueSaved = 'The ground is saved';
  static String venueStatusLabel(
          {required bool active, required bool hasManager, bool subscriptionEnded = false, bool shown = false}) =>
      !hasManager
          ? shown
              ? whatsappOnly
              : 'No manager yet'
          : subscriptionEnded
              ? 'Hidden'
              : active
                  ? 'Taking bookings'
                  : 'Paused';
  static const takingBookings = 'Taking bookings';
  static const takingBookingsHint = 'Customers can find and book this ground.';
  static const pausedHint = "Paused: customers can't see this ground or book it.";
  static const notVisibleYet = 'Not visible yet';
  static const notVisibleNoGrounds =
      "Customers and visitors can't see this ground yet: add its type, price and timings, and it appears.";
  static const timings = 'Timings';
  static const noTimingsYet = "No timings yet: customers can't book until you add them.";
  static const typeAndPriceFirst = "First add the ground's type and price, then its timings.";
  static const addTypeAndPrice = 'Add type and price';
  static const setTimings = 'Set timings';
  static const timingsHint =
      'Add the times people can book on each day, e.g. 6 – 8 pm and 8 – 10 pm. Customers book one whole time.';
  static const weeklyHours = 'Weekly hours';

  /// Under Weekly hours: 'Open every day · 14 times a week', 'Closed every day'.
  static String weekSummary(int openDays, int times) {
    if (openDays == 0) return 'Closed every day';
    final days = openDays == 7 ? 'Open every day' : 'Open $openDays ${openDays == 1 ? 'day' : 'days'} a week';
    return '$days · ${times == 1 ? '1 time' : '$times times'} a week';
  }

  /// Under a day's name: '4 times · up to Nu. 8,000'.
  static String daySummary(int times, int upToNu) =>
      '${times == 1 ? '1 time' : '$times times'} · up to ${PriceUtils.nu(upToNu)}';
  static String slotLengthAndPrice(int hours, int priceNu) => '${hoursCount(hours)} · ${PriceUtils.nu(priceNu)}';
  static const overlapsAnother = 'Overlaps another time';
  static const copyToOtherDays = 'Copy to other days';
  static const monToFri = 'Mon – Fri';
  static const satAndSun = 'Sat & Sun';
  static String copiedTimes(int fromWeekday, String to) => "${weekdayLong(fromWeekday)}'s times copied to $to";
  static const weekAtAGlance = 'Week at a glance';
  static const glanceBookable = 'Times to book';
  static const glanceOverlap = 'Overlapping';
  static String weekUpTo(int nu) => 'Up to ${PriceUtils.nu(nu)} a week, with every time booked';
  static const leaveTimingsTitle = 'Leave without saving?';
  static const leaveTimingsMessage = 'Your changes to the timings will be lost.';
  static const leave = 'Leave';

  // Setting up the week in one go
  static const setUpWeek = 'Set up the week in one go';
  static const setUpWeekInfo = 'Choose opening hours and how long each booking is; every time is made for you.';
  static const setUpWeekHint =
      'Choose when the ground opens and closes and how long one booking is. The times in between are made '
      "for you, replacing the chosen days' times. You can change any of them after.";
  static const opensAt = 'Opens at';
  static const closesAt = 'Closes at';
  static const eachBooking = 'Each booking';
  static const onTheseDays = 'On these days';
  static String setUpPreview(int count, String first, String last) => switch (count) {
        0 => 'Too short for one booking: open longer, or make the bookings shorter.',
        1 => '1 time a day: $first',
        2 => '2 times a day: $first and $last',
        _ => '$count times a day: $first … $last',
      };
  static String leftOut(String hours) => '$hours is left out: shorter than one booking.';
  static String setDays(int days) => days == 7 ? 'Set every day' : 'Set ${days == 1 ? '1 day' : '$days days'}';

  static const addTime = 'Add a time';
  static const removeTime = 'Remove this time';
  static const copyMondayToAll = "Copy Monday's times to every day";
  static const saveTimings = 'Save timings';
  static const timingsSaved = "Timings saved. Everyone sees them on your ground's page.";
  static const bookings = 'Bookings';
  static String requestsToAnswer(int n) =>
      n == 0 ? 'No new requests' : n == 1 ? '1 request to answer' : '$n requests to answer';
  static const seePublicVenue = 'View my public page';
  static const typeAndPrice = 'Type and price';
  static const sport = 'Type of ground';
  static const groundFormat = 'Format (optional)';
  static const groundFormatHint = 'e.g. 5-a-side';
  static const groundSurface = 'Surface (optional)';
  static const groundSurfaceHint = 'e.g. Artificial turf';
  static const indoorLabel = 'Indoor (covered)';
  static const floodlightsLabel = 'Floodlights for evening games';
  static const pricePerHour = 'Price per hour';
  static const nightPriceLabel = 'Different price at night';
  static const nightPriceHint = 'e.g. more when the floodlights are on. Off: the same price all day.';
  static const eveningPrice = 'Night price per hour';
  static const eveningFrom = 'Night price starts at';
  static const enterPrice = 'Please enter the price in Ngultrum';
  static const closed = 'Closed';
  static const addAtLeastOneTime = 'Please add at least one time';
  static const paused = 'Paused';
  static String weekdayName(int weekday) => const ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'][weekday];
  static String weekdayLong(int weekday) =>
      const ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'][weekday];

  // Sports grounds: a venue's bookings, for its manager
  static const requests = 'Requests';
  static String noVenueBookings(String tab) => switch (tab) {
        requests => 'No requests waiting. New ones show here and under the bell.',
        upcoming => 'No upcoming bookings.',
        _ => 'Nothing here yet.',
      };
  static String blockedFor(String? reason) =>
      reason == null || reason.trim().isEmpty ? 'Blocked' : 'Blocked: ${reason.trim()}';
  static String bookedBy(String name) => name.isEmpty ? 'A customer' : name;
  // Today at a glance, bookings by day, and quick answers
  static const todayAtGround = 'Today at the ground';
  static String bookingCount(int n) => n == 1 ? '1 booking' : '$n bookings';
  static String hoursCount(int n) => n == 1 ? '1 hour' : '$n hours';
  static const nothingBookedToday = 'Nothing booked today yet.';
  static String todayAllPlayed(int n) => n == 1 ? "Today's booking is over." : "Today's $n bookings are over.";
  // The requests on the manager's home, answered right there
  static const waitingForYou = 'Waiting for your answer';
  static String seeAllRequests(int n) => 'See all $n requests';
  static String expectedToday(int nu) => '${PriceUtils.nu(nu)} expected';
  /// 'Next: 6 pm · Karma FC', 'Playing now: Karma FC, until 8 pm'.
  static String nextUp(DateTime start, String who) => 'Next: ${clockTime(start)} · $who';
  static String playingNow(String who, DateTime until) => 'Playing now: $who, until ${clockTime(until)}';
  /// A day's heading: 'Today · 3 bookings · Nu. 4,500'.
  static String bookingDay(DateTime day, int bookings, int nu, {int blocks = 0}) {
    final today = BhutanTime.today();
    final name = day == today
        ? AppStrings.today
        : day == today.add(const Duration(days: 1))
            ? tomorrow
            : day == today.subtract(const Duration(days: 1))
                ? 'Yesterday'
                : dayLabel(day);
    return [
      name,
      if (bookings > 0) bookingCount(bookings),
      if (bookings == 0 && blocks > 0) blockedFor(null),
      if (nu > 0) PriceUtils.nu(nu),
    ].join(' · ');
  }
  /// How long a request has before it lapses: 'Answer within 3 h'.
  static String answerWithin(Duration left) => left.inHours >= 1
      ? 'Answer within ${left.inHours} h'
      : 'Answer within ${math.max(left.inMinutes, 1)} min';
  static const searchBookings = 'Search by name, team or phone';
  static const noBookingsMatch = 'No bookings match.';
  static String seeUpcoming(int n) => 'See upcoming ($n)';
  static const messageFromCustomer = 'Message from the customer';
  static const yourMessage = 'Your message';
  static const confirmBooking = 'Confirm';
  static const rejectBooking = 'Reject';
  static const confirmBookingTitle = 'Confirm this booking?';
  static const confirmBookingHint = 'Message for the customer (optional), e.g. Please come 10 minutes early.';
  static const rejectBookingTitle = 'Reject this booking?';
  static const rejectBookingHint = 'Reason (optional), e.g. The ground is closed for repairs that day.';
  static const cancelBookingVenueHint = 'Reason for the customer (optional), e.g. Heavy rain has flooded the ground.';
  static const markPlayed = 'Mark as played';
  static const markNoShow = "They didn't come";
  static const markPaid = 'Mark as paid';
  static const markNotPaid = 'Mark as not paid';
  static const removeBlock = 'Remove block';
  static const removeBlockTitle = 'Remove this block?';
  static String bookingStatusChanged(String status, {bool byOwner = false}) => switch (status) {
        BookingStatus.confirmed => 'Confirmed. The customer is told.',
        BookingStatus.rejected => 'Rejected. The customer is told.',
        BookingStatus.cancelled => byOwner ? 'Cancelled. The customer is told.' : 'Booking cancelled. The ground is told.',
        BookingStatus.completed => 'Marked as played.',
        _ => 'Marked as a no-show.',
      };
  static String paymentChanged({required bool paid}) => paid ? 'Marked as paid.' : 'Marked as not paid.';
  static const addBooking = 'Add a booking';
  static const regularBooking = 'Regular booking';
  static const regularBookings = 'Regular bookings';
  static const addRegularBooking = 'Add a regular booking';
  static const everyWeek = 'Mark as regular';
  static String everyWeekHint(int weekday) => 'Held every ${weekdayName(weekday)} at this time, until you edit or '
      'remove it. Everyone sees it as a regular booking, and nobody else can book it.';
  static String everyWeekday(int weekday, int startHour, int endHour) =>
      'Every ${weekdayName(weekday)}, ${hoursRange(startHour, endHour)}';
  static const regularTimesHint = 'Held every week at the times you choose, on one day or more, until you edit or '
      'remove them. Everyone sees them as regular bookings, and nobody else can book them.';
  static const regularMoreDays = 'Plays more than once a week? Choose another day and tap its time too.';
  /// 'Add a regular booking', or 'Add 2 regular bookings' for [n] times at once.
  static String addRegularBookings(int n) => n <= 1 ? addRegularBooking : 'Add $n regular bookings';
  static String regularAdded(int weekday, int startHour, int endHour) =>
      'Regular booking added: ${everyWeekday(weekday, startHour, endHour).toLowerCase()}.';
  /// [times]: each one's everyWeekday.
  static String regularsAdded(List<String> times) =>
      'Regular bookings added: ${times.map((t) => t.toLowerCase()).join(' and ')}.';
  static const regularClash =
      'This time is taken, by another regular booking or a booking in the week ahead. Cancel that booking first, '
      'or choose another time.';
  static const regularNotATime = "This time isn't one of the ground's timings any more. Add it under Timings first.";
  static const noRegularBookings = 'None yet. For a team that plays at the same time every week: the time is held '
      'for them every week until you edit or remove it. You can also open a booking and mark it as regular.';
  static const markRegular = 'Mark as regular';
  static const markRegularTitle = 'Make this a regular booking?';
  static String markRegularMessage(String name, int weekday, int startHour, int endHour) =>
      '${bookedBy(name)} gets ${everyWeekday(weekday, startHour, endHour).toLowerCase()}, every week from now on, '
      'until you edit or remove it. Everyone sees it as a regular booking, and nobody else can book it.';
  static const editRegular = 'Edit';
  static const editRegularTitle = 'Edit regular booking';
  static const saveRegular = 'Save';
  static String regularSaved(int weekday, int startHour, int endHour) =>
      'Regular booking saved: ${everyWeekday(weekday, startHour, endHour).toLowerCase()}.';
  static const stopRegular = 'Remove regular booking';
  static const stopRegularTitle = 'Remove this regular booking?';
  static const stopRegularMessage = "The time is free for everyone to book again. They aren't told in the app.";
  static const regularStopped = 'Regular booking removed. The time is free again.';
  static const regular = 'Regular';
  static const bookingRecords = 'Booking records';
  static const bookingRecordsHint = 'Everyone who has booked, in the app, by phone or every week.';
  static const noBookingRecords = 'No one has booked yet. Everyone who books, in the app or by phone, shows here.';
  static String timesBooked(int n) => n == 1 ? 'Booked once' : 'Booked $n times';
  static String lastBooked(DateTime start) => 'Last: ${dayLabel(BhutanTime.dayOf(start))}';
  // Records at a glance, found and sorted, and booked again in a tap
  static const recordsPeople = 'People';
  static const recordsReturning = 'Came back';
  static const recordsRegulars = 'Every week';
  static const searchRecords = 'Search by name, phone or team';
  static const noRecordsMatch = 'No one matches.';
  static const sortRecent = 'Recent';
  static const sortMostBookings = 'Most bookings';
  static const sortTopSpenders = 'Most spent';
  static const loyal = 'Loyal';
  static String noShowsCount(int n) => n == 1 ? '1 no-show' : '$n no-shows';
  static const spentLabel = 'Spent';
  static const bookingsLabel = 'Times booked';
  static const noShowsLabel = 'No-shows';
  static const bookAgain = 'Book again';
  static const holdEveryWeek = 'Every week';
  static const phoneBookingHint = "For someone who called you. It's confirmed at once, and everyone sees the "
      "time as Booked. They aren't told in the app.";
  static const callerName = 'Their name';
  static const enterCallerName = 'Please enter their name';
  static const callerPhone = 'Their mobile number (optional)';
  static const bookThisTime = 'Book this time';
  static const phoneBooked = 'Booked. Everyone sees this time as booked.';
  static const byPhone = 'By phone';
  static const cancelPhoneBookingMessage = "The time is free again. They aren't told in the app, so please let "
      'them know.';
  static const phoneBookingCancelled = 'Cancelled. The time is free again.';
  static const blockTime = 'Block time';
  static const blockTimeHint = "Customers can't book blocked time: for repairs, a tournament or a private event.";
  static const blockDay = 'Day';
  static const blockFrom = 'From';
  static const blockUntil = 'Until';
  static const blockReason = 'Reason (optional)';
  static const blockReasonHint = 'e.g. Tournament';
  static const timeBlocked = "Time blocked. Customers can't book it.";
  static const blockOverlaps = 'A booking already has some of this time. Reject or cancel it first.';
  static const blockRemoved = 'Block removed. Customers can book this time again.';

  // Sports grounds: income, for a ground's manager (supabase/updates.sql, section 15)
  static const income = 'Income';
  static const incomeCardHint = 'Money collected by day, week, month and year';
  /// On the ground's home: 'Collected today: Nu. 2,000'.
  static String collectedToday(int nu) => 'Collected today: ${PriceUtils.nu(nu)}';
  static String incomePeriodLabel(IncomePeriod period) => switch (period) {
        IncomePeriod.daily => 'Day',
        IncomePeriod.weekly => 'Week',
        IncomePeriod.monthly => 'Month',
        IncomePeriod.yearly => 'Year',
      };
  /// 'Fri 2 Oct 2026', '28 Sep – 4 Oct 2026', 'Oct 2026', '2026'.
  static String incomeDates(IncomePeriod period, DateTime start, DateTime lastDay) => switch (period) {
        IncomePeriod.daily => '${dayLabel(start)} ${start.year}',
        IncomePeriod.weekly => periodDates(start, lastDay),
        IncomePeriod.monthly => '${monthName(start)} ${start.year}',
        IncomePeriod.yearly => '${start.year}',
      };
  static const earlier = 'Earlier';
  static const later = 'Later';
  static const collected = 'Collected';
  static const paidBookings = 'Paid bookings';
  static const notPaidYetLabel = 'Not paid yet';
  /// 'Not paid yet (2)'.
  static String notPaidYet(int bookings) => '$notPaidYetLabel ($bookings)';
  /// 'Karma Wangdi · Changzamtog FC', or 'A customer'.
  static String bookerAndTeam(String name, String? team) =>
      [bookedBy(name), if (team != null && team.trim().isNotEmpty) team.trim()].join(' · ');
  static const byDay = 'By day';
  static const byMonth = 'By month';
  /// One day or month of a report: '3 paid · Nu. 1,000 not paid yet'.
  static String incomeLine({required int paidCount, required int unpaidNu, required int unpaidCount}) =>
      paidCount == 0 && unpaidCount == 0
          ? 'No bookings'
          : [
              if (paidCount > 0) '$paidCount paid',
              if (unpaidCount > 0) '${PriceUtils.nu(unpaidNu)} not paid yet',
            ].join(' · ');
  /// Back to the period with today in it: 'Back to this week'.
  static String backToNow(IncomePeriod period) => switch (period) {
        IncomePeriod.daily => 'Back to today',
        IncomePeriod.weekly => 'Back to this week',
        IncomePeriod.monthly => 'Back to this month',
        IncomePeriod.yearly => 'Back to this year',
      };
  /// 'Nu. 1,000 more than the day before', 'The same as last week'.
  static String incomeChange(int change, IncomePeriod period) {
    final before = switch (period) {
      IncomePeriod.daily => 'the day before',
      IncomePeriod.weekly => 'last week',
      IncomePeriod.monthly => 'last month',
      IncomePeriod.yearly => 'last year',
    };
    if (change == 0) return 'The same as $before';
    return '${PriceUtils.nu(change.abs())} ${change > 0 ? 'more' : 'less'} than $before';
  }
  /// '67% of it collected'.
  static String collectedShare(double share) => '${(share * 100).round()}% of it collected';
  /// 'Best day: Sat 10 Oct, Nu. 4,000'.
  static String bestPart(IncomePeriod brokenInto, DateTime start, int nu) => brokenInto == IncomePeriod.monthly
      ? 'Best month: ${monthName(start)}, ${PriceUtils.nu(nu)}'
      : 'Best day: ${dayLabel(start)}, ${PriceUtils.nu(nu)}';
  static String perDayAverage(int nu) => '${PriceUtils.nu(nu)} a day on average';
  static const markPaidShort = 'Mark paid';
  static const noIncomeDays = 'Nothing collected or to collect this month.';
  static const noIncomeBookings = 'Nothing collected or to collect on this day.';
  static const incomeHint = 'A booking counts on the day it is played: as collected once you mark it paid under '
      "Bookings, and as not paid yet until then. Regular bookings aren't counted.";
  // The report as a PDF (Download PDF): saved or sent from the share sheet.
  static const downloadPdf = 'Download PDF';
  static const incomeReport = 'Income report';
  static const total = 'Total';
  static const bookedByLabel = 'Booked by';
  /// 'Made with Kuzu Help on Fri 2 Oct 2026'.
  static String reportMadeOn(DateTime day) => 'Made with $appName on ${dayLabel(day)} ${day.year}';
  static String pageOf(int page, int pages) => 'Page $page of $pages';
  /// 'Changli Futsal income 2026-10.pdf': the ground, then the period as
  /// dates, which sort in order. Only letters, digits, spaces, - and _ of
  /// the ground's name, so every phone can save it.
  static String incomeFileName(String venue, IncomePeriod period, DateTime start, DateTime lastDay) {
    final name = venue.replaceAll(RegExp(r'[^A-Za-z0-9 _-]'), '').replaceAll(RegExp(r'\s+'), ' ').trim();
    final dates = switch (period) {
      IncomePeriod.daily => BhutanTime.isoDate(start),
      IncomePeriod.weekly => '${BhutanTime.isoDate(start)} to ${BhutanTime.isoDate(lastDay)}',
      IncomePeriod.monthly => BhutanTime.isoDate(start).substring(0, 7),
      IncomePeriod.yearly => '${start.year}',
    };
    return '${name.isEmpty ? '' : '$name '}income $dates.pdf';
  }

  // Sports grounds: inventory, for a ground's manager (supabase/updates.sql, section 17)
  static const inventory = 'Inventory';
  static const inventoryCardHint = 'Balls, bibs, cones and other equipment';
  /// On the ground's home: '12 items · 2 running low · 1 not back'.
  static String inventorySummary(int items, {int low = 0, int overdue = 0}) => items == 0
      ? inventoryCardHint
      : [
          items == 1 ? '1 item' : '$items items',
          if (low > 0) '$low running low',
          if (overdue > 0) '$overdue not back',
        ].join(' · ');
  static const inventoryHint = 'Everything the ground has, what is lent out and what to buy. Tap an item for more. '
      "Players don't see it.";
  static const noInventory = 'Nothing here yet. Start with what a ground usually has, or add your things one by one.';
  static String inventoryCategoryLabel(String category) => switch (category) {
        InventoryCategory.ball => 'Balls',
        InventoryCategory.bibs => 'Bibs and kit',
        InventoryCategory.cones => 'Cones and markers',
        InventoryCategory.goals => 'Goals and nets',
        InventoryCategory.firstAid => 'First aid',
        InventoryCategory.groundCare => 'Ground care',
        _ => 'Other',
      };
  static const searchInventory = 'Search items';
  static const filterAll = 'All';
  static String filterLow(int n) => 'Running low ($n)';
  static String filterDamaged(int n) => 'Damaged ($n)';
  static String filterLent(int n) => 'Lent out ($n)';
  static const noMatchingItems = 'Nothing matches.';
  static const runningLow = 'Running low';
  /// Above the list: 'Running low: Match ball (2 left), Bibs (0 left).'
  static String runningLowNote(List<({String name, int left})> items) =>
      'Running low: ${items.map((i) => '${i.name} (${i.left} left)').join(', ')}.';
  static String damagedCount(int n) => '$n damaged';
  static String lentCount(int n) => '$n lent out';
  static const addOne = 'Add one';
  static const takeOneAway = 'Take one away';
  /// For screen readers, on an item's count: 'Match ball: 12'.
  static String itemCountLabel(String name, int count) => '$name: $count';

  // Adding or editing an item
  static const addInventoryItem = 'Add an item';
  static const editInventoryItem = 'Edit item';
  static const itemName = 'What it is';
  static const itemNameHint = 'e.g. Futsal ball (size 4)';
  static const enterItemName = 'Please enter what it is';
  static String alreadyHaveItem(String name) => 'You already have $name: change it from the list instead';
  static const itemCategory = 'Kind';
  static const itemQuantity = 'How many';
  static const enterItemQuantity = 'Please enter how many there are (0 or more)';
  static String quantityBelowLent(int out) => '$out are lent out now: at least that many';
  static const itemDamaged = 'How many are damaged';
  static const itemDamagedHelp = 'Torn, flat or broken: counted above, but not usable';
  static const damagedTooMany = "Can't be more than how many there are";
  static String damagedTooManyLent(int out) => "Can't be more than how many there are, less the $out lent out";
  static const itemLowAt = 'Running low at';
  static const itemLowAtHelp = 'Warns you, and puts it on To buy, once there are this many usable or fewer';
  static const itemLowAtHint = 'e.g. 3';
  static const lowAtTooSmall = 'Enter 1 or more, or leave it empty';
  static const itemNoteHint = 'e.g. Kept in the store room';
  static String itemAdded(String name) => '$name added.';
  static const itemSaved = 'Saved.';
  static const removeItem = 'Remove item';
  static String removeItemTitle(String name) => 'Remove $name?';
  static const removeItemMessage = "It's taken off the inventory, with its history. This can't be undone.";
  static String itemRemoved(String name) => '$name removed.';
  static const someLentOut = 'Some are lent out. Mark them returned first.';

  // Starting with the usual (a starter set)
  static const starterSet = 'Start with the usual';
  static String starterSetHint(String? sport) =>
      'What ${sport == null ? 'a ground' : 'a ${sportLabel(sport).toLowerCase()} ground'} usually has. Untick what '
      "you don't have and set how many you do. You can change it all later.";
  static String addStarterItems(int n) => n == 1 ? 'Add 1 item' : 'Add $n items';
  static String starterAdded(int n) => n == 1 ? '1 item added.' : '$n items added.';
  static const chooseStarterItems = 'Tick at least one thing';

  // An item's page (a sheet)
  static const inAll = 'In all';
  static const onTheShelf = 'On the shelf';
  static const lentOut = 'Lent out';
  static const damagedLabel = 'Damaged';
  static const markDamaged = 'Mark damaged';
  static const markRepaired = 'Repaired';
  static const throwAwayDamaged = 'Throw away damaged';
  static const howManyDamaged = 'How many are damaged?';
  static const howManyRepaired = 'How many were repaired?';
  static const howManyThrownAway = 'How many damaged ones were thrown away?';
  static const thrownAwayHint = "They're no longer counted.";
  static String markedDamaged(int n) => '$n marked damaged.';
  static String markedRepaired(int n) => '$n repaired.';
  static String markedThrownAway(int n) => '$n thrown away.';
  static const notEnoughOnShelf = "There aren't that many on the shelf any more. Check the numbers and try again.";

  // Lending to a team
  static const lend = 'Lend';
  static const lendToTeam = 'Lend to a team';
  static const lentOutNow = 'Lent out now';
  static const nothingLentOut = 'Nothing is lent out.';
  static const playingToday = 'Playing today';
  static const lentTo = 'Lent to';
  static const lentToHint = 'A team or a person';
  static const enterBorrower = 'Please enter who they are lent to';
  static const whatTheyTake = 'What they take';
  static const chooseSomethingToLend = 'Choose at least one thing to lend';
  static const nothingToLend = 'Nothing is on the shelf to lend.';
  static String onShelfCount(int n) => '$n on the shelf';
  static const backBy = 'Back by';
  static String backAfterGame(DateTime end) => 'After their game (${clockTime(end)})';
  static const backTonight = 'Tonight';
  static const backNoTime = 'No set time';
  static String lendCount(int n) => n == 1 ? 'Lend 1 thing' : 'Lend $n things';
  static String lentToDone(String borrower) => 'Lent to $borrower.';
  /// What a lot has: '2 × Match ball, 10 × Bibs, orange'.
  static String loanItems(List<({String name, int quantity})> items) =>
      items.map((i) => '${i.quantity} × ${i.name}').join(', ');
  /// When a lot is due back: 'Back by 8 pm', 'Back by Sat 17 Oct, 8 pm'.
  static String dueBack(DateTime due) =>
      'Back by ${BhutanTime.dayOf(due) == BhutanTime.today() ? clockTime(due) : matchDayTime(due)}';
  static String overdueSince(DateTime due) =>
      'Should have been back by ${BhutanTime.dayOf(due) == BhutanTime.today() ? clockTime(due) : matchDayTime(due)}';
  static String lentAgo(DateTime lent) => 'Lent ${timeAgo(lent).toLowerCase()}';
  static const notBackYet = 'Not back yet';
  static const markReturned = 'Mark returned';
  static String backFrom(String borrower) => 'Back from $borrower';
  static const returnHint = "Everything came back fine? Just tap Mark returned. If not, say how many came back "
      'damaged, or not at all.';
  static const damagedOnReturn = 'Damaged';
  static const lostOnReturn = 'Not back';
  static String returnedDone(String borrower) => 'Marked back from $borrower.';

  // To buy: running-low items, and how many to get
  static const toBuy = 'To buy';
  static const toBuyHint = "Running-low items, with how many to buy to get back to where they should be.";
  static const nothingToBuy = 'Nothing is running low. Set "Running low at" on an item to see it here when it is.';
  static String buyCount(int n) => 'Buy $n';
  static String buyReason(int target, {required bool fromHistory}) =>
      fromHistory ? "Back to $target, the most you've had" : 'Back to $target, twice where it runs low';
  static String gotThem(int n) => 'Got them (+$n)';
  static String restocked(String name, int n) => '$name: $n added.';
  static const copyList = 'Copy the list';
  static const listCopied = 'Copied. Paste it into WhatsApp or a message.';
  /// The list to send: 'To buy for Changli Futsal:\n• Match ball: 7'.
  static String toBuyText(String? venue, List<({String name, int buy})> lines) => [
        venue == null ? 'To buy:' : 'To buy for $venue:',
        for (final l in lines) '• ${l.name}: ${l.buy}',
      ].join('\n');

  // History: every change, who made it and when
  static const history = 'History';
  static const noHistory = 'No changes yet.';
  static String inventoryEventLabel(String kind, int amount, String? detail) => switch (kind) {
        InventoryEventKind.added => 'Added: $amount',
        InventoryEventKind.edited => amount == 0 ? 'Edited' : 'Edited: ${amount > 0 ? '+' : ''}$amount',
        InventoryEventKind.adjusted => amount > 0 ? '$amount added' : '${-amount} taken away',
        InventoryEventKind.damaged => detail == null ? '$amount marked damaged' : '$amount damaged by $detail',
        InventoryEventKind.repaired => '$amount repaired',
        InventoryEventKind.discarded => '$amount damaged thrown away',
        InventoryEventKind.lent => '$amount lent to ${detail ?? 'someone'}',
        InventoryEventKind.returned => '$amount back from ${detail ?? 'a loan'}',
        InventoryEventKind.lost => '$amount lost by ${detail ?? 'someone'}',
        _ => 'Changed',
      };
  /// Under a change: 'Tashi · 2 hours ago'.
  static String inventoryEventMeta(String? by, DateTime at) => [if (by != null && by.isNotEmpty) by, timeAgo(at)].join(' · ');
  /// After a change: '→ 12'.
  static String countAfter(int quantity) => '→ $quantity';

  // Opponents (supabase/updates.sql, section 19): a team that has the ground
  // but no one to play. The ground's manager posts it, other teams ask to
  // play, and the manager chooses one.
  static const opponents = 'Opponents';
  static const opponentsCardHint = 'Find a team to play a team that has no opponent';
  /// On the ground's home: '1 team asks for an opponent · 2 searches have teams to answer'.
  static String opponentsSummary({required int asking, required int answering}) => asking == 0 && answering == 0
      ? opponentsCardHint
      : [
          if (asking > 0) asking == 1 ? '1 team asks for an opponent' : '$asking teams ask for an opponent',
          if (answering > 0) answering == 1 ? '1 game has teams to answer' : '$answering games have teams to answer',
        ].join(' · ');
  static const opponentsInfo = 'When a team has the ground but no one to play, post it here. Other teams see it '
      'under Find a match and ask to play; you choose one, and both teams are told in the app.';
  static const findOpponent = 'Find an opponent';
  static const findOpponentHint = 'Choose the game, then post it. Everyone sees the team, the time and your note; '
      'phone numbers stay with you.';
  static const whichGame = 'Which game?';
  static const anotherTime = 'Another time';
  static const anotherTimeHint = 'A game that isn\'t booked in the app, e.g. a team that called';
  static const chooseAGame = 'Please choose the game';
  static const noGamesToPost = 'No bookings in the week ahead without an opponent search. Choose another time.';
  static const teamNeedingOpponent = 'Team that needs an opponent';
  static const enterGameTeam = "Please enter the team's name";
  static const whoToCall = 'Who to call (optional)';
  static const noteForTeams = 'Note for other teams (optional)';
  static const noteForTeamsHint = 'e.g. Friendly, 5-a-side. Both teams share the ground fee.';
  static const postIt = 'Post it';
  static const opponentPosted = 'Posted. Teams can now ask to play under Find a match.';
  static const alreadySearching = 'This game is already looking for an opponent.';
  static const gameOver = 'This game has started, or it is cancelled.';
  static const gameEndsBeforeStart = 'The game ends after it starts: choose a later time.';
  // Where a search stands.
  static String opponentStatusLabel(String status, {bool over = false}) => switch (status) {
        _ when over && OpponentStatus.isLive(status) => 'Over',
        OpponentStatus.requested => 'Team asks you',
        OpponentStatus.open => 'Looking',
        OpponentStatus.matched => 'Matched',
        _ => 'Stopped',
      };
  static const teamsAsking = 'Teams asking for an opponent';
  static const lookingForOpponent = 'Looking for an opponent';
  static const matchedGames = 'Matched';
  static String noOpponentPosts({required bool upcoming}) => upcoming
      ? 'No searches. Open a booking and tap "$findOpponent", or use the button below.'
      : 'Nothing here yet.';
  /// 'Karma FC vs Dragons'.
  static String teamVersus(String team, String opponent) => '$team vs $opponent';
  static String vsTeam(String opponent) => 'vs $opponent';
  static const needsOpponent = 'Needs an opponent';
  static String teamsWantToPlay(int n) => switch (n) {
        0 => 'No team has asked yet',
        1 => '1 team wants to play',
        _ => '$n teams want to play',
      };
  static String teamsWantToPlayTitle(int n) => 'Teams that want to play ($n)';
  static const noRepliesYet = 'No team has asked yet. Teams see this game under Find a match.';
  static const opponentLabel = 'Opponent';
  static const contactLabel = 'Contact';
  static const askedInApp = 'The team posted it in the app';
  static const choose = 'Choose';
  static String chooseOpponentTitle(String team) => 'Choose $team?';
  static String chooseOpponentMessage(String team, String opponent) =>
      '$team is told they play $opponent. The other teams that asked are told the match is taken.';
  static String opponentChosen(String team) => 'Opponent chosen: $team. They are told in the app.';
  static const setOpponentByHand = 'Put in a team that called';
  static const opponentTeam = 'Their team';
  static const enterOpponentTeam = "Please enter the other team's name";
  static const saveOpponent = 'Save opponent';
  static String opponentSaved(String team) => 'Opponent saved: $team.';
  static const lookAgain = 'Opponent can\'t play';
  static const lookAgainTitle = 'Look for another opponent?';
  static String lookAgainMessage(String team) =>
      '$team is taken off this game, and the search is open again for other teams.';
  static const lookAgainConfirm = 'Look again';
  static const lookingAgain = 'Looking again. Teams can ask to play.';
  static const editPost = 'Edit';
  static const postSaved = 'Saved.';
  static const sayNo = 'Say no';
  static const sayNoTitle = 'Say no to this request?';
  static const stopLooking = 'Stop looking';
  static const stopLookingTitle = 'Stop looking for an opponent?';
  static const callOffMatch = 'Call off the match';
  static const callOffMatchTitle = 'Call off this match?';
  static const stopReasonHint = 'Reason for the team (optional), e.g. No team is free that evening.';
  static String searchStopped({required bool wasRequested}) =>
      wasRequested ? 'Done. The team is told in the app.' : 'Stopped. Teams that asked are told.';
  static const seeSearch = 'See the search';
  // The team that booked, on My bookings: it posts its game, sees who asks
  // to play, and chooses.
  static const findUsOpponent = 'Find us an opponent';
  static const findUsOpponentHint = 'Your game shows under Find a match. Teams ask to play you; you choose one, and '
      'you both get each other\'s number to set up the match.';
  static const ourTeam = 'Your team';
  static const postMyGame = 'Post my game';
  static const gamePosted = 'Posted. Teams can now ask to play you, under Find a match.';
  static String myOpponentLabel(OpponentPost post) => switch (post.status) {
        OpponentStatus.requested => 'Waiting for the ground to post it',
        OpponentStatus.open => 'Looking · ${teamsWantToPlay(post.waitingCount).toLowerCase()}',
        OpponentStatus.matched => post.opponentTeam ?? 'Found',
        _ => [
            'No opponent found',
            if (post.managerNote?.trim() case final note? when note.isNotEmpty) note,
          ].join(' · '),
      };
  static String seeWhoWantsToPlay(int n) => 'See who wants to play ($n)';
  static String chooseTheirTeamMessage(String team) =>
      "$team gets your number and you get theirs, to set up the match. Other teams that asked are told it's taken.";
  static String youPlayTeam(String team) => 'You play $team! Call them to set up the match.';
  /// Who to talk to about the match: 'Dragons (Dorji)'.
  static String teamAndContact(String team, String? contact) =>
      contact == null || contact.trim().isEmpty ? team : '$team (${contact.trim()})';
  static const matchGreeting = "Kuzuzangpo! We're playing you on Kuzu Help. Shall we sort out the match?";
  static String talkTo(String who) => 'Talk to $who';
  static const stopSearchTitle = 'Stop looking for an opponent?';
  static const stopSearchMessage = 'Teams that asked to play you are told, and so is the ground manager.';
  static const searchStoppedByTeam = 'Stopped. Teams that asked are told.';
  // Find a match: everyone, logged in or not.
  static const findMatch = 'Find a match';
  static const findMatchHint = 'Teams looking for an opponent';
  static String openMatchesCount(int n) => switch (n) {
        0 => findMatchHint,
        1 => '1 team needs an opponent',
        _ => '$n teams need an opponent',
      };
  static const openMatches = 'Open matches';
  static const yourRequests = 'Your requests';
  static String noOpenMatches({required bool everywhere}) => everywhere
      ? 'No team needs an opponent right now. Check back soon.'
      : offersAllDzongkhags
      ? 'No team needs an opponent in this area right now. Try "$allDzongkhags", or check back soon.'
      : 'No team needs an opponent in this area right now. Check back soon.';
  static const noMatchRequests = "You haven't asked to play a match yet.";
  static String needsAnOpponent(String team) => '$team needs an opponent';
  static String teamsAsked(int n) => n == 0 ? 'Be the first to ask' : n == 1 ? '1 team has asked' : '$n teams have asked';
  static const willPlay = "We'll play";
  static const yourGame = 'Your game';
  static const playHere = 'Teams looking for an opponent here';
  static String askedToPlayLabel(String status) => switch (status) {
        OpponentReplyStatus.accepted => 'You play!',
        _ => 'You asked: waiting',
      };
  static const willPlayHint = 'If they choose you, the team you play and the ground manager get this number, to '
      'set up the match.';
  static const enterMobile = 'Please enter your mobile number';
  static const willPlayNoteHint = 'e.g. We have 7 players and our own bibs.';
  static const noteForTheTeam = 'Message for the team (optional)';
  static const askToPlay = 'Ask to play';
  static const askedToPlay = "Asked to play. We'll let you know when they answer.";
  static const matchTaken = 'Sorry, this match has just been taken, or its time has come.';
  static const askedAlready = 'You have asked to play this match already.';
  static const ownGame = 'This is your own game.';
  static const logInToPlay = 'Log in to ask to play';
  static const logInToPlayNote = 'Create a free account with your name and email, or log in. You come straight back '
      'here to ask to play.';
  static const createAccountToPlay = 'Create a free account to play';
  static const addGroundsToPlay = 'Add sports grounds to this account to ask to play a match.';
  /// A request to play, for the player: where it stands.
  static String myReplyStatusLabel(String status, {required String postStatus, required bool over}) => switch (status) {
        OpponentReplyStatus.accepted => over ? 'Played' : 'You play!',
        OpponentReplyStatus.pending => over ? 'No answer' : 'Waiting for an answer',
        OpponentReplyStatus.withdrawn => 'Taken back',
        _ when postStatus == OpponentStatus.matched => 'Another team was chosen',
        _ => 'Match is off',
      };
  static const takeBack = 'Take back';
  static const takeBackTitle = 'Take back your request?';
  static const takeBackChosenMessage = "The team is told you can't play, and their game is open again for other teams.";
  static const takenBack = 'Taken back.';

  // Admin: sports venues and the people who run them
  static const sportsVenues = 'Sports grounds';
  static const noVenuesAdded = 'No grounds yet. Register a ground together with the person who runs it.';
  static const manageVenue = 'Manage this ground';
  static const groundManager = 'Ground manager';
  static const noManagerYet = "No manager yet: customers can't book this ground until it has one.";
  // A ground registered before its manager has an email (supabase/updates.sql,
  // add_venue): shown to players with WhatsApp only, if an admin chooses.
  static String pendingManager(String details) => 'To add as its manager: $details';
  static const showToPlayers = 'Show to players';
  static const showToPlayersNow = 'Show to players now';
  // What players need to find it and get in touch (its number and dzongkhag every ground has).
  static const showNeedsPhotoAndMap = 'To show it to players, add its photo and put it on the map.';
  static const addPhotoToShow = 'Please add a photo of the ground to show it to players';
  static const shownBeforeManagerHint =
      "Players see it and message it on WhatsApp. They can book once you add its manager and they set it up.";
  static const hiddenBeforeManagerHint =
      'Hidden from players. Turn this on to show it with WhatsApp only, before it has a manager.';
  static const managerEmailLaterHint = 'No email yet? Leave it empty: the ground is registered without a manager. '
      'Add them with their email later, from Manage this ground, and booking opens once they set it up.';
  static String venueRegisteredWithoutManager(String venue, {required bool shown}) => shown
      ? "$venue is registered. Players see it with WhatsApp only: add its manager's email to open booking."
      : "$venue is registered, hidden from players. Add its manager's email to open booking.";
  static const whatsappOnly = 'WhatsApp only';
  /// 'WhatsApp: +975 17714036', its number (+975XXXXXXXX) easy to read.
  static String whatsappNumberShown(String number) =>
      'WhatsApp: ${number.replaceFirst(RegExp(r'^\+975(?=\d)'), '+975 ')}';
  static const whatsappToBook = 'WhatsApp to book';
  static const bookingOpensSoon =
      'Booking on Kuzu Help opens soon. Until then, message them on WhatsApp for free times and prices.';
  static const priceLaterHint = "Not known yet? Leave it empty: its manager adds it before players can book.";
  static const addPriceFirst = "No price yet: add it, then the ground's timings.";
  static const addPrice = 'Add price';
  static const addManager = 'Add manager';
  static const changeManager = 'Change manager';
  static const editManager = 'Edit manager';
  static const editManagerHint = "These are the manager's own details, so they change on every ground they run. "
      'The email is their login and stays as it is: for someone else, use Change manager.';
  static const managerUpdated = "The manager's details are saved.";
  static const removeManager = 'Remove manager';
  static const removeManagerTitle = 'Remove this manager?';
  static const removeManagerMessage = "Customers can't book the ground until you add another manager.";
  static const managerRemoved = "Manager removed. Customers can't book this ground for now.";
  // Admins delete a ground: one added to try things out (supabase/updates.sql, section 25).
  static const deleteVenue = 'Delete this ground';
  static String deleteVenueTitle(String venue) => 'Delete $venue?';
  static const deleteVenueMessage = 'This deletes the ground and everything that is its: its bookings and '
      'regular bookings, tournaments, inventory, and subscription and billing history. Its manager keeps '
      "their account. It can't be undone. To stop a real ground taking bookings, pause it instead.";
  static const typeVenueNameToDelete = "Type the ground's name to delete it";
  static String venueDeleted(String venue) => '$venue deleted.';
  static const managerAccountHint = "We make a Kuzu Help account for this email, or use the one it has already. "
      "The first time, they open Kuzu Help, tap 'Log in', then '$forgotPassword': "
      'a code comes by email, and they choose their password.';
  static const managerName = "Manager's full name";
  static const enterManagerName = "Please enter the manager's name";
  static const managerEmail = "Manager's email";
  static const managerPhone = "Manager's mobile number";
  static const saveManager = 'Save manager';
  static String managerAdded(String name, String email, {required bool created}) => created
      ? '$name now runs this ground. Tell them to log in with $email and "$forgotPassword".'
      : '$name now runs this ground. They are told in the app.';
  static const managerNotAllowed =
      "This email is an admin's, a worker's or a deactivated account. Please use another email for the ground.";
  static const managerSetupMissing =
      'Adding managers is not set up yet: deploy supabase/functions/create-venue-manager in Supabase.';

  // Registering a ground (supabase/updates.sql, section 22): the person who
  // runs it sends it, with no account; admins approve it (their login is
  // emailed to them) or send it back.
  static const registerGround = 'Register your ground';
  static const registerGroundInfo =
      'Run a futsal or football ground? Send it to us. Once our team has checked it, players book it here.';
  static const registerGroundIntro = 'Tell us about your ground. The Kuzu Help team checks every ground before '
      'players can book it; once yours is approved, we email you how to log in and run it here.';
  static const groundPhotos = 'Photos of the ground';
  static String groundPhotosHint(int max) => 'Up to $max. The first is the one players see.';
  static const addGroundPhoto = 'Add a photo';
  static const coverLabel = 'Cover';
  static const removePhoto = 'Remove photo';
  static const addGroundPhotos = 'Please add at least one photo of the ground';
  static const mapLocationNeeded = 'Location on the map';
  static const putOnMap = 'Please put the ground on the map';
  static const aboutYou = 'About you';
  static const aboutYouHint = 'Once your ground is approved, we email your login to this address, and you run '
      'the ground with it.';
  static const yourName = 'Your full name';
  static const enterYourName = 'Please enter your name';
  static const yourEmail = 'Your email';
  static const yourMobile = 'Your mobile number';
  static const sendForApproval = 'Send for approval';
  static String groundSentTitle(String venue) => 'Thank you! We have $venue';
  static String groundSentInfo(String email) => 'Our team checks every ground before players can book it. Once '
      "yours is approved, we email your login to $email. If something's missing, we tell you there too.";
  static String groundApproved(String venue) => '$venue is approved!';
  static const groundApprovedInfo = 'You run it now. Set its timings so players can book it.';
  // Admins
  static const groundApplications = 'Ground applications';
  static String applicationsWaiting(int n) => switch (n) {
        0 => 'None waiting for approval',
        1 => '1 waiting for approval',
        _ => '$n waiting for approval',
      };
  static const noApplications =
      'No grounds sent for approval yet. People who run a ground send theirs from Register your ground.';
  static String applicationStatusLabel(String status) => switch (status) {
        VerificationStatus.approved => 'Approved',
        VerificationStatus.rejected => 'Sent back',
        _ => 'Waiting',
      };
  static const applicationNotFound = 'This application is not there any more.';
  static const whoRunsIt = 'Who runs it';
  static const theGround = 'The ground';
  static const placeLabel = 'Place';
  static const addressLabel = 'Address';
  static const groundLabel = 'Ground';
  static const surfaceLabel = 'Surface';
  static const confirmsAtOnce = 'Confirmed at once';
  static const confirmsByHand = 'The manager confirms each one';
  static const rulesLabel = 'Cancellation rules';
  static const advancePayment = 'Advance';
  static const approveGround = 'Approve and list it';
  static const approveHint = 'Their account is made, the ground listed with them as its manager, and their login '
      'emailed to them.';
  static const groundApprovedTitle = 'Approved';
  static String groundListedFor(String venue, String name) => '$venue is registered, and $name runs it.';
  static String loginEmailed(String email) => 'We emailed their login to $email.';
  static String loginNotEmailed(String reason) =>
      "The email with their login couldn't be sent ($reason). Please give them these yourself:";
  static const temporaryPassword = 'Temporary password';
  static const choosesOwnPassword = 'They choose their own password when they first log in.';
  static const usesOwnAccount = 'Their email has a Kuzu Help account already: they log in with its password '
      '(or "$forgotPassword").';
  static const copyLogin = 'Copy login';
  static const sendBack = 'Send back';
  static const sendBackTitle = 'Send it back?';
  static const sendBackHint = 'What should they change? We email it to them.';
  static const sendBackNoteNeeded = 'Please say what they should change';
  static String groundSentBack(String name) => 'Sent back. We emailed $name your note.';
  static String groundSentBackNotEmailed(String name, String reason) =>
      "Sent back, but the email to $name couldn't be sent ($reason). Please tell them yourself.";
  static const reviewSetupMissing = "Couldn't reach the review-venue-application function. Deploy "
      "supabase/functions/review-venue-application in Supabase, with 'Enforce JWT verification' turned off (README).";
  static const yourNoteToThem = 'Your note to them';

  // Admins: grounds to invite (supabase/updates.sql, section 23), found on
  // the web before their managers are on Kuzu Help.
  static const groundLeads = 'Grounds to invite';
  static String groundLeadsToCall(int n) => switch (n) {
        0 => 'None left to call',
        1 => '1 private ground to call',
        _ => '$n private grounds to call',
      };
  static const noGroundLeads = 'No grounds found yet. Find a dzongkhag\'s grounds with scripts/ground_leads.ts '
      '(README: Finding grounds to invite).';
  static const noGroundLeadsHere = 'No grounds here. Try another one above.';
  static const addGroundLead = 'Add a ground';
  static String groundLeadAdded(String name) => '$name added. It is To call.';
  static const searchGroundLeads = 'Search by name, area or phone';
  static const privateGroundsOnly = 'Private grounds only';
  static const allStatuses = 'All';
  static String groundLeadStatusLabel(String status) => switch (status) {
        GroundLeadStatus.called => 'Called',
        GroundLeadStatus.interested => 'Interested',
        GroundLeadStatus.joined => 'Joined',
        GroundLeadStatus.declined => 'Said no',
        GroundLeadStatus.wrong => 'Wrong or closed',
        _ => 'To call',
      };
  static String groundLeadKindLabel(String kind) => switch (kind) {
        GroundLeadKind.public => 'Public ground',
        GroundLeadKind.institution => 'School or institution',
        _ => 'Private ground',
      };
  static String groundLeadConfidence(String? confidence) => switch (confidence) {
        GroundLeadConfidence.high => 'Well confirmed',
        GroundLeadConfidence.medium => 'Partly confirmed',
        _ => 'Unconfirmed: check it when you call',
      };
  static const unconfirmed = 'Unconfirmed';
  static const groundLeadNotFound = 'This ground is not in the list any more.';
  static const whereYouAre = 'Where you are with it';
  static String groundLeadMarked(String status) => 'Marked as ${groundLeadStatusLabel(status)}.';
  static const callNotes = 'Notes from your calls';
  static const callNotesHint = 'Who you spoke to, what they said, when to call back';
  static const saveNote = 'Save note';
  static const noteSaved = 'Note saved.';
  static const whatResearchFound = 'What the research found';
  static const noLeadPhone = 'No phone number was found: try its pages below.';
  static const sportsLabel = 'Sports';
  static const notKnown = 'Not known';
  static const indoorOrOutdoor = 'Indoor or outdoor';
  static const researchNotes = 'Research notes';
  static const howSure = 'How sure';
  static const itsPages = 'Its pages';
  static const foundOn = 'Found on';
  static const cannotOpenLink = 'Could not open this page on this device.';
  static const correctDetails = 'Correct details';
  static const groundLeadSaved = 'Details saved.';
  static String groundLeadNameTaken(String dzongkhag) => 'Another ground in $dzongkhag has this name already.';
  static const kindOfPlace = 'Kind of place';
  static const leadArea = 'Area (optional)';
  static const leadAreaHint = 'e.g. Babesa';
  static const leadPhone = 'Phone for bookings (optional)';
  static const leadPhoneHint = 'A mobile, or a landline such as 2322345';
  static const invalidLeadPhone = 'Please enter its 8-digit mobile or 7-digit landline number';
  static const leadPrice = 'Price per hour (optional)';
  static const invalidLeadPrice = 'Please enter a price from 1 to 100,000, or leave it empty';
  static const leadNotes = 'Research notes (optional)';
  static const registerThisGround = 'Register this ground';
  static const fromGroundLead = 'Filled in from Grounds to invite. Check the details with the owner, and add '
      'the manager who will run it. Once it has its manager, this ground to invite is marked Joined.';
  /// The first WhatsApp to a ground's manager, greeting them by their
  /// [ground]: what Kuzu Help is, at [site], and what they'd get, with the
  /// features [guide] to download. Neither link when there's no website.
  static String inviteMessage({required String ground, String? site, String? guide}) {
    final more = guide == null
        ? ''
        : 'Everything Kuzu Help does, with pictures (a PDF to download): $guide\n'
            "You'll find more about it on our website.\n\n";
    return "Kuzuzangpo la, $ground! I'm with Kuzu Help${site == null ? '' : ' ($site)'}, where players in Bhutan "
        'find sports grounds, see their free times and book them by the hour, on the website or the Kuzu Help app.\n\n'
        "We'd like to list your ground on it. As its manager, you would get:\n"
        '• Booking requests from players, which you confirm or decline\n'
        '• One calendar for your free times, bookings taken by phone, and regular weekly ones\n'
        "• Your ground's own page and a QR poster, for players to find and book you\n"
        '• Your income, tournaments and equipment, kept track of in one place\n\n'
        '$more'
        "If you'd like to join, we'll create your login and set your ground up for you. "
        'Could we have a quick talk about it?';
  }

  // Getting in touch through Kuzu Help (supabase/updates.sql, section 24):
  // admins see who, under Settings; a ground's manager, how many.
  static const contactActivity = 'Contacts and bookings';
  static String contactMethodLabel(String method) => switch (method) {
        ContactMethod.whatsapp => 'WhatsApp',
        ContactMethod.booking => 'Booking',
        _ => 'Call',
      };
  static String daysBack(int days) => '$days days';
  static const allTime = 'All time';
  static const workersLabel = 'Workers';
  static String contactTotals({required int calls, required int whatsapps, required int bookings}) => [
        calls == 1 ? '1 call' : '$calls calls',
        '$whatsapps WhatsApp',
        bookings == 1 ? '1 booking' : '$bookings bookings',
      ].join(' · ');
  static String peopleCount(int n) => n == 1 ? 'From 1 person' : 'From $n people';
  static const visitorNotLoggedIn = 'Visitor (not logged in)';
  static const deletedAccount = 'Account since deleted';
  static const noPhoneOnAccount = 'No phone number on their account';
  static const areaNotKnown = 'Area not known';
  static const noContactActivity = 'No one got in touch through Kuzu Help in this time.';
  static const contactActivityNote = 'Taps on Call and WhatsApp on a page (the same person again within the hour '
      'counts once), and grounds booked in the app.';
  static const throughKuzuHelp = 'Through Kuzu Help';
  static const throughKuzuHelpHint = 'Players who called, messaged or booked you from Kuzu Help';
  static String contactsThisMonth(int total) => switch (total) {
        0 => 'No one yet this month',
        1 => '1 this month: a call, message or booking',
        _ => '$total this month: calls, messages and bookings',
      };
  static const thisMonth = 'This month';
  static const lastMonth = 'Last month';
  static const callsLabel = 'Calls';
  static const whatsappMessages = 'WhatsApp messages';
  static const bookingsInApp = 'Bookings in the app';
  static const whereTheyAreFrom = "Where they're from";
  static const throughKuzuHelpNote = 'Taps on Call and WhatsApp on your ground\'s page, and bookings made in the app. '
      'To keep players\' details private, you see how many, not who.';

  // Sports grounds: subscriptions (supabase/updates.sql, section 14). Only
  // admins change them and record payments; the ground's manager reads them.
  static const subscription = 'Subscription';
  static String subscriptionKindLabel(String? kind) => switch (kind) {
        SubscriptionKind.paid => 'Paid',
        SubscriptionKind.free => 'Free time',
        _ => 'Free trial',
      };
  /// What a period is called in a sentence.
  static String _subscriptionNoun(Object? kind) => switch (kind) {
        SubscriptionKind.paid => 'subscription',
        SubscriptionKind.free => 'free time',
        _ => 'free trial',
      };
  static String daysLeft(int days) => days <= 0 ? 'Last day today' : days == 1 ? '1 day left' : '$days days left';
  static const subscriptionEnded = 'Subscription ended';
  /// 'Free trial until 2 Nov'.
  static String subscriptionUntil(String kind, DateTime lastDay) =>
      '${subscriptionKindLabel(kind)} until ${dayMonth(lastDay)}';
  /// 'Paid · 3 days left'.
  static String subscriptionDaysLeft(String kind, int days) => '${subscriptionKindLabel(kind)} · ${daysLeft(days)}';
  static String listedUntil(DateTime lastDay) => 'Players can find and book it until ${dayLabel(lastDay)}.';
  static String endedOn(DateTime lastDay) =>
      "It ended on ${dayLabel(lastDay)}. Players can't find or book it until the next month is paid.";
  static const subscriptionEndedHint =
      "Hidden: the subscription has ended. Players can't find or book this ground until the next month is paid.";
  static const monthlyFee = 'Monthly fee';
  static String feePerMonth(int fee) => '${PriceUtils.nu(fee)} a month';
  static const feeNotSet = 'Not set yet';
  static String payNextMonth(int? fee) =>
      'Pay ${fee == null ? '' : '${PriceUtils.nu(fee)} '}for the next month to stay listed for players.';
  static String payToListAgain(int? fee) =>
      'Pay ${fee == null ? '' : '${PriceUtils.nu(fee)} '}for the next month to list it again.';
  static const howToPaySubscription = 'How to pay';
  static const howToPayNotSet = 'The Kuzu Help team will tell you how to pay.';
  static const subscriptionManagerNote = 'Only the Kuzu Help team changes subscriptions and records payments, one '
      'month at a time. You are told here and under the bell before yours ends.';
  static const billingHistory = 'Billing history';
  static const noBillingHistory = 'Nothing yet.';
  /// '2 Oct – 1 Nov 2026'.
  static String periodDates(DateTime firstDay, DateTime lastDay) =>
      '${dayMonth(firstDay)} – ${dayMonth(lastDay)} ${lastDay.year}';
  static String billingMethodLabel(String? method) => switch (method) {
        BillingMethod.mbob => 'mBoB transfer',
        BillingMethod.mpay => 'mPay transfer',
        BillingMethod.bank => 'Bank transfer',
        BillingMethod.cash => 'Cash',
        _ => 'Other',
      };
  static String journalNo(String reference) => 'Journal no. $reference';
  static const recordPayment = 'Record a payment';
  static String nextPaymentFrom(DateTime lastDay, DateTime payableFrom) => 'Paid until ${dayLabel(lastDay)}. '
      'Payments are one month at a time: the next one can be recorded from ${dayLabel(payableFrom)}.';
  static const giveFreeTime = 'Give free time';
  static const changeFee = 'Change monthly fee';
  static const amountPaid = 'Amount paid';
  static const enterAmount = 'Please enter the amount in Ngultrum';
  static const paidBy = 'Paid by';
  static const journalNumberOptional = 'Journal number (optional)';
  static const billingNote = 'Note (optional)';
  static const billingNoteHint = 'e.g. Paid at the Kuzu Help office';
  static String coversMonth(DateTime firstDay, DateTime lastDay) =>
      'Covers one month: ${dayLabel(firstDay)} – ${dayLabel(lastDay)}.';
  static const savePayment = 'Record payment';
  static const paymentRecorded = 'Payment recorded. The manager is told.';
  static const oneMonthAtATime = 'This ground is paid for more than a week ahead. Payments are one month at a '
      'time: record the next one in its last 7 days.';
  static const freeTimeHint = 'The ground stays listed for free, after the time it has now. As long as you like.';
  static const howLong = 'How long?';
  /// '1 week', '2 weeks', '1 month', '3 months'.
  static String freeLength(int months, int days) => months > 0
      ? (months == 1 ? '1 month' : '$months months')
      : days % 7 == 0
          ? (days == 7 ? '1 week' : '${days ~/ 7} weeks')
          : (days == 1 ? '1 day' : '$days days');
  static String freeUntil(DateTime lastDay) => 'Free until ${dayLabel(lastDay)}.';
  /// 'Give 2 months free'.
  static String giveLengthFree(int months, int days) => 'Give ${freeLength(months, days)} free';
  static const freeTimeGiven = 'Free time given. The manager is told.';
  static const shortenFreeTime = 'Shorten free time';
  static const shortenFreeTimeHint = "Take back free time this ground hasn't had yet, e.g. 6 months given that "
      'should have been 1. Months paid for stay.';
  static const chooseLastDay = 'Choose the new last day';
  /// 'New last day: Sun 2 Nov'.
  static String newLastDay(DateTime day) => 'New last day: ${dayLabel(day)}';
  static const freeTimeShortened = 'Free time shortened. The manager is told.';
  static const paidMonthsStay =
      "Months paid for can't be taken back. Choose a day after the last one paid for.";
  static const feeHint = "This ground's fee each month, after any free time. Its manager sees it with their "
      'subscription and reminders.';
  static const feeSaved = 'Monthly fee saved.';
  static const billingSettings = 'Billing settings';
  static const defaultFee = 'Monthly fee for new grounds (optional)';
  static const defaultFeeHint = "New grounds get this fee for after their free month. Change one ground's fee on "
      'its Subscription page.';
  static const howManagersPay = 'How managers pay (optional)';
  static const howManagersPayHint = 'e.g. mBoB 200123456 (Kuzu Help). Send the journal number to 17123456.';
  static const billingSettingsSaved = 'Billing settings saved.';
  /// 'Invoice KH-2026-00012 · emailed'.
  static String invoiceLabel(String number, {required bool emailed}) =>
      'Invoice $number${emailed ? ' · emailed' : ''}';
  static const emailInvoice = 'Email the invoice to the manager';
  static const emailInvoiceTitle = 'Email the invoice again?';
  /// 'Invoice KH-2026-00012 goes to the ground manager's email again.'
  static String emailInvoiceMessage(String? number) =>
      "${number == null ? 'The invoice' : 'Invoice $number'} goes to the ground manager's email again.";
  static const emailIt = 'Email it';
  static const invoiceJustEmailed = "This invoice was emailed less than 10 minutes ago. If the manager still hasn't "
      'got it, try again a little later.';
  static const invoiceEmailing = "Emailing the invoice to the manager. It shows 'emailed' here once it's sent.";
  static const invoiceEmailsOff = "Invoice emails aren't set up yet: see 'Invoice emails' in the README.";
  // Admins: Billing (Settings -> Billing), every ground's subscription and
  // billing history in one place.
  static const billing = 'Billing';
  static const billingGrounds = 'Grounds';
  static const billingRecords = 'History';
  static const billingHidden = 'Hidden';
  static const billingDueSoon = 'Due in 7 days';
  /// 'Received in Oct'.
  static String receivedIn(DateTime month) => 'Received in ${_months[month.month - 1]}';
  static const billingAll = 'All';
  static const billingToPay = 'To pay';
  static const billingFree = 'Free';
  /// 'To pay (3)'.
  static String withCount(String label, int count) => '$label ($count)';
  static const noGroundsHere = 'No grounds here.';
  static const noBillingRecords = 'No free months, free time or payments yet.';
  static const billingHint = 'Tap a ground to give or shorten its free time, change its fee, or see its billing '
      'history.';
  static const subscriptionEndedError =
      "This ground's subscription has ended. Bookings can be added again once the next month is paid.";

  // Billing made easier (supabase/updates.sql, section 18): managers say
  // they've paid; admins check it in one tap, and remind those who haven't.
  static const ivePaid = "I've paid";
  static const ivePaidHint = 'Paid with the details under How to pay? Tell the Kuzu Help team here. Once they '
      'check it, the month is added and your invoice comes by email.';
  static const ivePaidTitle = "Tell us you've paid";
  static String payFromDay(DateTime payableFrom) =>
      'You can pay for the next month from ${dayLabel(payableFrom)}. You are reminded before then.';
  static const amountYouPaid = 'Amount you paid';
  static String notTheFee(int fee) => "Your monthly fee is ${PriceUtils.nu(fee)}: check this is what you paid";
  static const transferJournalNumber = 'Journal number';
  static const transferJournalHint = 'On your mBoB or mPay receipt';
  static const enterTransferJournal = 'Please enter the journal number of the transfer';
  static const receiptPhoto = 'Photo of the receipt (optional)';
  static const receiptPhotoHint = 'A screenshot from mBoB or mPay helps the team find it quickly';
  static const paymentSent = 'Sent. The Kuzu Help team will check it and let you know.';
  static const paymentWaiting = 'Payment sent: waiting to be checked';
  static String paymentWaitingSince(DateTime sent) => 'Sent ${timeAgo(sent).toLowerCase()}. You are told here and '
      'under the bell once it is checked.';
  static const withdrawPayment = 'Take it back';
  static const withdrawPaymentTitle = 'Take back this payment?';
  static const withdrawPaymentMessage = 'The team won\'t check it. You can send it again, with the right details.';
  static const paymentWithdrawn = 'Taken back. You can send it again.';
  static const paymentNotConfirmed = 'Your payment was not confirmed';
  static String paymentNotConfirmedWhy(String? reason) =>
      [if (reason != null && reason.trim().isNotEmpty) reason.trim(), 'Please check it, then send it again.']
          .join(' ');
  static const paymentAlreadyWaiting = 'A payment is already waiting to be checked.';
  static String tooEarlyToPay(DateTime payableFrom) =>
      'Your ground is paid for more than a week ahead. You can pay from ${dayLabel(payableFrom)}.';
  static const copy = 'Copy';
  static String copyAmount(int nu) => 'Copy ${PriceUtils.nu(nu)}';
  static const copied = 'Copied.';
  static const receipt = 'Receipt';
  /// '1,500 · mBoB transfer · Journal no. 123456'.
  static String claimLine(int amountNu, String method, String? reference) => [
        PriceUtils.nu(amountNu),
        billingMethodLabel(method),
        if (reference != null && reference.trim().isNotEmpty) journalNo(reference),
      ].join(' · ');
  // Admins: payments to check, reminders and insights
  static const toCheck = 'Payments to check';
  static String saysPaid(String venue) => '$venue says they paid';
  static const paymentToCheck = 'Payment to check';
  static String feeIs(int fee) => "Not the ground's fee (${PriceUtils.nu(fee)})";
  static String journalUsedBefore(String invoice) =>
      invoice.isEmpty ? 'This journal number was recorded before' : 'This journal number was recorded for $invoice';
  static const journalInAnotherClaim = 'Another payment sent this journal number';
  static const approvePaymentTitle = 'Approve this payment?';
  static String approvePaymentMessage(String venue, int amountNu) =>
      'The next month of $venue is recorded as paid (${PriceUtils.nu(amountNu)}), and the invoice goes to the '
      'manager.';
  static const paymentApproved = 'Approved: the month is recorded and the manager is told.';
  static const rejectPaymentTitle = 'Why not?';
  static const rejectReason = 'Reason, for the manager';
  static const rejectReasonHint = 'e.g. No transfer with this journal number came in';
  static const enterRejectReason = 'Please say why, so the manager can put it right';
  static const paymentRejected = 'Rejected. The manager is told why.';
  static const remind = 'Remind';
  static const reminded = 'Reminder sent to the manager.';
  static const remindedToday = 'They were reminded today already.';
  static const toCollect = 'To collect';
  /// 'Nu. 4,500 from 3 grounds'.
  static String toCollectLine(int nu, int grounds, int noFee) => [
        '${PriceUtils.nu(nu)} from ${grounds == 1 ? '1 ground' : '$grounds grounds'}',
        if (noFee > 0) '$noFee without a fee',
      ].join(' · ');
  static const lastSixMonths = 'Received, last 6 months';
  static String monthShort(DateTime month) => _months[month.month - 1];
  static const searchBilling = 'Search grounds or managers';

  // Bhutan time, for bookings
  /// '6 am', '12 pm'; 0 and 24 are '12 am' (midnight).
  static String hourLabel(int hour) {
    final h = hour % 24;
    return '${h % 12 == 0 ? 12 : h % 12} ${h < 12 ? 'am' : 'pm'}';
  }

  /// An hour as a clock shows it, for time fields: '6:00 pm', midnight '12:00 am'.
  static String clockHour(int hour) {
    final h = hour % 24;
    return '${h % 12 == 0 ? 12 : h % 12}:00 ${h < 12 ? 'am' : 'pm'}';
  }

  /// A Bhutan day: 'Sat 4 Oct'.
  static String dayLabel(DateTime day) => '${weekdayName(BhutanTime.weekdayOf(day))} ${dayMonth(day)}';

  /// '4 Oct'.
  static String dayMonth(DateTime day) => '${day.day} ${_months[day.month - 1]}';

  /// 'Oct'.
  static String monthName(DateTime month) => _months[month.month - 1];

  /// 'Sat 4 Oct, 6 pm – 8 pm' in Bhutan time; both days when it runs past midnight.
  static String bookingTime(DateTime start, DateTime end) {
    final from = BhutanTime.of(start);
    final to = BhutanTime.of(end);
    final day = BhutanTime.dayOf(start);
    final endsSameDay = BhutanTime.dayOf(end) == day || (to.hour == 0 && end.difference(start).inHours <= 24);
    return endsSameDay
        ? '${dayLabel(day)}, ${hourLabel(from.hour)} – ${hourLabel(to.hour)}'
        : '${dayLabel(day)} ${hourLabel(from.hour)} – ${dayLabel(BhutanTime.dayOf(end))} ${hourLabel(to.hour)}';
  }

  // Forms: a field that must be filled in is marked * (RequiredLabel).
  static String requiredField(String label) => '$label, required';
  static const fixFieldsMarked = 'Some details are missing or need fixing: see the fields in red above.';
  static const requiredNote = 'Fields marked * are required; the rest are optional.';

  // Tournaments (supabase/updates.sql, section 16): everyone follows them;
  // players register teams; a ground's manager (and admins) runs them, and
  // so does a player whose request for a ground its manager agreed to.
  static const tournaments = 'Tournaments';
  static const tournamentsCardHint = 'Fixtures, tables and results. Register your team.';
  static const runTournamentsHint = 'Run a football or futsal tournament here';
  static const noTournaments =
      'No tournaments yet. When a ground runs one, it shows here with its fixtures and results.';
  static const noVenueTournaments =
      'No tournaments here yet. Start one: teams register from its page, and you run it from start to finish.';
  static const tournamentsOnNow = 'On now';
  static const tournamentsComingUp = 'Coming up';
  static const tournamentsFinished = 'Finished';
  static const tournamentNotFound = "This tournament isn't available.";
  static String teamsCount(int n) => n == 1 ? '1 team' : '$n teams';
  static String seasonLabel(String season) => 'Season $season';

  /// 'Sat 7 Nov 2026', or 'Sat 7 Nov – Sun 8 Nov 2026'.
  static String tournamentDates(DateTime first, DateTime last) =>
      first == last ? '${dayLabel(first)} ${first.year}' : '${dayLabel(first)} – ${dayLabel(last)} ${last.year}';

  static String tournamentStatusLabel(Tournament t) => switch (t.status) {
        TournamentStatus.draft => 'Draft',
        TournamentStatus.cancelled => 'Cancelled',
        TournamentStatus.completed => 'Finished',
        _ when t.registrationOpen() => 'Registration open',
        _ when t.isOn() => 'On now',
        _ when t.isPast() => 'Finished',
        _ => 'Coming up',
      };

  /// What its manager should know about where it stands.
  static String tournamentStatusHint(Tournament t) => switch (t.status) {
        TournamentStatus.draft =>
          'A draft: only you can see it. Publish it so teams can find it and register.',
        TournamentStatus.completed =>
          "Finished, so it's no longer public. You and the teams that registered still see its results and winners.",
        TournamentStatus.cancelled => "Cancelled, so it's no longer public. The teams were told.",
        _ when t.registrationOpen() => 'Published. ${registrationOpenUntil(t.registrationCloses)}.',
        _ when t.registrationNotYetOpen() => 'Published. ${registrationOpensOn(t.registrationOpensAt!)}.',
        _ when t.isPast() =>
          "Its last day has passed, so it's no longer public. Enter the last results, then mark it finished.",
        _ => 'Published. Teams follow its fixtures and results on its page.',
      };

  static String tournamentStatusSaved(String status) => switch (status) {
        TournamentStatus.published => 'Published.',
        TournamentStatus.completed => "Tournament finished. The teams have been told who won, and it's no longer public.",
        TournamentStatus.cancelled => 'Tournament cancelled. The teams have been told.',
        _ => 'Back to a draft.',
      };

  // A player's tournament: they organize it at any ground, once its manager
  // lets them have the ground on its days (supabase/updates.sql, section 16).
  static const organizeTournament = 'Organize a tournament';
  static const logInToOrganize = 'Log in to organize a tournament';
  static const logInToOrganizeNote =
      'Create a free account with your name and email, or log in. You come straight back here.';
  static const createAccountToOrganize = 'Create a free account';
  static const addGroundsToOrganize = 'Add sports grounds to this account to organize a tournament.';
  static const organizeTournamentHint = 'Choose a ground and your days; once its manager agrees, teams register here.';
  static const organizeHere = 'Hold a tournament here';
  static const organizeHereHint = "Ask this ground's manager for it on your days";
  static const chooseGroundTitle = 'Where will it be played?';
  static const chooseGroundHint = "Its manager gets your request for the days and times you choose.";
  static const searchGroundsField = 'Search grounds';
  static const noGroundsMatch = 'No grounds match. Try another name or place.';
  static const yourTournaments = 'Your tournaments';
  static String askGroundNote(String venue) =>
      "Saving sends your request to $venue's manager. Once they agree, the ground is yours on these days and "
      'times, and you can publish the tournament.';
  static const bookingTheGround = 'Booking the ground';
  static const playerGroundsHint =
      "The grounds you'd like. Once the manager agrees, they're yours on the days and times above.";
  static const organizerPhoneHint = "The ground's manager and teams call you on it. It's shown on the tournament's page.";
  static const groundMessageLabel = "Message for the ground's manager";
  static const groundMessageHint = 'e.g. 8 teams; we bring our own referees';
  static String requestSentTo(String venue) => "Request sent to $venue. We'll tell you when its manager answers.";
  static const groundLockedNote =
      "Its days, times and grounds are what the ground's manager agreed to, so they stay as they are now.";
  static const changeAsksAgain = "Changing its days, times or grounds asks the ground's manager again.";
  static String groundCost(int nu) => 'Ground: ${PriceUtils.nu(nu)}';
  static const organizer = 'Organizer';
  static String organizedBy(String? name) => 'Organized by ${name?.trim().isNotEmpty ?? false ? name!.trim() : 'a player'}';

  /// Where a player's request for the ground stands, for its organizer.
  static String groundRequestLabel(Tournament t) => switch (t.groundRequest) {
        GroundRequestStatus.approved => 'Ground booked',
        GroundRequestStatus.declined => 'Ground declined',
        _ => 'Waiting for the ground',
      };
  static String groundPendingTitle(String venue) => "Waiting for $venue's manager";
  static const groundPendingHint = "They'll agree or decline, and you'll be told. You can publish it once they agree.";
  static String groundBookedTitle(String venue) => '$venue is booked for it';
  static const groundApprovedHint = "The ground is yours on its days and times: players can't book them.";
  static String groundDeclinedTitle(String venue) => "$venue can't host it";
  static const groundDeclinedHint = 'Change its days or times and send it again, or choose another ground.';
  static const changeAndAskAgain = 'Change and ask again';
  static const publishAfterGround = "You can publish it once the ground's manager agrees.";
  static const managerNote = "The manager's note";

  // The ground's manager answers a player's request
  static const asksForYourGround = 'Asks for your ground';
  static String groundRequestFrom(String? name) =>
      '${name?.trim().isNotEmpty ?? false ? name!.trim() : 'A player'} wants to hold this tournament here';
  static const groundRequestHint =
      "Agreeing holds these days and times on your ground, so players can't book them. The player runs the tournament.";
  static const playersAskingTitle = 'Players asking for your ground';
  static String groundRequestsWaiting(int n) =>
      n == 1 ? '1 player asks for your ground' : '$n players ask for your ground';
  static const agree = 'Agree';
  static const decline = 'Decline';
  static const agreeTitle = 'Let them have the ground?';
  static const declineTitle = 'Decline this request?';
  static const groundCostLabel = 'What the ground costs';
  static const groundCostHint = 'For all its days, in Ngultrum';
  static const noteForOrganizer = 'Message for the organizer';
  static const agreeNoteHint = 'e.g. Pay half before the first day';
  static const declineNoteHint = 'e.g. We have a school event that week';
  static const enterGroundCost = 'Enter an amount up to Nu. 1,00,00,000, or leave it empty';
  static const theirMessage = 'Their message';
  static const yourAnswer = 'Your answer';
  static const agreed = 'Agreed';
  static const declined = 'Declined';
  static String aboutYourTournament(String name) => 'Hello, I am writing about your tournament $name on Kuzu Help.';
  static const requestAgreed = 'Agreed. The time is held on your ground, and the organizer has been told.';
  static const requestDeclined = 'Declined. The organizer has been told.';
  static const dailyFromTo = 'Each day';

  // A tournament's page
  static const overview = 'Overview';
  static const fixtures = 'Fixtures';
  static const tables = 'Tables';
  static const teams = 'Teams';
  static const stats = 'Stats';
  static const runTournament = 'Run this tournament';
  static const draftOnlyYou = "This is a draft: only you can see it. Publish it when it's ready.";
  static const draftYouAndGround = "This is a draft: only you and the ground's manager can see it.";
  static const tournamentCancelledNote = 'This tournament has been cancelled.';
  static const announcements = 'Announcements';
  static const howItsPlayed = "How it's played";
  static const formatLabel = 'Format';
  static const matchesLabel = 'Matches';
  static const dailyTimes = 'Each day';
  static const cardsLabel = 'Cards';
  static const fees = 'Fees';
  static const rules = 'Rules';
  static const termsAndConditions = 'Terms and conditions';
  static const documents = 'Documents';
  static const seasons = 'Seasons';
  static const seasonsHint = 'Past winners, results and stats';
  static const winners = 'Winners';
  static const entryFee = 'Entry fee';
  static String optionalFee(String name) => '$name (optional)';
  static const feeRequiredNote = "A team's place is confirmed once its fees are paid.";
  static const howToPay = 'How to pay';
  static const documentsOnPage = "The rules documents are on the tournament's page.";
  static const deleteAnnouncementTitle = 'Delete this announcement?';
  static const delete = 'Delete';

  static String formatSummary(Tournament t) => switch (t.format) {
        TournamentFormat.league => t.leagueRounds == 2 ? 'League, home and away' : 'League: everyone plays everyone once',
        TournamentFormat.knockout =>
          'Knockouts from the first round${t.thirdPlaceMatch ? ', with a third-place match' : ''}',
        _ => '${groupsCount(t.groupCount)}, the top ${t.advancePerGroup} of each into knockouts'
            '${t.thirdPlaceMatch ? ', with a third-place match' : ''}',
      };

  static String matchLengthSummary(Tournament t) => [
        '2 × ${t.halfMinutes} min${t.halfTimeMinutes > 0 ? ', ${t.halfTimeMinutes} min half-time' : ''}',
        if (t.hasKnockouts)
          t.extraTimeMinutes > 0
              ? 'level knockouts: 2 × ${t.extraTimeMinutes} min extra time, then penalties'
              : 'level knockouts go to penalties',
      ].join('; ');

  static String teamsSummary(Tournament t) => 'Up to ${t.maxTeams} teams, squads of ${t.squadMin} to ${t.squadMax} players';

  static String disciplineSummary(Tournament t) => [
        t.redCardBan == 0
            ? 'No ban for a red card'
            : 'A red card misses the next ${t.redCardBan == 1 ? 'match' : '${t.redCardBan} matches'}',
        if (t.yellowCardLimit > 0) 'every ${t.yellowCardLimit} yellow cards miss a match',
      ].join('; ');

  /// '9 am', '9:30 am', midnight '12 am': [minute] minutes after midnight.
  static String minuteOfDay(int minute) {
    final m = minute % 60;
    final h = minute ~/ 60;
    if (m == 0) return hourLabel(h);
    final h12 = h % 12 == 0 ? 12 : h % 12;
    return '$h12:${m.toString().padLeft(2, '0')} ${h % 24 < 12 ? 'am' : 'pm'}';
  }

  /// A kick-off in Bhutan time: '9:30 am'.
  static String clockTime(DateTime time) {
    final t = BhutanTime.of(time);
    return minuteOfDay(t.hour * 60 + t.minute);
  }

  /// 'Sat 7 Nov, 9:30 am'.
  static String matchDayTime(DateTime time) => '${dayLabel(BhutanTime.dayOf(time))}, ${clockTime(time)}';

  // Registration, on its page
  static String registrationOpenUntil(DateTime closes) =>
      'Registration open until ${dayLabel(BhutanTime.dayOf(closes.subtract(const Duration(seconds: 1))))}';
  static String registrationOpensOn(DateTime opens) => 'Registration opens on ${dayLabel(BhutanTime.dayOf(opens))}';
  static const registrationClosed = 'Registration is closed';
  static String placesTaken(int taken, int places) => '$taken of $places places taken';
  static String entryFeeLine(int nu) => 'Entry ${PriceUtils.nu(nu)}';
  static const freeEntry = 'Free to enter';
  static const registerTeam = 'Register a team';
  static const registerForWaitlist = 'Register for the waiting list';
  static String yourTeam(String name) => 'Your team: $name';
  static String paidOf(int paid, int due) => 'Paid ${PriceUtils.nu(paid)} of ${PriceUtils.nu(due)}';

  static String teamStatusLabel(String status, {bool awaitsPayment = false}) => switch (status) {
        TeamStatus.approved when awaitsPayment => 'Approved: waiting for payment',
        TeamStatus.approved => 'Confirmed',
        TeamStatus.waitlisted => 'On the waiting list',
        TeamStatus.rejected => 'Not accepted',
        TeamStatus.withdrawn => 'Withdrawn',
        _ => 'Waiting for an answer',
      };

  // Fixtures, tables, teams and stats
  static const noFixturesYet = 'The fixtures show here once the organiser publishes them.';
  static const timeToBeConfirmed = 'Time to be confirmed';
  static const leagueTable = 'League table';
  static const knockouts = 'Knockouts';
  static const noTablesYet = 'The tables show here once the fixtures are out.';
  static const noTeamsYet = 'Confirmed teams show here.';
  static const noStatsYet = 'Stats show here once matches have been played.';
  static const matchesPlayed = 'Matches played';
  static const goals = 'Goals';
  static const topScorers = 'Top scorers';
  static const noScorersYet = 'No scorers yet';
  static const fairPlay = 'Fair play';
  static const fairPlayHint = 'Points taken off for cards: −1 for a yellow, −3 for a red. Closest to 0 is fairest.';

  /// A team's fair-play score: its card points, taken off ('−4 pts', '0 pts').
  static String fairPlayScore(int cardPoints) => switch (cardPoints) {
        0 => '0 pts',
        1 => '−1 pt',
        _ => '−$cardPoints pts',
      };
  static String cardCount(int yellows, int reds) => yellows == 0 && reds == 0
      ? 'No cards'
      : [if (yellows > 0) '$yellows yellow', if (reds > 0) '$reds red'].join(', ');
  static String goalsCount(int n) => n == 1 ? '1 goal' : '$n goals';
  static const unknownTeam = 'Unknown team';
  static const toBeDecided = 'To be decided';
  static String groupName(String name) => 'Group $name';
  static String matchday(int round) => 'Matchday $round';
  static const thirdPlaceMatch = 'Third-place match';
  static String matchNumber(int number) => 'Match $number';
  static const postponed = 'Postponed';
  static const versus = 'v';
  static const fullTime = 'Full time';
  static const daysLabel = 'Days';
  static const allDays = 'All days';
  static const goalsPerMatch = 'Goals a match';
  static const afterExtraTimeShort = 'After extra time';
  static String penaltiesShort(int home, int away) => 'Pens $home–$away';
  static String sideResult(SideResult result) => switch (result) {
        SideResult.won => 'Won',
        SideResult.lost => 'Lost',
        SideResult.drawn => 'Draw',
      };
  static const tbc = 'Time TBC';
  static const registerNow = 'Register';
  static const changeTime = 'Change day or time';
  static String goesThrough(int n) => n == 1 ? 'The top team goes through' : 'The top $n go through';
  static const tableHeadings = ['P', 'W', 'D', 'L', 'GD', 'Pts'];
  static const tiedNote = '* Level on everything: the organiser decides this place, e.g. by drawing lots.';

  /// 'Winner Group A', 'Runner-up Group B', '3rd Group C'.
  static String groupPlaceLabel(int place, String group) => switch (place) {
        1 => 'Winner Group $group',
        2 => 'Runner-up Group $group',
        3 => '3rd Group $group',
        _ => '${place}th Group $group',
      };

  static String matchOutcomeLabel(int matchNumber, {required bool winner}) =>
      winner ? 'Winner of match $matchNumber' : 'Loser of match $matchNumber';

  /// A knockout round by how far it is from the final: 0 the final.
  static String knockoutRound(int fromFinal) => switch (fromFinal) {
        <= 0 => 'Final',
        1 => 'Semi-finals',
        2 => 'Quarter-finals',
        _ => 'Round of ${2 << fromFinal}',
      };

  static String awardLabel(String kind, {String? title}) => switch (kind) {
        AwardKind.champion => 'Champions',
        AwardKind.runnerUp => 'Runners-up',
        AwardKind.thirdPlace => 'Third place',
        AwardKind.topScorer => 'Top scorer',
        AwardKind.bestPlayer => 'Best player',
        AwardKind.bestGoalkeeper => 'Best goalkeeper',
        AwardKind.fairPlay => 'Fair play',
        _ => (title ?? '').trim().isEmpty ? 'Award' : title!.trim(),
      };

  /// 'Karma Dorji (Druk Stars) · 7 goals', or the team alone.
  static String awardWinner({String? team, String? player, String? note}) => [
        if ((player ?? '').trim().isNotEmpty) team == null ? player!.trim() : '${player!.trim()} ($team)' else team ?? '',
        if ((note ?? '').trim().isNotEmpty) note!.trim(),
      ].where((s) => s.isNotEmpty).join(' · ');

  // A team's page
  static const teamNotFound = "This team isn't available.";
  static const suspended = 'Suspended';
  static String suspensionLine(String name, int matchNumber, {required bool forRed}) =>
      '$name misses match $matchNumber (${forRed ? 'sent off' : 'yellow cards'})';
  static String squadCount(int n) => 'Squad ($n)';
  static String playerCount(int n) => n == 1 ? '1 player' : '$n players';
  static const noSquadYet = 'No players listed yet.';
  static const goalkeeperShort = 'GK';
  static const entry = 'Entry';
  static const organiserSays = "The organiser's message";
  static const entryWaitingHint =
      "The organiser will approve your entry or put it on the waiting list. We'll let you know.";
  static const captain = 'Captain';
  static const registeredLabel = 'Registered';
  static const addedByOrganiser = 'Added by the organiser';
  static const feeLabel = 'Fees';
  static String paymentStateLabel(TeamPaymentState state) => switch (state) {
        TeamPaymentState.noFee => 'Nothing to pay',
        TeamPaymentState.pending => 'Not paid yet',
        TeamPaymentState.partial => 'Part paid',
        TeamPaymentState.paid => 'Paid',
      };
  static const removePayment = 'Remove payment';
  static const removePaymentTitle = 'Remove this payment?';
  static const answerEntry = 'Answer this entry';
  static const callCaptain = 'Call the captain';
  static const whatsappCaptain = 'WhatsApp the captain';
  static const changeJournalNumber = 'Change the journal number';
  static const editEntry = 'Edit entry';
  static const withdraw = 'Withdraw from the tournament';
  static const withdrawTitle = 'Withdraw your team?';
  static const withdrawMessage = "Your place is given up and the organiser is told. This can't be undone.";
  static const withdrawn = 'Your team has withdrawn.';
  static const paymentReferenceSaved = 'Saved. The organiser will check your payment.';
  static String tournamentFull(int teams) =>
      'The tournament has all its $teams teams. Put this one on the waiting list, or allow more teams.';
  static const teamNameTaken = 'Another team in this tournament has this name.';
  static const noteToTeamTitle = 'A message for the team (optional)';
  static const noteToTeamHint = 'e.g. Welcome! Please pay the entry fee by Friday.';
  static String teamStatusAction(String status) => switch (status) {
        TeamStatus.approved => 'Approve',
        TeamStatus.waitlisted => 'Put on the waiting list',
        TeamStatus.rejected => 'Reject',
        TeamStatus.withdrawn => 'Mark as withdrawn',
        _ => 'Back to waiting',
      };
  static String teamStatusHint(String status) => switch (status) {
        TeamStatus.approved => 'The team is in (once it has paid, if fees come first).',
        TeamStatus.waitlisted => 'It gets a place if another team drops out.',
        TeamStatus.rejected => "The team is told it isn't in.",
        TeamStatus.withdrawn => 'The team pulled out.',
        _ => 'Decide later.',
      };
  static String teamStatusSaved(String status) => '${switch (status) {
        TeamStatus.approved => 'Approved',
        TeamStatus.waitlisted => 'On the waiting list',
        TeamStatus.rejected => 'Rejected',
        TeamStatus.withdrawn => 'Withdrawn',
        _ => 'Back to waiting',
      }}. The team has been told.';
  static String recordPaymentFor(String team) => 'Record a payment: $team';
  static const amount = 'Amount';
  static const noteOptional = 'Note (optional)';
  static const teamPaymentRecorded = 'Payment recorded. The team has been told.';
  static String paymentUpTo(int nu) => 'Up to ${PriceUtils.nu(nu)}, what the team still owes';
  static String paymentTooMuch(int nu) =>
      'The team owes ${PriceUtils.nu(nu)}. For anything more, tick the extra it is paying for.';
  static const paymentNothingOwed = 'The team has paid everything it owes. Tick an extra it is paying for.';
  static const payingForExtras = 'Paying for an extra too?';
  static const payingForExtrasHint = 'Ticked extras are added to what the team owes.';
  static String extraFeeChip(String name, int nu) => '$name · ${PriceUtils.nu(nu)}';
  static const changeTeamLogo = 'Change the team logo';
  static const teamLogoSaved = 'Team logo saved.';
  static const wonLabel = 'Won';
  static const goalsFor = 'Goals for';
  static const tournamentStatusTitle = 'Tournament status';

  // A match's page
  static const matchNotFound = "This match isn't available.";
  static const clearResultTitle = 'Take this result back?';
  static const clearResultMessage =
      'The match goes back to not played, without its goals and cards. Knockout places it decided are emptied.';
  static const clearResult = 'Take the result back';
  static const resultCleared = 'Result taken back.';
  static String afterExtraTime({required bool extraTime, int? homePens, int? awayPens}) => [
        if (extraTime) 'After extra time',
        if (homePens != null && awayPens != null) 'Penalties $homePens–$awayPens',
      ].join(' · ');
  static const officials = 'Officials';
  static const notesLabel = 'Notes';
  static const suspendedForThisMatch = 'Suspended for this match:';
  static const goalsAndCards = 'Goals and cards';
  static const unknownPlayer = 'Player not named';
  static String eventKindLabel(String kind) => switch (kind) {
        MatchEventKind.penaltyGoal => 'Penalty goal',
        MatchEventKind.ownGoal => 'Own goal',
        MatchEventKind.yellow => 'Yellow card',
        MatchEventKind.secondYellow => 'Second yellow',
        MatchEventKind.red => 'Red card',
        _ => 'Goal',
      };
  static String officialRoleLabel(String role) => switch (role) {
        OfficialRole.referee => 'Referee',
        OfficialRole.assistantReferee => 'Assistant referee',
        OfficialRole.fourthOfficial => 'Fourth official',
        OfficialRole.matchCommissioner => 'Match commissioner',
        _ => 'Official',
      };
  static const runMatch = 'Run this match';
  static const editResult = 'Change the result';
  static const enterResult = 'Enter the result';
  static String resultAfterKickOff(DateTime start) =>
      'The result can be entered once the match kicks off: ${matchDayTime(start)}.';
  static const resultNeedsTime = 'Give the match a day and time first: its result can be entered once it kicks off.';
  static const resultBeforeKickOff = "This match hasn't kicked off yet, so its result can't be entered.";
  static const teamsNotKnownYet = "The teams aren't known yet: they're filled in as the earlier matches finish.";
  static const moveMatch = 'Move or postpone';
  static const swapMatch = 'Swap with another match';
  static const matchesSwapped = 'Matches swapped. Their teams have been told.';
  static const chooseTeams = 'Choose the teams';
  static const assignOfficials = 'Officials for this match';
  static const matchPostponed = 'Match postponed. Its teams have been told.';
  static const matchMoved = 'Match moved. Its teams have been told.';
  static String moveMatchTitle(int number) => 'Change match $number';
  static const anotherDay = 'Another day…';
  static String endsAt(String time) => 'Ends at $time, with half-time (and room for extra time in a knockout).';
  static const warningsCanSave = 'You can still save it.';
  // A match moved by hand: what's wrong with its new time (MatchMoveCheck).
  static String groundTaken(int match) => 'Match $match is on this ground then.';
  static String teamBusy(String team, int match) => '$team plays match $match then.';
  static String bookingClash(DateTime start, DateTime end) =>
      'A booking already has this ground ${bookingTime(start, end)}.';
  static String shortBreak(int match, int minutes, int breakMinutes) =>
      'Only $minutes min between this and match $match on the ground (the break set is $breakMinutes min).';
  static String shortRest(String team, int match, int minutes, int restMinutes) =>
      '$team would rest only $minutes min around match $match (the rest set is $restMinutes min).';
  static String outsideHours(int dayStart, int dayEnd) =>
      "Outside the day's playing hours (${minuteOfDay(dayStart)} – ${minuteOfDay(dayEnd)}).";
  static const outsideDays = "Not one of the tournament's days.";
  static String beforeMatchDone(int match) => "Match $match, which its teams come from, isn't over by then.";
  static String beforeGroupDone(String group) => "${groupName(group)} isn't over by then, so its teams aren't known.";
  static String laterRoundFirst(int match) => 'Match $match, which takes a team from this one, starts before it ends.';
  static const inThePast = 'This time has already passed.';
  static const day = 'Day';
  static String kickOffAt(int hour, int minute) => 'Kick-off: ${minuteOfDay(hour * 60 + minute)}';
  static const ground = 'Ground';
  static const moveMatchSave = 'Move the match';
  static const postponeNoTime = 'Postpone: no time yet';
  static String swapWithTitle(int number) => 'Swap match $number with…';
  static const swapHint = 'They change grounds and kick-off times.';
  static const sameTeamTwice = 'Choose two different teams.';
  static const chooseTeamsHint =
      'When nothing separates two teams in a group, choose who goes through (e.g. after drawing lots).';
  static const noOfficialsYet = 'Add officials first, from Running the tournament → Officials.';

  // A match's result
  static const matchResult = 'Result';
  static const penaltiesNeeded = 'A knockout match needs a winner: enter the penalty shootout.';
  static const resultSaved = 'Result saved. The tables and the next round are up to date.';
  static const oneLess = 'One less';
  static const oneMore = 'One more';
  static const wentToExtraTime = 'Went to extra time';
  static const wentToExtraTimeHint = 'The score includes extra time.';
  static const penaltiesHint = 'Level after the match: enter the penalty shootout.';
  static String penaltiesFor(String team) => 'Penalties: $team';
  static const goalsAndCardsHint =
      'Optional: who scored and who was booked. Suspensions and the top scorers come from these.';
  static String scorersDontAddUp(int home, int away) =>
      'The scorers listed add up to $home–$away; the rest of the score has no scorer listed.';
  static String goalsMoreThanScore(int home, int away) =>
      'The goals listed add up to $home–$away. The score can\'t be less: take a goal off the list instead.';
  static String goalsListed(int n) => n == 1 ? '1 goal listed' : '$n goals listed';
  static const matchNotes = 'Notes (optional)';
  static const matchNotesHint = 'e.g. Played under protest';
  static const saveResult = 'Save the result';
  static const choosePlayer = 'Choose the player, or type a name.';
  static const ownGoalHint = 'Choose the team of the player who scored it: it counts for the other team.';
  static const player = 'Player';
  static const someoneElse = 'Someone else';
  static const playerName = "Player's name";
  static const minuteOptional = 'Minute (optional)';
  static const add = 'Add';

  // Registering a team
  static String alreadyRegistered(String team) => "You've registered $team for this tournament.";
  static const alreadyRegisteredShort = "You've already registered a team for this tournament.";
  static const seeYourTeam = 'See your team';
  static const logInToRegisterNote =
      'Teams register with a free Kuzu Help account, so you hear when your team is approved and when it plays.';
  static const createAccountToRegister = 'Create a free account to register';
  static const addGroundsToRegister =
      'Tournaments are part of sports grounds. Add them to this account to register a team.';
  static String squadSize(int min, int max, int count) =>
      'Add $min to $max players: ${count == 1 ? '1 is' : '$count are'} filled in.';
  static const acceptTermsFirst = 'Please accept the terms and conditions.';
  static const teamAdded = 'Team added.';
  static const registrationSent = "Registration sent. We'll let you know when the organiser answers.";
  static const entrySaved = 'Entry saved.';
  static const registerHint =
      'Fill in your team. The organiser approves each entry; you hear by notification and email.';
  static const teamLogo = 'Team logo (optional)';
  static const teamLogoHint = 'A square picture works best';
  static const tournamentTeamName = 'Team name';
  static const enterTeamName = "Please enter the team's name (at least 2 letters)";
  static const enterCaptainName = "Please enter the captain's name";
  static const captainName = "Captain's name";
  static const captainPhone = "Captain's phone";
  static const captainEmail = "Captain's email";
  static const captainEmailHint = 'News about the entry and the fixtures goes here too';
  static String squadOf(int min, int max) => 'Squad: $min to $max players';
  static const shirtNumberShort = 'No.';
  static String playerNumbered(int n) => 'Player $n';
  static const goalkeeper = 'Goalkeeper';
  static const addPlayer = 'Add a player';
  static const journalNumberLater = 'If you have paid already; you can add it later';
  static const acceptTerms = 'I accept the terms and conditions and the rules';
  static const addTeam = 'Add a team';
  static const sendRegistration = 'Send registration';

  // Setting up a tournament
  static const newTournament = 'New tournament';
  static const editTournament = 'Edit tournament';
  static const createTournament = 'Create tournament';
  static const tournamentCreated = "Tournament created as a draft. Publish it when it's ready.";
  static const tournamentSaved = 'Tournament saved.';
  static const chooseAGround = 'Choose at least one ground to play on.';
  static const feeNameNeeded = 'Please say what this fee is for';
  static const feeAmountNeeded = 'Please enter the amount';
  static const endBeforeStart = 'The last day is before the first.';
  static const tooManyDays = 'A tournament is at most 61 days.';
  static const dayEndsBeforeStart = "The day's last whistle is before its first kick-off.";
  static const registrationClosesBeforeOpening = 'Registration closes before it opens.';
  static const clear = 'Clear';
  static String minutesLabel(int minutes) => minutes == 0 ? 'None' : '$minutes min';
  static const banner = 'Banner';
  static const bannerHint = 'A wide picture for the top of its page';
  static const logo = 'Logo';
  static const logoHint = 'A square picture for lists';
  static const tournamentName = 'Tournament name';
  static const tournamentNameHint = 'e.g. Thimphu Futsal Cup';
  static const enterTournamentName = "Please enter the tournament's name (at least 2 letters)";
  static const tournamentAbout = 'About the tournament';
  static const tournamentAboutHint = 'Prizes, who can play, anything teams should know';
  static const everyYear = 'Played every year';
  static const everyYearHint = "Start next year's season with these settings; past seasons keep their winners.";
  static const seasonName = 'Season';
  static const seasonNameHint = 'e.g. 2026';
  static const firstDay = 'First day';
  static const lastDay = 'Last day';
  static const firstKickOff = 'First kick-off';
  static const lastWhistle = 'Last whistle';
  static String formatLabelOf(String format) => switch (format) {
        TournamentFormat.league => 'League',
        TournamentFormat.knockout => 'Knockouts',
        _ => 'Groups, then knockouts',
      };
  static String formatHint(String format) => switch (format) {
        TournamentFormat.league => 'Everyone plays everyone; the table decides the winner.',
        TournamentFormat.knockout => "Lose and you're out, from the first round. The top seeds get any byes.",
        _ => 'Teams play everyone in their group; the best of each group go into the knockouts.',
      };
  static const groupsLabel = 'Groups';
  static const goThroughLabel = 'Go through';
  static String topOfEachGroup(int n) => 'Top $n of each';
  static const legsLabel = 'Matches between two teams';
  static String legsOption(int legs) => legs == 2 ? 'Two: home and away' : 'One';
  static const thirdPlaceHint = 'The losing semi-finalists play for third place.';
  static const halfLength = 'Each half';
  static const halfTime = 'Half-time';
  static const breakBetween = 'Break between matches';
  static const teamRest = "A team's rest";
  static const extraTimeLabel = 'Extra time in knockouts';
  static String extraTimeOption(int minutes) =>
      minutes == 0 ? 'None: straight to penalties' : '2 × $minutes min, then penalties';
  static String matchSlotNote(int matchMinutes, int breakMinutes) =>
      'Each match takes $matchMinutes minutes, with $breakMinutes minutes before the next one on the same ground.';
  static const maxTeams = 'Most teams';
  static const squadMin = 'Smallest squad';
  static const squadMax = 'Largest squad';
  static const groundsLabel = 'Grounds';
  static const groundsHint = "Matches are played on these, and their time is blocked so players can't book it.";
  static const noGroundsToUse = 'No grounds to use yet.';
  static const registration = 'Registration';
  static const registrationOpens = 'Registration opens';
  static const whenPublished = "When it's published";
  static const registrationClosesAfter = 'Registration closes after';
  static const whenFirstDayStarts = 'When the first day starts';
  static const entryFeePerTeam = 'Entry fee per team';
  static const freeIfEmpty = 'Leave empty if free';
  static const feeName = "What it's for";
  static const optionalFeeSwitch = 'Optional: teams choose it';
  static const addFee = 'Add another fee';
  static const feeRequiredSwitch = "Confirm teams once they've paid";
  static const feeRequiredHint = 'An approved team is only in once its fees are paid.';
  static const rulesAndTerms = 'Rules and terms';
  static const rulesHint = 'How matches are played: squads, substitutions, kit…';
  static const termsHint = 'What teams agree to when they register';
  static const documentsLater = 'Add rules documents (PDF, photos, links) from Running the tournament, once it is saved.';
  static const yellowLimit = 'Yellow cards for a ban';
  static String yellowLimitOption(int n) => n == 0 ? 'No ban' : 'Every $n';
  static const redBan = 'A red card misses';
  static String redBanOption(int n) => n == 0 ? 'No ban' : (n == 1 ? '1 match' : '$n matches');

  // Running a tournament
  static const publishTitle = 'Publish this tournament?';
  static const publishMessage = 'Everyone can see it, and teams can register from its page on the dates you set.';
  static const publish = 'Publish';
  static const reopenTitle = 'Reopen this tournament?';
  static const reopenMessage = "You can change its results and winners again; the teams aren't told.";
  static const reopen = 'Reopen';
  static const finishTitle = 'Finish the tournament?';
  static const finishMessage = 'The teams are told who won. Its results and winners stay on its page and in its seasons.';
  static const finishNoWinnerMessage =
      'No champion is declared yet: declare the winners first (Winners and awards), so the teams hear who won.';
  static const finish = 'Finish the tournament';
  static String finishAfterResults(int played, int total) =>
      'It can be finished once every match has its result: $played of $total so far.';
  static const finishNeedsResults = 'Every match needs its result before the tournament can be finished.';
  static const cancelTitle = 'Cancel this tournament?';
  static const cancelMessage =
      'Every team that registered is told, and the time it blocked on your grounds is free again.';
  static const cancelTournament = 'Cancel the tournament';
  static const unpublishTitle = 'Back to a draft?';
  static const unpublishMessage = 'Only you will see it, until you publish it again.';
  static const unpublish = 'Back to a draft';
  static const subscriptionEndedPublish =
      "This ground's subscription has ended, so tournaments can't be published until the next month is paid.";
  static const deleteDraftTitle = 'Delete this draft?';
  static const deleteDraftMessage = "It's gone for good.";
  static const deleteDraft = 'Delete the draft';
  static const draftDeleted = 'Draft deleted.';
  static const teamsConfirmed = 'Teams';
  static const stillOwed = 'Still owed';
  static const teamsAndEntries = 'Teams and entries';
  static String entriesWaiting(int n) =>
      n == 0 ? 'None waiting for an answer' : (n == 1 ? '1 waiting for an answer' : '$n waiting for an answer');
  static const groupsAndDraw = 'Groups and draw';
  static const notDrawnYet = 'Not drawn yet';
  static String groupsCount(int n) => n == 1 ? '1 group' : '$n groups';
  static const fixturesAndResults = 'Fixtures and results';
  static const fixturesNotMadeYet = 'Not made yet';
  static String matchesCount(int n) => n == 1 ? '1 match' : '$n matches';
  static const winnersAndAwards = 'Winners and awards';
  static const notDeclaredYet = 'Not declared yet';
  static String awardsCount(int n) => n == 1 ? '1 award' : '$n awards';
  static String officialsCount(int n) => n == 0 ? 'None yet' : (n == 1 ? '1 official' : '$n officials');
  static const post = 'Post';
  static const noAnnouncementsYet = 'Nothing posted yet. Every team that registered hears each announcement.';
  static String announcementsCount(int n) => n == 1 ? '1 posted' : '$n posted';
  static const noTournamentDocuments = 'No documents yet: add the rules as a PDF, photos or a link.';
  static const removeDocumentTitle = 'Remove this document?';
  static const export = 'Export';
  static const exportHint = 'Fixtures, tables and a report as PDF, or everything in Excel';
  static const seePublicPage = 'See its page';
  static const nextSeason = 'Next season';
  static const nextSeasonHint = "Start next year's tournament with these settings";
  static const postAnnouncement = 'Post an announcement';
  static const announcementHint = "It shows on the tournament's page, and every team that registered hears it.";
  static const announcementTitle = 'Title';
  static const announcementBody = 'Message (optional)';
  static const announcementTitleNeeded = 'Give it a title.';
  static const announcementPosted = 'Posted. The teams have been told.';
  static const addDocument = 'Add a document';
  static const pdf = 'PDF';
  static const photo = 'Photo';
  static const link = 'Link';
  static const documentTitle = 'Title';
  static const documentTitleHint = 'e.g. Tournament rules';
  static const documentTitleNeeded = 'Give it a title.';
  static const linkNeeded = 'Paste a link starting with https://';
  static const chooseFileFirst = 'Choose the file first.';
  static const choosePdf = 'Choose a PDF';
  static const choosePhoto = 'Choose a photo';
  static const photoChosen = 'Photo chosen';
  static const fileTooBig = 'Files can be up to 10 MB.';
  static const excelWorkbook = 'Excel workbook';
  static const exportFixturesHint = 'Every match, by day (PDF)';
  static const exportTablesHint = 'Group and league tables (PDF)';
  static const exportReportHint = 'Winners, tables, results, scorers, cards and payments (PDF)';
  static const exportExcelHint = 'Fixtures, tables, teams, scorers and cards, a sheet each';
  static const tournamentReport = 'Report';
  static const nextSeasonExplained = 'A new draft with the same settings, grounds, fees, officials and documents. '
      'Teams register again. This season stays as it is, with its winners.';
  static const startNextSeason = 'Start the next season';

  // Entries, groups and the draw
  static String entriesFilter(String status, int n) => '${switch (status) {
        TeamStatus.pending => 'Waiting',
        TeamStatus.approved => 'Approved',
        TeamStatus.waitlisted => 'Waiting list',
        _ => 'Rejected or withdrawn',
      }} ($n)';
  static const noEntriesHere = 'No entries here.';
  static const drawAgainTitle = 'Draw again?';
  static const drawAgainMessage = 'The groups are drawn again from scratch. Seeds stay.';
  static const drawGroups = 'Draw the groups';
  static const drawAgain = 'Draw again';
  static String seedLabel(int seed) => 'Seed $seed';
  static String groupsHint(int groups, int goThrough) =>
      '${groupsCount(groups)}; the top $goThrough of each go through. Seeded teams go one per group, the rest at '
      'random. Tap a team to seed it or move it.';
  static String unpaidNotInDraw(int n) => n == 1
      ? "1 approved team hasn't paid yet, so it's not in the draw until it does."
      : "$n approved teams haven't paid yet, so they're not in the draw until they do.";
  static const groupsLocked = "Group results are in, so the groups can't change.";
  static const needTwoTeams = 'At least two confirmed teams are needed.';
  static const emptyGroup = 'No teams';
  static const notInAGroup = 'Not in a group';
  static const seedsBeforeDraw = "Seed the strongest teams before the draw, so they're kept apart (optional):";
  static const saveGroups = 'Save the groups';
  static const groupsSaved = 'Groups saved.';
  static const groupsSavedRemake = 'Groups saved. Plan the fixtures again, so they follow the new groups.';
  static const seed = 'Seed';
  static const seedHint = 'Seeded teams are kept apart in the draw';
  static const noSeed = 'Not seeded';
  static const groupLabel = 'Group';
  static const done = 'Done';

  // Fixtures
  static const publishBeforeFixtures = 'Publish the tournament first.';
  static const drawGroupsFirst = 'Draw the groups first.';
  static const groupNeedsTwo = 'Every group needs at least two teams.';
  static const publishFixturesTitle = 'Publish these fixtures?';
  static const publishFixturesMessage =
      "The teams are told, and the time is blocked on your grounds so players can't book it.";
  static const publishFixtures = 'Publish the fixtures';
  static String fixturesPublished(int n) => 'Fixtures published: ${matchesCount(n)}. The teams have been told.';
  static String planFixturesHint(int matchMinutes, int breakMinutes, int restMinutes) =>
      "Plan every match at once: each gets a ground and kick-off on your days, around what's booked already, "
      'with $breakMinutes minutes between matches and $restMinutes minutes of rest for teams. '
      'You look it over before publishing.';
  static const fixturesLockedHint = 'Results are in, so the fixtures stay. Move or swap matches from their pages.';
  static const fixturesSavedHint = "Published. Change a match's day, time or ground with its calendar button (its "
      'teams are told), swap matches from their pages, or plan them all again.';
  static const planEditHint = "Tap a match to change its day, time or ground. Nothing reaches the teams until you publish.";
  static String publishUntimed(int n) => "${n == 1 ? '1 match has' : '$n matches have'} no time yet: "
      "${n == 1 ? 'it shows' : 'they show'} as 'Time to be confirmed' until you set one. The rest are published "
      'and the teams told.';
  static const fixturesStale = 'The groups changed since these fixtures were made: plan them again.';
  static const planFixtures = 'Plan the fixtures';
  static const planAgain = 'Plan them again';
  static String planSummary(int matches, int days) =>
      '${matchesCount(matches)} over ${days == 1 ? '1 day' : '$days days'}. Look them over, then publish.';
  static String planDoesntFit(int n) => "${n == 1 ? "1 match doesn't" : "$n matches don't"} fit in the days and "
      'times set. Tap ${n == 1 ? 'it' : 'them'} to set a time by hand, or plan again after adding a day or a ground, '
      'shortening the matches or breaks, or starting earlier.';
  static const discardPlan = 'Discard this plan';

  // Winners and awards
  static const awardsHint = 'Filled in from the results: check each one and change any you like, then save. '
      'Finishing the tournament tells the teams who won.';
  static const fillInFromResults = 'Fill in from the results';
  // Locked until every match has its result (KH426).
  static const awardsLockedTitle = 'Declared once every match is played';
  static String awardsLockedBody(int total) => total == 0
      ? 'Winners and awards are worked out from the results. Make the fixtures and enter every result first.'
      : 'Winners and awards are worked out from the results, so they open once every match has one.';
  static String playedOf(int played, int total) => '$played of $total matches played';
  static const awardsAfterLastMatch = 'Once every match is played';
  static const awardsNeedResults = 'Every match needs its result before the winners can be declared.';
  // What the results suggest for each award, and why.
  static const suggested = 'Suggested';
  static const podiumPreview = 'How the winners will show';
  static const podiumPreviewHint = 'Everyone sees this on the tournament page once saved.';
  static String fromResults(String reason) => 'From the results: $reason';
  static String suggestedChoice(String name, String reason) => 'Suggested: $name, $reason';
  static const use = 'Use';
  static String wonFinal(String score) => 'won the final $score';
  static String lostFinal(String score) => 'lost the final $score';
  static String wonThirdPlace(String score) => 'won the third-place match $score';
  static String leaguePlace(int place, int points, {bool tied = false}) =>
      '${ordinal(place)} in the league, $points pts${tied ? ' (level on everything with another team)' : ''}';
  static String topScorerReason(int goals, {int level = 0}) => '${goalsCount(goals)}'
      '${level == 0 ? '' : level == 1 ? ', level with 1 other player' : ', level with $level other players'}';
  static String thirdByRecord(int points, int goalDifference, {required bool semiFinals, bool level = false}) =>
      '${semiFinals ? 'best record of the semi-finals\' losers' : 'best record of the teams not in the final'} '
      '($points pts, ${goalDifference > 0 ? '+$goalDifference' : goalDifference < 0 ? '−${-goalDifference}' : '0'} goal difference)'
      '${level ? ', level on everything with another team' : ''}';
  static String bestPlayerReason(String place, int goals) =>
      'top scorer of the ${place == AwardKind.champion ? 'champions' : 'runners-up'}, ${goalsCount(goals)}';
  static String goalkeeperReason(int conceded, int played, int cleanSheets) =>
      'best defence, $conceded conceded in ${matchesCount(played)}'
      '${cleanSheets == 0 ? '' : cleanSheets == 1 ? ', 1 clean sheet' : ', $cleanSheets clean sheets'}';
  static String fairPlayReason(int points, {int level = 0}) => 'best fair-play score (${fairPlayScore(points)})'
      '${level == 0 ? '' : level == 1 ? ', level with 1 other team' : ', level with $level other teams'}';
  /// '2–1', or '1–1, 4–3 on penalties', from one team's side.
  static String scoreLine(int goalsFor, int goalsAgainst, {int? pensFor, int? pensAgainst}) =>
      pensFor == null || pensAgainst == null
          ? '$goalsFor–$goalsAgainst'
          : '$goalsFor–$goalsAgainst, $pensFor–$pensAgainst on penalties';
  static String ordinal(int n) => switch (n % 100) {
        11 || 12 || 13 => '${n}th',
        _ => switch (n % 10) { 1 => '${n}st', 2 => '${n}nd', 3 => '${n}rd', _ => '${n}th' },
      };
  // Champions, runners-up and third are three different teams.
  static String alreadyChosenAs(String kind) => 'Already chosen as ${awardLabel(kind).toLowerCase()}';
  static const onePlacePerTeam = 'A team can take only one place: champions, runners-up or third.';
  static const individualAwards = 'Individual awards';
  static const topScorerNote = 'Note';
  static const topScorerNoteHint = 'e.g. 7 goals';
  static const otherAwards = 'Other awards';
  static const otherAwardsHint = 'e.g. Best fans, Young player';
  static const awardTitle = 'Award';
  static const noTeam = 'No team';
  static const awardPerson = 'Player or person (optional)';
  static const addAward = 'Add an award';
  static const saveAwards = 'Save winners and awards';
  static const awardsSaved = 'Saved.';
  static const awardsSavedFinishNext = 'Saved. Finish the tournament from Running it, so the teams hear who won.';
  static const notDeclared = 'Not declared';

  // Officials
  static const officialsHint = "Referees and other officials. Choose each match's officials on its page.";
  static const officialNameNeeded = "Please enter the official's name";
  static const officialRole = 'Role';
  static const addOfficial = 'Add an official';
  static const saveOfficials = 'Save officials';
  static const officialsSaved = 'Officials saved.';

  // Exports (PDF and Excel)
  static const matchShort = 'No.';
  static const kickOff = 'Kick-off';
  static const roundLabel = 'Round';
  static const home = 'Home';
  static const score = 'Score';
  static const away = 'Away';
  static const pensShort = 'pens';
  static const aetShort = 'aet';
  static const positionShort = 'Pos';
  static const pointsHeading = 'Pts';
  static const statusLabel = 'Status';
  static const playersHeading = 'Players';
  static const feeDue = 'Due (Nu.)';
  static const feePaid = 'Paid (Nu.)';
  static const feeOwed = 'Owed (Nu.)';
  static const yellowCards = 'Yellow';
  static const redCards = 'Red';
  static const awardHeading = 'Award';
  static const winnerHeading = 'Winner';
  static const teamsAndPayments = 'Teams and payments';

  // D1 Settings and edit profile
  static const settings = 'Settings';
  static const account = 'Account';
  static const display = 'Display';
  static const adminTools = 'Admin tools';
  static const personalDetails = 'Personal details';
  static const location = 'Location';
  static const darkMode = 'Dark mode';
  static const darkModeHint = 'Dark colours, easier on the eyes at night.';
  /// The sun-or-moon button's tooltip: what a tap does.
  static String switchTheme({required bool toDark}) => toDark ? 'Switch to dark mode' : 'Switch to light mode';
  static String roleLabel(String role) => switch (role) {
        UserRole.worker => 'Worker',
        UserRole.admin => 'Admin',
        UserRole.groundManager => 'Ground manager',
        UserRole.player => 'Player',
        _ => 'Customer',
      };

  // One account, more than one service (UserRole.addable)
  /// The service a role is for.
  static String serviceLabel(String role) => role == UserRole.player ? 'Sports grounds' : 'Home services';
  static String addingToAccount(String role) => 'This email already has a Kuzu Help account. Enter the code to '
      'log in: ${serviceLabel(role).toLowerCase()} are added to it, and you keep everything you have.';
  static String addService(String role) => 'Use this account for ${serviceLabel(role).toLowerCase()}';
  static String serviceAdded(String role) => '${serviceLabel(role)} added to your account.';
  static const addGroundsNote = 'Sports grounds are a separate service from home services. Add them to this '
      'account to book: same log-in, and you keep everything you have.';
  static const myServices = 'My services';
  static const stopOfferingServices = 'Stop offering services';
  static const stopOfferingServicesMessage = "Customers won't see your worker profile. "
      'To offer your services later, ask our team to add it to your account.';
  static const onlyWantToFindWorkers = 'I only want to find workers';
  static const logoutConfirm = 'Log out of Kuzu Help?';
  static const cancel = 'Cancel';
  static const continueLabel = 'Continue';
  static const emailCantChange = "Used to log in. It can't be changed here.";
  static const profileSaved = 'Your profile is saved';
  static const deleteAccount = 'Delete account';
  static const deleteAccountHint = 'Remove your account and details for good';
  static const deleteAccountTitle = 'Delete your account?';
  static const deleteAccountMessage =
      'Your profile, photo, reviews and reports are deleted for good. If you offer services, '
      "your worker profile and documents are deleted too. This can't be undone.";
  static const deleteForGood = 'Delete for good';
  static const accountDeleted = 'Your account is deleted.';
  static const accountDeletionNotSetUp =
      'Deleting accounts is not set up yet: deploy supabase/functions/delete-account in Supabase.';

  // Sharing: a ground, a tournament or a match that needs an opponent, sent
  // on WhatsApp or anywhere; and a ground's poster with its QR code.
  static const share = 'Share';
  static const shareOnWhatsapp = 'WhatsApp';
  static const shareOnWhatsappHint = 'Send it to a chat or a group';
  static const copyMessage = 'Copy the message';
  static const copyMessageHint = 'Paste it anywhere: Facebook, Instagram, a text';
  static const moreApps = 'More apps';
  static const messageCopied = 'Copied. Paste it in any chat or post.';
  static const shareThisGround = 'Share this ground';
  static const shareMyGround = 'Share my ground';
  static const shareMyGame = 'Share my game';
  static const posterTitle = 'Poster with a QR code';
  static const posterHint = 'Print it for your ground: players scan it to see free times and book.';
  static const posterHeadline = 'Book this ground online';
  static const posterScan = 'Scan to see the free times and book in a minute';
  static String posterInApp(String venue) => 'Or find "$venue" in the Kuzu Help app';
  // A ground's page on the website, on a computer: open it on a phone with a QR code.
  static const bookOnPhone = 'Book on your phone';
  static const openOnPhone = 'Open on your phone';
  static String onPhoneHint(String venue, {required bool bookable}) => bookable
      ? "Scan it with your phone's camera: $venue opens in your phone's browser, ready to book."
      : "Scan it with your phone's camera: $venue opens in your phone's browser, to call or message it.";
  static String qrCodeOf(String what) => 'QR code: $what';
  static String posterFileName(String venue) => 'Kuzu Help poster - $venue.pdf';
  /// Where to get the app, when there's no website to link to.
  static String getTheApp(String googlePlay, String appStore) =>
      'Get the Kuzu Help app: Google Play $googlePlay · App Store $appStore';
  static String shareVenueMessage({required String venue, required String place, int? fromPriceNu, required String link}) =>
      'Book $venue${place.isEmpty ? '' : ' ($place)'} on Kuzu Help: see its free times and book in a minute'
      '${fromPriceNu == null ? '' : ', from ${PriceUtils.nu(fromPriceNu)} an hour'}.\n$link';
  static String shareTournamentMessage(
          {required String tournament, required String venue, required String dates, required String link}) =>
      'Register your team for $tournament at $venue ($dates) on Kuzu Help.\n$link';
  static String shareMatchMessage(
          {required String team, required String venue, required String when, required String link}) =>
      '$team needs an opponent at $venue, $when. Want to play? Tap "$willPlay" on Kuzu Help:\n$link';

  // Notifications (the bell on each home screen)
  static const notifications = 'Notifications';
  static const viewIt = 'View'; // on a new booking's alert, while the app is open
  static const markAllRead = 'Mark all as read';
  static const noNotifications = "Nothing yet. We'll let you know here when something happens.";

  /// Worded here from the type and data the database saves, so they can be translated.
  /// Push notifications use the same words from supabase/functions/send-push/index.ts:
  /// change both.
  static String notificationTitle(String type, Map<String, dynamic> data) {
    String text(String key, String fallback) {
      final value = (data[key] as String?)?.trim() ?? '';
      return value.isEmpty ? fallback : value;
    }

    final rating = data['rating'] as int? ?? 0;
    return switch (type) {
      NotificationTypes.welcome => 'Welcome to Kuzu Help!',
      NotificationTypes.newUser =>
        '${text('name', 'Someone')} joined as a ${roleLabel(text('role', UserRole.customer)).toLowerCase()}',
      NotificationTypes.workerSubmitted => '${text('name', 'A worker')} is waiting for approval',
      NotificationTypes.workerResubmitted => '${text('name', 'A worker')} asks to be checked again',
      NotificationTypes.reportNew => 'New report about ${text('worker_name', 'a worker')}',
      NotificationTypes.workerApproved => approvedTitle,
      NotificationTypes.workerRejected => rejectedTitle,
      NotificationTypes.reviewNew => 'A customer rated you ${starsLabel(rating)}',
      NotificationTypes.reviewUpdated => 'A customer changed their rating to ${starsLabel(rating)}',
      NotificationTypes.contact => 'A customer is getting in touch',
      NotificationTypes.reportUpdated => 'Update on your report about ${text('worker_name', 'a worker')}',
      NotificationTypes.accountDeactivated => deactivatedTitle,
      NotificationTypes.accountReactivated => 'Your account is active again',
      NotificationTypes.reviewReply => '${text('worker_name', 'The worker')} replied to your review',
      NotificationTypes.jobNew => 'New job request from ${text('customer_name', 'a customer')}',
      NotificationTypes.jobAccepted => '${text('worker_name', 'The worker')} accepted your job request',
      NotificationTypes.jobDeclined => "${text('worker_name', 'The worker')} can't take your job",
      NotificationTypes.jobCancelled => '${text('customer_name', 'The customer')} cancelled their job request',
      NotificationTypes.jobCompleted => data['by'] == 'worker'
          ? '${text('worker_name', 'The worker')} marked your job as done'
          : '${text('customer_name', 'The customer')} marked the job as done',
      NotificationTypes.venueAssigned => data['approved'] == true
          ? groundApproved(text('venue_name', 'Your ground'))
          : 'You now run ${text('venue_name', 'a ground')}',
      NotificationTypes.bookingNew => data['status'] == BookingStatus.confirmed
          ? '${text('customer_name', 'A customer')} booked ${text('ground_name', 'your ground')}'
          : 'New booking request from ${text('customer_name', 'a customer')}',
      NotificationTypes.bookingConfirmed => '${text('venue_name', 'The ground')} confirmed your booking',
      NotificationTypes.bookingRejected => "${text('venue_name', 'The ground')} can't take your booking",
      NotificationTypes.bookingCancelled => data['by'] == 'customer'
          ? '${text('customer_name', 'A customer')} cancelled their booking'
          : '${text('venue_name', 'The ground')} cancelled your booking',
      NotificationTypes.bookingExpired => "${text('venue_name', 'The ground')} didn't answer your request",
      NotificationTypes.bookingCompleted => 'How was ${text('venue_name', 'the ground')}?',
      NotificationTypes.venueReviewNew => 'A customer rated your ground ${starsLabel(rating)}',
      NotificationTypes.venueReviewUpdated =>
        'A customer changed their rating of your ground to ${starsLabel(rating)}',
      NotificationTypes.subscriptionUpdated => switch (data['kind']) {
          SubscriptionKind.paid => 'Payment received for ${text('venue_name', 'your ground')}',
          SubscriptionKind.free => 'More free time for ${text('venue_name', 'your ground')}',
          _ => 'Free trial for ${text('venue_name', 'your ground')}',
        },
      NotificationTypes.subscriptionShortened => 'Less free time for ${text('venue_name', 'your ground')}',
      NotificationTypes.subscriptionEnding =>
        "${text('venue_name', 'Your ground')}'s ${_subscriptionNoun(data['kind'])} ends soon",
      NotificationTypes.subscriptionEnded => '${text('venue_name', 'Your ground')} is hidden from players',
      NotificationTypes.subscriptionLapsed => "${text('venue_name', 'A ground')}'s subscription ended",
      NotificationTypes.subscriptionPaid => 'Payment recorded for ${text('venue_name', 'a ground')}',
      NotificationTypes.subscriptionDue => 'Payment due soon: ${text('venue_name', 'a ground')}',
      NotificationTypes.subscriptionClaim => saysPaid(text('venue_name', 'A ground')),
      NotificationTypes.subscriptionClaimRejected => 'Payment not confirmed: ${text('venue_name', 'your ground')}',
      NotificationTypes.subscriptionReminder => 'Reminder: pay for ${text('venue_name', 'your ground')}',
      NotificationTypes.tournamentRegistration =>
        '${text('team_name', 'A team')} registered for ${text('tournament_name', 'your tournament')}',
      NotificationTypes.tournamentTeamWithdrawn =>
        '${text('team_name', 'A team')} withdrew from ${text('tournament_name', 'your tournament')}',
      NotificationTypes.tournamentPaymentClaimed => '${text('team_name', 'A team')} says it has paid',
      NotificationTypes.tournamentTeamStatus => switch (data['status']) {
          TeamStatus.approved => "${text('team_name', 'Your team')} is in ${text('tournament_name', 'the tournament')}!",
          TeamStatus.waitlisted => "${text('team_name', 'Your team')} is on the waiting list",
          TeamStatus.rejected => "${text('team_name', 'Your team')} isn't in ${text('tournament_name', 'the tournament')}",
          TeamStatus.withdrawn =>
            "${text('team_name', 'Your team')} was withdrawn from ${text('tournament_name', 'the tournament')}",
          _ => "${text('team_name', 'Your team')}'s entry is waiting for an answer",
        },
      NotificationTypes.tournamentPayment => 'Payment received: ${text('tournament_name', 'tournament')}',
      NotificationTypes.tournamentFixtures => 'Fixtures are out: ${text('tournament_name', 'your tournament')}',
      NotificationTypes.tournamentMatchChanged => data['status'] == MatchStatus.postponed
          ? 'Match ${data['match_number'] ?? ''} is postponed'
          : 'Match ${data['match_number'] ?? ''} has moved',
      NotificationTypes.tournamentResult => 'Result: ${text('home_name', 'Home')} '
          '${data['home_score'] ?? ''}–${data['away_score'] ?? ''} ${text('away_name', 'Away')}',
      NotificationTypes.tournamentAnnouncement => '${text('tournament_name', 'Tournament')}: ${text('title', 'news')}',
      NotificationTypes.tournamentCancelled => '${text('tournament_name', 'The tournament')} is cancelled',
      NotificationTypes.tournamentCompleted => (data['champion'] as String?)?.trim().isNotEmpty ?? false
          ? '${text('champion', '')} won ${text('tournament_name', 'the tournament')}!'
          : '${text('tournament_name', 'The tournament')} is over',
      NotificationTypes.tournamentGroundRequest => data['again'] == true
          ? '${text('organizer_name', 'A player')} changed their request for your ground'
          : '${text('organizer_name', 'A player')} wants your ground for a tournament',
      NotificationTypes.tournamentGroundAnswer => data['status'] == GroundRequestStatus.approved
          ? '${text('venue_name', 'The ground')} agreed: ${text('tournament_name', 'your tournament')} is on'
          : "${text('venue_name', 'The ground')} can't host ${text('tournament_name', 'your tournament')}",
      NotificationTypes.tournamentGroundWithdrawn =>
        '${text('organizer_name', 'A player')} cancelled ${text('tournament_name', 'their tournament')}',
      NotificationTypes.opponentRequested => data['posted'] == true
          ? '${text('team_name', 'A team')} is looking for an opponent'
          : '${text('team_name', 'A team')} asks for an opponent',
      NotificationTypes.opponentReply =>
        '${text('reply_team', 'A team')} wants to play ${text('team_name', 'your game')}',
      NotificationTypes.opponentWithdrawn => data['by'] == 'opponent'
          ? "${text('reply_team', 'The opponent')} can't play ${text('team_name', 'the match')}"
          : "${text('team_name', 'A team')} doesn't need an opponent any more",
      NotificationTypes.opponentStatus => switch (data['status']) {
          OpponentStatus.matched => 'You play ${text('opponent_team', 'a team')}!',
          OpponentStatus.open when data['reopened'] == true => "${text('reply_team', 'Your opponent')} can't play",
          OpponentStatus.open => '${text('venue_name', 'The ground')} is finding you an opponent',
          _ when data['was'] == OpponentStatus.requested =>
            "${text('venue_name', 'The ground')} can't find you an opponent",
          _ when data['was'] == OpponentStatus.matched =>
            'Your match with ${text('opponent_team', 'the other team')} is off',
          _ => '${text('venue_name', 'The ground')} stopped looking for an opponent',
        },
      NotificationTypes.opponentAnswer => switch (data['status']) {
          OpponentReplyStatus.accepted => 'You play ${text('team_name', 'the match')}!',
          OpponentReplyStatus.declined => '${text('team_name', 'The team')} has an opponent',
          _ when data['was_chosen'] == true => 'Your match with ${text('team_name', 'the other team')} is off',
          _ => "${text('team_name', 'The team')} doesn't need an opponent any more",
        },
      NotificationTypes.bookingReminder =>
        'Your game at ${text('venue_name', 'the ground')} starts ${_noticeClock(data, 'starts_at')}',
      NotificationTypes.opponentReminder =>
        'You play ${text('team_name', 'your match')} ${_noticeClock(data, 'starts_at')}',
      NotificationTypes.tournamentMatchReminder =>
        'Match ${data['match_number'] ?? ''} starts ${_noticeClock(data, 'starts_at')}',
      NotificationTypes.bookingRequestExpiring => "Answer ${text('customer_name', 'a customer')}'s request",
      NotificationTypes.venueApplication =>
        '${text('name', 'Someone')} wants to list ${text('venue_name', 'their ground')}',
      _ => appName,
    };
  }

  /// A subscription notification's last day, 'Sun 2 Nov' (its period ends at
  /// the midnight after); null if it doesn't say.
  static String? _subscriptionLastDay(Map<String, dynamic> data) {
    final end = DateTime.tryParse(data['ends_at'] as String? ?? '');
    return end == null ? null : dayLabel(BhutanTime.dayOf(end.subtract(const Duration(seconds: 1))));
  }

  /// A tournament notification's days: 'Sat 7 Nov – Sun 8 Nov 2026'; '' if
  /// it doesn't say.
  static String _noticeDates(Map<String, dynamic> data) {
    final (first, last) = (data['starts_on'] as String?, data['ends_on'] as String?);
    if (first == null || last == null) return '';
    return tournamentDates(BhutanTime.parseDate(first), BhutanTime.parseDate(last));
  }

  /// When a notification's [key] time is, on the clock: 'at 6 pm'; 'soon'
  /// if it doesn't say.
  static String _noticeClock(Map<String, dynamic> data, String key) =>
      switch (DateTime.tryParse(data[key] as String? ?? '')) {
        final time? => 'at ${clockTime(time)}',
        null => 'soon',
      };

  /// A booking notification's court and time: 'Court A · Sat 4 Oct, 6 pm – 8 pm'.
  static String _bookingNoticeTime(Map<String, dynamic> data) {
    final start = DateTime.tryParse(data['starts_at'] as String? ?? '');
    final hours = data['hours'] as int?;
    return [
      if ((data['ground_name'] as String?)?.trim() case final ground? when ground.isNotEmpty) ground,
      if (start != null && hours != null) bookingTime(start, start.add(Duration(hours: hours))),
    ].join(' · ');
  }

  static String notificationBody(String type, Map<String, dynamic> data) {
    final note = (data['note'] as String? ?? data['reason'] as String? ?? '').trim();
    final lastDay = _subscriptionLastDay(data);
    final until = lastDay == null ? '' : ' until $lastDay';
    final fee = data['fee_nu'] as int?;
    return switch (type) {
      NotificationTypes.welcome => switch (data['role']) {
          UserRole.worker => 'Set up your worker profile. Our team checks it before customers can see you.',
          UserRole.player => 'Find a sports ground near you, choose a free time and book it.',
          UserRole.groundManager => 'You run a ground on Kuzu Help. Set its timings, so players can book it.',
          _ => 'Choose a service to find trusted local workers near you.',
        },
      NotificationTypes.newUser => data['email'] as String? ?? '',
      NotificationTypes.workerSubmitted => 'They sent their documents. Tap to check them.',
      NotificationTypes.workerResubmitted => 'They have fixed their details. Tap to check them.',
      NotificationTypes.reportNew => reportReason(data['reason'] as String? ?? ''),
      NotificationTypes.workerApproved => approvedMessage,
      NotificationTypes.workerRejected => note.isEmpty ? rejectedMessage : note,
      NotificationTypes.reviewNew || NotificationTypes.reviewUpdated => 'Tap to see your reviews.',
      NotificationTypes.contact => data['method'] == ContactMethod.whatsapp
          ? 'They tapped WhatsApp on your profile, so check your messages.'
          : 'They tapped Call on your profile, so expect a phone call.',
      NotificationTypes.reportUpdated => switch (data['status']) {
          'reviewed' => 'Our team has looked into it. Thank you for telling us.',
          'closed' => 'Our team has closed it. Thank you for telling us.',
          _ => 'Our team is looking into it.',
        },
      NotificationTypes.accountDeactivated => note.isEmpty ? deactivatedMessage : note,
      NotificationTypes.accountReactivated => 'You can use Kuzu Help again.',
      NotificationTypes.reviewReply => 'Tap to read it.',
      NotificationTypes.jobNew => [
          if (data['category'] case final String category) category,
          'Tap to see the job and reply.',
        ].join(' · '),
      NotificationTypes.jobAccepted => note.isEmpty ? "They'll call you on the number you gave." : note,
      NotificationTypes.jobDeclined => note.isEmpty ? 'Try another worker for this job.' : note,
      NotificationTypes.jobCompleted => data['by'] == 'worker' ? 'How did it go? Leave a review.' : '',
      NotificationTypes.venueAssigned => data['approved'] == true
          ? groundApprovedInfo
          : 'Answer its bookings, and keep its type, price and timings up to date here.',
      NotificationTypes.bookingNew => [
          _bookingNoticeTime(data),
          if (data['status'] == BookingStatus.pending) 'Tap to confirm or reject.',
        ].where((part) => part.isNotEmpty).join(' · '),
      NotificationTypes.bookingConfirmed =>
        [_bookingNoticeTime(data), note].where((part) => part.isNotEmpty).join(' · '),
      NotificationTypes.bookingRejected => note.isEmpty ? 'Try another time or ground.' : note,
      NotificationTypes.bookingCancelled =>
        data['by'] == 'customer' || note.isEmpty ? _bookingNoticeTime(data) : note,
      NotificationTypes.bookingExpired =>
        'The request is cancelled, so the time is free again. Try another time or ground.',
      NotificationTypes.bookingCompleted => 'Tap to leave a review.',
      NotificationTypes.venueReviewNew || NotificationTypes.venueReviewUpdated => 'Tap to see your reviews.',
      NotificationTypes.subscriptionUpdated => switch (data['kind']) {
          SubscriptionKind.paid => [
              [if (data['amount_nu'] case final int amount) PriceUtils.nu(amount), 'Paid$until.'].join(' · '),
              if (data['invoice_number'] case final String invoice) 'Invoice $invoice.',
            ].join(' '),
          SubscriptionKind.free => 'Listed for free$until.',
          _ => 'Listed for free$until. After that, '
              '${fee == null ? 'a monthly subscription' : feePerMonth(fee)} keeps it listed for players.',
        },
      NotificationTypes.subscriptionShortened => [
          'Listed$until. After that, '
              '${fee == null ? 'a monthly subscription' : feePerMonth(fee)} keeps it listed for players.',
          if (note.isNotEmpty) note,
        ].join(' '),
      NotificationTypes.subscriptionEnding => '${lastDay == null ? '' : 'Last day: $lastDay. '}${payNextMonth(fee)}',
      NotificationTypes.subscriptionEnded =>
        'Its ${_subscriptionNoun(data['kind'])} ended${lastDay == null ? '' : ' on $lastDay'}. ${payToListAgain(fee)}',
      NotificationTypes.subscriptionLapsed => "${lastDay == null ? '' : 'Last day: $lastDay. '}Players can't find "
          'it until you record a payment or give free time.',
      NotificationTypes.subscriptionPaid => [
          if (data['amount_nu'] case final int amount) PriceUtils.nu(amount),
          if (data['payment_method'] case final String method) billingMethodLabel(method),
          'Paid$until.',
        ].join(' · '),
      NotificationTypes.subscriptionDue => "${lastDay == null ? '' : 'Last day: $lastDay. '}Record the next month's "
          "payment${fee == null ? '' : ' (${PriceUtils.nu(fee)})'} once they pay.",
      NotificationTypes.subscriptionClaim => [
          if (data['amount_nu'] case final int amount) PriceUtils.nu(amount),
          if (data['payment_method'] case final String method) billingMethodLabel(method),
          if (data['reference'] case final String reference) journalNo(reference),
          'Tap to check it.',
        ].join(' · '),
      NotificationTypes.subscriptionClaimRejected => paymentNotConfirmedWhy(note),
      NotificationTypes.subscriptionReminder => '${lastDay == null ? '' : 'Last day: $lastDay. '}${payNextMonth(fee)} '
          "Tap I've paid once you have.",
      NotificationTypes.tournamentRegistration => 'Tap to approve, waitlist or reject it.',
      NotificationTypes.tournamentTeamWithdrawn => (data['tournament_name'] as String?) ?? '',
      NotificationTypes.tournamentPaymentClaimed => [
          if (data['reference'] case final String reference) 'Journal no. $reference',
          'Check it, then record the payment.',
        ].join(' · '),
      NotificationTypes.tournamentTeamStatus => note.isNotEmpty
          ? note
          : switch (data['status']) {
              TeamStatus.approved => 'Tap to see your entry and its fees.',
              TeamStatus.waitlisted => 'You get a place if another team drops out.',
              _ => (data['tournament_name'] as String?) ?? '',
            },
      NotificationTypes.tournamentPayment => [
          if (data['amount_nu'] case final int amount) PriceUtils.nu(amount),
          if (data['paid_nu'] case final int paid)
            if (data['due_nu'] case final int due) paidOf(paid, due),
          if (data['confirmed'] == true) 'Your place is confirmed.',
        ].join(' · '),
      NotificationTypes.tournamentFixtures => 'Tap to see when and where your team plays.',
      NotificationTypes.tournamentMatchChanged => [
          '${(data['home_name'] as String?) ?? toBeDecided} v ${(data['away_name'] as String?) ?? toBeDecided}',
          switch (DateTime.tryParse(data['starts_at'] as String? ?? '')) {
            final start? => matchDayTime(start),
            null => timeToBeConfirmed,
          },
          if (data['ground_name'] case final String ground) ground,
        ].join(' · '),
      NotificationTypes.tournamentResult => [
          (data['tournament_name'] as String?) ?? '',
          if (data['home_penalties'] case final int home)
            if (data['away_penalties'] case final int away) 'Penalties $home–$away',
        ].where((part) => part.isNotEmpty).join(' · '),
      NotificationTypes.tournamentAnnouncement => (data['body'] as String?) ?? '',
      NotificationTypes.tournamentCancelled => 'Sorry: the organiser cancelled it.',
      NotificationTypes.tournamentCompleted => 'Tap to see the results and winners.',
      NotificationTypes.tournamentGroundRequest => [
          (data['tournament_name'] as String?) ?? '',
          _noticeDates(data),
          'Tap to agree or decline.',
        ].where((part) => part.isNotEmpty).join(' · '),
      NotificationTypes.tournamentGroundAnswer => data['status'] == GroundRequestStatus.approved
          ? [
              if (data['price_nu'] case final int price) groundCost(price),
              if (note.isNotEmpty) note,
              'Publish it so teams can register.',
            ].join(' · ')
          : note.isEmpty
              ? groundDeclinedHint
              : note,
      NotificationTypes.tournamentGroundWithdrawn => [
          _noticeDates(data),
          'The time it held on your ground is free again.',
        ].where((part) => part.isNotEmpty).join(' · '),
      NotificationTypes.opponentRequested => [
          _bookingNoticeTime(data),
          note,
          if (data['posted'] != true) 'Tap to post it.',
        ].where((part) => part.isNotEmpty).join(' · '),
      NotificationTypes.opponentReply =>
        [_bookingNoticeTime(data), note, 'Tap to choose a team.'].where((part) => part.isNotEmpty).join(' · '),
      NotificationTypes.opponentWithdrawn => data['by'] == 'opponent'
          ? [_bookingNoticeTime(data), 'The search is open again.'].where((part) => part.isNotEmpty).join(' · ')
          : _bookingNoticeTime(data),
      NotificationTypes.opponentStatus => switch (data['status']) {
          OpponentStatus.open when data['reopened'] == true =>
            ['Teams can ask to play you again.', _bookingNoticeTime(data)]
                .where((part) => part.isNotEmpty)
                .join(' · '),
          OpponentStatus.open =>
            [_bookingNoticeTime(data), 'Teams can now ask to play you.'].where((part) => part.isNotEmpty).join(' · '),
          OpponentStatus.matched => _bookingNoticeTime(data),
          _ => note.isEmpty ? _bookingNoticeTime(data) : note,
        },
      NotificationTypes.opponentAnswer => switch (data['status']) {
          OpponentReplyStatus.declined => 'Another team was chosen. Find another match.',
          _ => _bookingNoticeTime(data),
        },
      NotificationTypes.bookingReminder => [
          _bookingNoticeTime(data),
          if ((data['opponent_team'] as String?)?.trim() case final opponent? when opponent.isNotEmpty) vsTeam(opponent),
        ].where((part) => part.isNotEmpty).join(' · '),
      NotificationTypes.opponentReminder => [
          (data['venue_name'] as String?) ?? '',
          _bookingNoticeTime(data),
        ].where((part) => part.isNotEmpty).join(' · '),
      NotificationTypes.tournamentMatchReminder => [
          '${(data['home_name'] as String?) ?? toBeDecided} v ${(data['away_name'] as String?) ?? toBeDecided}',
          if (data['ground_name'] case final String ground) ground,
          if (data['tournament_name'] case final String tournament) tournament,
        ].join(' · '),
      NotificationTypes.bookingRequestExpiring => [
          _bookingNoticeTime(data),
          "Unanswered, it's cancelled ${_noticeClock(data, 'lapses_at')}.",
        ].where((part) => part.isNotEmpty).join(' · '),
      NotificationTypes.venueApplication => 'Tap to check it, then approve it or send it back.',
      _ => '',
    };
  }

  static String timeAgo(DateTime time, {DateTime? now}) {
    final ago = (now ?? DateTime.now()).difference(time);
    if (ago.inMinutes < 1) return 'Just now';
    if (ago.inHours < 1) return '${ago.inMinutes} min ago';
    if (ago.inDays < 1) return ago.inHours == 1 ? '1 hour ago' : '${ago.inHours} hours ago';
    if (ago.inDays < 7) return ago.inDays == 1 ? '1 day ago' : '${ago.inDays} days ago';
    return shortDate(time);
  }

  // Shared
  static const retry = 'Retry';
  static const genericError = 'Something went wrong. Please check your internet and try again.';
  static const logout = 'Log out';

  static const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  static String shortDate(DateTime date) {
    final d = date.toLocal();
    return '${d.day} ${_months[d.month - 1]} ${d.year}';
  }
}
