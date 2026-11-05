/// Text only the website shows; the rest comes from AppStrings.
abstract final class WebStrings {
  static const sportsSection = 'Sports';
  static const venueSection = 'Your ground';
  static const adminSection = 'Admin';
  static const venues = 'Venues';
  static const getStarted = 'Get started';
  static const menu = 'Menu';
  static const records = 'Records';
  static const account = 'Your account';

  static const searchHint = 'Search pages and actions…';
  static const searchTrigger = 'Search or jump to…';
  static const noMatches = 'Nothing matches that. Try another word.';
  static const toMove = 'to move';
  static const toOpen = 'to open';
  static const toClose = 'to close';
  static const pages = 'Page';
  static const actions = 'Action';
  static const searchGrounds = 'Search sports grounds';
  static const toggleTheme = 'Switch light or dark';
  static const viewAll = 'View all';
  static const upcomingBookings = 'Upcoming bookings';
  static const openTournaments = 'Open for teams';
  static const playerHint = 'Find a ground, book your time and follow the tournaments.';
  static const groundsHint = 'Futsal, football, basketball and badminton across Bhutan. See the free times and book.';

  // Welcome, in a wide window: the landing page. kuzuhelp.com's plain home
  // page (web/index.html) says the same: change both together.
  static const tagline = 'Sports grounds and tournaments across Bhutan, in one place.';
  static const eyebrow = 'Sports grounds across Bhutan';
  static const heroInfo =
      'Find futsal, football, basketball and badminton grounds near you, see the free times, and book in a minute.';
  static const navGrounds = 'Grounds';
  static const navContacts = 'Contacts';
  static const navHowItWorks = 'How it works';
  static const navVenues = 'For venues';
  static const navFaq = 'FAQ';
  static const sport = 'Sport';
  static const where = 'Where';
  static const findGrounds = 'Find grounds';
  static const noAccountToBrowse = 'No account needed to look';
  static const verifiedVenues = 'Verified venues';
  static const realReviews = 'Reviews from players';

  static const sportsEyebrow = 'Four sports';
  static const groundsEyebrow = 'Top rated';
  static const whyEyebrow = 'Why Kuzu Help';
  static const howEyebrow = 'Three steps';
  static const faqEyebrow = 'Good to know';
  static const moreGroundsTitle = 'Every ground,\none search away';
  static const moreGroundsInfo = 'Futsal, football, basketball and badminton across the dzongkhags.';
  static const verifiedTag = 'Verified';
  static const mockLive = 'LIVE · TONIGHT';
  static const mockReview = '"Great turf, lights on till late."';
  static const browseBySport = 'Browse by sport';
  static const browseBySportInfo = 'Every ground, by the game you play.';
  static const viewAllGrounds = 'View all grounds';
  static const seeGrounds = 'See grounds';
  static String groundCount(int n) => n == 1 ? '1 ground' : '$n grounds';

  static const popularGrounds = 'Popular grounds';
  static const popularGroundsInfo = 'Highly rated by the players who book them.';
  static const fromPrice = 'from';

  static const whyTitle = 'Everything you need to get a game on';
  static const whyInfo = 'No more calling around. See what is free, book it, and play.';
  static const feature1 = 'Live free times';
  static const feature1Info = "See each ground's open hours and the times already taken, before you call anyone.";
  static const feature2 = 'Book in a minute';
  static const feature2Info =
      'Pick a free hour and send your booking. Some grounds confirm at once; at others the manager confirms it.';
  static const feature3 = 'Tournaments';
  static const feature3Info = 'Fixtures, tables and results as they happen. Register your team online.';
  static const feature4 = 'Verified venues';
  static const feature4Info = 'Every venue is checked by Kuzu Help, and only players who have played there review it.';

  // The phone apps' Welcome shows these steps and the questions below too.
  static const howItWorks = 'How it works';
  static const howItWorksInfo = 'From looking to playing in three steps.';
  static String stepNumber(int n) => 'Step ${n.toString().padLeft(2, '0')}';
  static const step1 = 'Find a ground';
  static const step1Info = 'Search by sport and dzongkhag. Compare prices, photos and reviews.';
  static const step2 = 'Choose a time';
  static const step2Info = 'Pick a day and a free hour, and book it. You will be told when it is confirmed.';
  static const step3 = 'Play';
  static const step3Info = 'Turn up and play. Afterwards, rate the ground for the next team.';

  static const tournamentsEyebrow = 'Tournaments';
  static const tournamentsTitle = 'Leagues and cups,\nall in one place';
  static const tournamentsInfo =
      'Follow the tournaments played on the grounds, and register your team when entries open.';
  static const tournamentPoints = [
    'Fixtures and kick-off times',
    'Group tables and knockout rounds',
    'Results, top scorers and awards',
    'Team registration online',
  ];
  static const seeTournaments = 'See tournaments';
  static const cupParts = ['Fixtures', 'Tables', 'Results', 'Awards'];
  static const upcomingTournaments = 'Coming up';

  static const venuesEyebrow = 'For venue owners';
  static const venuesTitle = 'Run your ground\non Kuzu Help';
  static const venuesInfo = 'Everything a ground needs, from the first booking to the final of its own cup.';
  static const venuePoints = [
    'A bookings calendar, with requests to accept',
    'Phone bookings and blocked times',
    'Income and booking records',
    'Tournaments on your grounds',
  ];
  static const venuesRegister = 'Register your ground';
  static const venuesLogIn = 'Log in to your venue';
  static const venuesNote = 'The Kuzu Help team checks every ground before players can book it.';
  static const featuresGuide = 'Download the features guide (PDF)';
  static const footerFeaturesGuide = 'Features guide (PDF)';

