import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:health_pro_core/health_pro_core.dart';

import '../data/office_models.dart';

/// Office's keyboard shortcuts, the same on every page that has them
/// ([PageShortcuts]): each page says which it uses.
abstract final class OfficeKeys {
  static final find = ShortcutKeys.character('/');
  static final add = ShortcutKeys.character('N');
  static final change = ShortcutKeys.character('E');
  static final print = WindowKeys.print;

  /// Assets: its reports. Purchases: the suppliers. Supplies: the goods to sell.
  static final reports = ShortcutKeys.character('R');
  static final suppliers = ShortcutKeys.character('S');
  static final goods = ShortcutKeys.character('G');

  /// Cash book: count the cash.
  static final count = ShortcutKeys.character('C');

  /// A payslip, or a supplier.
  static final pay = ShortcutKeys.character('Y');

  /// A note beside a window's main button, which has Ctrl Enter.
  static final saveNote = ShortcutKeys.ctrl('S');

  /// A form's main button.
  static final save = WindowKeys.submit;
}

/// For a page's list of shortcuts: the keys of the windows it opens, [change]
/// what E does in one, [remove] what Del does.
ShortcutGuide officeWindowGuide(String title, {String? change, String? remove}) => (
      title: title,
      keys: [if (change != null) (OfficeKeys.change.label, change), (OfficeKeys.save.label, 'Save'), if (remove != null) (WindowKeys.remove.label, remove), (WindowKeys.close, 'Close')],
    );

/// A page's Export is an icon in a window narrower than this: its
/// name makes room for the shortcuts on the buttons beside them.
const officeExportNamed = 1340.0;

/// A date in a form: tap to pick it from a calendar.
class OfficeDateField extends FormField<DateTime> {
  OfficeDateField({
    super.key,
    required String label,
    required DateTime? value,
    required ValueChanged<DateTime?> onChanged,
    required DateTime firstDate,
    required DateTime lastDate,
    bool required = false,
    bool clearable = false,
  }) : super(
          initialValue: value,
          validator: required ? (v) => v == null ? 'Choose the date' : null : null,
          builder: (state) {
            final context = state.context;
            Future<void> pick() async {
              final start = state.value ?? (lastDate.isBefore(DateTime.now()) ? lastDate : DateTime.now());
              final picked = await showDatePicker(
                context: context,
                initialDate: start.isBefore(firstDate) ? firstDate : (start.isAfter(lastDate) ? lastDate : start),
                firstDate: firstDate,
                lastDate: lastDate,
              );
              if (picked == null) return;
              final day = DateTime(picked.year, picked.month, picked.day);
              state.didChange(day);
              onChanged(day);
            }

            return InkWell(
              onTap: pick,
              borderRadius: BorderRadius.circular(12),
              child: InputDecorator(
                decoration: InputDecoration(
                  labelText: required ? '$label *' : label,
                  errorText: state.errorText,
                  suffixIcon: clearable && state.value != null
                      ? IconButton(
                          tooltip: 'Clear',
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () {
                            state.didChange(null);
                            onChanged(null);
                          },
                        )
                      : const Icon(Icons.calendar_month_outlined),
                ),
                child: Text(state.value == null ? 'Choose' : formatDate(state.value!),
                    style: state.value == null ? TextStyle(color: context.brand.muted) : null),
              ),
            );
          },
        );
}

/// Whole Ngultrum in a form, 'Nu. ' before it.
class AmountField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final int min;
  final int max;
  final bool required;
  final String? hint;
  final ValueChanged<String>? onChanged;
  final bool autofocus;

  const AmountField({
    super.key,
    required this.controller,
    required this.label,
    this.min = 0,
    this.max = 100000000,
    this.required = true,
    this.hint,
    this.onChanged,
    this.autofocus = false,
  });

  @override
  Widget build(BuildContext context) => TextFormField(
        controller: controller,
        autofocus: autofocus,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        onChanged: onChanged,
        decoration: InputDecoration(labelText: required ? '$label *' : label, prefixText: 'Nu. ', hintText: hint),
        validator: (v) => !required && (v ?? '').trim().isEmpty ? null : Validators.wholeNumber(v, min: min, max: max),
      );
}

