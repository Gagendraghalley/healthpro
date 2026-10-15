import 'package:flutter/material.dart';

import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../shared/models/ground.dart';

/// The week's opening times, as business hours are set: under a heading
/// with how open the week is (and [onCopyMonday], Monday's times to every
/// day), each day, Monday first, with a switch to open or close it, what it
/// can take ([priceOf] each time), and its times, as many as the manager
/// likes, each a start and an end field with its length and price, marked
/// when it overlaps another. Under them, Add a time (as long as the day's
/// last) and Copy to other days ([onCopy]). A day the switch closed gets its
/// times back when it's opened again. [slots] is by weekday (0 = Sunday); an
/// empty list: closed that day. Wide, the days make a column on the left;
/// narrow (a phone), each sits over its times.
class TimeSlotsEditor extends StatefulWidget {
  final Map<int, List<TimeSlot>> slots;
  final void Function(int weekday, List<TimeSlot> slots) onChanged;
  final VoidCallback onCopyMonday;
  final void Function(int fromWeekday, List<int> toWeekdays) onCopy;
  final int Function(TimeSlot slot) priceOf;

  const TimeSlotsEditor({
    super.key,
    required this.slots,
    required this.onChanged,
    required this.onCopyMonday,
    required this.onCopy,
    required this.priceOf,
  });

  /// Monday first, as people read a week.
  static const week = [1, 2, 3, 4, 5, 6, 0];

  /// What a day's times can be copied to.
  static const copyTargets = [
    (week, AppStrings.everyDay),
    ([1, 2, 3, 4, 5], AppStrings.monToFri),
    ([6, 0], AppStrings.satAndSun),
  ];

  @override
  State<TimeSlotsEditor> createState() => _TimeSlotsEditorState();
}

class _TimeSlotsEditorState extends State<TimeSlotsEditor> {
  /// The times of days the switch closed, to open them with again.
  final _closedTimes = <int, List<TimeSlot>>{};

