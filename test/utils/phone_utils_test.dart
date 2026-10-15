import 'package:sports_services/core/utils/phone_utils.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('adds +975 to local numbers', () {
    expect(PhoneUtils.toInternational('17123456'), '+97517123456');
  });

  test('accepts valid B-Mobile and TashiCell numbers', () {
    expect(PhoneUtils.isValidMobile('17123456'), isTrue);
    expect(PhoneUtils.isValidMobile('77123456'), isTrue);
    expect(PhoneUtils.isValidMobile('12345'), isFalse);
  });

  group('phone fields take 8 digits while typing', () {
    const formatter = BhutanPhoneFormatter();
    TextEditingValue typed(String text) => TextEditingValue(
          text: text,
          selection: TextSelection.collapsed(offset: text.length),
        );
    String after(String before, String now) => formatter.formatEditUpdate(typed(before), typed(now)).text;

    test('up to 8 digits go in as typed', () {
      expect(after('', '1'), '1');
      expect(after('1712345', '17123456'), '17123456');
    });

    test('a ninth digit is not taken', () {
      expect(after('17123456', '171234567'), '17123456');
    });

    test('letters, spaces and dashes are not taken', () {
      expect(after('1712', '1712a'), '1712');
      expect(after('1712', '1712 '), '1712');
      expect(after('1712', '1712-'), '1712');
    });

    test('a pasted number loses its spaces and +975, and is cut to 8 digits', () {
      expect(after('', '+975 17 12 34 56'), '17123456');
      expect(after('', '975-17123456'), '17123456');
      expect(after('', '17 123 456'), '17123456');
      expect(after('', '1712345678'), '17123456');
    });
  });
}
