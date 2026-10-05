import 'package:flutter/services.dart';

import '../constants/app_constants.dart';

class PhoneUtils {
  /// A Bhutan number without +975: 8 digits.
  static const localDigits = 8;

  /// For every phone field: digits only, at most [localDigits], as they're typed.
  static const inputFormatters = <TextInputFormatter>[BhutanPhoneFormatter()];

  /// Always store numbers as +975XXXXXXXX.
  static String toInternational(String input) {
    final digits = input.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.startsWith('975')) return '+$digits';
    return '${AppConstants.countryCode}$digits';
  }

  /// Bhutan mobile numbers are 8 digits starting with 17 or 77.
  static bool isValidMobile(String input) {
    final n = toInternational(input);
    return RegExp(r'^\+975(17|77)\d{6}$').hasMatch(n);
  }
}

/// Keeps a phone field to the 8 digits of a Bhutan number while typing: a
/// ninth digit, a letter or a space isn't taken. A pasted number loses its
/// spaces and dashes, and its +975 (the field shows that already).
class BhutanPhoneFormatter extends TextInputFormatter {
  const BhutanPhoneFormatter();

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    var digits = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length > PhoneUtils.localDigits && digits.startsWith('975')) digits = digits.substring(3);
    if (digits == newValue.text && digits.length <= PhoneUtils.localDigits) return newValue;
    // Typed one too many, or something that isn't a digit: as it was.
    if (newValue.text.length == oldValue.text.length + 1 && oldValue.text == oldValue.text.replaceAll(RegExp(r'[^0-9]'), '')) {
      return oldValue;
    }
    if (digits.length > PhoneUtils.localDigits) digits = digits.substring(0, PhoneUtils.localDigits);
    return TextEditingValue(text: digits, selection: TextSelection.collapsed(offset: digits.length));
  }
}
