import 'package:sports_services/core/constants/app_constants.dart';
import 'package:sports_services/core/strings/app_strings.dart';
import 'package:sports_services/core/utils/bhutan_time.dart';
import 'package:sports_services/features/grounds/logic/inventory_catalogue.dart';
import 'package:sports_services/features/grounds/widgets/inventory_lend_sheet.dart';
import 'package:sports_services/features/grounds/widgets/inventory_return_sheet.dart';
import 'package:sports_services/features/grounds/widgets/inventory_starter_sheet.dart';
import 'package:sports_services/shared/models/ground_booking.dart';
import 'package:sports_services/shared/models/inventory_item.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fakes.dart';

// A ground's inventory (supabase/updates.sql, section 17): its manager keeps
// track of the balls, bibs, cones and other things the ground has, lends
// them to teams, and sees what to buy. On a phone-sized screen, as the
// Android and iPhone apps show it.

String required(String label) => '$label *';

/// The + or − (by [tooltip]) on [item]'s row, inside [within] (the page by
/// default, or a sheet).
Finder stepOn(String item, String tooltip, {Finder? within}) => find.descendant(
      of: find.ancestor(
        of: within == null ? find.text(item) : find.descendant(of: within, matching: find.text(item)),
        matching: find.byType(ListTile),
      ),
      matching: find.byTooltip(tooltip),
    );

/// Scrolls the sheet until [finder] shows, then taps it (with the keyboard
/// down, as someone done typing would).
Future<void> tapInSheet(WidgetTester tester, Finder finder) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Scrolls the page until [finder] shows.
Future<void> scrollTo(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(finder, 200, scrollable: find.byType(Scrollable).first);
  await tester.pumpAndSettle();
}

