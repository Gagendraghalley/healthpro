import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health_pro_core/health_pro_core.dart';

/// A money field's commas, and reading it without them.
void main() {
  test('filled in, set and read', () {
    for (final (typed, shown, amount) in [
      ('', '', null),
      ('0', '0', 0),
      ('999', '999', 999),
      ('1000', '1,000', 1000),
      ('12012000', '12,012,000', 12012000),
      ('1,23', '123', 123),
      ('-1250.50', '-1,250.50', null),
      ('abc', 'abc', null),
    ]) {
      final c = MoneyController(text: typed);
      expect(c.text, shown);
      expect(c.amount, amount, reason: typed);
      c.text = '5';
      c.text = typed;
      expect(c.text, shown);
    }
    expect(Validators.wholeNumber('1,000,000'), isNull);
    expect(Validators.wholeNumber('1,000,001'), isNotNull);
  });

  testWidgets('typed in the middle, the cursor stays by its digit; eight digits are still eight', (tester) async {
    final c = MoneyController();
    final said = <String>[];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: TextField(
            controller: c, onChanged: said.add, inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(8)]),
      ),
    ));
    await tester.enterText(find.byType(TextField), '600000');
    expect(c.text, '600,000');
    expect(said.map(parseMoney), [600000]);
    // 6 5|00,000
    tester.testTextInput.updateEditingValue(const TextEditingValue(text: '6500,000', selection: TextSelection.collapsed(offset: 2)));
    await tester.pump();
    expect(c.text, '6,500,000');
    expect(c.selection.baseOffset, 3);
    await tester.enterText(find.byType(TextField), '12345678');
    expect(c.text, '12,345,678');
  });
}
