import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Supabase's order() puts the highest first unless told `ascending: true`, so a list left to the default comes back
/// Z to A, or last place first. Every one says which way; only the closing `.order('id')`, there to settle ties, needn't.
void main() {
  test('every query says which way it is ordered', () {
    final unsaid = <String>[];
    final order = RegExp(r'''\.order\(\s*['"](\w+)['"]([^)]*)\)''');
    var seen = 0;
    for (final package in Directory('..').listSync().whereType<Directory>()) {
      final lib = Directory('${package.path}/lib');
      if (!lib.existsSync()) continue;
      for (final file in lib.listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
        for (final m in order.allMatches(file.readAsStringSync())) {
          seen++;
          if (m[1] != 'id' && !m[2]!.contains('ascending:')) unsaid.add('${file.path}: ${m[0]}');
        }
      }
    }
    expect(seen, greaterThan(50), reason: 'the queries are found');
    expect(unsaid, isEmpty);
  });
}