/// [controller]'s whole number (0 when empty).
int amountOf(TextEditingController controller) => int.tryParse(controller.text.trim()) ?? 0;

/// A depreciation rate, % a year: more than 0, up to 100, two decimals; empty for none.
class RateField extends StatelessWidget {
  final TextEditingController controller;
  final ValueChanged<String>? onChanged;
  final String? helper;
  final bool enabled;

  const RateField({super.key, required this.controller, this.onChanged, this.helper, this.enabled = true});

  @override
  Widget build(BuildContext context) => TextFormField(
        controller: controller,
        enabled: enabled,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d{0,3}(\.\d{0,2})?'))],
        onChanged: onChanged,
        decoration: InputDecoration(labelText: 'Depreciation a year', suffixText: '%', hintText: '10', helperText: helper, helperMaxLines: 3),
        validator: (v) => (v ?? '').trim().isEmpty || rateOf(controller) != null ? null : 'More than 0, up to 100',
      );
}

/// [controller]'s rate; null when empty or not one.
double? rateOf(TextEditingController controller) {
  final v = double.tryParse(controller.text.trim());
  return v == null || v <= 0 || v > 100 ? null : v;
}

/// A month with the months before and after: '‹ December 2026 ›'. No month
/// after [last] (this one, when not given).
class MonthStepper extends StatelessWidget {
  final DateTime month;
  final ValueChanged<DateTime> onChanged;
  final DateTime? first;
  final DateTime? last;

  const MonthStepper({super.key, required this.month, required this.onChanged, this.first, this.last});

  @override
  Widget build(BuildContext context) {
    final end = monthOf(last ?? BhutanTime.today());
    final start = first == null ? null : monthOf(first!);
    final m = monthOf(month);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      IconButton(
        tooltip: 'Month before',
        onPressed: start != null && !m.isAfter(start) ? null : () => onChanged(DateTime(m.year, m.month - 1)),
        icon: const Icon(Icons.chevron_left_rounded),
      ),
      Text(formatMonth(m), style: const TextStyle(fontWeight: FontWeight.w700)),
      IconButton(
        tooltip: 'Month after',
        onPressed: m.isBefore(end) ? () => onChanged(DateTime(m.year, m.month + 1)) : null,
        icon: const Icon(Icons.chevron_right_rounded),
      ),
    ]);
  }
}

/// How it was paid: cash, bank transfer, other.
class MethodChips extends StatelessWidget {
  final PaymentMethod value;
  final ValueChanged<PaymentMethod> onChanged;

  const MethodChips({super.key, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) => Wrap(spacing: 8, runSpacing: 8, children: [
        for (final m in PaymentMethod.received)
          ChoiceChip(label: Text(m.label), selected: value == m, onSelected: (_) => onChanged(m)),
      ]);
}

/// A form's small heading.
class FieldLabel extends StatelessWidget {
  final String text;

  const FieldLabel(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 6),
        child: Text(text, style: TextStyle(fontWeight: FontWeight.w600, color: context.brand.ink)),
      );
}

/// Each bank's colour on its badge.
Color bankColor(BhutanBank bank) => switch (bank) {
      BhutanBank.bob => BrandColors.blue,
      BhutanBank.bnb => BrandColors.green,
      BhutanBank.tbank => BrandColors.orange,
      BhutanBank.dpnb => BrandColors.red,
      BhutanBank.bdbl => BrandColors.amber,
      BhutanBank.dkbank => BrandColors.navy,
      BhutanBank.other => BrandColors.mutedSlate,
    };

/// A bank's own logo, small, on a white tile (in dark mode too: the logos are
/// drawn for white). Another bank has none: a plain bank icon.
class BankLogo extends StatelessWidget {
  final BhutanBank bank;
  final double size;

