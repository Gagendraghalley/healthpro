import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:gym_membership/gym_membership.dart';
import 'package:gym_membership/src/data/exports.dart';
import 'package:gym_membership/src/data/receipts.dart';
import 'package:gym_membership/src/data/follow_ups.dart';
import 'package:gym_membership/src/data/receivables.dart';
import 'package:gym_membership/src/screens/members_screens.dart';
import 'package:gym_membership/src/widgets/delete_member_dialog.dart';
import 'package:gym_membership/src/widgets/follow_up_widgets.dart';
import 'package:gym_membership/src/widgets/receipt_view.dart';
import 'package:health_pro_core/health_pro_core.dart';

DateTime day(int offset) {
  final t = BhutanTime.today();
  return DateTime(t.year, t.month, t.day + offset);
}

GymSubscription sub(String id, int from, int to, {String status = SubscriptionStatus.active, String? paymentId}) =>
    GymSubscription(
      id: id,
      venueId: 'g1',
      memberId: 'm1',
      gymMemberId: 'm1',
      planName: 'Monthly',
      durationDays: 30,
      price: 1500,
      status: status,
      startDate: day(from),
      endDate: day(to),
      requestedAt: DateTime.now().toUtc(),
      paymentId: paymentId,
    );

GymPause pause(int from, int to, {String member = 'm1', String? reason}) => GymPause(
      id: 'pz$from',
      venueId: 'g1',
      gymMemberId: member,
      startDate: day(from),
      endDate: day(to),
      reason: reason,
    );

final member = GymMember.fromJson({
  'id': 'm1',
  'venue_id': 'g1',
  'code': 'K7P9QA',
  'qr_token': '0123456789abcdef0123456789abcdef',
  'full_name': 'Karma Wangmo',
  'phone': '+97517123456',
  'email': 'karma@example.bt',
  'blood_group': 'B+',
  'date_of_birth': '1995-04-12',
  'medical_notes': 'Asthma',
  'joined_on': '2026-11-01',
  'created_at': '2026-11-01T03:00:00Z',
});

final receiptJson = {
  'payment_id': 'pay1',
  'receipt_no': 12,
  'paid_at': '2026-11-18T04:30:00Z',
  'amount': 4500,
  'method': 'mbob',
  'reference': '123456789',
  'status': 'completed',
  'gym_name': 'Peak <Fitness> & Co',
  'gym_phone': '+97517000301',
  'gym_address': 'Changzamtok, Thimphu',
  'member_name': 'Karma Wangmo',
  'member_code': 'K7P9QA',
  'member_phone': '+97517123456',
  'plan_name': 'Monthly',
  'start_date': '2026-11-18',
  'end_date': '2027-02-18',
  'received_by': 'Dawa Desk',
};

