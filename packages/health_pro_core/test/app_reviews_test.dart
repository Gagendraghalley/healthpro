import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health_pro_core/health_pro_core.dart';
import 'package:health_pro_core/src/admin/app_reviews_screen.dart';

const phone = Size(360, 780);
const laptop = Size(1280, 800);

/// Health Pro reviews without a database: what was sent.
class _Reviews implements AppReviewRepository {
  final saved = <(int, String)>[];
  final statuses = <(String, AppReviewStatus)>[];
  var deleted = 0;

  @override
  Future<List<AppReview>> shown({int max = 10}) async => const [];

  @override
  Future<bool> canReview() async => true;

  @override
  Future<AppReview?> mine(String userId) async => null;

  @override
  Future<void> save(int rating, String comment) async => saved.add((rating, comment));

  @override
  Future<void> deleteMine() async => deleted++;

  @override
  Future<List<AppReview>> all() async => const [];

  @override
  Future<void> setStatus(String id, AppReviewStatus status) async => statuses.add((id, status));
}

AppReview review(String id, AppReviewStatus status, {String name = 'Dechen W.', int stars = 5, String? writer, String at = '20'}) =>
    AppReview(
      id: id,
      shortName: name,
      rating: stars,
      comment: 'Review $id: finding a place near me is easy now.',
      status: status,
      createdAt: DateTime.parse('2026-11-${at}T08:00:00Z'),
      writer: writer,
      email: writer == null ? null : '$id@x.bt',
    );

Future<void> show(WidgetTester tester, Widget page, Size size, List<Override> overrides) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(overrides: overrides, child: MaterialApp(theme: AppTheme.light, home: page)));
  await tester.pumpAndSettle();
}

/// The card on My dashboard, alone on a page.
const card = Scaffold(body: SingleChildScrollView(padding: EdgeInsets.all(16), child: ReviewHealthProCard()));

