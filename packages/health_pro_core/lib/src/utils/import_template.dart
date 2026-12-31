import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:intl/intl.dart';
import 'package:xml/xml.dart';

import 'spreadsheet.dart';

/// [amount]: money with up to two decimals, kept in chhetrum (Nu. 1 = 100).
enum ImportType { text, whole, yesNo, date, amount }

/// A column of an [ImportTemplate]. [min] and [max]: a text's length, or a
/// whole number's range; for an amount, in Ngultrum.
class ImportColumn {
  final String key;
  final String label;
  final String help;
  final String example;
  final ImportType type;
  final bool required;

  /// No two rows the same (whatever the capitals).
  final bool unique;
  final int min;
  final int max;

  const ImportColumn(this.key, this.label,
      {required this.help, this.example = '', this.type = ImportType.text, this.required = false, this.unique = false, this.min = 0, this.max = 100});

  String get heading => required ? '$label *' : label;
}

/// A filled row: its number in Excel, and what it says by [ImportColumn.key]
/// (a String, an int, a bool, a DateTime, or null when left empty).
class ImportRow {
  final int number;
  final Map<String, Object?> values;

  const ImportRow(this.number, this.values);

  String? text(String key) => values[key] as String?;
  int? whole(String key) => values[key] as int?;
  bool? yes(String key) => values[key] as bool?;
  DateTime? date(String key) => values[key] as DateTime?;

  /// In chhetrum.
  int? amount(String key) => values[key] as int?;
}

/// What to put right in a row before the file can be imported.
class ImportProblem {
  final int row;
  final String message;

  const ImportProblem(this.row, this.message);
}

/// The file isn't the template: nothing in it is read.
class ImportRefused implements Exception {
  final String message;
  const ImportRefused(this.message);

  @override
  String toString() => message;
}

/// An Excel file people download, fill in and import. Only this template is
/// read back: a hidden sheet says which one it is, and its heading row must be
/// as it was made.
class ImportTemplate {
  /// Never changed once files are out; a new [version] when columns change.
  final String id;
  final int version;
  final String sheetName;
  final List<ImportColumn> columns;

  /// What a row is: 'item'.
  final String noun;

  const ImportTemplate({required this.id, this.version = 1, required this.sheetName, required this.columns, this.noun = 'item'});

  static const maxRows = 500;
  static const maxBytes = 5 * 1024 * 1024;
  static const _markSheet = 'Health Pro';
  static const _mark = 'health-pro-template';

  /// The empty template, with a second sheet that explains each column.
  Uint8List toXlsx() => Spreadsheet.workbook([
        Spreadsheet(
          sheetName: sheetName,
          headings: [for (final c in columns) c.heading],
          rows: const [],
          textColumns: {for (final (i, c) in columns.indexed) if (c.type == ImportType.text) i},
        ),
        Spreadsheet(
          sheetName: 'How to fill it in',
          headings: const ['Column', 'Needed', 'Example', 'What to write'],
          rows: [
            for (final c in columns) [c.label, c.required ? 'Yes' : 'No', c.example, c.help],
            const [],
            ['Write in the "$sheetName" sheet, one $noun a row, $maxRows at most. Don\'t change its heading row or the sheets\' names.'],
          ],
        ),
        Spreadsheet(sheetName: _markSheet, headings: [_mark, id, '$version'], rows: const [], hidden: true),
      ]);