void main() {
  group('pausing', () {
    test('a running pause makes them paused; one planned or over does not', () {
      final subs = [sub('s1', -10, 20)];
      expect(standingOf(subs, day(0), pause: pause(-2, 5)), MemberStanding.paused);
      expect(standingOf(subs, day(0), pause: pause(3, 9)), MemberStanding.active);
      expect(standingOf(subs, day(0)), MemberStanding.active);
    });

    test('the open pause is the one running or planned, for that member', () {
      final all = [pause(-20, -11), pause(3, 9), pause(-1, 4, member: 'm2')];
      expect(openPauseOf(all, 'm1', day(0))!.startDate, day(3));
      expect(openPauseOf(all, 'm2', day(0))!.gymMemberId, 'm2');
      expect(openPauseOf([pause(-20, -11)], 'm1', day(0)), isNull);
      expect(pause(3, 9).days, 7);
      expect(pause(3, 9).isUpcomingOn(day(0)), isTrue);
    });

    test('until when they run after a pause: everything from its first day moves, as the database does', () {
      final subs = [sub('old', -90, -60, status: SubscriptionStatus.expired), sub('now', -10, 20), sub('next', 20, 50)];
      expect(runsUntilAfterPause(subs, day(5), 14), day(64));
      expect(runningOn(subs, day(5))!.id, 'now');
      expect(runningOn(subs, day(30))!.id, 'next');
      expect(runningOn(subs, day(80)), isNull);
      expect(runsUntilAfterPause(subs, day(80), 14), isNull);
    });
  });

  group('receipts', () {
    final r = Receipt.fromJson(receiptJson);

    test('read from the database, numbered, with the JRN', () {
      expect(r.number, 'No. 000012');
      expect(receiptNumber(7), '000007');
      expect(r.referenceLine, 'JRN 123456789');
      expect(r.period, '${formatDate(DateTime(2026, 11, 18))} to ${formatDate(DateTime(2027, 2, 18))}');
      expect(r.lines.map((l) => l.$1), ['Received from', 'Member code', 'Package', 'Valid', 'Paid by', 'Reference', 'Received by']);
      expect(r.fileName, isNot(contains('<')));
    });

    test('with GST in the fee: a tax invoice, with the TPN and the GST; the amount is the same', () {
      final g = Receipt.fromJson({...receiptJson, 'gst': 214, 'gst_rate': 5, 'gst_number': 'BAB12345'});
      expect(g.lines.sublist(g.lines.length - 3), [('TPN', 'BAB12345'), ('Before GST', formatNu(4286)), ('GST 5%', formatNu(214))]);
      expect(g.message, allOf(contains('Tax invoice No. 000012'), contains('Amount: *${formatNu(4500)}*')));
      expect(g.html, contains('TAX INVOICE No. 000012'));
      expect(r.html, isNot(contains('TAX INVOICE')));
    });

    test("as a WhatsApp message: a package's invoice, paid", () {
      expect(r.message, startsWith('*Peak <Fitness> & Co*\nPackage invoice No. 000012 · ${formatDate(BhutanTime.toBhutan(r.paidAt))}'));
      expect(r.message, contains('Amount: *${formatNu(4500)}*\nStatus: Paid'));
      expect(r.message, contains('Reference: JRN 123456789'));
      final refunded = Receipt.fromJson({...receiptJson, 'status': 'refunded'});
      expect(refunded.message, contains('(refunded)'));
      expect(refunded.message, isNot(contains('Status: Paid')));
      expect(Receipt.fromJson({...receiptJson, 'plan_name': null}).message, contains('\nReceipt No. 000012'));
    });

    test('on a thermal roll: its width, its lines, black only, words escaped', () {
      final roll = receiptHtml(r.printed, ReceiptPrinter.thermal58);
      expect(roll, contains('width: 48mm'));
      expect(roll, contains('Peak &lt;Fitness&gt; &amp; Co'));
      expect(roll, contains('PACKAGE INVOICE'));
      expect(roll, contains('Receipt No.</td><td class="r">000012'));
      expect(roll, contains('Received from'));
      expect(roll, contains('AMOUNT'));
      expect(roll, isNot(contains('#5B6478')));
      expect(receiptHtml(r.printed, ReceiptPrinter.thermal80), contains('width: 72mm'));
      expect(receiptHtml(Receipt.fromJson({...receiptJson, 'status': 'refunded'}).printed, ReceiptPrinter.thermal80), contains('REFUNDED'));
    });

    test('as a page to print, its words escaped', () {
      expect(r.html, contains('Peak &lt;Fitness&gt; &amp; Co'));
      expect(r.html, isNot(contains('<Fitness>')));
      expect(r.html, contains('RECEIPT No. 000012'));
      expect(Receipt.fromJson({...receiptJson, 'status': 'refunded'}).html, contains('Refunded'));
    });

    testWidgets('the receipt opens with its paper and ways to send it', (tester) async {
      await tester.pumpWidget(ProviderScope(
        overrides: [gymReceiptProvider.overrideWith((ref, id) async => r)],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(child: TextButton(onPressed: () => showReceipt(context, 'pay1'), child: const Text('Open'))),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('RECEIPT No. 000012'), findsOneWidget);
      expect(find.text('Dawa Desk'), findsOneWidget);
      expect(find.text(formatNu(4500)), findsOneWidget);
      expect(find.text('Send invoice on WhatsApp'), findsOneWidget);
      expect(find.text('Share'), findsOneWidget, reason: 'a phone shares the picture');
      expect(find.text('Print'), findsNothing, reason: 'printing is on the website');
    });
  });

  group('exports', () {
    test('members: details, package, until when, and where they stand', () {
      final data = MembersExport(
        members: [member],
        subscriptions: [sub('s1', -10, 20)],
        pauses: [pause(-1, 5)],
      );
      final sheet = membersSheet(data, day(0));
      expect(sheet.headings.first, 'Member code');
      final row = sheet.rows.single;
      expect(row[0], 'K7P9QA');
      expect(row[2], '+97517123456', reason: 'a phone number stays text');
      expect(row[4], DateTime(1995, 4, 12));
      expect(row[12], 'Monthly');
      expect(row[13], day(20));
      expect(row[14], 'Paused until ${formatDate(day(5))}');
      expect(sheet.sheetXml(), contains('<t xml:space="preserve">+97517123456</t>'));
    });

    test('payments: receipt, Bhutan time, package, amount as a number', () {
      final p = ExportedPayment.fromJson({
        'id': 'pay1',
        'venue_id': 'g1',
        'module_key': gymModuleKey,
        'amount': 4500,
        'method': 'mbob',
        'reference': '123456789',
        'status': 'completed',
        'receipt_no': 12,
        'payer_name': 'Karma Wangmo',
        'created_at': '2026-11-18T04:30:00Z',
        'package': [
          {'plan_name': 'Monthly', 'start_date': '2026-11-18', 'end_date': '2027-02-18', 'registered': {'code': 'K7P9QA'}},
        ],
      });
      final row = paymentsSheet([p]).rows.single;
      expect(row[0], '000012');
      expect(row[1], DateTime(2026, 11, 18, 10, 30), reason: '04:30 UTC is 10:30 in Bhutan');
      expect(row.sublist(2, 5), ['Karma Wangmo', 'K7P9QA', 'Monthly']);
      expect(row[7], 4500);
      expect(row.sublist(8), ['Bank transfer', '123456789', 'Received']);
    });

    test('payments: a counter sale says so; a walk-in, a voided one', () {
      ExportedPayment sale(String status, {String? payer}) => ExportedPayment.fromJson({
            'id': 'pay2',
            'venue_id': 'g1',
            'module_key': counterModuleKey,
            'amount': 120,
            'method': 'cash',
            'status': status,
            'receipt_no': 13,
            'payer_name': payer,
            'created_at': '2026-11-18T04:30:00Z',
            'package': <Object>[],
          });
      final rows = paymentsSheet([sale('completed'), sale('refunded', payer: 'Dorji')]).rows;
      expect(rows[0].sublist(2, 7), ['Walk-in', null, 'Counter sale', null, null]);
      expect(rows[0].last, 'Received');
      expect(rows[1][2], 'Dorji');
      expect(rows[1].last, 'Voided', reason: 'a voided sale\'s payment is marked refunded');
    });

    test('visits: when and who, a registered member or an account', () {
      final rows = visitsSheet([
        ExportedVisit.fromJson({
          'checked_in_at': '2026-11-18T00:15:00Z',
          'registered': {'full_name': 'Karma Wangmo', 'code': 'K7P9QA', 'phone': '+97517123456'},
        }),
        ExportedVisit.fromJson({
          'checked_in_at': '2026-11-18T01:00:00Z',
          'member': {'full_name': 'Pema', 'member_code': 'ABCDEF', 'phone': null},
        }),
      ]).rows;
      expect(rows[0], [DateTime(2026, 11, 18, 6, 15), 'Karma Wangmo', 'K7P9QA', '+97517123456']);
      expect(rows[1], [DateTime(2026, 11, 18, 7), 'Pema', 'ABCDEF', null]);
    });
  });

  testWidgets("a paused member's page says so, with Resume, and receipts by their packages", (tester) async {
    tester.view.physicalSize = const Size(1440, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final gym = Venue.fromJson({
      'id': 'g1',
      'type': gymVenueType,
      'name': 'Peak Fitness',
      'dzongkhag': 'Thimphu',
      'verification_status': 'verified',
      'created_at': '2026-11-01T00:00:00Z',
    });
    await tester.pumpWidget(ProviderScope(
      overrides: [
        currentUserIdProvider.overrideWithValue('u1'),
        venueAccessProvider.overrideWith((ref, id) async => VenueAccess(gym, VenueRole.owner)),
        gymMemberProvider.overrideWith((ref, id) async => member),
        gymSubscriptionsProvider.overrideWith((ref, id) async => [sub('s1', -10, 34, paymentId: 'pay1')]),
        gymMemberCheckInsProvider.overrideWith((ref, id) async => const <GymCheckIn>[]),
        gymMemberPausesProvider.overrideWith((ref, id) async => [pause(-2, 11, reason: 'Travelling')]),
        gymReceivablesProvider.overrideWith((ref, id) async => const []),
        gymMemberClaimsProvider.overrideWith((ref, id) async => const []),
        gymVerifiedTrainersProvider.overrideWith((ref, id) async => const []),
        memberTrainerProvider.overrideWith((ref, id) async => null),
        unreadCountProvider.overrideWithValue(0),
      ],
      child: MaterialApp.router(
        theme: AppTheme.light,
        routerConfig: GoRouter(routes: [
          GoRoute(path: '/', builder: (_, __) => const GymMemberScreen(venueId: 'g1', memberId: 'm1')),
          GoRoute(path: GymRoutes.editMemberFor('g1', 'm1'), builder: (_, __) => const Text('The edit page')),
        ]),
      ),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Paused to ${formatShortDate(day(11))}'), findsOneWidget);
    expect(find.text('Paused: no check-in until it ends'), findsOneWidget);
    expect(find.textContaining('Travelling'), findsOneWidget);
    expect(find.text('Resume'), findsOneWidget);
    expect(find.text('Pause'), findsNothing, reason: 'one pause at a time');
    expect(find.byTooltip('Receipt'), findsOneWidget);
    expect(find.text('Delete member'), findsOneWidget, reason: 'the owner can take them off the register');
    // P, which pauses, resumes now: it asks first.
    await tester.sendKeyEvent(LogicalKeyboardKey.keyP, character: 'p');
    await tester.pumpAndSettle();
    expect(find.text('Resume Karma Wangmo\'s membership today?'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    // W opens their chat, C calls, B their receivable report.
    final opened = <String>[];
    const links = MethodChannel('plugins.flutter.io/url_launcher');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(links, (call) async {
      if (call.method == 'launch') opened.add((call.arguments as Map)['url'] as String);
      return true;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(links, null));
    await tester.sendKeyEvent(LogicalKeyboardKey.keyW, character: 'w');
    await tester.pumpAndSettle();
    expect(opened, [whatsAppLink(member.phone).toString()]);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyC, character: 'c');
    await tester.pumpAndSettle();
    expect(opened.skip(1), ['tel:${member.phone}']);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyB, character: 'b');
    await tester.pumpAndSettle();
    expect(find.byType(DetailsDialog), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(DetailsDialog), findsNothing);
    // Del deletes, asking first; E edits.
    await tester.sendKeyEvent(LogicalKeyboardKey.delete);
    await tester.pumpAndSettle();
    expect(find.byType(DeleteMemberDialog), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(DeleteMemberDialog), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyE, character: 'e');
    await tester.pumpAndSettle();
    expect(find.text('The edit page'), findsOneWidget);
  });

  for (final (name, size) in [('computer', const Size(1440, 1200)), ('phone', const Size(390, 844))]) {
    testWidgets("each figure under a member's header opens all that's behind it ($name)", (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final gym = Venue.fromJson({
        'id': 'g1',
        'type': gymVenueType,
        'name': 'Peak Fitness',
        'dzongkhag': 'Thimphu',
        'verification_status': 'verified',
        'created_at': '2026-11-01T00:00:00Z',
      });
      GymCheckIn visit(int daysAgo, int hour) => GymCheckIn(
            id: 'v$daysAgo',
            venueId: 'g1',
            memberId: 'm1',
            gymMemberId: 'm1',
            memberName: 'Karma Wangmo',
            checkedInAt: bhutanMidnightUtc(day(-daysAgo)).add(Duration(hours: hour)),
          );
      await tester.pumpWidget(ProviderScope(
        overrides: [
          currentUserIdProvider.overrideWithValue('u1'),
          venueAccessProvider.overrideWith((ref, id) async => VenueAccess(gym, VenueRole.owner)),
          gymMemberProvider.overrideWith((ref, id) async => member),
          gymSubscriptionsProvider.overrideWith((ref, id) async => [
                sub('s1', -40, 19, paymentId: 'pay1'),
                sub('s0', -70, -41, status: SubscriptionStatus.expired, paymentId: 'pay0'),
              ]),
          // Newest first, as the page reads them.
          gymMemberCheckInsProvider.overrideWith((ref, id) async => [visit(0, 18), visit(2, 7), visit(9, 18), visit(40, 12)]),
          gymMemberPausesProvider.overrideWith((ref, id) async => const <GymPause>[]),
          gymMemberClaimsProvider.overrideWith((ref, id) async => const []),
          gymVerifiedTrainersProvider.overrideWith((ref, id) async => const []),
          memberTrainerProvider.overrideWith((ref, id) async => null),
          unreadCountProvider.overrideWithValue(0),
        ],
        child: MaterialApp(theme: AppTheme.light, home: const GymMemberScreen(venueId: 'g1', memberId: 'm1')),
      ));
      await tester.pumpAndSettle();

      Future<void> open(String figure, List<String> shows) async {
        await tester.tap(find.text(figure));
        await tester.pumpAndSettle();
        expect(find.byType(DetailsDialog), findsOneWidget, reason: figure);
        for (final text in shows) {
          expect(find.descendant(of: find.byType(DetailsDialog), matching: find.text(text)), findsWidgets, reason: '$figure: $text');
        }
        expect(tester.takeException(), isNull, reason: figure);
        await tester.tap(find.byTooltip('Close'));
        await tester.pumpAndSettle();
        expect(find.byType(DetailsDialog), findsNothing, reason: figure);
      }

      await open('Visits, 30 days', ['THE LAST 12 WEEKS', 'EVERY VISIT', '3']);
      await open('Last visit', ['Today', 'THE LATEST DAYS THEY CAME', '2 days after']);
      // Two packages bought, at Nu. 1,500 each; Renew from here too.
      await open('Paid until', ['WHAT THEY HAVE PAID', 'EVERY PACKAGE', 'Nu. 3,000', 'Renew']);

      // R renews and P pauses: one window each, and R in the Paid until window too.
      Future<void> press(LogicalKeyboardKey key, String character) async {
        await tester.sendKeyEvent(key, character: character);
        await tester.pumpAndSettle();
      }

      Future<void> cancel() async {
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(find.byType(AppDialog), findsNothing);
      }

      await press(LogicalKeyboardKey.keyP, 'p');
      expect(find.text('Pause Karma Wangmo\'s membership'), findsOneWidget);
      await cancel();
      await press(LogicalKeyboardKey.keyR, 'r');
      expect(find.byType(AppDialog), findsOneWidget);
      final renewing = tester.widget<Text>(find.descendant(of: find.byType(AppDialog), matching: find.byType(Text)).first).data;
      await cancel();
      await tester.tap(find.text('Paid until'));
      await tester.pumpAndSettle();
      await press(LogicalKeyboardKey.keyR, 'r');
      expect(find.byType(DetailsDialog), findsNothing);
      expect(find.descendant(of: find.byType(AppDialog), matching: find.text(renewing!)), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the reminder button is pressed by its key, and shows it, only when given one', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Future<void> show(ShortcutKeys? keys) => tester.pumpWidget(ProviderScope(
          overrides: [gymMemberMessagesProvider.overrideWith((ref, id) async => const [])],
          child: MaterialApp(
            theme: AppTheme.light,
            home: Scaffold(
              body: WhatsAppFollowUpButton(
                  venueId: 'g1', gymMemberId: 'm1', phone: member.phone, message: 'Hello', kind: MessageKind.renewal, keys: keys),
            ),
          ),
        ));
    await show(null);
    await tester.pumpAndSettle();
    expect(find.byType(PageShortcuts), findsNothing);
    await show(WindowKeys.whatsApp);
    await tester.pumpAndSettle();
    expect(find.text('Remind on WhatsApp'), findsOneWidget);
    final shortcut = tester.widget<PageShortcuts>(find.byType(PageShortcuts)).shortcuts.single;
    expect(shortcut.keys.label, 'W');
    expect(shortcut.onPressed, tester.widget<OutlinedButton>(find.bySubtype<OutlinedButton>()).onPressed);
  });
}
