import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// One sheet of a workbook: a bold header row, then [rows] (text, whole
/// numbers, or empty).
class XlsxSheet {
  final String name;
  final List<String> headers;
  final List<List<Object?>> rows;

  const XlsxSheet({required this.name, required this.headers, required this.rows});
}

/// A small Excel workbook (.xlsx) writer: plain sheets of text and numbers,
/// a bold, frozen header row and columns as wide as their contents. Enough
/// for tournament exports, without a spreadsheet package.
class XlsxWriter {
  static const mimeType = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

  static Uint8List build(List<XlsxSheet> sheets) {
    final names = _sheetNames(sheets);
    final archive = Archive();
    void add(String path, String xml) {
      final bytes = utf8.encode(xml);
      archive.addFile(ArchiveFile(path, bytes.length, bytes));
    }

    add('[Content_Types].xml', '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
<Default Extension="xml" ContentType="application/xml"/>
<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>
<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>
${[for (var i = 1; i <= sheets.length; i++) '<Override PartName="/xl/worksheets/sheet$i.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'].join('\n')}
</Types>''');
    add('_rels/.rels', '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>
</Relationships>''');
    add('xl/workbook.xml', '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
<sheets>
${[for (var i = 1; i <= sheets.length; i++) '<sheet name="${_escape(names[i - 1])}" sheetId="$i" r:id="rId$i"/>'].join('\n')}
</sheets>
</workbook>''');
    add('xl/_rels/workbook.xml.rels', '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
${[for (var i = 1; i <= sheets.length; i++) '<Relationship Id="rId$i" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet$i.xml"/>'].join('\n')}
<Relationship Id="rId${sheets.length + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>
</Relationships>''');
    add('xl/styles.xml', '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
<fonts count="2"><font><sz val="11"/><name val="Calibri"/></font><font><b/><sz val="11"/><name val="Calibri"/></font></fonts>
<fills count="2"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill></fills>
<borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders>
<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>
<cellXfs count="2"><xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/><xf numFmtId="0" fontId="1" fillId="0" borderId="0" xfId="0" applyFont="1"/></cellXfs>
</styleSheet>''');
    for (final (i, sheet) in sheets.indexed) {
      add('xl/worksheets/sheet${i + 1}.xml', _sheet(sheet));
    }
    return Uint8List.fromList(ZipEncoder().encode(archive));
  }

  static String _sheet(XlsxSheet sheet) {
    final all = [sheet.headers, ...sheet.rows];
    final columns = all.fold(0, (most, row) => row.length > most ? row.length : most);
    final widths = [
      for (var c = 0; c < columns; c++)
        all.fold(8, (most, row) {
          final length = c < row.length ? '${row[c] ?? ''}'.length + 2 : 0;
          return length > most ? (length > 60 ? 60 : length) : most;
        }),
    ];
    final rows = StringBuffer();
    for (final (r, row) in all.indexed) {
      rows.write('<row r="${r + 1}">');
      for (final (c, value) in row.indexed) {
        final ref = '${columnName(c)}${r + 1}';
        final style = r == 0 ? ' s="1"' : '';
        if (value == null || (value is String && value.isEmpty)) continue;
        if (value is int) {
          rows.write('<c r="$ref"$style><v>$value</v></c>');
        } else {
          rows.write('<c r="$ref"$style t="inlineStr"><is><t xml:space="preserve">${_escape('$value')}</t></is></c>');
        }
      }
      rows.write('</row>');
    }
    return '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
<sheetViews><sheetView workbookViewId="0"><pane ySplit="1" topLeftCell="A2" activePane="bottomLeft" state="frozen"/></sheetView></sheetViews>
${columns == 0 ? '' : '<cols>${[for (final (c, w) in widths.indexed) '<col min="${c + 1}" max="${c + 1}" width="$w" customWidth="1"/>'].join()}</cols>'}
<sheetData>$rows</sheetData>
</worksheet>''';
  }

  /// A, B ... Z, AA, AB ...
  static String columnName(int index) {
    var n = index + 1;
    var name = '';
    while (n > 0) {
      final rest = (n - 1) % 26;
      name = String.fromCharCode(65 + rest) + name;
      n = (n - 1) ~/ 26;
    }
    return name;
  }

  /// Excel's rules: up to 31 characters, none of []:*?/\, each different.
  static List<String> _sheetNames(List<XlsxSheet> sheets) {
    final used = <String>{};
    return [
      for (final s in sheets)
        () {
          var name = s.name.replaceAll(RegExp(r'[\[\]:*?/\\]'), ' ').trim();
          if (name.isEmpty) name = 'Sheet';
          if (name.length > 31) name = name.substring(0, 31);
          var unique = name;
          for (var i = 2; !used.add(unique.toLowerCase()); i++) {
            final suffix = ' $i';
            unique = (name.length + suffix.length > 31 ? name.substring(0, 31 - suffix.length) : name) + suffix;
          }
          return unique;
        }(),
    ];
  }

  static String _escape(String text) => text
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      // Characters XML can't hold (control characters) are dropped.
      .replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), '');
}
