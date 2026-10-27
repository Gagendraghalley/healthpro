class UserRole {
  static const customer = 'customer'; // uses the home services
  static const worker = 'worker';
  static const admin = 'admin';
  static const groundManager = 'ground_manager'; // runs a sports venue and its grounds; an admin makes them one
  static const player = 'player'; // books sports grounds; signs up from a ground

  /// The roles an account adds for itself, one for each service: signing up
  /// for another service with the same email adds it (add_my_role).
  static const addable = {customer, player};

  /// The roles an admin gives and takes away in Users (set_user_roles).
  static const editable = [customer, player, worker];

  /// Every role, in the order Users filters by them.
  static const all = [customer, player, worker, groundManager, admin];

  /// An account's main role, which home the app opens, from all its [roles],
  /// as set_user_roles works it out.
  static String mainOf(Set<String> roles) => roles.contains(groundManager)
      ? groundManager
      : roles.contains(worker)
          ? worker
          : roles.contains(customer)
              ? customer
              : player;
}

class VerificationStatus {
  static const pending = 'pending';
  static const approved = 'approved';
  static const rejected = 'rejected';
}

class Buckets {
  static const avatars = 'avatars';                    // public
  static const verificationDocs = 'verification-docs'; // private
  static const workPhotos = 'work-photos';             // public
  static const jobPhotos = 'job-photos';               // private: the customer, the job's worker, admins
  static const venuePhotos = 'venue-photos';           // public: venues' cover photos
  static const tournamentFiles = 'tournament-files';   // public: banners, logos, team logos, rules
  static const paymentProofs = 'payment-proofs';       // private: photos of receipts; the manager, admins
  static const venueApplications = 'venue-applications'; // private: photos of grounds sent for approval; admins
}

/// venues.venue_type values (supabase/updates.sql, section 13).
class VenueType {
  static const sportsGround = 'sports_ground';
  static const restaurant = 'restaurant'; // party bookings, later
  static const bar = 'bar';               // party bookings, later
}

/// grounds.sport values.
class Sport {
  static const futsal = 'futsal';
  static const football = 'football';
  static const basketball = 'basketball';
  static const badminton = 'badminton';
  static const other = 'other';
  static const all = [futsal, football, basketball, badminton, other];
}

/// ground_bookings.status values. Only set_booking_status changes them.
class BookingStatus {
  static const pending = 'pending';
  static const confirmed = 'confirmed';
  static const rejected = 'rejected';
  static const cancelled = 'cancelled';
  static const completed = 'completed';
  static const noShow = 'no_show';

  /// Still holding its time on the ground.
  static bool isOpen(String status) => status == pending || status == confirmed;

  /// A request the manager hasn't answered in this long is cancelled
  /// (expire_stale_ground_bookings).
  static const unansweredFor = Duration(hours: 12);
}

/// ground_bookings.kind values: a customer's booking, or time the owner blocked.
class BookingKind {
  static const customer = 'customer';
  static const ownerBlock = 'owner_block';
  static const phone = 'phone'; // the manager booked it for someone who called
}

/// ground_bookings.payment_method values.
class PaymentMethod {
  static const payAtVenue = 'pay_at_venue';
  static const mbob = 'mbob_transfer';
  static const mpay = 'mpay_transfer';
  static const all = [payAtVenue, mbob, mpay];
}

/// ground_bookings.payment_status values.
class PaymentStatus {
  static const unpaid = 'unpaid';
  static const depositClaimed = 'deposit_claimed'; // the customer gave a journal number
  static const paid = 'paid';                      // the owner marked it paid
}

/// venue_subscription_periods.kind values (supabase/updates.sql, section 14).
class SubscriptionKind {
  static const trial = 'trial'; // a new ground's first month, free
  static const free = 'free';   // free time an admin gave
  static const paid = 'paid';   // a month paid for
}

/// How a ground paid for a month (venue_subscription_periods.payment_method).
class BillingMethod {
  static const mbob = 'mbob_transfer';
  static const mpay = 'mpay_transfer';
  static const bank = 'bank_transfer';
  static const cash = 'cash';
  static const other = 'other';
  static const all = [mbob, mpay, bank, cash, other];
}

/// venue_payment_claims.status values (supabase/updates.sql, section 18):
/// a manager's 'I've paid', until an admin checks it.
class ClaimStatus {
  static const pending = 'pending';     // waiting to be checked
  static const approved = 'approved';   // the month was recorded
  static const rejected = 'rejected';   // with the admin's reason
  static const withdrawn = 'withdrawn'; // the manager took it back
}