  // The phone apps (web_get_app.dart).
  static const navApp = 'Get the app';
  static const appEyebrow = 'The Kuzu Help app';
  static const appTitle = 'Your next game,\nin your pocket';
  static const appInfo =
      'Everything on this website, in a free app for Android and iPhone, with the things only a phone can do.';
  static const appPoints = [
    (
      'Booking news on your phone',
      'Know the moment a ground confirms, declines or cancels your booking, even with the app closed. '
          'Managers hear of each new request at once.',
    ),
    ('Nearest grounds first', "Your phone's location puts the closest grounds at the top, with directions a tap away."),
    ('Always a tap away', 'Stay logged in and book a free hour from your home screen, wherever you are.'),
    ('Find a match', 'Your team has a ground but no one to play? Ask for an opponent, and say yes in a tap.'),
  ];
  static const onGooglePlay = 'Get it on Google Play';
  static const onAppStore = 'Download on the App Store';
  static const sameAccount = 'One account for the app and the website';

  /// How to log in to both, by the ways this website offers: [google],
  /// [apple].
  static String sameAccountInfo({required bool google, required bool apple}) {
    final others = [if (google) 'Google', if (apple) 'Apple'];
    final or = others.isEmpty ? '' : ', or the same ${others.join(' or ')} account,';
    return 'Log in with the same email and password$or on both. Your bookings, teams and notifications go with you.';
  }

  // Continue with Google, where Google's button can't work (WebGoogleButton).
  static const googleInAppBrowser = "Google doesn't allow signing in inside apps like Facebook, Messenger or WeChat. "
      'Open this page in Chrome or Safari (from the ⋯ menu), or use your email.';
  static const googleDidntLoad = "Google sign-in didn't load in this browser. Check your internet, or turn off "
      'any blocker for this site, then reload the page. Or use your email.';

  static const appFaq = 'Can I use my account in the app?';
  static const appFaqAnswer = 'Yes. The app and this website share one account, so there is nothing new to sign up for.';
  static const getTheApp = 'Get the Kuzu Help app';
  static const getTheAppInfo = 'Booking news on your phone, the nearest grounds first, and your matches.';
  static const mockTime = '7:42';
  static const mockNow = 'now';
  static const mockSearch = 'Search grounds';
  static const mockNextBooking = 'Your next booking';
  static const mockConfirmedTag = 'Confirmed';
  static const mockDistance = '1.2 km away';

  static const faqTitle = 'Questions, answered';
  static const faqInfo = 'What people ask before their first booking.';
  static const faqs = [
    (
      'Do I need an account to look around?',
      'No. Grounds, their free times and the tournaments are open to everyone. '
          'You only need an account to book a ground or register a team.',
    ),
    (
      'How do bookings work?',
      'Choose a ground, a day and a free hour, and send your booking. Grounds with instant booking '
          'confirm it straight away; at the others the manager confirms it, and you are told either way.',
    ),
    (
      'How do I pay?',
      'Each ground says how it takes payment, such as an advance by mBoB, and what its cancellation '
          'policy is. You see both before you book.',
    ),
    (
      'Can I cancel a booking?',
      'Yes, from My bookings. Each ground says how long before your time you can cancel for free.',
    ),
    (
      'I run a ground. How do I join?',
      'Tap Register your ground and send its details, with no account. The Kuzu Help team checks it and '
          'emails your login; then log in to manage your bookings, times, income and tournaments.',
    ),
  ];

  static const bandTitle = 'Ready to play?';
  static const bandInfo = 'See every ground and its free times. You only need an account when you book.';
  static const browseGrounds = 'Browse grounds';
  static const createAccount = 'Create an account';

  static const footerInfo = 'Book sports grounds and follow tournaments across Bhutan.';
  static const footerExplore = 'Explore';
  static const footerAccount = 'Account';
  static const footerVenues = 'Venues';
  static const madeInBhutan = 'Made in Bhutan';

  // The landing page's pictures of the app (not real bookings).
  static const mockGround = 'Futsal ground';
  static const mockPlace = 'Thimphu';
  static const mockTonight = 'Tonight';
  static const mockSlots = ['6 – 7 pm', '7 – 8 pm', '8 – 9 pm', '9 – 10 pm'];
  static const mockBookedSlot = 2; // which of [mockSlots] is taken
  static const mockChosenSlot = 1; // which is chosen
  static const mockBook = 'Book 7 – 8 pm';
  static const mockConfirmed = 'Booking confirmed';
  static const mockConfirmedWhen = 'Tonight, 7 – 8 pm';
  static const mockCup = 'Futsal cup';
  static const mockCupInfo = 'Registration open · 8 teams';
  static const mockMatchStage = 'Semi-final · Full time';
  static const mockMatch = [('Druk Lions', 3), ('Paro Eagles', 1)]; // the winner first
  static const mockToday = "Today's bookings";
  static const mockTodayInfo = 'Futsal ground · 6 of 8 hours booked';
  static const mockDay = [
    ('5 – 6 pm', 'Booked'),
    ('6 – 7 pm', 'Phone booking'),
    ('7 – 8 pm', 'Request'),
    ('8 – 9 pm', 'Free'),
  ];
  static const mockIncome = 'This week';
  static const mockIncomeDays = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
  static const free = 'Free';
  static const taken = 'Taken';

  static String greeting(DateTime now, String? name) {
    final first = name?.trim().split(RegExp(r'\s+')).first ?? '';
    final part = now.hour < 12
        ? 'Good morning'
        : now.hour < 17
            ? 'Good afternoon'
            : 'Good evening';
    return first.isEmpty ? part : '$part, $first';
  }

  static String copyright(int year) => '© $year Kuzu Help';
}
