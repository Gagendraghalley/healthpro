import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health_pro_core/health_pro_core.dart';

const _columns = [
  ImportColumn('name', 'Name', help: 'The name', required: true, unique: true, min: 2, max: 20),
  ImportColumn('price', 'Price', help: 'The price', type: ImportType.whole, min: 1, max: 1000),
  ImportColumn('on', 'On sale', help: 'Yes or No', type: ImportType.yesNo),
];
const _template = ImportTemplate(id: 'test', sheetName: 'Items', columns: _columns);

/// The template [from] with [rows] typed in, and its headings changed to [headings].
Uint8List _filled(List<List<Object?>> rows, {ImportTemplate from = _template, List<String>? headings, String sheet = 'Items'}) {
  final zip = ZipDecoder().decodeBytes(from.toXlsx());
  final typed = Spreadsheet(sheetName: sheet, headings: headings ?? [for (final c in from.columns) c.heading], rows: rows);
  final out = Archive();
  for (final f in zip.files) {
    out.addFile(f.name == 'xl/worksheets/sheet1.xml' ? ArchiveFile.string(f.name, typed.sheetXml()) : ArchiveFile.bytes(f.name, f.content as List<int>));
  }
  return ZipEncoder().encodeBytes(out);
}

Matcher _refuses(String text) => throwsA(isA<ImportRefused>().having((e) => e.message, 'message', contains(text)));

void main() {
  test('the filled template is read: text, numbers, yes and no, empty rows left out', () {
    final read = _template.read(_filled([
      ['  Bottled   water ', 30, 'yes'],
      [],
      ['100', '45', null],
    ]));
    expect(read.problems, isEmpty);
    expect([for (final r in read.rows) (r.number, r.text('name'), r.whole('price'), r.yes('on'))], [(2, 'Bottled water', 30, true), (4, '100', 45, null)]);
  });

  test('every wrong cell is told, with its row', () {
    final read = _template.read(_filled([
      ['Water', 30],
      [null, 5],
      ['water', 2.5, 'maybe'],
      ['Tea', 'Nu. 20'],
      ['Gum', 1001],
    ]));
    expect([for (final p in read.problems) '${p.row} ${p.message}'], [
      '3 Name is empty',
      '4 water is already in row 2',
      '4 Price must be a whole number from 1 to 1,000, not "2.5"',
      '4 On sale must be Yes or No, not "maybe"',
      '5 Price must be a whole number from 1 to 1,000, not "Nu. 20"',
      '6 Price must be a whole number from 1 to 1,000, not "1001"',
    ]);
  });

  test('dates however they are written, and money with chhetrum', () {
    const template = ImportTemplate(id: 'money', sheetName: 'Items', noun: 'line', columns: [
      ImportColumn('day', 'Day', help: 'The day', type: ImportType.date, required: true),
      ImportColumn('sum', 'Sum', help: 'The money', type: ImportType.amount, min: -5000, max: 5000),
    ]);
    final good = template.read(_filled([
      [DateTime(2026, 12, 5), 1250.5],
      ['05/12/2026', '1,250.50'],
      ['5-Dec-26', 'Nu. 3'],
      ['2026-12-05', -0.05],
      ['5 December 2026 14:30', null],
    ], from: template));
    expect(good.problems, isEmpty);
    expect({for (final r in good.rows) r.date('day')}, {DateTime(2026, 12, 5)});
    expect([for (final r in good.rows) r.amount('sum')], [125050, 125050, 300, -5, null]);
    final bad = template.read(_filled([
      ['31/02/2026', 1],
      [12, 'ten'],
      ['5 Dec 2026', 5001],
    ], from: template));
    expect([for (final p in bad.problems) p.row], [2, 3, 3, 4]);
    expect(bad.problems.first.message, contains('isn\'t a date'));
  });

  test('only this template: anything else is refused', () {
    Uint8List plain(String sheet) => Spreadsheet(sheetName: sheet, headings: const ['Name *', 'Price', 'On sale'], rows: const [['Water', 30, 'Yes']]).toXlsx();
    expect(() => _template.read(utf8.encode('Name,Price\nWater,30')), _refuses('isn\'t an Excel'));
    expect(() => _template.read(Uint8List(0)), _refuses('isn\'t an Excel'));
    expect(() => _template.read(ZipEncoder().encodeBytes(Archive()..addFile(ArchiveFile.string('a.txt', 'a')))), _refuses('isn\'t an Excel'));
    expect(() => _template.read(plain('Items')), _refuses('isn\'t the Health Pro template'), reason: 'the same headings, typed by hand');
    const other = ImportTemplate(id: 'other', sheetName: 'Items', columns: _columns);
    expect(() => _template.read(_filled([['Water']], from: other)), _refuses('another page'));
    const old = ImportTemplate(id: 'test', version: 0, sheetName: 'Items', columns: _columns);
    expect(() => _template.read(_filled([['Water']], from: old)), _refuses('older template'));
    expect(() => _template.read(_filled([['Water']], headings: ['Name *', 'Cost', 'On sale'])), _refuses('column B should be "Price"'));
    expect(() => _template.read(_filled([['Water', 1, 'Yes', 'note']])), _refuses('Column D isn\'t part'));
    expect(() => _template.read(_template.toXlsx()), _refuses('is empty'));
    expect(() => _template.read(_filled([for (var i = 0; i < 501; i++) ['Item $i']])), _refuses('501 rows'));
  });
}