  void _setOpen(int weekday, bool open) {
    if (open) {
      final times = _closedTimes.remove(weekday);
      widget.onChanged(weekday, times == null || times.isEmpty ? [_after(weekday, const [])] : times);
    } else {
      _closedTimes[weekday] = widget.slots[weekday] ?? const [];
      widget.onChanged(weekday, const []);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final text = Theme.of(context).textTheme;
    final week = [for (final day in TimeSlotsEditor.week) widget.slots[day] ?? const <TimeSlot>[]];
    final openDays = week.where((times) => times.isNotEmpty).length;
    final times = week.fold(0, (n, day) => n + day.length);

    return Card(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 600;
          final heading = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(AppStrings.weeklyHours, style: text.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 2),
              Text(AppStrings.weekSummary(openDays, times), style: text.bodySmall?.copyWith(color: p.muted)),
            ],
          );
          final copy = TextButton.icon(
            icon: const Icon(Icons.copy_all_rounded, size: 18),
            label: const Text(AppStrings.copyMondayToAll),
            onPressed: widget.onCopyMonday,
          );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: wide
                    ? const EdgeInsets.fromLTRB(Space.xl, Space.md, Space.sm, Space.md)
                    : const EdgeInsets.fromLTRB(Space.md, Space.md, Space.xs, Space.xs),
                child: wide
                    ? Row(children: [Expanded(child: heading), copy])
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [heading, const SizedBox(height: Space.xxs), copy],
                      ),
              ),
              for (final (i, day) in TimeSlotsEditor.week.indexed) ...[
                const Divider(height: 1),
                _Day(
                  weekday: day,
                  slots: week[i],
                  wide: wide,
                  priceOf: widget.priceOf,
                  onChanged: (slots) => widget.onChanged(day, slots),
                  onOpen: (open) => _setOpen(day, open),
                  onCopy: (to) => widget.onCopy(day, to),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

/// A new time for [weekday]: after its last one and as long (it runs on
/// to midnight at most); 6 to 8 pm on an empty day.
TimeSlot _after(int weekday, List<TimeSlot> slots) {
  final last = slots.lastOrNull;
  if (last == null) return TimeSlot(weekday: weekday, startHour: 18, endHour: 20);
  final length = last.hours;
  final start = last.endHour + length <= 24 ? last.endHour : (24 - length).clamp(0, 23);
  return TimeSlot(weekday: weekday, startHour: start, endHour: (start + length).clamp(start + 1, 24));
}

/// Whether the day's time at [i] shares an hour with another of its times.
bool _overlaps(List<TimeSlot> day, int i) {
  final a = day[i];
  for (final (j, b) in day.indexed) {
    if (j != i && a.startHour < b.endHour && b.startHour < a.endHour) return true;
  }
  return false;
}

/// How tall a time's fields are, for the day's name and Closed to line up with them.
const _fieldHeight = 46.0;

/// One day: its switch, name and what it can take, then its times (or
/// Closed), Add a time and Copy to other days.
class _Day extends StatelessWidget {
  final int weekday;
  final List<TimeSlot> slots;
  final bool wide;
  final int Function(TimeSlot slot) priceOf;
  final ValueChanged<List<TimeSlot>> onChanged;
  final ValueChanged<bool> onOpen;
  final ValueChanged<List<int>> onCopy;

  const _Day({
    required this.weekday,
    required this.slots,
    required this.wide,
    required this.priceOf,
    required this.onChanged,
    required this.onOpen,
    required this.onCopy,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final open = slots.isNotEmpty;
    final upTo = slots.fold(0, (sum, slot) => sum + priceOf(slot));
    final name = MergeSemantics(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Switch(value: open, onChanged: onOpen),
          const SizedBox(width: Space.sm),
          Flexible(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  AppStrings.weekdayLong(weekday),
                  style: TextStyle(color: open ? p.ink : p.muted, fontSize: 15.5, fontWeight: FontWeight.w700),
                ),
                if (open)
                  Text(AppStrings.daySummary(slots.length, upTo), style: TextStyle(color: p.muted, fontSize: 12.5)),
              ],
            ),
          ),
        ],
      ),
    );
    final closed = Text(AppStrings.closed, style: TextStyle(color: p.muted, fontWeight: FontWeight.w500));
    final compact = TextButton.styleFrom(
      visualDensity: VisualDensity.compact,
      padding: const EdgeInsets.symmetric(horizontal: 10),
    );
    final actions = Wrap(
      spacing: Space.xxs,
      children: [
        TextButton.icon(
          style: compact,
          icon: const Icon(Icons.add_rounded, size: 18),
          label: const Text(AppStrings.addTime),
          onPressed: () => onChanged([...slots, _after(weekday, slots)]),
        ),
        if (open)
          MenuAnchor(
            menuChildren: [
              for (final (days, label) in TimeSlotsEditor.copyTargets)
                MenuItemButton(onPressed: () => onCopy(days), child: Text(label)),
            ],
            builder: (context, menu, _) => TextButton.icon(
              style: compact.copyWith(foregroundColor: WidgetStatePropertyAll(p.inkSoft)),
              icon: const Icon(Icons.copy_all_rounded, size: 18),
              label: const Text(AppStrings.copyToOtherDays),
              onPressed: () => menu.isOpen ? menu.close() : menu.open(),
            ),
          ),
      ],
    );
    final times = [
      for (final (i, slot) in slots.indexed)
        _Time(
          slot: slot,
          wide: wide,
          price: priceOf(slot),
          overlaps: _overlaps(slots, i),
          onChanged: (changed) => onChanged([...slots]..[i] = changed),
          onRemove: () => onChanged([...slots]..removeAt(i)),
        ),
    ];

    if (wide) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(Space.xl, Space.md, Space.sm, Space.sm),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 248,
              child: Padding(
                padding: const EdgeInsets.only(right: Space.md),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: _fieldHeight),
                  child: Align(alignment: Alignment.centerLeft, child: name),
                ),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (!open) SizedBox(height: _fieldHeight, child: Align(alignment: Alignment.centerLeft, child: closed)),
                  ...times,
                  actions,
                ],
              ),
            ),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.md, Space.sm, Space.xs, Space.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Align(alignment: AlignmentDirectional.centerStart, child: name)),
              if (!open) Padding(padding: const EdgeInsets.only(right: Space.xs), child: closed),
            ],
          ),
          if (open) const SizedBox(height: Space.xs),
          ...times,
          Align(alignment: AlignmentDirectional.centerStart, child: actions),
        ],
      ),
    );
  }
}