  const BankLogo(this.bank, {super.key, this.size = 20});

  @override
  Widget build(BuildContext context) {
    if (bank == BhutanBank.other) return Icon(Icons.account_balance_rounded, size: size * 0.9, color: context.brand.muted);
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.22),
      child: ColoredBox(
        color: Colors.white,
        child: Image.asset(
          'assets/banks/${bank.value}.png',
          package: 'office',
          width: size,
          height: size,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.medium,
          excludeFromSemantics: true,
        ),
      ),
    );
  }
}

/// A bank's short name on a tile of its colour: 'BoB', 'BNB'.
class BankBadge extends StatelessWidget {
  final BankAccount account;
  final double size;

  const BankBadge({super.key, required this.account, this.size = 40});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final color = themeTone(context, bankColor(account.bank));
    final text = account.bank == BhutanBank.other
        ? account.bankShort.split(' ').where((w) => w.isNotEmpty).take(2).map((w) => w[0].toUpperCase()).join()
        : account.bank.short.replaceAll(' ', '');
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(size * 0.3),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(text,
          maxLines: 1,
          style: TextStyle(
              fontSize: text.length > 4 ? size * 0.22 : size * 0.28, fontWeight: FontWeight.w800, color: brand.readable(color))),
    );
  }
}

/// An asset's condition on a chip of its colour.
class AssetStatusChip extends StatelessWidget {
  final AssetStatus status;

  const AssetStatusChip(this.status, {super.key});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    return switch (status) {
      AssetStatus.inUse => StatusChip(label: status.label, color: brand.success, icon: Icons.check_circle_rounded),
      AssetStatus.underMaintenance => StatusChip(label: status.label, color: brand.warning, icon: Icons.build_rounded),
      AssetStatus.damaged => StatusChip(label: status.label, color: brand.danger, icon: Icons.report_problem_rounded),
      AssetStatus.lost => StatusChip(label: status.label, color: brand.danger, icon: Icons.help_outline_rounded),
      AssetStatus.disposed => StatusChip(label: status.label, color: brand.muted, icon: Icons.delete_outline_rounded),
    };
  }
}

/// The type of a list's lines: a name or sum, a figure beside it, and the small print.
({TextStyle strong, TextStyle plain, TextStyle small}) listType(BuildContext context) {
  final ink = ConsoleInk.of(context);
  const figures = [FontFeature.tabularFigures()];
  final strong = TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: ink.heading, fontFeatures: figures);
  return (
    strong: strong,
    plain: strong.copyWith(fontWeight: FontWeight.w500, color: ink.body),
    small: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: context.brand.muted, fontFeatures: figures),
  );
}

/// The arrow that ends a line that opens; its room is kept where it doesn't.
Widget listArrow(BuildContext context, {required bool wide, bool shown = true}) => SizedBox(
      width: wide ? PosTable.openWidth : 24,
      child: shown ? Align(alignment: Alignment.centerRight, child: Icon(Icons.chevron_right_rounded, size: 18, color: context.brand.muted)) : null,
    );

/// A list of named amounts to change: an allowance or deduction a line, a
/// name and an amount, with [suggestions] to start from. [withKind]: each
/// line is paid or taken off (a month's extras).
class PayLinesEditor extends StatefulWidget {
  final List<PayLine> lines;
  final ValueChanged<List<PayLine>> onChanged;
  final List<String> suggestions;
  final String addLabel;
  final bool withKind;

  const PayLinesEditor({
    super.key,
    required this.lines,
    required this.onChanged,
    this.suggestions = const [],
    this.addLabel = 'Add a line',
    this.withKind = false,
  });

  @override
  State<PayLinesEditor> createState() => _PayLinesEditorState();
}

class _PayLinesEditorState extends State<PayLinesEditor> {
  late final List<({TextEditingController name, TextEditingController amount, PayLineKind kind})> _rows = [
    for (final l in widget.lines)
      (
        name: TextEditingController(text: l.name),
        amount: TextEditingController(text: l.amount == 0 ? '' : '${l.amount}'),
        kind: l.kind ?? PayLineKind.earning,
      ),
  ];

