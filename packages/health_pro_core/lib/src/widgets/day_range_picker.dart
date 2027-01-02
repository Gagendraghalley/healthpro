import 'package:flutter/material.dart';

import '../theme/brand.dart';
import '../utils/formatters.dart';
import 'app_dialog.dart';
import 'dashboard_kit.dart';
import 'feedback.dart';
import 'shortcuts.dart';

/// Asks for some days, from one to another, in a small calendar window (never
/// [showDateRangePicker]: it fills the screen). Null when closed.
Future<DateTimeRange?> pickDayRange(BuildContext context, {required DateTime first, required DateTime last, DateTimeRange? initial}) =>
    showAppDialog<DateTimeRange>(
        context: context, builder: (_) => DayRangeDialog(first: DateUtils.dateOnly(first), last: DateUtils.dateOnly(last), initial: initial));

/// A month at a time: the first tap is the first day, the next the last one
/// (or a new first day, when it is earlier). The month's name opens the years.
class DayRangeDialog extends StatefulWidget {
  final DateTime first;
  final DateTime last;
  final DateTimeRange? initial;

  const DayRangeDialog({super.key, required this.first, required this.last, this.initial});

  @override
  State<DayRangeDialog> createState() => _DayRangeDialogState();
}

class _DayRangeDialogState extends State<DayRangeDialog> {
  late DateTime? _from = _within(widget.initial?.start);
  late DateTime? _to = _within(widget.initial?.end);
  late DateTime _month = DateTime((_to ?? widget.last).year, (_to ?? widget.last).month);
  bool _years = false;

  DateTime? _within(DateTime? d) {
    if (d == null) return null;
    final day = DateUtils.dateOnly(d);
    return day.isBefore(widget.first) ? widget.first : (day.isAfter(widget.last) ? widget.last : day);
  }

  void _tap(DateTime day) => setState(() {
        if (_from == null || _to != null || day.isBefore(_from!)) {
          _from = day;
          _to = null;
        } else {
          _to = day;
        }
      });

  void _show(DateTime month) {
    final first = DateTime(widget.first.year, widget.first.month), last = DateTime(widget.last.year, widget.last.month);
    setState(() {
      _month = month.isBefore(first) ? first : (month.isAfter(last) ? last : month);
      _years = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    final words = MaterialLocalizations.of(context);
    final before = DateTime(_month.year, _month.month - 1), after = DateTime(_month.year, _month.month + 1);

    // Which of the two the next tap gives is lit.
    Widget end(String label, DateTime? day, {required bool next}) => Expanded(
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 7, 12, 8),
            decoration: BoxDecoration(
                color: ink.tint,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: next ? brand.accent : brand.glassBorder, width: next ? 1.5 : 1)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: TextStyle(fontSize: 12, color: brand.muted)),
              FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(day == null ? 'Choose' : formatDate(day),
                      style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: day == null ? brand.muted : ink.heading))),
            ]),
          ),
        );

    final blanks = DateUtils.firstDayOffset(_month.year, _month.month, words);
    final days = DateUtils.getDaysInMonth(_month.year, _month.month);
    return AppDialog(
      scrollable: true,
      icon: Icons.date_range_outlined,
      title: const Text('Choose days'),
      subtitle: 'Tap the first day, then the last.',
      width: 400,
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          end('From', _from, next: _from == null || _to != null),
          const SizedBox(width: 10),
          end('To', _to, next: _from != null && _to == null),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          // Large text on a phone: the name shrinks to fit.
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => setState(() => _years = !_years),
                iconAlignment: IconAlignment.end,
                icon: Icon(_years ? Icons.arrow_drop_up_rounded : Icons.arrow_drop_down_rounded),
                label: Text(formatMonth(_month)),
              ),
            ),
          ),
          IconButton(
              tooltip: words.previousMonthTooltip,
              onPressed: _years || !_month.isAfter(widget.first) ? null : () => _show(before),
              icon: const Icon(Icons.chevron_left_rounded)),
          IconButton(
              tooltip: words.nextMonthTooltip,
              onPressed: _years || after.isAfter(widget.last) ? null : () => _show(after),
              icon: const Icon(Icons.chevron_right_rounded)),
        ]),
        // As tall for every month, and for the years.
        SizedBox(
          height: 28 + 6 * 42,
          child: _years
              ? YearPicker(
                  firstDate: widget.first,
                  lastDate: widget.last,
                  selectedDate: _month.isBefore(widget.first) ? widget.first : _month,
                  onChanged: (y) => _show(DateTime(y.year, _month.month)))
              : Column(children: [
                  SizedBox(
                    height: 28,
                    child: Row(children: [
                      for (var i = 0; i < 7; i++)
                        Expanded(
                          child: ExcludeSemantics(
                            child: Text(words.narrowWeekdays[(words.firstDayOfWeekIndex + i) % 7],
                                textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: brand.muted)),
                          ),
                        ),
                    ]),
                  ),
                  for (var week = 0; week * 7 < blanks + days; week++)
                    SizedBox(
                      height: 42,
                      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        for (var i = week * 7 - blanks + 1; i <= week * 7 - blanks + 7; i++)
                          Expanded(child: i < 1 || i > days ? const SizedBox.shrink() : _day(context, DateTime(_month.year, _month.month, i), words)),
                      ]),
                    ),
                ]),
        ),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const ShortcutLabel('Cancel', WindowKeys.close)),
        // One day alone is both ends.
        SubmitButton('Show', onPressed: _from == null ? null : () => Navigator.pop(context, DateTimeRange(start: _from!, end: _to ?? _from!))),
      ],
    );
  }

  Widget _day(BuildContext context, DateTime day, MaterialLocalizations words) {
    final brand = context.brand;
    final colors = Theme.of(context).colorScheme;
    final off = day.isBefore(widget.first) || day.isAfter(widget.last);
    final isFrom = day == _from, isTo = day == _to;
    final isEnd = isFrom || isTo;
    final ranged = _from != null && _to != null && _from != _to && !day.isBefore(_from!) && !day.isAfter(_to!);
    final band = ranged ? brand.accent.withValues(alpha: 0.14) : null;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Stack(alignment: Alignment.center, children: [
        // The days between, one band from the first circle to the last.
        if (band != null)
          Positioned.fill(
            child: Row(children: [
              Expanded(child: ColoredBox(color: isFrom ? Colors.transparent : band, child: const SizedBox.expand())),
              Expanded(child: ColoredBox(color: isTo ? Colors.transparent : band, child: const SizedBox.expand())),
            ]),
          ),
        Semantics(
          button: !off,
          selected: isEnd || ranged,
          label: words.formatFullDate(day),
          excludeSemantics: true,
          onTap: off ? null : () => _tap(day),
          child: SizedBox.square(
            dimension: 38,
            child: Material(
              color: isEnd ? colors.primary : Colors.transparent,
              shape: CircleBorder(side: DateUtils.isSameDay(day, widget.last) && !isEnd ? BorderSide(color: brand.accent) : BorderSide.none),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: off ? null : () => _tap(day),
                child: Center(
                  child: Text('${day.day}',
                      style: TextStyle(
                          fontSize: 14,
                          fontWeight: isEnd ? FontWeight.w700 : FontWeight.w500,
                          color: isEnd ? colors.onPrimary : (off ? brand.muted.withValues(alpha: 0.45) : brand.ink))),
                ),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}