/// venue_inventory_items.category values (supabase/updates.sql, section
/// 17), in the order the Inventory page shows them.
class InventoryCategory {
  static const ball = 'ball';
  static const bibs = 'bibs';
  static const cones = 'cones';            // and other markers
  static const goals = 'goals';            // goals, nets and corner flags
  static const firstAid = 'first_aid';
  static const groundCare = 'ground_care'; // mowers, line paint, brooms, pumps
  static const other = 'other';
  static const all = [ball, bibs, cones, goals, firstAid, groundCare, other];
}

/// venue_inventory_events.kind values: what changed. damaged, repaired and
/// discarded are also set_inventory_damage's actions.
class InventoryEventKind {
  static const added = 'added';
  static const edited = 'edited';
  static const adjusted = 'adjusted'; // + and −
  static const damaged = 'damaged';
  static const repaired = 'repaired';
  static const discarded = 'discarded'; // damaged ones thrown away
  static const lent = 'lent';
  static const returned = 'returned';
  static const lost = 'lost';
}

/// opponent_posts.status values (supabase/updates.sql, section 19): a game
/// whose team needs someone to play.
class OpponentStatus {
  static const requested = 'requested'; // the team that booked asked; the manager hasn't posted it yet
  static const open = 'open';           // posted: other teams ask to play
  static const matched = 'matched';     // the manager chose the opponent
  static const closed = 'closed';       // stopped: by the manager or the team, or the booking was cancelled

  /// Still going on: the game has a search, so it can't get another.
  static bool isLive(String status) => status == requested || status == open || status == matched;
}

/// opponent_replies.status values: a team asking to play a post's match.
class OpponentReplyStatus {
  static const pending = 'pending';     // waiting for the manager
  static const accepted = 'accepted';   // chosen: they play
  static const declined = 'declined';   // another team was chosen, or the match is off
  static const withdrawn = 'withdrawn'; // the team took it back

  static bool isActive(String status) => status == pending || status == accepted;
}

/// tournaments.sport values (supabase/updates.sql, section 16): the two
/// grounds.sport values tournaments are for.
class TournamentSport {
  static const football = Sport.football;
  static const futsal = Sport.futsal;
  static const all = [football, futsal];
}

/// tournaments.status values. Only set_tournament_status changes them.
class TournamentStatus {
  static const draft = 'draft';         // only its manager (and admins) see it
  static const published = 'published'; // public: teams register, then it's played
  static const completed = 'completed'; // finished: its winners are declared
  static const cancelled = 'cancelled';
}

/// tournaments.ground_request values: a player's tournament asks the
/// ground's manager for the ground (supabase/updates.sql, section 16).
class GroundRequestStatus {
  static const pending = 'pending';   // waiting for the manager
  static const approved = 'approved'; // the time is held on the ground
  static const declined = 'declined';
  // How many may wait for managers at once (save_tournament).
  static const maxWaiting = 3;
}

/// tournaments.format values.
class TournamentFormat {
  static const groupsKnockout = 'groups_knockout'; // groups, then the best of each into knockouts
  static const league = 'league';                  // everyone plays everyone
  static const knockout = 'knockout';              // knockouts from the first round
  static const all = [groupsKnockout, league, knockout];
}

/// tournament_teams.status values. Only save_team and set_team_status change them.
class TeamStatus {
  static const pending = 'pending'; // registered, waiting for the manager
  static const approved = 'approved';
  static const waitlisted = 'waitlisted';
  static const rejected = 'rejected';
  static const withdrawn = 'withdrawn'; // by the team, or the manager

  /// Still in the running: the team can change its entry or withdraw.
  static bool isActive(String status) => status == pending || status == approved || status == waitlisted;
}

/// tournament_matches.stage values.
class MatchStage {
  static const group = 'group';
  static const league = 'league';
  static const knockout = 'knockout';
  static const thirdPlace = 'third_place';

  /// Ends with a winner: extra time and penalties when it's level.
  static bool isKnockout(String stage) => stage == knockout || stage == thirdPlace;
}

/// tournament_matches.status values.
class MatchStatus {
  static const scheduled = 'scheduled';
  static const completed = 'completed';
  static const postponed = 'postponed'; // no time for now
}

/// tournament_match_events.kind values.
class MatchEventKind {
  static const goal = 'goal';
  static const penaltyGoal = 'penalty_goal'; // in the match, not the shootout
  static const ownGoal = 'own_goal';         // counts for the other team
  static const yellow = 'yellow';
  static const secondYellow = 'second_yellow'; // sent off
  static const red = 'red';
  static const all = [goal, penaltyGoal, ownGoal, yellow, secondYellow, red];

  static bool isGoal(String kind) => kind == goal || kind == penaltyGoal || kind == ownGoal;
  static bool isCard(String kind) => kind == yellow || kind == secondYellow || kind == red;
}

/// tournament_officials.role values.
class OfficialRole {
  static const referee = 'referee';
  static const assistantReferee = 'assistant_referee';
  static const fourthOfficial = 'fourth_official';
  static const matchCommissioner = 'match_commissioner';
  static const other = 'other';
  static const all = [referee, assistantReferee, fourthOfficial, matchCommissioner, other];
}

