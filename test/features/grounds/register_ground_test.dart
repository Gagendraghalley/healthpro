import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sports_services/core/constants/app_constants.dart';
import 'package:sports_services/core/strings/app_strings.dart';
import 'package:sports_services/core/utils/geo_utils.dart';
import 'package:sports_services/core/utils/image_utils.dart';
import 'package:sports_services/shared/models/app_notification.dart';
import 'package:sports_services/shared/models/ground.dart';
import 'package:sports_services/shared/models/venue.dart';
import 'package:sports_services/shared/models/venue_application.dart';
import 'package:sports_services/shared/widgets/dzongkhag_field.dart';
import 'package:sports_services/shared/widgets/required_label.dart';

import '../../helpers/fakes.dart';

// Registering a ground (supabase/updates.sql, section 22): whoever runs one
// sends it from the public pages, with no account; admins approve it (their
// account is made, the ground registered, and their login emailed) or send
// it back with a note, which is emailed too.

const _babesa = GeoPoint(27.4380, 89.6520);

/// Dechen Futsal in Babesa, Thimphu, Nu 1,200 an hour, sent by Sonam Choden.
VenueApplication application({String email = 'sonam@example.com'}) => VenueApplication(
      id: 'application-1',
      status: VerificationStatus.pending,
      venue: const VenueDraft(
        name: 'Dechen Futsal',
        dzongkhag: 'Thimphu',
        town: 'Babesa',
        phone: '+97517123456',
        coordinates: _babesa,
      ),
      ground: const GroundDraft(name: 'Dechen Futsal', sport: Sport.futsal, pricePerHourNu: 1200),
      managerName: 'Sonam Choden',
      managerEmail: email,
      managerPhone: '+97517555555',
      photoPaths: const ['new/2b1f0c8e-6a51-4d2e-9a7c-0d4b8e1f3a21/photo_0.jpg'],
      photoUrls: const ['https://example.supabase.co/storage/v1/object/sign/venue-applications/photo_0.jpg'],
      createdAt: DateTime(2026, 10, 1),
    );

/// A text field whose label has the red * (the application marks its required ones).
Finder starredField(String label) => find.ancestor(
      of: find.byWidgetPredicate((w) => w is RequiredLabel && w.text == label),
      matching: find.byType(TextFormField),
    );

Future<void> type(WidgetTester tester, String label, String text) async {
  final field = starredField(label);
  await tester.ensureVisible(field);
  await tester.pumpAndSettle();
  await tester.enterText(field, text);
  await tester.pumpAndSettle(); // the field scrolls into view as it's typed in
}

/// A photo as small as they come: 1 by 1 pixel.
final _photo = base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=');

/// A visitor, not logged in, on Register your ground from Welcome; picking
/// a photo gives [_photo].
Future<Fakes> openRegisterGround(WidgetTester tester, {List<VenueApplication> applications = const []}) async {
  ImageUtils.debugPicker = (_) async => _photo;
  addTearDown(() => ImageUtils.debugPicker = null);
  final fakes = await pumpApp(tester, myPosition: _babesa, venueApplications: applications);
  await scrollAndTap(tester, find.text(AppStrings.registerGround));
  return fakes;
}

/// Everything the application needs: a photo, the ground, its place, its price, and who runs it.
Future<void> fillIn(WidgetTester tester, {String email = ' Sonam@Example.com '}) async {
  await scrollAndTap(tester, find.text(AppStrings.addGroundPhoto));
  await tapAndSettle(tester, AppStrings.chooseFromGallery);
  await type(tester, AppStrings.venueName, 'Dechen Futsal');
  await type(tester, AppStrings.venuePhone, '17123456');
  await scrollAndTap(tester, find.byType(DzongkhagField));
  await tapAndSettle(tester, 'Thimphu');
  await scrollAndTap(tester, find.text(AppStrings.useMyLocation));
  await type(tester, AppStrings.pricePerHour, '1200');
  await type(tester, AppStrings.yourName, 'Sonam Choden');
  await type(tester, AppStrings.yourEmail, email);
  await type(tester, AppStrings.yourMobile, '17555555');
}

