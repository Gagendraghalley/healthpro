import 'package:archive/archive.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health_pro_core/health_pro_core.dart';
import 'package:office/office.dart';
import 'package:office/src/screens/asset_import.dart';
import 'package:office/src/screens/asset_screens.dart';

// Assets from Excel (the database side: tests/database/depreciation_test.sql).

const _one = '11111111-2222-3333-4444-555555555555';
const _two = '11111111-2222-3333-4444-666666666666';
const _org = 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee';

/// The template as someone filled it in.
XFile _filled(List<List<Object?>> rows) {
  final out = Archive();
  for (final f in ZipDecoder().decodeBytes(assetsTemplate.toXlsx()).files) {
    out.addFile(f.name == 'xl/worksheets/sheet1.xml'
        ? ArchiveFile.string(f.name, Spreadsheet(sheetName: 'x', headings: [for (final c in assetsTemplate.columns) c.heading], rows: rows).sheetXml())
        : ArchiveFile.bytes(f.name, f.content as List<int>));
  }
  return XFile.fromData(ZipEncoder().encodeBytes(out), name: 'filled.xlsx');
}

class _FakeRepo extends Fake implements OfficeRepository {
  List<Map<String, dynamic>>? imported;

  @override
  Future<void> importAssets(String venueId, List<Map<String, dynamic>> items) async => imported = items;
}

void main() {
  Venue venue(String id, String name) => Venue.fromJson({
        'id': id, 'type': 'gym', 'name': name, 'dzongkhag': 'Thimphu', 'verification_status': 'verified',
        'created_at': '2026-11-01T00:00:00Z', 'organisation_id': _org,
      });

  for (final (name, size, dark) in [('computer', const Size(1440, 1800), false), ('phone', const Size(390, 1800), true)]) {
    testWidgets('assets from Excel on a $name: wrong rows are told, then all of it goes in', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final repo = _FakeRepo();
      var file = _filled([
        ['Treadmill', 'equipment', null, 1, 85000, null, null, 'TM-01'],
        ['Rower', 'Boat'],
        ['Bike', 'Machines', 'Nowhere'],
        ['Mat', 'Other', null, null, null, null, 10],
        ['Fan', 'Electronics', null, null, null, DateTime(2025, 1, 5), 0.1],
        ['Desk', 'Furniture', null, null, null, DateTime(2090, 1, 5)],
        ['Bench', 'Furniture'],
        ['bench', 'Furniture', 'Peak Fitness'],
      ]);
      await tester.pumpWidget(ProviderScope(
        overrides: [
          currentUserIdProvider.overrideWithValue('u1'),
          unreadCountProvider.overrideWithValue(0),
          myVenuesProvider.overrideWith((ref) async => [
                for (final v in [venue(_one, 'Peak Fitness'), venue(_two, 'Peak Two')]) MyVenue(v, VenueRole.owner, organisationName: 'Peak Fitness'),
              ]),
          assetsProvider.overrideWith((ref, id) async =>
              const [Asset(id: 'a', venueId: _one, name: 'Treadmill', category: AssetCategory.equipment, assetCode: 'TM-01')]),
          pickExcelFileProvider.overrideWithValue(() async => file),
          officeRepositoryProvider.overrideWithValue(repo),
        ],
        child: MaterialApp(debugShowCheckedModeBanner: false, theme: dark ? AppTheme.dark : AppTheme.light, home: const AssetsScreen(venueId: _one)),
      ));
      await tester.pumpAndSettle();
      Future<void> choose(String button) async {
        // At a computer, by the keys on the buttons.
        await tester.ensureVisible(find.text(button));
        await tester.runAsync(() => name == 'computer' ? tester.sendKeyEvent(LogicalKeyboardKey.keyF, character: 'f') : tester.tap(find.text(button)));
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }

      if (name == 'computer') {
        for (final keys in ['X', 'I', 'N']) {
          expect(find.byWidgetPredicate((w) => w is Keycaps && w.keys == keys), findsOneWidget, reason: keys);
        }
        await tester.sendKeyEvent(LogicalKeyboardKey.keyI, character: 'i');
      } else {
        await tester.tap(find.byIcon(Icons.upload_file_outlined));
      }
      await tester.pumpAndSettle();
      await choose('Choose file');
      for (final text in [
        'already in the register at Peak Fitness', 'not "Boat"', '"Nowhere" isn\'t one of your branches', 'Give the day it was bought',
        'write 10 for 10%', 'Bought on is today or before', 'bench is already in row 8',
      ]) {
        expect(find.byWidgetPredicate((w) => w is Text && (w.data ?? '').contains(text)), findsOneWidget, reason: text);
      }
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Import')).onPressed, isNull);

      file = _filled([
        ['Treadmill', 'equipment', 'peak two', null, 85000, DateTime(2025, 12, 5), 12.5, 'TM-01', 'SN1', 'Druk Sports', DateTime(2027, 12, 5), DateTime(2027, 3, 15), 'By the door'],
        ['Mirror', 'Building & fittings', null, 4],
      ]);
      await choose('Choose another file');
      expect(find.text('Mirror × 4'), findsOneWidget);
      await tester.ensureVisible(find.text('Import 2 assets'));
      await tester.tap(find.text('Import 2 assets'));
      await tester.pumpAndSettle();
      expect(find.byType(ImportDialog), findsNothing);
      final rows = repo.imported!;
      expect(rows.length, 2);
      expect(rows.first, {
        'row': 2,
        ...Asset.details(
          branchId: _two, name: 'Treadmill', category: AssetCategory.equipment, assetCode: 'TM-01', serialNo: 'SN1', unitCost: 85000, boughtOn: DateTime(2025, 12, 5),
          supplier: 'Druk Sports', warrantyUntil: DateTime(2027, 12, 5), nextServiceOn: DateTime(2027, 3, 15), note: 'By the door', depreciationRate: 12.5),
      });
      expect(rows.last, allOf(containsPair('branch_id', _one), containsPair('category', 'building'), containsPair('quantity', 4), containsPair('row', 3)));
      expect(tester.takeException(), isNull);
    });
  }
}