  /// The filled rows of [bytes], and what is wrong in them. Throws
  /// [ImportRefused] when it isn't this template.
  ({List<ImportRow> rows, List<ImportProblem> problems}) read(Uint8List bytes) {
    const again = 'Download the template, fill that in and choose it.';
    if (bytes.length > maxBytes) throw const ImportRefused('This file is too big (5 MB at most).');
    final Map<String, Map<int, Map<int, Object>>> sheets;
    try {
      sheets = _readWorkbook(bytes, {sheetName, _markSheet});
    } on ImportRefused {
      rethrow;
    } catch (_) {
      throw const ImportRefused('This isn\'t an Excel (.xlsx) file. $again');
    }
    final mark = sheets[_markSheet]?[1];
    if (mark == null || mark[0] != _mark) throw const ImportRefused('This isn\'t the Health Pro template. $again');
    if (mark[1] != id) throw const ImportRefused('This is the template of another page. $again');
    if ('${mark[2]}' != '$version') throw const ImportRefused('This is an older template. $again');
    final sheet = sheets[sheetName];
    if (sheet == null) throw ImportRefused('The "$sheetName" sheet was renamed or removed. $again');
    final headings = sheet[1] ?? const {};
    for (final (i, c) in columns.indexed) {
      if (_text(headings[i]) != c.heading) {
        throw ImportRefused('The heading row was changed: column ${Spreadsheet.columnName(i)} should be "${c.heading}". $again');
      }
    }
    final extra = sheet.values.expand((r) => r.keys).where((c) => c >= columns.length).firstOrNull;
    if (extra != null) throw ImportRefused('Column ${Spreadsheet.columnName(extra)} isn\'t part of the template. $again');

    final numbers = [for (final e in sheet.entries) if (e.key > 1 && e.value.isNotEmpty) e.key]..sort();
    if (numbers.isEmpty) throw ImportRefused('The "$sheetName" sheet is empty. Fill in a row for each $noun, save it and choose it again.');
    if (numbers.length > maxRows) throw ImportRefused('It has ${numbers.length} rows. Import $maxRows at a time at most.');

    final rows = <ImportRow>[];
    final problems = <ImportProblem>[];
    final seen = {for (final c in columns) if (c.unique) c.key: <String, int>{}};
    for (final n in numbers) {
      final values = <String, Object?>{};
      for (final (i, c) in columns.indexed) {
        final (value, problem) = _value(c, sheet[n]![i]);
        values[c.key] = value;
        if (problem != null) problems.add(ImportProblem(n, problem));
        if (value is String && c.unique) {
          final first = seen[c.key]!.putIfAbsent(value.toLowerCase(), () => n);
          if (first != n) problems.add(ImportProblem(n, '$value is already in row $first'));
        }
      }
      rows.add(ImportRow(n, values));
    }
    return (rows: rows, problems: problems);
  }

  static (Object?, String?) _value(ImportColumn c, Object? cell) {
    if (cell is _CellError) return (null, '${c.label} shows an error in Excel (${cell.code})');
    final text = _text(cell);
    if (text.isEmpty) return (null, c.required ? '${c.label} is empty' : null);
    switch (c.type) {
      case ImportType.date:
        final day = _date(cell, text);
        return day == null ? (null, '${c.label} isn\'t a date: write it like 5 Dec 2026 or 05/12/2026, not "$text"') : (day, null);
      case ImportType.amount:
        final typed = text.replaceAll(RegExp(r'^Nu\.?\s*|,', caseSensitive: false), '');
        final n = cell is num ? cell.toDouble() : (RegExp(r'^-?\d{1,12}(\.\d{1,2})?$').hasMatch(typed) ? double.parse(typed) : null);
        if (n != null && n.isFinite && n >= c.min && n <= c.max) return ((n * 100).round(), null);
        return (null, '${c.label} must be an amount like 1250 or 1250.50, not "$text"');
      case ImportType.text:
        if (text.length < c.min) return (null, '${c.label} is too short (${c.min} characters or more)');
        return text.length > c.max ? (null, '${c.label} is too long (${c.max} characters at most)') : (text, null);
      case ImportType.whole:
        final n = RegExp(r'^\d{1,9}$').hasMatch(text) ? int.parse(text) : null;
        if (n != null && n >= c.min && n <= c.max) return (n, null);
        final number = NumberFormat.decimalPattern('en');
        return (null, '${c.label} must be a whole number from ${number.format(c.min)} to ${number.format(c.max)}, not "$text"');
      case ImportType.yesNo:
        return switch (text.toLowerCase()) {
          'yes' => (true, null),
          'no' => (false, null),
          _ => (null, '${c.label} must be Yes or No, not "$text"'),
        };
    }
  }

  static const _months = ['jan', 'feb', 'mar', 'apr', 'may', 'jun', 'jul', 'aug', 'sep', 'oct', 'nov', 'dec'];

