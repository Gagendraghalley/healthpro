import 'package:flutter/widgets.dart';

/// What a money field holds: its thousands get their commas as it is typed or
/// filled in ('600000' reads '600,000'). Read it with [amount] or [parseMoney],
/// never `int.parse(controller.text)`.
class MoneyController extends TextEditingController {
  MoneyController({String? text}) : super(text: text == null ? null : _grouped(text));

  /// The whole number typed; null when empty or not one.
  int? get amount => parseMoney(text);

  @override
  set value(TextEditingValue newValue) => super.value = _withCommas(newValue);

  // Chhetrum after the point and a minus before are left as they are.
  static final _number = RegExp(r'^(-?)([\d,]+)(\.\d*)?$');

  static String _grouped(String text) {
    final m = _number.firstMatch(text);
    if (m == null) return text;
    final digits = m[2]!.replaceAll(',', '');
    return '${m[1]}${digits.replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => ',')}${m[3] ?? ''}';
  }

  static TextEditingValue _withCommas(TextEditingValue v) {
    final text = _grouped(v.text);
    if (text == v.text) return v;
    // The cursor stays after the same digit.
    int at(int offset) {
      if (offset < 0) return offset;
      var left = v.text.substring(0, offset).replaceAll(',', '').length;
      var i = 0;
      for (; i < text.length && left > 0; i++) {
        if (text[i] != ',') left--;
      }
      return i;
    }

    return TextEditingValue(
      text: text,
      selection: v.selection.copyWith(baseOffset: at(v.selection.baseOffset), extentOffset: at(v.selection.extentOffset)),
    );
  }
}

/// The whole number in a money field's text, its commas left out; null when
/// empty or not one.
int? parseMoney(String? text) => int.tryParse((text ?? '').replaceAll(',', '').trim());