  @override
  void dispose() {
    for (final r in _rows) {
      r.name.dispose();
      r.amount.dispose();
    }
    super.dispose();
  }

  void _changed() => widget.onChanged([
        for (final r in _rows)
          if (r.name.text.trim().isNotEmpty || r.amount.text.trim().isNotEmpty)
            PayLine(r.name.text.trim(), amountOf(r.amount), kind: widget.withKind ? r.kind : null),
      ]);

  void _add([String name = '']) {
    setState(() => _rows.add((name: TextEditingController(text: name), amount: TextEditingController(), kind: PayLineKind.earning)));
    _changed();
  }

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final used = {for (final r in _rows) r.name.text.trim().toLowerCase()};
    final left = [for (final s in widget.suggestions) if (!used.contains(s.toLowerCase())) s];
    Widget kind(int i) => SegmentedButton<PayLineKind>(
          showSelectedIcon: false,
          style: const ButtonStyle(visualDensity: VisualDensity.compact),
          segments: [for (final k in PayLineKind.values) ButtonSegment(value: k, label: Text(k.label))],
          selected: {_rows[i].kind},
          onSelectionChanged: (s) {
            setState(() => _rows[i] = (name: _rows[i].name, amount: _rows[i].amount, kind: s.first));
            _changed();
          },
        );
    // A narrow dialog (a phone) has the kind under the name and amount.
    final narrow = widget.withKind && MediaQuery.sizeOf(context).width < 600;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      for (var i = 0; i < _rows.length; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              flex: 5,
              child: TextFormField(
                controller: _rows[i].name,
                maxLength: 40,
                onChanged: (_) => _changed(),
                decoration: const InputDecoration(labelText: 'Name', counterText: '', isDense: true),
                validator: (v) => _rows[i].amount.text.trim().isNotEmpty && (v ?? '').trim().length < 2 ? 'Name it' : null,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 4,
              child: TextFormField(
                controller: _rows[i].amount,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                onChanged: (_) => _changed(),
                decoration: const InputDecoration(labelText: 'Amount', prefixText: 'Nu. ', isDense: true),
                validator: (v) => _rows[i].name.text.trim().isEmpty ? null : Validators.wholeNumber(v, min: 1, max: 10000000),
              ),
            ),
            if (widget.withKind && !narrow) ...[
              const SizedBox(width: 8),
              Padding(padding: const EdgeInsets.only(top: 4), child: kind(i)),
            ],
            IconButton(
              tooltip: 'Remove',
              onPressed: () {
                final r = _rows.removeAt(i);
                setState(() {});
                _changed();
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  r.name.dispose();
                  r.amount.dispose();
                });
              },
              icon: Icon(Icons.close_rounded, color: brand.muted),
            ),
            ]),
            if (narrow) Padding(padding: const EdgeInsets.only(top: 6), child: kind(i)),
          ]),
        ),
      Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
        for (final s in left) ActionChip(avatar: const Icon(Icons.add_rounded, size: 16), label: Text(s), onPressed: () => _add(s)),
        TextButton.icon(onPressed: _add, icon: const Icon(Icons.add_rounded, size: 18), label: Text(widget.addLabel)),
      ]),
    ]);
  }
}

String _esc(String s) =>
    s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;');

