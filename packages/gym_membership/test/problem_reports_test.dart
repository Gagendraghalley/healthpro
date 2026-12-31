import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_membership/gym_membership.dart';
import 'package:gym_membership/src/data/problem_reports.dart';
import 'package:gym_membership/src/screens/problem_report_screens.dart';
import 'package:health_pro_core/health_pro_core.dart';

import 'gym_screens_test.dart' show day, gym, inDialog, overrides, show;

// Problems reported from the QR code on the wall (the database side:
// tests/database/problem_reports_test.sql).

class _FakeRepo extends Fake implements ProblemReportRepository {
  final sent = <String>[];

  @override
  Future<void> send(String venueId, {required ProblemCategory category, required String details, String? spot, String? name, String? phone}) async =>
      sent.add([venueId, category.value, details, spot, name, phone].join('|'));

  @override
  Future<void> answer(String reportId, ProblemStatus status, {String? note}) async => sent.add('$reportId|${status.value}|$note');
}

final _reports = [
  ProblemReport.fromJson({
    'id': 'r1', 'category': 'equipment', 'details': 'The treadmill cable is torn', 'spot': 'Upstairs', 'status': 'new',
    'created_at': bhutanMidnightUtc(day(0)).toIso8601String(),
  }),
  ProblemReport.fromJson({
    'id': 'r2', 'category': 'behaviour', 'details': 'Shouted at a member', 'reporter_name': 'Sonam', 'reporter_phone': '+97517123456',
    'status': 'resolved', 'note': 'Spoke to them', 'created_at': bhutanMidnightUtc(day(-3)).toIso8601String(),
  }),
];

void main() {
  const phone = Size(390, 1200);

  test('the form is open to visitors; the reports are not', () {
    const module = GymModule();
    expect(module.publicPaths, contains(GymRoutes.reportProblem));
    expect(module.publicPaths, isNot(contains(GymRoutes.problems)));
    expect(_reports.first.from, 'Anonymous');
  });

  testWidgets('a visitor says what happened and sends it, with no name', (tester) async {
    final repo = _FakeRepo();
    await show(tester, const ReportProblemScreen(venueId: 'g1'), size: phone, with_: [
      ...overrides(userId: null),
      venueProvider.overrideWith((ref, id) async => gym),
      problemReportRepositoryProvider.overrideWithValue(repo),
    ]);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Send report'));
    await tester.pumpAndSettle();
    expect(find.text('Choose what it is about'), findsOneWidget);
    expect(find.text('Say what happened, in a few words'), findsOneWidget);
    expect(repo.sent, isEmpty);
    await tester.tap(find.text('Safety or injury'));
    await tester.enterText(find.byType(TextFormField).first, 'Wet floor by the door');
    await tester.tap(find.text('Send report'));
    await tester.pumpAndSettle();
    expect(repo.sent, ['g1|safety|Wet floor by the door|||']);
    expect(find.text('Report sent'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the owner opens one, notes what was done and resolves it', (tester) async {
    for (final size in [const Size(1440, 1000), phone]) {
      final repo = _FakeRepo();
      await show(tester, ProblemReportsScreen(key: UniqueKey(), venueId: 'g1'), size: size, with_: [
        ...overrides(),
        problemReportsProvider.overrideWith((ref, id) async => _reports),
        problemReportRepositoryProvider.overrideWithValue(repo),
      ]);
      await tester.pumpAndSettle();
      expect(find.text('1 new report'), findsOneWidget);
      await tester.tap(find.byWidgetPredicate((w) => w is PosCategoryTab && w.label == 'New' && w.count == 1));
      await tester.pumpAndSettle();
      expect(find.text('Shouted at a member'), findsNothing);
      await tester.tap(find.text('The treadmill cable is torn'));
      await tester.pumpAndSettle();
      expect(inDialog(find.text('Anonymous')), findsOneWidget);
      expect(inDialog(find.text('Call')), findsNothing, reason: 'no phone left');
      await tester.tap(inDialog(find.text('Resolved')));
      await tester.enterText(inDialog(find.byType(TextField)), 'Cable replaced');
      await tester.tap(inDialog(find.text('Save')));
      await tester.pumpAndSettle();
      expect(repo.sent, ['r1|resolved|Cable replaced']);
      expect(find.byType(Dialog), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a manager sees none of it until given the right', (tester) async {
    await show(tester, const ProblemReportsScreen(venueId: 'g1'), with_: overrides(role: VenueRole.manager, rights: {GymPermission.members}));
    await tester.pumpAndSettle();
    expect(find.text("Your role here doesn't include this"), findsOneWidget);
  });

  testWidgets('the poster to print carries the report link', (tester) async {
    await show(tester, const ProblemQrScreen(venueId: 'g1'), size: phone, with_: overrides());
    await tester.pumpAndSettle();
    expect(find.text('SCAN TO REPORT A PROBLEM'), findsOneWidget);
    expect(find.textContaining('#/gyms/g1/report'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
