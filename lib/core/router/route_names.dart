class Routes {
  // Auth (Part A)
  static const splash = '/';
  static const welcome = '/welcome';
  static const login = '/login';
  static const verifyOtp = '/verify';
  static const setPassword = '/set-password';
  static const deactivated = '/deactivated';

  // Worker (Part B)
  static const workerSetup = '/worker/setup';
  static const workerServices = '/worker/services';
  static const workerVerification = '/worker/verification';
  static const workerPending = '/worker/pending';
  static const workerDashboard = '/worker';
  static const workPhotos = '/worker/photos';

  // Customer (Part C)
  static const customerHome = '/home';
  static const workerList = '/home/workers';
  static const workerDetails = '/home/worker/:id';
  static const writeReview = '/home/worker/:id/review';
  static const reportWorker = '/home/worker/:id/report';
  static const requestJob = '/home/worker/:id/request';
  static const searchWorkers = '/home/search';
  static const savedWorkers = '/home/saved';

  static String workerDetailsFor(String id) => '/home/worker/$id';
  static String writeReviewFor(String id) => '/home/worker/$id/review';
  static String reportWorkerFor(String id) => '/home/worker/$id/report';
  static String requestJobFor(String id) => '/home/worker/$id/request';

  // Job requests: sent (customers) or received (workers)
  static const jobs = '/jobs';

  // Sports grounds: customers (Customer Home switches to them; workers open /grounds)
  static const grounds = '/grounds';
  static const myBookings = '/grounds/bookings';
  static const searchGrounds = '/grounds/search';
  static const venueDetails = '/grounds/venue/:id';
  static const bookGround = '/grounds/venue/:id/book/:groundId';
  static const writeVenueReview = '/grounds/venue/:id/review';
  // Teams that need an opponent, for everyone; ?tab=mine: the player's requests to play.
  static const findMatch = '/grounds/matches';
  static const myMatchRequests = '/grounds/matches?tab=mine';
  // Every free time left today (or tomorrow), for everyone.
  static const playTonight = '/grounds/tonight';

  static String venueDetailsFor(String id) => '/grounds/venue/$id';
  static String bookGroundFor(String venueId, String groundId) => '/grounds/venue/$venueId/book/$groundId';
  static String writeVenueReviewFor(String id) => '/grounds/venue/$id/review';

  // Sports grounds: running a venue. A venue manager's home is theirs;
  // admins add venues (Settings -> Sports venues) and run any.
  static const managerHome = '/manager';
  static const playerHome = '/play'; // players: sports grounds and their bookings
  static const addVenue = '/venues/new';
  static const venueManage = '/venues/:id';
  static const editVenue = '/venues/:id/edit';
  static const venueBookings = '/venues/:id/bookings';
  static const venueTimings = '/venues/:id/timings';
  static const venueRecords = '/venues/:id/records';
  static const venueIncome = '/venues/:id/income';
  static const venueInventory = '/venues/:id/inventory'; // balls, bibs, cones and other equipment
  static const venueOpponents = '/venues/:id/opponents'; // finding opponents for teams with no one to play
  static const venueSubscription = '/venues/:id/subscription'; // the manager reads it; admins change it

  static String venueManageFor(String id) => '/venues/$id';
  /// Register a ground, filled in from a ground to invite.
  static String addVenueFromLead(String leadId) => '$addVenue?lead=$leadId';
  static String editVenueFor(String id) => '/venues/$id/edit';
  static String venueBookingsFor(String id) => '/venues/$id/bookings';
  static String venueTimingsFor(String venueId) => '/venues/$venueId/timings';
  static String venueRecordsFor(String venueId) => '/venues/$venueId/records';
  static String venueIncomeFor(String venueId) => '/venues/$venueId/income';
  static String venueInventoryFor(String venueId) => '/venues/$venueId/inventory';
  static String venueOpponentsFor(String venueId) => '/venues/$venueId/opponents';
  static String venueSubscriptionFor(String venueId) => '/venues/$venueId/subscription';

  // Tournaments: everyone sees published ones (logged in or not); players
  // register a team; a ground's manager (and admins) runs them from the venue.
  static const tournaments = '/tournaments';
  static const tournamentDetails = '/tournaments/:id';
  static const tournamentSeasons = '/tournaments/:id/seasons';
  static const tournamentTeam = '/tournaments/:id/teams/:teamId';
  static const tournamentMatch = '/tournaments/:id/matches/:matchId';
  static const registerTeam = '/tournaments/:id/register'; // ?team=<id>: change that entry
  static const venueTournaments = '/venues/:id/tournaments';
  static const addTournament = '/venues/:id/tournaments/new';
  static const manageTournament = '/tournaments/:id/manage';
  static const editTournament = '/tournaments/:id/manage/edit';
  static const tournamentEntries = '/tournaments/:id/manage/teams';
  static const tournamentGroups = '/tournaments/:id/manage/groups';
  static const tournamentFixtures = '/tournaments/:id/manage/fixtures';
  static const tournamentAwards = '/tournaments/:id/manage/awards';
  static const tournamentOfficials = '/tournaments/:id/manage/officials';
  static const matchResult = '/tournaments/:id/matches/:matchId/result';

  static String tournamentFor(String id) => '/tournaments/$id';
  static String tournamentSeasonsFor(String id) => '/tournaments/$id/seasons';
  static String tournamentTeamFor(String id, String teamId) => '/tournaments/$id/teams/$teamId';
  static String tournamentMatchFor(String id, String matchId) => '/tournaments/$id/matches/$matchId';
  static String registerTeamFor(String id, {String? teamId}) =>
      teamId == null ? '/tournaments/$id/register' : '/tournaments/$id/register?team=$teamId';
  static String venueTournamentsFor(String venueId) => '/venues/$venueId/tournaments';
  static String addTournamentFor(String venueId) => '/venues/$venueId/tournaments/new';
  static String manageTournamentFor(String id) => '/tournaments/$id/manage';
  static String editTournamentFor(String id) => '/tournaments/$id/manage/edit';
  static String tournamentEntriesFor(String id) => '/tournaments/$id/manage/teams';
  static String tournamentGroupsFor(String id) => '/tournaments/$id/manage/groups';
  static String tournamentFixturesFor(String id) => '/tournaments/$id/manage/fixtures';
  static String tournamentAwardsFor(String id) => '/tournaments/$id/manage/awards';
  static String tournamentOfficialsFor(String id) => '/tournaments/$id/manage/officials';
  static String matchResultFor(String id, String matchId) => '/tournaments/$id/matches/$matchId/result';

  // Shared (Part D)
  static const settings = '/settings';
  static const editProfile = '/settings/edit';
  static const notifications = '/notifications';

  // Admin (Phase 5)
  static const pendingWorkers = '/admin/pending';
  static const users = '/admin/users';
  static const reports = '/admin/reports';
  static const adminVenues = '/admin/venues';
  static const adminBilling = '/admin/billing'; // every ground's subscription and billing
  static const contactActivity = '/admin/contacts'; // who called, messaged or booked through Kuzu Help
  static const venueApplications = '/admin/venues/applications'; // grounds sent for approval
  static const venueApplication = '/admin/venues/applications/:id';

  static String venueApplicationFor(String id) => '/admin/venues/applications/$id';

  static const groundLeads = '/admin/venues/leads'; // grounds found on the web, to invite
  static const addGroundLead = '/admin/venues/leads/new'; // one the research missed
  static const groundLead = '/admin/venues/leads/:id';
  static const editGroundLead = '/admin/venues/leads/:id/edit';

  static String groundLeadFor(String id) => '/admin/venues/leads/$id';
  static String editGroundLeadFor(String id) => '/admin/venues/leads/$id/edit';

  // Registering a ground: sent for approval by the person who runs it
  static const registerGround = '/register-ground';
}