Future<void> tapAt(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  // 3 match balls, 1 of them flat: 2 usable, which is running low.
  const balls = InventoryItem(
    id: 'item-balls',
    venueId: 'venue-1',
    name: 'Match ball',
    category: InventoryCategory.ball,
    quantity: 3,
    damaged: 1,
    lowAt: 2,
  );
  const bibs = InventoryItem(
    id: 'item-bibs',
    venueId: 'venue-1',
    name: 'Orange bibs',
    category: InventoryCategory.bibs,
    quantity: 20,
    note: 'In the store room',
  );

  Future<Fakes> openHome(
    WidgetTester tester, {
    List<InventoryItem> items = const [balls, bibs],
    List<InventoryLoan> loans = const [],
    List<GroundBooking> Function()? bookings,
  }) =>
      pumpApp(
        tester,
        role: UserRole.groundManager,
        loggedIn: true,
        hasPassword: true,
        venues: [venue(manager: me)],
        grounds: [ground()],
        bookings: bookings?.call() ?? const [],
        inventory: items,
        inventoryLoans: loans,
      );

  Future<void> openInventory(WidgetTester tester) => scrollAndTap(tester, find.text(AppStrings.inventory));

  testWidgets('the manager sees what is running low, and changes a count with one tap', (tester) async {
    final fakes = await openHome(tester);

    // On the ground's home: how many items, and how many are running low.
    expect(find.text(AppStrings.inventorySummary(2, low: 1)), findsOneWidget);
    await openInventory(tester);

    // By kind, with what's running low on top.
    expect(find.text(AppStrings.runningLowNote([(name: 'Match ball', left: 2)])), findsOneWidget);
    await scrollTo(tester, find.text(AppStrings.inventoryCategoryLabel(InventoryCategory.ball)));
    expect(find.text(AppStrings.runningLow), findsOneWidget);
    await scrollTo(tester, find.text('In the store room'));
    expect(find.text(AppStrings.inventoryCategoryLabel(InventoryCategory.bibs)), findsOneWidget);

    // A new ball: 3 usable now, no longer running low.
    await tapAt(tester, stepOn('Match ball', AppStrings.addOne));
    expect(fakes.inventory.item(balls.id).quantity, 4);
    expect(find.text('4'), findsOneWidget);
    expect(find.text(AppStrings.runningLow), findsNothing);

    // Two bibs lost, tapped quickly: both count.
    await tester.tap(stepOn('Orange bibs', AppStrings.takeOneAway));
    await tester.tap(stepOn('Orange bibs', AppStrings.takeOneAway));
    await tester.pumpAndSettle();
    expect(fakes.inventory.item(bibs.id).quantity, 18);
    expect(find.text('18'), findsOneWidget);

    // Search, then a filter.
    final search = find.widgetWithText(TextField, AppStrings.searchInventory);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 600));
    await tester.pumpAndSettle();
    await tester.enterText(search, 'store');
    await tester.pumpAndSettle();
    expect(find.text('Orange bibs'), findsOneWidget);
    expect(find.text('Match ball'), findsNothing);
    await tester.enterText(search, 'zzz');
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.noMatchingItems), findsOneWidget);
    await tester.enterText(search, '');
    await tester.pumpAndSettle();
    await scrollAndTap(tester, find.text(AppStrings.filterDamaged(1)));
    expect(find.text('Match ball'), findsOneWidget);
    expect(find.text('Orange bibs'), findsNothing);
  });

  testWidgets('an item page: counts, marking some damaged and repaired, and its history', (tester) async {
    final fakes = await openHome(tester);
    await openInventory(tester);
    await scrollAndTap(tester, find.text('Orange bibs'));

    // In all, on the shelf, lent out, damaged.
    expect(find.text(AppStrings.onTheShelf), findsOneWidget);
    expect(find.text(AppStrings.noHistory), findsOneWidget);

    await tapInSheet(tester, find.text(AppStrings.markDamaged));
    expect(find.text(AppStrings.howManyDamaged), findsOneWidget);
    await tapAt(tester, find.descendant(of: find.byType(AlertDialog), matching: find.byTooltip(AppStrings.addOne)));
    await tapAt(tester, find.widgetWithText(FilledButton, AppStrings.save));
    expect(find.text(AppStrings.markedDamaged(2)), findsOneWidget);
    expect(fakes.inventory.item(bibs.id).damaged, 2);
    expect(find.text(AppStrings.inventoryEventLabel(InventoryEventKind.damaged, 2, null)), findsOneWidget);

    await tapInSheet(tester, find.text(AppStrings.markRepaired));
    await tapAt(tester, find.widgetWithText(FilledButton, AppStrings.save));
    expect(fakes.inventory.item(bibs.id).damaged, 1);
    expect(find.text(AppStrings.inventoryEventLabel(InventoryEventKind.repaired, 1, null)), findsOneWidget);
  });

  testWidgets('adding an item: suggestions, the kind guessed from the name, and what must be filled in',
      (tester) async {
    final fakes = await openHome(tester);
    await openInventory(tester);
    await tapAt(tester, find.text(AppStrings.addInventoryItem));

    // Nothing filled in: both required fields say so.
    await tapInSheet(tester, find.widgetWithText(FilledButton, AppStrings.save));
    expect(find.text(AppStrings.enterItemName), findsOneWidget);
    expect(find.text(AppStrings.enterItemQuantity), findsOneWidget);
    expect(find.text(AppStrings.fixFieldsMarked), findsOneWidget);

    // The kind follows the name until one is picked by hand.
    bool picked(String category) => tester
        .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, AppStrings.inventoryCategoryLabel(category)))
        .selected;
    await enterField(tester, required(AppStrings.itemName), 'Spare bibs');
    await tester.pumpAndSettle();
    expect(picked(InventoryCategory.bibs), isTrue);

    // Something it already has.
    await enterField(tester, required(AppStrings.itemName), 'match ball');
    await tapInSheet(tester, find.widgetWithText(FilledButton, AppStrings.save));
    expect(find.text(AppStrings.alreadyHaveItem('match ball')), findsOneWidget);

    // A suggestion fills in its name, kind and when it runs low.
    await enterField(tester, required(AppStrings.itemName), 'cone');
    await tester.pumpAndSettle();
    await tapAt(tester, find.widgetWithText(ActionChip, 'Training cones'));
    expect(picked(InventoryCategory.cones), isTrue);

    // More damaged than there are.
    await enterField(tester, required(AppStrings.itemQuantity), '20');
    await enterField(tester, AppStrings.itemDamaged, '25');
    await tapInSheet(tester, find.widgetWithText(FilledButton, AppStrings.save));
    expect(find.text(AppStrings.damagedTooMany), findsOneWidget);
    expect(fakes.inventory.items, hasLength(2));

    await enterField(tester, AppStrings.itemDamaged, '2');
    await tapInSheet(tester, find.widgetWithText(FilledButton, AppStrings.save));
    expect(find.text(AppStrings.itemAdded('Training cones')), findsOneWidget);
    final cones = fakes.inventory.items.last;
    expect((cones.name, cones.category, cones.quantity, cones.damaged, cones.lowAt),
        ('Training cones', InventoryCategory.cones, 20, 2, 10));

    // Edited from its page: a different name.
    await scrollAndTap(tester, find.text('Training cones'));
    await tapInSheet(tester, find.text(AppStrings.edit));
    expect(find.text(AppStrings.editInventoryItem), findsOneWidget);
    await enterField(tester, required(AppStrings.itemName), 'Marker cones');
    await tapInSheet(tester, find.widgetWithText(FilledButton, AppStrings.save));
    expect(fakes.inventory.items.last.name, 'Marker cones');

    // Removed, after asking.
    await scrollAndTap(tester, find.text('Marker cones'));
    await tapInSheet(tester, find.text(AppStrings.edit));
    await tapInSheet(tester, find.text(AppStrings.removeItem));
    expect(find.text(AppStrings.removeItemTitle('Marker cones')), findsOneWidget);
    await tapAt(tester, find.widgetWithText(FilledButton, AppStrings.remove));
    expect(find.text(AppStrings.itemRemoved('Marker cones')), findsOneWidget);
    expect(fakes.inventory.items.map((i) => i.name), ['Match ball', 'Orange bibs']);
  });

  testWidgets('lending to a team playing today, then marking it back with one ball lost', (tester) async {
    // Karma FC has the ground from this hour, for two hours.
    final start = BhutanTime.at(BhutanTime.today(), BhutanTime.of(DateTime.now()).hour);
    final end = start.add(const Duration(hours: 2));
    final fakes = await openHome(
      tester,
      items: const [
        InventoryItem(
            id: 'item-balls', venueId: 'venue-1', name: 'Match ball', category: InventoryCategory.ball, quantity: 6, lowAt: 2),
        bibs,
      ],
      bookings: () => [
        groundBooking(
          id: 'booking-karma', venue: venue(manager: me), ground: ground(), start: start, hours: 2, bookedBy: 'karma',
          contactName: 'Karma Wangdi', contactPhone: '+97517123456', team: 'Karma FC', status: BookingStatus.confirmed),
      ],
    );
    await openInventory(tester);
    expect(find.text(AppStrings.nothingLentOut), findsOneWidget);
    await tapAt(tester, find.text(AppStrings.lendToTeam));

    // Today's team, one tap: their name and phone, back after their game.
    final sheet = find.byType(InventoryLendSheet);
    await tapAt(tester, find.descendant(of: sheet, matching: find.widgetWithText(ChoiceChip, '${AppStrings.clockTime(start)} · Karma FC')));
    expect(find.descendant(of: sheet, matching: find.text(AppStrings.backAfterGame(end))), findsOneWidget);

    // Nothing chosen yet.
    await tapInSheet(tester, find.widgetWithText(FilledButton, AppStrings.lend));
    expect(find.text(AppStrings.chooseSomethingToLend), findsOneWidget);

    // 2 balls (of the 6 on the shelf).
    await tester.ensureVisible(stepOn('Match ball', AppStrings.addOne, within: sheet));
    await tester.pumpAndSettle();
    await tapAt(tester, stepOn('Match ball', AppStrings.addOne, within: sheet));
    await tapAt(tester, stepOn('Match ball', AppStrings.addOne, within: sheet));
    await tapInSheet(tester, find.widgetWithText(FilledButton, AppStrings.lendCount(2)));
    expect(find.text(AppStrings.lentToDone('Karma FC')), findsOneWidget);
    final loan = fakes.inventory.openLoans.single;
    expect((loan.borrower, loan.quantity, loan.phone, loan.bookingId, loan.dueAt),
        ('Karma FC', 2, '+97517123456', 'booking-karma', end));

    // Lent out now, on the page and on the ball.
    expect(find.text(AppStrings.loanItems([(name: 'Match ball', quantity: 2)])), findsOneWidget);
    expect(find.text(AppStrings.lentCount(2)), findsOneWidget);

    // Back, with one ball lost: 5 now, and in the history.
    await scrollAndTap(tester, find.text(AppStrings.markReturned));
    final back = find.byType(InventoryReturnSheet);
    expect(find.text(AppStrings.backFrom('Karma FC')), findsOneWidget);
    await tapAt(tester, find.descendant(of: back, matching: find.byTooltip(AppStrings.addOne)).last); // Not back: 1
    await tapInSheet(tester, find.widgetWithText(FilledButton, AppStrings.markReturned));
    expect(find.text(AppStrings.returnedDone('Karma FC')), findsOneWidget);
    expect(fakes.inventory.openLoans, isEmpty);
    expect(fakes.inventory.item('item-balls').quantity, 5);
    expect(find.text(AppStrings.nothingLentOut), findsOneWidget);

    await tapAt(tester, find.byTooltip(AppStrings.history));
    expect(find.text('Match ball: 1 lost by Karma FC'), findsOneWidget);
    expect(find.text('Match ball: 1 back from Karma FC'), findsOneWidget);
    expect(find.text('Match ball: 2 lent to Karma FC'), findsOneWidget);
  });

  testWidgets('a lot not back by the time it was due shows on the home and the page', (tester) async {
    final due = DateTime.now().subtract(const Duration(hours: 1));
    await openHome(tester, loans: [
      InventoryLoan(
          id: 'loan-1', groupId: 'group-1', itemId: bibs.id, quantity: 10, borrower: 'Dorji',
          dueAt: due, lentAt: due.subtract(const Duration(hours: 2))),
    ]);
    expect(find.text(AppStrings.inventorySummary(2, low: 1, overdue: 1)), findsOneWidget);
    await openInventory(tester);
    expect(find.text(AppStrings.notBackYet), findsOneWidget);
    expect(find.textContaining(AppStrings.overdueSince(due)), findsOneWidget);
    await scrollAndTap(tester, find.text(AppStrings.filterLent(1)));
    expect(find.textContaining(AppStrings.lentCount(10)), findsOneWidget);
    // Lent ones can't be taken away with −: 10 lent of 20, so − stops at 10.
    expect(find.text('20'), findsOneWidget);
  });

  testWidgets('to buy: how many to get back to the most it has had, copied or bought in one tap', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String;
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    final fakes = await openHome(tester);
    // Once, it had 10 good balls.
    fakes.inventory.events.add(InventoryEvent(
        id: 'event-old', itemId: balls.id, itemName: balls.name, kind: InventoryEventKind.added, amount: 10,
        quantity: 10, damaged: 0, createdAt: DateTime(2026, 1, 1)));
    await openInventory(tester);
    await tapAt(tester, find.byTooltip(AppStrings.toBuy));

    expect(find.text(AppStrings.buyCount(8)), findsOneWidget); // 2 usable, back to 10
    expect(find.text(AppStrings.buyReason(10, fromHistory: true)), findsOneWidget);

    await tapInSheet(tester, find.text(AppStrings.copyList));
    expect(copied, AppStrings.toBuyText('Changli Futsal', [(name: 'Match ball', buy: 8)]));

    await tapInSheet(tester, find.text(AppStrings.gotThem(8)));
    expect(fakes.inventory.item(balls.id).quantity, 11);
    expect(find.text(AppStrings.nothingToBuy), findsOneWidget);
  });

  testWidgets('an empty inventory starts with the usual for a futsal ground', (tester) async {
    final fakes = await openHome(tester, items: const []);
    expect(find.text(AppStrings.inventoryCardHint), findsOneWidget);
    await openInventory(tester);
    expect(find.text(AppStrings.noInventory), findsOneWidget);
    await tapAt(tester, find.text(AppStrings.starterSet));

    final starter = InventoryCatalogue.starterFor(Sport.futsal);
    final sheet = find.byType(InventoryStarterSheet);
    expect(find.descendant(of: sheet, matching: find.text('Futsal ball (size 4)')), findsOneWidget);
    expect(find.descendant(of: sheet, matching: find.text('Football (size 5)')), findsNothing);

    // No whistles here.
    await tapInSheet(tester, find.descendant(of: sheet, matching: find.text('Whistle')));
    await tapInSheet(tester, find.widgetWithText(FilledButton, AppStrings.addStarterItems(starter.length - 1)));
    expect(find.text(AppStrings.starterAdded(starter.length - 1)), findsOneWidget);
    expect(fakes.inventory.items, hasLength(starter.length - 1));
    expect(fakes.inventory.items.map((i) => i.name), isNot(contains('Whistle')));
    final ball = fakes.inventory.items.firstWhere((i) => i.name == 'Futsal ball (size 4)');
    expect((ball.quantity, ball.lowAt, ball.category), (6, 2, InventoryCategory.ball));
  });

  group('InventoryItem', () {
    test('running low counts the usable ones, lent ones too', () {
      expect(balls.usable, 2);
      expect(balls.isLow, isTrue);
      expect(balls.adjusted(1).isLow, isFalse);
      expect(bibs.isLow, isFalse); // no number set: never
    });

    test('a count never goes below what is lent out, and damaged ones stay at most the rest', () {
      final none = balls.adjusted(-5);
      expect((none.quantity, none.damaged), (0, 0));
      final withLoans = Inventory.from([balls], [
        InventoryLoan(id: 'l', groupId: 'g', itemId: balls.id, quantity: 2, borrower: 'Karma FC', lentAt: DateTime(2026)),
      ]).items.single;
      expect((withLoans.out, withLoans.available), (2, 0));
      final floor = withLoans.adjusted(-3);
      expect((floor.quantity, floor.damaged), (2, 0));
    });

    test('grouped by kind in the page order, each by name', () {
      const cones =
          InventoryItem(id: 'c', venueId: 'venue-1', name: 'cones', category: InventoryCategory.cones, quantity: 1);
      const aid =
          InventoryItem(id: 'a', venueId: 'venue-1', name: 'Kit', category: InventoryCategory.firstAid, quantity: 1);
      const spare =
          InventoryItem(id: 's', venueId: 'venue-1', name: 'Spare ball', category: InventoryCategory.ball, quantity: 1);
      final groups = InventoryItem.byCategory([aid, cones, spare, balls]);
      expect(groups.keys, [InventoryCategory.ball, InventoryCategory.cones, InventoryCategory.firstAid]);
      expect(groups[InventoryCategory.ball]!.map((i) => i.name), ['Match ball', 'Spare ball']);
    });
  });

  group('lent out', () {
    test('by who has it: overdue and soonest due first', () {
      final now = DateTime(2026, 10, 15, 12);
      InventoryLoan loan(String group, String who, DateTime? due) => InventoryLoan(
          id: '$group-1', groupId: group, itemId: bibs.id, quantity: 1, borrower: who, dueAt: due, lentAt: now);
      final inventory = Inventory.from([bibs], [
        loan('a', 'Later', now.add(const Duration(hours: 3))),
        loan('b', 'No time', null),
        loan('c', 'Late', now.subtract(const Duration(hours: 1))),
      ]);
      expect(inventory.loanGroups.map((g) => g.borrower), ['Late', 'Later', 'No time']);
      expect(inventory.overdueCount(now: now), 1);
      expect(inventory.items.single.out, 3);
    });
  });

  group('to buy', () {
    test('back to the most it has had, or else twice where it runs low', () {
      final fromHistory = RestockLine.suggest([balls], {balls.id: 10}).single;
      expect((fromHistory.buy, fromHistory.target, fromHistory.fromHistory), (8, 10, true));
      final fallback = RestockLine.suggest([balls], const {}).single;
      expect((fallback.buy, fallback.target, fallback.fromHistory), (2, 4, false));
      expect(RestockLine.suggest([bibs], const {}), isEmpty); // not running low
    });

    test('the most usable from the history', () {
      expect(
          RestockLine.peaksFrom([
            (itemId: 'a', quantity: 10, damaged: 4),
            (itemId: 'a', quantity: 8, damaged: 0),
            (itemId: 'b', quantity: 3, damaged: 0),
          ]),
          {'a': 8, 'b': 3});
    });
  });

  group('InventoryCatalogue', () {
    test('guesses the kind from the name', () {
      expect(InventoryCatalogue.guessCategory('Ball pump'), InventoryCategory.groundCare);
      expect(InventoryCatalogue.guessCategory('Spare futsal ball'), InventoryCategory.ball);
      expect(InventoryCatalogue.guessCategory('Yellow vests'), InventoryCategory.bibs);
      expect(InventoryCatalogue.guessCategory('Ice packs'), InventoryCategory.firstAid);
      expect(InventoryCatalogue.guessCategory('Corner flags'), InventoryCategory.goals);
      expect(InventoryCatalogue.guessCategory('Chairs'), isNull);
    });

    test('suggests what grounds have, for the sport first, nothing already there', () {
      final names = InventoryCatalogue.suggest('ball', sport: Sport.football).map((s) => s.name).toList();
      expect(names.first, 'Football (size 5)');
      expect(InventoryCatalogue.suggest('bibs', taken: {'Bibs, orange'}).map((s) => s.name), ['Bibs, green']);
      expect(InventoryCatalogue.suggest(''), isEmpty);
    });

    test('a starter set for each sport', () {
      final football = InventoryCatalogue.starterFor(Sport.football).map((s) => s.name);
      expect(football, containsAll(['Football (size 5)', 'Corner flags', 'Goal nets', 'First aid kit']));
      expect(football, isNot(contains('Futsal ball (size 4)')));
    });
  });
}