/// tournament_awards.kind values, in the order the page shows them.
class AwardKind {
  static const champion = 'champion';
  static const runnerUp = 'runner_up';
  static const thirdPlace = 'third_place';
  static const topScorer = 'top_scorer';
  static const bestPlayer = 'best_player';
  static const bestGoalkeeper = 'best_goalkeeper';
  static const fairPlay = 'fair_play';
  static const other = 'other'; // with its own title
  static const winners = [champion, runnerUp, thirdPlace];
  static const individual = [topScorer, bestPlayer, bestGoalkeeper, fairPlay];
  static const all = [...winners, ...individual, other];

  /// For a team (the rest are for a player).
  static bool isForTeam(String kind) => winners.contains(kind) || kind == fairPlay;
}

/// tournament_documents.file_type values.
class DocumentType {
  static const pdf = 'pdf';
  static const image = 'image';
  static const link = 'link';
}

/// job_requests.status values (supabase/updates.sql, section 11).
class JobStatus {
  static const pending = 'pending';
  static const accepted = 'accepted';
  static const declined = 'declined';
  static const cancelled = 'cancelled';
  static const completed = 'completed';

  /// Still going on: shown under 'Active'; only one per customer and worker.
  static bool isOpen(String status) => status == pending || status == accepted;
}

/// reports.status values. Only admins change them (set_report_status in updates.sql).
class ReportStatus {
  static const open = 'open';
  static const reviewed = 'reviewed';
  static const closed = 'closed';
  static const all = [open, reviewed, closed];
}

/// ground_leads.status values (supabase/updates.sql, section 23): where the
/// team is with a ground it found, from not called yet ([fresh]) to joined.
class GroundLeadStatus {
  static const fresh = 'new';
  static const called = 'called';
  static const interested = 'interested';
  static const joined = 'joined';
  static const declined = 'declined';
  static const wrong = 'wrong'; // closed, not a ground, or found twice
  static const all = [fresh, called, interested, joined, declined, wrong];
}

/// ground_leads.kind values: only businesses take bookings, so only they are
/// invited; public grounds and institutions (schools, colleges) are kept so
/// they aren't researched again.
class GroundLeadKind {
  static const business = 'business';
  static const public = 'public';
  static const institution = 'institution';
  static const all = [business, public, institution];
}

/// ground_leads.confidence values: how sure the research is that the ground
/// is there, as found.
class GroundLeadConfidence {
  static const high = 'high';
  static const medium = 'medium';
  static const low = 'low';
}

class ReportReasons {
  static const all = [
    'did_not_show_up',
    'poor_work',
    'overcharged',
    'rude_or_unsafe',
    'other',
  ];
}