void main() {
  test('named by first name and initial: their initials for the round mark', () {
    expect(review('1', AppReviewStatus.shown).initials, 'DW');
    expect(review('1', AppReviewStatus.shown, name: 'Tashi').initials, 'T');
    expect(AppReviewStatus.of('hidden'), AppReviewStatus.hidden);
    expect(AppReviewStatus.of('something new'), AppReviewStatus.waiting);
  });

  group('a member reviews Health Pro on My dashboard', () {
    testWidgets('only members see it', (tester) async {
      await show(tester, card, phone, [canReviewAppProvider.overrideWith((ref) async => false)]);
      expect(find.text('Review Health Pro'), findsNothing);
    });

    testWidgets('stars and words, sent to the Health Pro team', (tester) async {
      final reviews = _Reviews();
      await show(tester, card, phone, [
        canReviewAppProvider.overrideWith((ref) async => true),
        myAppReviewProvider.overrideWith((ref) async => null),
        appReviewRepositoryProvider.overrideWithValue(reviews),
      ]);
      expect(find.text('Review Health Pro'), findsOneWidget);
      expect(find.textContaining('first name and initial'), findsOneWidget);

      await tester.tap(find.text('Send review'));
      await tester.pumpAndSettle();
      expect(find.text('Choose 1 to 5 stars'), findsOneWidget);
      await tester.tap(find.byTooltip('4 stars'));
      await tester.enterText(find.byType(TextField), 'Too short');
      await tester.tap(find.text('Send review'));
      await tester.pumpAndSettle();
      expect(find.text('Write at least 10 characters'), findsOneWidget);
      expect(reviews.saved, isEmpty);

      await tester.enterText(find.byType(TextField), '  Booking and check-in are so easy now.  ');
      // Still in the words: Ctrl Enter sends.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(reviews.saved, [(4, 'Booking and check-in are so easy now.')]);
      expect(tester.takeException(), isNull);
    });

    testWidgets('their review: where it stands, then change or delete it', (tester) async {
      final reviews = _Reviews();
      await show(tester, card, phone, [
        canReviewAppProvider.overrideWith((ref) async => true),
        myAppReviewProvider.overrideWith((ref) async => review('1', AppReviewStatus.shown)),
        appReviewRepositoryProvider.overrideWithValue(reviews),
      ]);
      expect(find.text('On the welcome page, as Dechen W.'), findsOneWidget);
      expect(find.bySemanticsLabel('5 out of 5 stars'), findsOneWidget);

      await tester.tap(find.text('Change'));
      await tester.pumpAndSettle();
      expect(find.text('Save changes'), findsOneWidget);
      expect(find.text('Review 1: finding a place near me is easy now.'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(find.text('Delete your review?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();
      expect(reviews.deleted, 1);
    });

    testWidgets('a waiting or hidden one says so', (tester) async {
      for (final (status, says) in [
        (AppReviewStatus.waiting, 'Waiting for the Health Pro team to read it'),
        (AppReviewStatus.hidden, 'Hidden by the Health Pro team'),
      ]) {
        // A fresh start each time: a new ProviderScope where the old one stood keeps the old answers.
        await tester.pumpWidget(const SizedBox());
        await show(tester, card, phone, [
          canReviewAppProvider.overrideWith((ref) async => true),
          myAppReviewProvider.overrideWith((ref) async => review('1', status)),
        ]);
        expect(find.text(says), findsOneWidget, reason: '$status');
      }
    });
  });

  group('Admin -> Health Pro reviews', () {
    List<Override> adminWith(List<AppReview> list, _Reviews reviews, {Set<String> permissions = const {}, bool superAdmin = true}) => [
          myAccessProvider
              .overrideWith((ref) async => PlatformAccess(isSuperAdmin: superAdmin, isActive: true, permissions: permissions)),
          allAppReviewsProvider.overrideWith((ref) async => list),
          appReviewRepositoryProvider.overrideWithValue(reviews),
        ];

    final list = [
      review('old', AppReviewStatus.shown, writer: 'Dechen Wangmo', at: '10'),
      review('new', AppReviewStatus.waiting, name: 'Karma T.', stars: 4, writer: 'Karma Tshering', at: '25'),
      review('gone', AppReviewStatus.hidden, name: 'Pema D.', stars: 2, writer: 'Pema Dorji', at: '20'),
    ];

    for (final size in [phone, laptop]) {
      testWidgets('waiting ones first, with who wrote them; Show puts one on the welcome page (${size == phone ? 'phone' : 'laptop'})',
          (tester) async {
        final reviews = _Reviews();
        await show(tester, const AdminAppReviewsScreen(), size, adminWith(list, reviews));
        expect(tester.takeException(), isNull);
        expect(find.text('Karma Tshering'), findsOneWidget);
        expect(find.textContaining('shown as Karma T.'), findsOneWidget);
        expect(tester.getTopLeft(find.text('Karma Tshering')).dy, lessThan(tester.getTopLeft(find.text('Dechen Wangmo')).dy));
        expect(find.text('Waiting'), findsOneWidget);

        await tester.tap(find.text('Show on welcome page').first);
        await tester.pumpAndSettle();
        expect(reviews.statuses, [('new', AppReviewStatus.shown)]);
      });
    }

    testWidgets('says when there are none', (tester) async {
      await show(tester, const AdminAppReviewsScreen(), phone, adminWith(const [], _Reviews()));
      expect(find.text('No reviews yet'), findsOneWidget);
    });

    testWidgets('is for those with reviews.manage', (tester) async {
      await show(tester, const AdminAppReviewsScreen(), phone,
          adminWith(list, _Reviews(), superAdmin: false, permissions: {PlatformPermission.users}));
      expect(find.text("Your role doesn't include this"), findsOneWidget);
      expect(find.text('Karma Tshering'), findsNothing);
    });
  });
}