  /// Excel's own date (days since 30 Dec 1899), 2026-12-05, 05/12/2026 (day
  /// first), 5 Dec 2026 or 05-Dec-26; the time after it is left out.
  static DateTime? _date(Object? cell, String text) {
    if (cell is num) return cell >= 20000 && cell < 80000 ? DateTime(1899, 12, 30 + cell.floor()) : null;
    DateTime? day(int y, int m, int d) {
      final made = DateTime(y < 100 ? 2000 + y : y, m, d);
      return made.month == m && made.day == d && made.year >= 1955 && made.year < 2120 ? made : null;
    }

    const time = r'(?:[T ]\d{1,2}:\d{2}.*)?$';
    final iso = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})' + time).firstMatch(text);
    if (iso != null) return day(int.parse(iso[1]!), int.parse(iso[2]!), int.parse(iso[3]!));
    final numbers = RegExp(r'^(\d{1,2})[/.-](\d{1,2})[/.-](\d{4}|\d{2})' + time).firstMatch(text);
    if (numbers != null) return day(int.parse(numbers[3]!), int.parse(numbers[2]!), int.parse(numbers[1]!));
    final named = RegExp(r'^(\d{1,2})[ /.-]([A-Za-z]{3,9})[ ,/.-]+(\d{4}|\d{2})' + time).firstMatch(text);
    final month = named == null ? -1 : _months.indexOf(named[2]!.toLowerCase().substring(0, 3));
    return month < 0 ? null : day(int.parse(named![3]!), month + 1, int.parse(named[1]!));
  }

  static String _text(Object? cell) {
    final text = cell is num && cell.isFinite && cell == cell.roundToDouble() ? cell.toStringAsFixed(0) : '${cell ?? ''}';
    return text.replaceAll(RegExp(r'\s+'), ' ').trim();
  }
}

class _CellError {
  final String code;
  const _CellError(this.code);
}

/// The sheets named in [wanted]: row number (from 1), column (from 0), and
/// what the cell holds (text, a number or an error; empty ones left out).
Map<String, Map<int, Map<int, Object>>> _readWorkbook(Uint8List bytes, Set<String> wanted) {
  final zip = ZipDecoder().decodeBytes(bytes);
  if (zip.files.fold(0, (n, f) => n + f.size) > 60 * 1024 * 1024) throw const ImportRefused('This file is too big.');
  XmlDocument? open(String path) {
    final file = zip.findFile(path);
    return file == null ? null : XmlDocument.parse(utf8.decode(file.content as List<int>));
  }

  // By local name: some programs write a prefix (<x:row>).
  Iterable<XmlElement> all(XmlNode node, String name) => node.descendants.whereType<XmlElement>().where((e) => e.name.local == name);
  String? attribute(XmlElement e, String name) => e.attributes.where((a) => a.name.local == name).firstOrNull?.value;
  // Rich text comes in runs; <rPh> is only how to pronounce it.
  String textOf(XmlElement e) =>
      all(e, 't').where((t) => !t.ancestors.whereType<XmlElement>().any((a) => a.name.local == 'rPh')).map((t) => t.innerText).join();

  final workbook = open('xl/workbook.xml');
  final rels = open('xl/_rels/workbook.xml.rels');
  if (workbook == null || rels == null) throw const FormatException('not a workbook');
  final targets = {for (final r in all(rels, 'Relationship')) attribute(r, 'Id'): attribute(r, 'Target') ?? ''};
  final strings = open('xl/sharedStrings.xml');
  final shared = strings == null ? const <String>[] : [for (final si in all(strings, 'si')) textOf(si)];

  final sheets = <String, Map<int, Map<int, Object>>>{};
  for (final s in all(workbook, 'sheet')) {
    final name = attribute(s, 'name') ?? '';
    if (!wanted.contains(name)) continue;
    // r:id, not sheetId.
    final target = targets[s.attributes.where((a) => a.name.local == 'id').firstOrNull?.value] ?? '';
    final document = open(target.startsWith('/') ? target.substring(1) : 'xl/$target');
    if (document == null) throw const FormatException('a sheet is missing');
    final rows = sheets[name] = {};
    var row = 0;
    for (final r in all(document, 'row')) {
      row = int.tryParse(attribute(r, 'r') ?? '') ?? row + 1;
      var column = -1;
      for (final c in r.childElements.where((e) => e.name.local == 'c')) {
        column = _column(attribute(c, 'r')) ?? column + 1;
        final v = c.childElements.where((e) => e.name.local == 'v').firstOrNull?.innerText ?? '';
        final Object value = switch (attribute(c, 't')) {
          's' => shared[int.parse(v)],
          'inlineStr' => textOf(c),
          'str' || 'd' => v,
          'b' => v == '1' ? 'Yes' : 'No',
          'e' => _CellError(v),
          _ => v.isEmpty ? '' : num.parse(v),
        };
        if (value is String && value.trim().isEmpty) continue;
        (rows[row] ??= {})[column] = value;
      }
    }
  }
  return sheets;
}

/// 'A7' -> 0, 'AB7' -> 27.
int? _column(String? ref) {
  final letters = RegExp(r'^[A-Z]+').stringMatch(ref ?? '');
  return letters == null ? null : letters.codeUnits.fold<int>(0, (n, u) => n * 26 + u - 64) - 1;
}
