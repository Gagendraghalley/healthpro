import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sports_services/core/constants/app_constants.dart';
import 'package:sports_services/core/strings/app_strings.dart';
import 'package:sports_services/core/utils/geo_utils.dart';
import 'package:sports_services/shared/models/ground_lead.dart';
import 'package:sports_services/shared/widgets/dzongkhag_field.dart';
import 'package:sports_services/shared/widgets/required_label.dart';

import '../../helpers/fakes.dart';

// Grounds to invite (supabase/updates.sql, section 23): grounds found on the
// web before their managers are on Kuzu Help. Admins call them, note how it
// went, and put their details right.

const _bebena = GroundLead(
  id: 'lead-bebena',
  name: 'Bebena Sports Center',
  sports: [Sport.futsal, Sport.badminton],
  dzongkhag: 'Thimphu',
  town: 'Hejo',
  phone: '+97577922744',
  links: ['https://bhutansports.com/'],
  sources: ['https://bhutansports.com/court-rates/'],
  isIndoor: true,
  pricePerHourNu: 800,
  notes: 'Also called Bebena Futsal.',
  confidence: GroundLeadConfidence.high,
);
const _areaOne = GroundLead(
  id: 'lead-area-one',
  name: 'Area One Futsal',
  sports: [Sport.futsal],
  dzongkhag: 'Thimphu',
  phone: '+97517308427',
  confidence: GroundLeadConfidence.low,
);
const _debsi = GroundLead(
  id: 'lead-debsi',
  name: 'Debsi Futsal & Bubbles',
  dzongkhag: 'Thimphu',
  town: 'Debsi',
  status: GroundLeadStatus.called,
  adminNote: 'Call back Monday',
  confidence: GroundLeadConfidence.high,
);
const _stadium = GroundLead(
  id: 'lead-stadium',
  name: 'Changlimithang Stadium',
  kind: GroundLeadKind.public,
  dzongkhag: 'Thimphu',
  town: 'Changlimithang',
);

/// An admin on Settings -> Sports grounds -> Grounds to invite.
Future<Fakes> openLeads(WidgetTester tester, {List<GroundLead> leads = const [_bebena, _areaOne, _debsi, _stadium]}) async {
  final fakes = await pumpApp(tester, role: UserRole.admin, loggedIn: true, hasPassword: true, groundLeads: leads);
  await tester.tap(find.byTooltip(AppStrings.settings));
  await tester.pumpAndSettle();
  await scrollAndTap(tester, find.text(AppStrings.sportsVenues));
  await tapAndSettle(tester, AppStrings.groundLeads);
  return fakes;
}

/// Scrolls [finder] into view (the chips scroll sideways), then taps it.
Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> tapChip(WidgetTester tester, String label) => tapVisible(tester, find.widgetWithText(ChoiceChip, label));

/// The text field labelled [label] with the red * (the form's one needed field).
Finder starredField(String label) => find.ancestor(
      of: find.byWidgetPredicate((w) => w is RequiredLabel && w.text == label),
      matching: find.byType(TextFormField),
    );