void main() {
  group('whoever runs a ground', () {
    testWidgets('sends it from Welcome with no account, and hears their login comes by email', (tester) async {
      final fakes = await openRegisterGround(tester);
      expect(find.text(AppStrings.registerGroundIntro), findsOneWidget);
      expect(find.text(AppStrings.signUpTitle), findsNothing); // no signing up first

      await scrollAndTap(tester, find.text(AppStrings.sendForApproval));
      for (final problem in [
        AppStrings.fixFieldsMarked,
        AppStrings.addGroundPhotos,
        AppStrings.enterVenueName,
        AppStrings.putOnMap,
        AppStrings.enterPrice,
        AppStrings.enterYourName,
        AppStrings.invalidEmail,
      ]) {
        expect(find.text(problem), findsOneWidget, reason: problem);
      }
      expect(find.text(AppStrings.invalidMobile), findsNWidgets(2)); // the ground's and theirs
      expect(find.text(AppStrings.chooseDzongkhag), findsOneWidget); // Thimphu or Paro, the ones open so far
      expect(fakes.venueApplications.sent, isEmpty);

      await fillIn(tester);
      expect(find.text(AppStrings.coverLabel), findsOneWidget); // the first photo
      await scrollAndTap(tester, find.text(AppStrings.sendForApproval));

      final sent = fakes.venueApplications.sent.single;
      expect((sent.venue.name, sent.venue.dzongkhag, sent.venue.coordinates), ('Dechen Futsal', 'Thimphu', _babesa));
      expect((sent.venue.phone, sent.ground.pricePerHourNu), ('+97517123456', 1200));
      expect((sent.name, sent.email, sent.phone, sent.photos), ('Sonam Choden', 'sonam@example.com', '+97517555555', 1));
      expect(find.text(AppStrings.groundSentTitle('Dechen Futsal')), findsOneWidget);
      expect(find.text(AppStrings.groundSentInfo('sonam@example.com')), findsOneWidget);
    });

    testWidgets('one sent with the same email waits for the first', (tester) async {
      final fakes = await openRegisterGround(tester, applications: [application()]);
      await fillIn(tester, email: 'sonam@example.com');
      await scrollAndTap(tester, find.text(AppStrings.sendForApproval));
      expect(find.text('A ground sent with this email is waiting to be checked already'), findsOneWidget);
      expect(fakes.venueApplications.sent, isEmpty);
    });

    testWidgets('a photo taken off is not sent', (tester) async {
      final fakes = await openRegisterGround(tester);
      await fillIn(tester);
      await tester.ensureVisible(find.byTooltip(AppStrings.removePhoto));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip(AppStrings.removePhoto));
      await tester.pumpAndSettle();
      await scrollAndTap(tester, find.text(AppStrings.sendForApproval));
      expect(find.text(AppStrings.addGroundPhotos), findsOneWidget);
      expect(fakes.venueApplications.sent, isEmpty);
    });
  });

  group('admins', () {
    Future<Fakes> openApplication(WidgetTester tester, {void Function(FakeVenueApplicationRepository)? setUp}) async {
      final fakes = await pumpApp(
        tester,
        role: UserRole.admin,
        loggedIn: true,
        hasPassword: true,
        venueApplications: [application()],
      );
      setUp?.call(fakes.venueApplications);
      await tester.tap(find.byTooltip(AppStrings.settings));
      await tester.pumpAndSettle();
      await scrollAndTap(tester, find.text(AppStrings.sportsVenues));
      expect(find.text(AppStrings.applicationsWaiting(1)), findsOneWidget);
      await tapAndSettle(tester, AppStrings.groundApplications);
      expect(find.text(AppStrings.applicationStatusLabel(VerificationStatus.pending)), findsOneWidget);
      await tapAndSettle(tester, 'Dechen Futsal');
      return fakes;
    }

    testWidgets('see all that was sent, and approve it: the ground is registered and the login emailed',
        (tester) async {
      final fakes = await openApplication(tester);
      expect(find.text(AppStrings.coverLabel), findsOneWidget);
      for (final shown in ['Babesa, Thimphu', '+97517123456', 'Nu. 1,200', 'Sonam Choden', 'sonam@example.com']) {
        final fact = find.textContaining(shown, findRichText: true);
        await tester.scrollUntilVisible(fact, 200, scrollable: find.byType(Scrollable).first);
        expect(fact, findsWidgets, reason: shown);
      }

      await scrollAndTap(tester, find.text(AppStrings.approveGround));
      expect(find.text(AppStrings.groundApprovedTitle), findsOneWidget);
      expect(find.text(AppStrings.loginEmailed('sonam@example.com')), findsOneWidget);
      expect(find.textContaining(FakeVenueApplicationRepository.temporaryPassword), findsOneWidget); // to pass on
      expect(find.text(AppStrings.choosesOwnPassword), findsOneWidget);

      await tapAndSettle(tester, AppStrings.done);
      final venue = fakes.venues.venues.last;
      expect((venue.name, venue.managerId, venue.dzongkhag), ('Dechen Futsal', 'manager-of-application-1', 'Thimphu'));
      expect(fakes.venues.savedGrounds.single.pricePerHourNu, 1200);
      expect(fakes.venueApplications.applications.single.isApproved, isTrue);
      expect(find.text(AppStrings.approveGround), findsNothing); // on the ground's page now
    });

    testWidgets("when the email can't go, the admin passes the login on", (tester) async {
      await openApplication(tester, setUp: (f) => f.emailError = "emails aren't set up (SMTP_USER and SMTP_PASS)");
      await scrollAndTap(tester, find.text(AppStrings.approveGround));
      expect(find.text(AppStrings.loginNotEmailed("emails aren't set up (SMTP_USER and SMTP_PASS)")), findsOneWidget);
      expect(find.textContaining(FakeVenueApplicationRepository.temporaryPassword), findsOneWidget);
    });

    testWidgets('an email with an account already logs in as before', (tester) async {
      await openApplication(tester, setUp: (f) => f.emailHasAccount = true);
      await scrollAndTap(tester, find.text(AppStrings.approveGround));
      expect(find.text(AppStrings.usesOwnAccount), findsOneWidget);
      expect(find.textContaining(AppStrings.temporaryPassword), findsNothing);
    });

    testWidgets("an email whose account can't run a ground is refused, saying why", (tester) async {
      const why = "This email is an admin's or a worker's account, or a deactivated one, so it can't run a ground.";
      final fakes = await openApplication(tester, setUp: (f) => f.refusal = why);
      await scrollAndTap(tester, find.text(AppStrings.approveGround));
      expect(find.text(why), findsOneWidget);
      expect(fakes.venues.added, isEmpty);
      expect(fakes.venueApplications.applications.single.isPending, isTrue);
    });

    testWidgets("when the function can't be reached, the admin is told how to set it up", (tester) async {
      final fakes = await openApplication(tester, setUp: (f) => f.unreachable = true);
      await scrollAndTap(tester, find.text(AppStrings.approveGround));
      expect(find.text(AppStrings.reviewSetupMissing), findsOneWidget);
      expect(fakes.venueApplications.applications.single.isPending, isTrue);
    });

    testWidgets('or send it back, saying what to change: it is emailed to them', (tester) async {
      final fakes = await openApplication(tester);

      await scrollAndTap(tester, find.text(AppStrings.sendBack));
      final dialog = find.byType(AlertDialog);
      final confirm = find.descendant(of: dialog, matching: find.text(AppStrings.sendBack));
      await tester.tap(confirm); // with no note
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.sendBackNoteNeeded), findsOneWidget);
      await tester.enterText(find.descendant(of: dialog, matching: find.byType(TextField)), 'Blurry photos');
      await tester.tap(confirm);
      await tester.pumpAndSettle();

      final answered = fakes.venueApplications.applications.single;
      expect((answered.isRejected, answered.adminNote), (true, 'Blurry photos'));
      expect(fakes.venues.added, isEmpty);
      expect(find.text(AppStrings.groundSentBack('Sonam Choden')), findsOneWidget);
      expect(find.text(AppStrings.approveGround), findsNothing); // answered
    });

    testWidgets('the notification opens what was sent', (tester) async {
      await pumpApp(
        tester,
        role: UserRole.admin,
        loggedIn: true,
        hasPassword: true,
        venueApplications: [application()],
        notifications: [
          AppNotification(
            id: 'n1',
            type: NotificationTypes.venueApplication,
            data: const {'application_id': 'application-1', 'venue_name': 'Dechen Futsal', 'name': 'Sonam Choden'},
            createdAt: DateTime.now(),
          ),
        ],
      );
      await tester.tap(find.byTooltip(AppStrings.notifications));
      await tester.pumpAndSettle();
      await tapAndSettle(tester, 'Sonam Choden wants to list Dechen Futsal');
      expect(find.text(AppStrings.applicationStatusLabel(VerificationStatus.pending)), findsOneWidget);
      expect(find.text('Dechen Futsal'), findsOneWidget);
    });
  });

  test('once approved, the new manager is told so when they log in', () {
    expect(AppStrings.notificationTitle(NotificationTypes.venueAssigned, {'venue_name': 'Dechen Futsal', 'approved': true}),
        AppStrings.groundApproved('Dechen Futsal'));
    expect(AppStrings.notificationTitle(NotificationTypes.venueAssigned, {'venue_name': 'Dechen Futsal'}),
        'You now run Dechen Futsal');
  });
}