/// A time: its start and end fields, its length and [price] (wide), a way
/// to remove it, and a note when it [overlaps] another.
class _Time extends StatelessWidget {
  final TimeSlot slot;
  final bool wide;
  final int price;
  final bool overlaps;
  final ValueChanged<TimeSlot> onChanged;
  final VoidCallback onRemove;

  const _Time({
    required this.slot,
    required this.wide,
    required this.price,
    required this.overlaps,
    required this.onChanged,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final start = _HourField(
      // Built anew when the hour changes from outside (a copy, the week's set-up).
      key: ValueKey(('start', slot.startHour)),
      hour: slot.startHour,
      short: !wide,
      choices: [for (var h = 0; h < slot.endHour; h++) h],
      onSelected: (h) => onChanged(TimeSlot(weekday: slot.weekday, startHour: h, endHour: slot.endHour)),
    );
    final end = _HourField(
      key: ValueKey(('end', slot.endHour)),
      hour: slot.endHour,
      short: !wide,
      choices: [for (var h = slot.startHour + 1; h <= 24; h++) h],
      onSelected: (h) => onChanged(TimeSlot(weekday: slot.weekday, startHour: slot.startHour, endHour: h)),
    );
    final dash = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Text('–', style: TextStyle(color: p.muted, fontWeight: FontWeight.w600)),
    );
    final remove = IconButton(
      tooltip: AppStrings.removeTime,
      icon: Icon(Icons.close_rounded, size: 20, color: p.muted),
      onPressed: onRemove,
    );
    final warning = p.status(StatusTone.pending).foreground;
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: wide
                ? [
                    SizedBox(width: 140, child: start),
                    dash,
                    SizedBox(width: 140, child: end),
                    const SizedBox(width: Space.md),
                    Expanded(
                      child: Text(
                        AppStrings.slotLengthAndPrice(slot.hours, price),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: p.muted, fontSize: 13.5),
                      ),
                    ),
                    remove,
                  ]
                : [Expanded(child: start), dash, Expanded(child: end), const SizedBox(width: Space.xxs), remove],
          ),
          if (overlaps)
            Padding(
              padding: const EdgeInsets.only(top: Space.xxs, left: 2),
              child: Row(
                children: [
                  Icon(Icons.info_outline_rounded, size: 15, color: warning),
                  const SizedBox(width: 6),
                  Text(
                    AppStrings.overlapsAnother,
                    style: TextStyle(color: warning, fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// An hour, as a field like the form's others that opens on the [choices]:
/// '6:00 pm', or [short] (a phone's half-width field) '6 pm'.
class _HourField extends StatelessWidget {
  final int hour;
  final bool short;
  final List<int> choices;
  final ValueChanged<int> onSelected;

  const _HourField({
    super.key,
    required this.hour,
    required this.short,
    required this.choices,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return DropdownButtonFormField<int>(
      initialValue: hour,
      isDense: true,
      isExpanded: true,
      icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 20),
      borderRadius: BorderRadius.circular(Radii.xl),
      dropdownColor: p.surface,
      menuMaxHeight: 360,
      // The theme's text, so the field keeps the app's typeface.
      style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: p.ink, fontWeight: FontWeight.w600),
      decoration: const InputDecoration(contentPadding: EdgeInsets.symmetric(horizontal: Space.sm, vertical: 12)),
      items: [
        for (final h in choices)
          DropdownMenuItem(value: h, child: Text(short ? AppStrings.hourLabel(h) : AppStrings.clockHour(h))),
      ],
      onChanged: (h) {
        if (h != null && h != hour) onSelected(h);
      },
    );
  }
}