Future<void> typeIn(WidgetTester tester, Finder field, String text) async {
  await tester.ensureVisible(field);
  await tester.pumpAndSettle();
  await tester.enterText(field, text);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Sports grounds says how many private grounds are left to call', (tester) async {
    await pumpApp(tester,
        role: UserRole.admin, loggedIn: true, hasPassword: true, groundLeads: const [_bebena, _areaOne, _debsi]);
    await tester.tap(find.byTooltip(AppStrings.settings));
    await tester.pumpAndSettle();
    await scrollAndTap(tester, find.text(AppStrings.sportsVenues));
    expect(find.text(AppStrings.groundLeadsToCall(2)), findsOneWidget);
  });

  testWidgets('the private grounds still to call come first, the surest on top; others by the chips',
      (tester) async {
    await openLeads(tester);
    expect(find.text('Bebena Sports Center'), findsOneWidget);
    expect(find.text('Area One Futsal'), findsOneWidget);
    expect(find.text('Debsi Futsal & Bubbles'), findsNothing); // called already
    expect(find.text('Changlimithang Stadium'), findsNothing); // public: not to invite
    expect(tester.getTopLeft(find.text('Bebena Sports Center')).dy,
        lessThan(tester.getTopLeft(find.text('Area One Futsal')).dy));
    expect(find.text(AppStrings.unconfirmed), findsOneWidget); // Area One's only source is old

    await tapChip(tester, '${AppStrings.groundLeadStatusLabel(GroundLeadStatus.called)} (1)');
    expect(find.text('Debsi Futsal & Bubbles'), findsOneWidget);
    expect(find.text('Bebena Sports Center'), findsNothing);

    await tapVisible(tester, find.widgetWithText(FilterChip, AppStrings.privateGroundsOnly));
    await tapChip(tester, '${AppStrings.allStatuses} (4)');
    expect(find.text('Changlimithang Stadium'), findsOneWidget);
  });

  testWidgets("once there's more than one dzongkhag, a chip shows each one's", (tester) async {
    const woochu = GroundLead(
      id: 'lead-woochu',
      name: 'Woochu Sports Arena',
      dzongkhag: 'Paro',
      town: 'Woochu',
      phone: '+97516180205',
      confidence: GroundLeadConfidence.high,
    );
    await openLeads(tester, leads: const [_bebena, _areaOne, _debsi, woochu]);
    expect(find.text('Woochu Sports Arena'), findsOneWidget);
    expect(find.text('Bebena Sports Center'), findsOneWidget);

    await tapChip(tester, 'Paro (1)');
    expect(find.text('Woochu Sports Arena'), findsOneWidget);
    expect(find.text('Bebena Sports Center'), findsNothing);
    expect(find.widgetWithText(ChoiceChip, '${AppStrings.groundLeadStatusLabel(GroundLeadStatus.fresh)} (1)'),
        findsOneWidget);

    await tapChip(tester, '${AppStrings.allDzongkhags} (3)');
    expect(find.text('Bebena Sports Center'), findsOneWidget);
  });

  testWidgets('with one dzongkhag, there are no dzongkhag chips', (tester) async {
    await openLeads(tester);
    expect(find.widgetWithText(ChoiceChip, 'Thimphu (2)'), findsNothing);
  });

  testWidgets('the search finds grounds by area or phone as it is typed', (tester) async {
    await openLeads(tester);

    await tester.enterText(find.byType(TextField), 'hejo');
    await tester.pumpAndSettle();
    expect(find.text('Bebena Sports Center'), findsOneWidget);
    expect(find.text('Area One Futsal'), findsNothing);

    await tester.enterText(find.byType(TextField), '17308');
    await tester.pumpAndSettle();
    expect(find.text('Area One Futsal'), findsOneWidget);
    expect(find.text('Bebena Sports Center'), findsNothing);
  });

  testWidgets("a ground's page: call it, mark it called, and keep a note; it leaves To call", (tester) async {
    final fakes = await openLeads(tester);
    await tapAndSettle(tester, 'Bebena Sports Center');
    expect(find.text(AppStrings.call), findsOneWidget);
    expect(find.text(AppStrings.whatsapp), findsOneWidget);
    expect(find.textContaining('Also called Bebena Futsal.', findRichText: true), findsOneWidget);
    expect(find.text('bhutansports.com/'), findsOneWidget); // its page, to open

    await tapChip(tester, AppStrings.groundLeadStatusLabel(GroundLeadStatus.called));
    expect(fakes.admin.leads.first.status, GroundLeadStatus.called);
    expect(find.text(AppStrings.groundLeadMarked(GroundLeadStatus.called)), findsOneWidget);

    await typeIn(tester, find.byType(TextField), 'Spoke to Karma. Interested, call back Friday.');
    await scrollAndTap(tester, find.text(AppStrings.saveNote));
    expect(fakes.admin.leads.first.adminNote, 'Spoke to Karma. Interested, call back Friday.');
    expect(fakes.admin.leads.first.status, GroundLeadStatus.called); // the note keeps it

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Bebena Sports Center'), findsNothing); // not to call any more
    expect(find.text('Area One Futsal'), findsOneWidget);
  });

  testWidgets('a ground with no phone says so, and has no Call', (tester) async {
    await openLeads(tester, leads: const [_debsi]);
    await tapChip(tester, '${AppStrings.groundLeadStatusLabel(GroundLeadStatus.called)} (1)');
    await tapAndSettle(tester, 'Debsi Futsal & Bubbles');
    expect(find.text(AppStrings.noLeadPhone), findsOneWidget);
    expect(find.text(AppStrings.call), findsNothing);
    expect(find.text('Call back Monday'), findsOneWidget); // its note so far
  });

  testWidgets('correcting details: the name is needed and the phone checked, then it is saved', (tester) async {
    final fakes = await openLeads(tester);
    await tapAndSettle(tester, 'Area One Futsal');
    await tester.tap(find.byTooltip(AppStrings.correctDetails));
    await tester.pumpAndSettle();
    expect(find.textContaining(AppStrings.requiredNote, findRichText: true), findsOneWidget);

    await typeIn(tester, starredField(AppStrings.venueName), '');
    await typeIn(tester, find.widgetWithText(TextFormField, AppStrings.leadPhone), '123');
    await tester.tap(find.text(AppStrings.save));
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.enterVenueName), findsOneWidget);
    expect(find.text(AppStrings.invalidLeadPhone), findsOneWidget);
    expect(find.text(AppStrings.fixFieldsMarked), findsOneWidget);
    expect(fakes.admin.savedLeads, isEmpty);

    await typeIn(tester, starredField(AppStrings.venueName), 'Area 1 Futsal');
    await typeIn(tester, find.widgetWithText(TextFormField, AppStrings.leadPhone), '2322345'); // a landline
    await tapVisible(tester, find.widgetWithText(FilterChip, AppStrings.sportLabel(Sport.badminton)));
    await typeIn(tester, find.widgetWithText(TextFormField, AppStrings.leadPrice), '1000');
    await tester.tap(find.text(AppStrings.save));
    await tester.pumpAndSettle();

    final saved = fakes.admin.savedLeads.single;
    expect((saved.name, saved.phone, saved.pricePerHourNu), ('Area 1 Futsal', '+9752322345', 1000));
    expect(saved.sports, [Sport.futsal, Sport.badminton]);
    expect(saved.status, GroundLeadStatus.fresh); // still to call
    expect(find.text(AppStrings.groundLeadSaved), findsOneWidget);
    expect(find.text('Area 1 Futsal'), findsOneWidget); // back on its page
  });

  testWidgets('a ground the research missed is added by hand, in any dzongkhag, and opens on its page', (tester) async {
    final fakes = await openLeads(tester);
    await tapAndSettle(tester, AppStrings.addGroundLead);

    // Its name and dzongkhag are needed.
    await tester.tap(find.text(AppStrings.save));
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.enterVenueName), findsOneWidget);
    expect(find.text(AppStrings.chooseDzongkhag), findsOneWidget);
    expect(fakes.admin.leads, hasLength(4));

    await typeIn(tester, starredField(AppStrings.venueName), 'Chamkhar Futsal');
    // A dzongkhag not open yet: grounds are found before it opens.
    await tapVisible(tester, find.byType(DzongkhagField));
    await tapAndSettle(tester, 'Bumthang');
    await tapVisible(tester, find.widgetWithText(FilterChip, AppStrings.sportLabel(Sport.futsal)));
    await typeIn(tester, find.widgetWithText(TextFormField, AppStrings.leadArea), 'Chamkhar');
    await typeIn(tester, find.widgetWithText(TextFormField, AppStrings.leadPhone), '17123456');
    await tester.tap(find.text(AppStrings.save));
    await tester.pumpAndSettle();

    final added = fakes.admin.leads.last;
    expect((added.name, added.dzongkhag, added.town, added.phone), ('Chamkhar Futsal', 'Bumthang', 'Chamkhar', '+97517123456'));
    expect((added.kind, added.status), (GroundLeadKind.business, GroundLeadStatus.fresh)); // to call
    expect(added.sports, [Sport.futsal]);
    expect(find.text(AppStrings.groundLeadAdded('Chamkhar Futsal')), findsOneWidget);
    expect(find.text(AppStrings.whereYouAre), findsOneWidget); // on its page, to call it
  });

  testWidgets('adding one the list has already is refused, saying so', (tester) async {
    final fakes = await openLeads(tester);
    await tapAndSettle(tester, AppStrings.addGroundLead);
    await typeIn(tester, starredField(AppStrings.venueName), 'Bebena  sports-center');
    await tapVisible(tester, find.byType(DzongkhagField));
    await tapAndSettle(tester, 'Thimphu');
    await tester.tap(find.text(AppStrings.save));
    await tester.pumpAndSettle();

    expect(find.text(AppStrings.groundLeadNameTaken('Thimphu')), findsOneWidget);
    expect(fakes.admin.leads, hasLength(4));
  });

  testWidgets('a name another ground in the dzongkhag has is refused, saying so', (tester) async {
    final fakes = await openLeads(tester);
    await tapAndSettle(tester, 'Area One Futsal');
    await tester.tap(find.byTooltip(AppStrings.correctDetails));
    await tester.pumpAndSettle();

    // The same name as Bebena's, spaces and punctuation aside.
    await typeIn(tester, starredField(AppStrings.venueName), 'Bebena Sports-Center');
    await tester.tap(find.text(AppStrings.save));
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.groundLeadNameTaken('Thimphu')), findsOneWidget);
    expect(fakes.admin.savedLeads, isEmpty);
    expect(find.text(AppStrings.correctDetails), findsOneWidget); // still on the form, to change it
  });

  testWidgets('with none found yet, the list says how to find them', (tester) async {
    await openLeads(tester, leads: const []);
    expect(find.text(AppStrings.noGroundLeads), findsOneWidget);
  });

  testWidgets('a ground that wants to join is registered from its page, filled in, and marked Joined', (tester) async {
    final fakes = await openLeads(tester);
    await tapAndSettle(tester, 'Bebena Sports Center');
    await scrollAndTap(tester, find.text(AppStrings.registerThisGround));

    // Register a ground, with what the research found.
    expect(find.text(AppStrings.fromGroundLead), findsOneWidget);
    expect(find.text('Bebena Sports Center'), findsOneWidget); // its name, in the field
    expect(find.text('77922744'), findsNWidgets(2)); // its phone, and the manager's to start with
    expect(find.text('800'), findsOneWidget);
    await enterField(tester, AppStrings.managerName, 'Dorji Wangmo');
    await enterField(tester, AppStrings.managerEmail, 'dorji@example.com');
    await tester.pumpAndSettle();
    await scrollAndTap(tester, find.text(AppStrings.registerVenue));

    final added = fakes.venues.added.single;
    expect((added.name, added.dzongkhag, added.town, added.phone), ('Bebena Sports Center', 'Thimphu', 'Hejo', '+97577922744'));
    final ground = fakes.venues.savedGrounds.single;
    expect((ground.sport, ground.pricePerHourNu, ground.isIndoor), (Sport.futsal, 800, true));
    expect(fakes.venues.accounts.single.phone, '+97577922744');
    final lead = fakes.admin.leads.firstWhere((l) => l.id == _bebena.id);
    expect((lead.status, lead.venueId), (GroundLeadStatus.joined, 'venue-new-1'));
  });

  testWidgets("registering one whose research found it on the map starts on the map: Google's link, or OpenStreetMap's",
      (tester) async {
    const spg = GroundLead(
      id: 'lead-spg',
      name: 'SPG Futsal Complex',
      dzongkhag: 'Thimphu',
      links: ['https://www.google.com/maps?q=27.3823429,89.4529269'],
    );
    const babesa = GroundLead(
      id: 'lead-babesa',
      name: 'Babesa Futsal Ground (BFG)',
      dzongkhag: 'Thimphu',
      links: ['https://mapcarta.com/W1027613628'],
    );
    final fakes = await openLeads(tester, leads: const [spg, babesa]);
    fakes.location.osmPlaces['https://mapcarta.com/W1027613628'] = const GeoPoint(27.42904, 89.64549);

    await tapAndSettle(tester, 'SPG Futsal Complex');
    await scrollAndTap(tester, find.text(AppStrings.registerThisGround));
    expect(find.text(const GeoPoint(27.3823429, 89.4529269).label), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tapAndSettle(tester, 'Babesa Futsal Ground (BFG)');
    await scrollAndTap(tester, find.text(AppStrings.registerThisGround));
    expect(find.text(const GeoPoint(27.42904, 89.64549).label), findsOneWidget);
  });

  testWidgets(
      'Find it on the map looks the ground up by its name and dzongkhag, then shorter, and the one chosen is its place',
      (tester) async {
    final fakes = await openLeads(tester, leads: const [_debsi]);
    const debsi = GeoPoint(27.4310920, 89.6389428);
    // The map knows it as Debsi Futsal, without '& Bubbles'.
    fakes.location.places['Debsi Futsal, Thimphu'] = [
      (name: 'Debsi Futsal', address: 'Debsi Futsal, Tserina Lam, Debsi, Thimphu', place: debsi),
    ];
    await tapChip(tester, '${AppStrings.groundLeadStatusLabel(GroundLeadStatus.called)} (1)');
    await tapAndSettle(tester, 'Debsi Futsal & Bubbles');
    await scrollAndTap(tester, find.text(AppStrings.registerThisGround));
    expect(find.text(AppStrings.notOnMapYet), findsOneWidget);

    await scrollAndTap(tester, find.text(AppStrings.findOnMap));
    expect(fakes.location.searches,
        ['Debsi Futsal & Bubbles, Thimphu', 'Debsi Futsal & Bubbles', 'Debsi Futsal, Thimphu']);
    expect(find.text(AppStrings.placesFound), findsOneWidget);
    await tapAndSettle(tester, 'Debsi Futsal');
    expect(find.text(debsi.label), findsOneWidget);
  });

  testWidgets("a ground the map doesn't know by its name says so, after looking for its name alone", (tester) async {
    final fakes = await openLeads(tester, leads: const [_areaOne]);
    await tapAndSettle(tester, 'Area One Futsal');
    await scrollAndTap(tester, find.text(AppStrings.registerThisGround));
    await scrollAndTap(tester, find.text(AppStrings.findOnMap));
    expect(fakes.location.searches, ['Area One Futsal, Thimphu', 'Area One Futsal']);
    expect(find.text(AppStrings.notFoundOnMap), findsOneWidget);
    expect(find.text(AppStrings.notOnMapYet), findsOneWidget);
  });

  test("a ground to invite's place comes from its links: Google's coordinates, or its OpenStreetMap page", () {
    const lead = GroundLead(
      id: 'lead',
      name: 'Somewhere',
      dzongkhag: 'Paro',
      links: ['https://www.facebook.com/somewhere', 'https://mapcarta.com/N13925209072'],
      sources: ['https://www.google.com/maps?q=27.3823429,89.4529269'],
    );
    expect(lead.mapPlace, const GeoPoint(27.3823429, 89.4529269));
    expect(lead.osmLink, 'https://mapcarta.com/N13925209072');
    expect(_bebena.mapPlace, isNull);
    expect(_bebena.osmLink, isNull);
    // Coordinates outside Bhutan aren't its place.
    expect(const GroundLead(id: 'x', name: 'Far', dzongkhag: 'Paro', links: ['https://maps.google.com/?q=51.5,-0.12']).mapPlace,
        isNull);
  });

  testWidgets('a ground that has joined, said no or is wrong has no Register this ground', (tester) async {
    await openLeads(tester, leads: [
      const GroundLead(id: 'lead-no', name: 'Said No Futsal', dzongkhag: 'Thimphu', status: GroundLeadStatus.declined),
    ]);
    await tapChip(tester, '${AppStrings.groundLeadStatusLabel(GroundLeadStatus.declined)} (1)');
    await tapAndSettle(tester, 'Said No Futsal');
    expect(find.text(AppStrings.registerThisGround), findsNothing);
  });

  test("the WhatsApp to a manager greets them by their ground's name and links the website and the guide", () {
    final message = AppStrings.inviteMessage(
      ground: 'Bebena Sports Center',
      site: 'https://kuzuhelp.com',
      guide: 'https://kuzuhelp.com/kuzu-help-features.pdf',
    );
    expect(message, startsWith('Kuzuzangpo la, Bebena Sports Center!'));
    expect(message, contains('Kuzu Help (https://kuzuhelp.com)'));
    expect(message, contains('https://kuzuhelp.com/kuzu-help-features.pdf'));
    expect(message, contains('more about it on our website'));
    expect(message, contains('create your login'));
    expect(message, isNot(contains('free month')));

    // No website to link to: neither link.
    final without = AppStrings.inviteMessage(ground: 'Bebena Sports Center');
    expect(without, isNot(contains('(')));
    expect(without, isNot(contains('PDF')));
  });
}