/// notifications.type values (supabase/updates.sql, section 5).
class NotificationTypes {
  static const welcome = 'welcome';
  static const newUser = 'new_user';                     // admins
  static const workerSubmitted = 'worker_submitted';     // admins
  static const workerResubmitted = 'worker_resubmitted'; // admins
  static const reportNew = 'report_new';                 // admins
  static const workerApproved = 'worker_approved';
  static const workerRejected = 'worker_rejected';
  static const reviewNew = 'review_new';
  static const reviewUpdated = 'review_updated';
  static const contact = 'contact';
  static const reportUpdated = 'report_updated';
  static const accountDeactivated = 'account_deactivated';
  static const accountReactivated = 'account_reactivated';
  static const reviewReply = 'review_reply';
  static const jobNew = 'job_new';             // the worker
  static const jobAccepted = 'job_accepted';   // the customer
  static const jobDeclined = 'job_declined';   // the customer
  static const jobCancelled = 'job_cancelled'; // the worker
  static const jobCompleted = 'job_completed'; // whoever didn't mark it done
  // Sports grounds (supabase/updates.sql, section 13)
  static const venueAssigned = 'venue_assigned';             // the new manager ('approved': their application)
  static const bookingNew = 'booking_new';                   // the manager
  static const bookingConfirmed = 'booking_confirmed';       // the customer
  static const bookingRejected = 'booking_rejected';         // the customer
  static const bookingCancelled = 'booking_cancelled';       // whoever didn't cancel ('by')
  static const bookingExpired = 'booking_expired';           // the customer
  static const bookingCompleted = 'booking_completed';       // the customer
  static const venueReviewNew = 'venue_review_new';          // the manager
  static const venueReviewUpdated = 'venue_review_updated';  // the manager
  // Ground subscriptions (supabase/updates.sql, section 14)
  static const subscriptionUpdated = 'subscription_updated'; // the manager: a free month, free time or a payment
  static const subscriptionShortened = 'subscription_shortened'; // the manager: an admin took back free time
  static const subscriptionEnding = 'subscription_ending';   // the manager: 7, 3 and 1 days before it ends
  static const subscriptionEnded = 'subscription_ended';     // the manager: their ground is hidden
  static const subscriptionLapsed = 'subscription_lapsed';   // admins: a ground's subscription ended
  static const subscriptionPaid = 'subscription_paid';       // admins: another admin recorded a payment
  static const subscriptionDue = 'subscription_due';         // admins: 7, 3 and 1 days before a ground's end
  // Billing made easier (supabase/updates.sql, section 18)
  static const subscriptionClaim = 'subscription_claim';                  // admins: a manager says they've paid
  static const subscriptionClaimRejected = 'subscription_claim_rejected'; // the manager: with the admin's reason
  static const subscriptionReminder = 'subscription_reminder';            // the manager: an admin's reminder to pay
  // Tournaments (supabase/updates.sql, section 16). The team's are for the
  // player who registered it; the captain gets most of them by email too.
  static const tournamentRegistration = 'tournament_registration';      // the manager: a team registered
  static const tournamentTeamWithdrawn = 'tournament_team_withdrawn';   // the manager
  static const tournamentPaymentClaimed = 'tournament_payment_claimed'; // the manager: a team gave a journal number
  static const tournamentTeamStatus = 'tournament_team_status';         // the team: approved, waitlisted... ('status')
  static const tournamentPayment = 'tournament_payment';                // the team: a payment was recorded
  static const tournamentFixtures = 'tournament_fixtures';              // the team: the fixtures are out
  static const tournamentMatchChanged = 'tournament_match_changed';     // the team: its match moved
  static const tournamentResult = 'tournament_result';                  // the team: its match's result
  static const tournamentAnnouncement = 'tournament_announcement';      // the team
  static const tournamentCancelled = 'tournament_cancelled';            // the team
  static const tournamentCompleted = 'tournament_completed';            // the team: who won ('champion')
  // A player's tournament and its ground
  static const tournamentGroundRequest = 'tournament_ground_request';     // the ground's manager ('again')
  static const tournamentGroundAnswer = 'tournament_ground_answer';       // the player: 'status', 'note', 'price_nu'
  static const tournamentGroundWithdrawn = 'tournament_ground_withdrawn'; // the ground's manager: cancelled or deleted
  // Opponents (supabase/updates.sql, section 19)
  static const opponentRequested = 'opponent_requested'; // the manager: a team asks for an opponent
  static const opponentReply = 'opponent_reply';         // the manager: a team wants to play
  static const opponentWithdrawn = 'opponent_withdrawn'; // the manager: the chosen team pulled out, or the team stopped ('by')
  static const opponentStatus = 'opponent_status';       // the team that booked: posted, matched, stopped, open again
  static const opponentAnswer = 'opponent_answer';       // a team that asked to play: chosen, or not ('status')
  // Game reminders (supabase/updates.sql, section 20), about 2 hours before
  static const bookingReminder = 'booking_reminder';                   // the player who booked
  static const opponentReminder = 'opponent_reminder';                 // a team chosen to play in the app
  static const tournamentMatchReminder = 'tournament_match_reminder';  // the player who registered each team
  static const bookingRequestExpiring = 'booking_request_expiring';    // the manager: a request about to lapse ('lapses_at')
  // Registering a ground (supabase/updates.sql, section 22)
  static const venueApplication = 'venue_application'; // admins: a ground sent for approval
}

/// C3: which contact button a customer tapped (record_contact and
/// record_venue_contact in updates.sql); [booking]: a ground booked in the
/// app, as Contacts and bookings lists it with them (section 24).
class ContactMethod {
  static const call = 'call';
  static const whatsapp = 'whatsapp';
  static const booking = 'booking';
}

/// C2 sort orders.
enum WorkerSort { rating, reviews, experience }

class AppConstants {
  static const countryCode = '+975';
  static const defaultDzongkhag = 'Thimphu'; // C1, until the customer picks one
  static const otpLength = 6;
  static const otpResendSeconds = 60;
  static const minPasswordLength = 8; // match Supabase > Auth > Email > Minimum password length
  static const maxImageKb = 200;
  static const maxWorkPhotos = 12; // match work_photos in supabase/updates.sql
  // Match ground_slot_price in supabase/updates.sql, section 13: from now to a week ahead.
  static const bookingDaysAhead = 7;
  // How far ahead a manager can block time (repairs, a tournament).
  static const blockDaysAhead = 60;
  // Match post_opponent_wanted in supabase/updates.sql, section 19: a game
  // posted by hand is up to 60 days ahead.
  static const opponentDaysAhead = 60;
  // Match record_subscription_payment and send_subscription_notices in
  // supabase/updates.sql, section 14: the next month can be paid, and the
  // manager is reminded, in a subscription's last 7 days.
  static const subscriptionNoticeDays = 7;
}