/// An A4 page to print: Health Pro's logo, the organisation and [title] in a
/// ruled bar, [details] (label, value), and [tables] (headings, rows; the
/// last row of a table with [footer] is its total), black on white.
String officePrintHtml({
  required String organisation,
  required String title,
  String? subtitle,
  List<(String, String)> details = const [],
  List<({String? heading, List<String> columns, List<List<String>> rows, bool footer, Set<int> numeric})> tables = const [],
  String? note,
  List<String> signatures = const [],
}) {
  final out = StringBuffer()
    ..write('<!DOCTYPE html><html><head><meta charset="utf-8"><title>${_esc(title)}</title><style>'
        '@page{size:A4;margin:14mm}body{font-family:Helvetica,Arial,sans-serif;color:#000;font-size:10.5pt;margin:0}'
        '.top{display:flex;justify-content:space-between;align-items:flex-end;border-bottom:2px solid #000;padding-bottom:6px}'
        '.org{font-size:15pt;font-weight:700}.sub{color:#333;margin-top:2px}'
        '.bar{margin:12px 0;padding:6px 0;border-top:1px solid #000;border-bottom:1px solid #000;display:flex;'
        'justify-content:space-between;font-weight:700;letter-spacing:.5px}'
        'dl{display:grid;grid-template-columns:auto 1fr auto 1fr;gap:3px 14px;margin:0 0 12px}dt{color:#333}dd{margin:0;font-weight:600}'
        'h3{font-size:11pt;margin:16px 0 6px}table{width:100%;border-collapse:collapse}'
        'th{text-align:left;border-bottom:1px solid #000;padding:5px 4px;font-size:9.5pt}td{padding:4px;border-bottom:1px solid #ddd;'
        'vertical-align:top}.n{text-align:right;white-space:nowrap}tr.total td{border-top:2px solid #000;border-bottom:none;font-weight:700}'
        '.note{margin-top:14px;color:#333}.foot{margin-top:22px;color:#555;font-size:8.5pt;text-align:center}'
        '.sign{display:flex;gap:28px;margin-top:64px}.sign div{flex:1;border-top:1px solid #000;padding-top:4px;color:#333}'
        '</style></head><body>')
    ..write('<div class="top"><div><div class="org">${_esc(organisation)}</div>')
    ..write(subtitle == null ? '' : '<div class="sub">${_esc(subtitle)}</div>')
    ..write('</div>${printLogoImg(heightMm: 11)}</div>')
    ..write('<div class="bar"><span>${_esc(title.toUpperCase())}</span><span>${_esc(formatDate(BhutanTime.today()))}</span></div>');
  if (details.isNotEmpty) {
    out.write('<dl>');
    for (final (k, v) in details) {
      out.write('<dt>${_esc(k)}</dt><dd>${_esc(v)}</dd>');
    }
    out.write('</dl>');
  }
  for (final t in tables) {
    if (t.heading != null) out.write('<h3>${_esc(t.heading!)}</h3>');
    out.write('<table><thead><tr>');
    for (var c = 0; c < t.columns.length; c++) {
      out.write('<th${t.numeric.contains(c) ? ' class="n"' : ''}>${_esc(t.columns[c])}</th>');
    }
    out.write('</tr></thead><tbody>');
    for (var r = 0; r < t.rows.length; r++) {
      final total = t.footer && r == t.rows.length - 1;
      out.write(total ? '<tr class="total">' : '<tr>');
      for (var c = 0; c < t.rows[r].length; c++) {
        out.write('<td${t.numeric.contains(c) ? ' class="n"' : ''}>${_esc(t.rows[r][c])}</td>');
      }
      out.write('</tr>');
    }
    out.write('</tbody></table>');
  }
  if (note != null) out.write('<p class="note">${_esc(note)}</p>');
  if (signatures.isNotEmpty) out.write('<div class="sign">${[for (final s in signatures) '<div>${_esc(s)}</div>'].join()}</div>');
  out.write('<div class="foot">Printed from Health Pro</div></body></html>');
  return out.toString();
}

/// Prints the page [html] makes (once Health Pro's logo is read) through
/// the browser's print window (the website only); says what went wrong
/// otherwise.
Future<void> printOfficePage(BuildContext context, String Function() html) async {
  if (!PagePrinter.available) {
    showFeedback(context, 'Printing is on the website. Export to Excel here instead.', problem: true);
    return;
  }
  await PrintLogo.load();
  if (!context.mounted) return;
  try {
    PagePrinter.printHtml(html());
  } catch (e) {
    showFeedback(context, friendlyError(e), problem: true);
  }
}
