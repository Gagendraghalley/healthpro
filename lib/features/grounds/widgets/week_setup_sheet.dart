import 'package:flutter/material.dart';

import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../shared/models/ground.dart';
import '../../../shared/widgets/app_sheet.dart';
import '../../../shared/widgets/info_note.dart';
import '../../../shared/widgets/sheet_title.dart';
import 'time_slots_editor.dart';

/// What Set up the week made: the [days] (0 = Sunday) to give the [times]
/// (start and end hours) to, in place of theirs.
typedef WeekSetup = ({List<int> days, List<(int, int)> times});

/// Setting up the week in one go: when the ground opens and closes, how
/// long one booking is, and on which days; every time in between is made,
/// back to back. Starts from [week]'s first open day (as it is now), else
/// 6 am to 10 pm in hours, every day. Null if closed without setting.
Future<WeekSetup?> showWeekSetup(BuildContext context, Map<int, List<TimeSlot>> week) => showAppSheet<WeekSetup>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => _WeekSetupSheet(week: week),
    );

/// The times made from [opens] to [closes], [length] hours each, back to back.
List<(int, int)> timesBetween(int opens, int closes, int length) => [
      for (var h = opens; h + length <= closes; h += length) (h, h + length),
    ];

class _WeekSetupSheet extends StatefulWidget {
  final Map<int, List<TimeSlot>> week;

  const _WeekSetupSheet({required this.week});

  @override
  State<_WeekSetupSheet> createState() => _WeekSetupSheetState();
}

class _WeekSetupSheetState extends State<_WeekSetupSheet> {
  static const _lengths = [1, 2, 3];

  late int _opens;
  late int _closes;
  late int _length;
  late final Set<int> _days = {...TimeSlotsEditor.week};

  @override
  void initState() {
    super.initState();
    // As the week is now: its first open day's hours and usual length.
    final day = [for (final d in TimeSlotsEditor.week) widget.week[d] ?? const <TimeSlot>[]]
        .firstWhere((times) => times.isNotEmpty, orElse: () => const []);
    if (day.isEmpty) {
      _opens = 6;
      _closes = 22;
      _length = 1;
      return;
    }
    _opens = day.map((s) => s.startHour).reduce((a, b) => a < b ? a : b);
    _closes = day.map((s) => s.endHour).reduce((a, b) => a > b ? a : b);
    final lengths = <int, int>{};
    for (final s in day) {
      lengths[s.hours] = (lengths[s.hours] ?? 0) + 1;
    }
    final usual = lengths.entries.reduce((a, b) => b.value > a.value ? b : a).key;
    _length = _lengths.contains(usual) ? usual : 1;
  }

  void _setOpens(int h) => setState(() {
        _opens = h;
        if (_closes <= h) _closes = (h + _length).clamp(h + 1, 24);
      });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final text = Theme.of(context).textTheme;
    final times = timesBetween(_opens, _closes, _length);
    final lastEnd = times.isEmpty ? _opens : times.last.$2;
    final days = [for (final d in TimeSlotsEditor.week) if (_days.contains(d)) d];

    Widget hourField(String label, int value, Iterable<int> choices, ValueChanged<int> onChanged) =>
        DropdownButtonFormField<int>(
          // Built anew when the hour changes from the other field.
          key: ValueKey((label, value)),
          initialValue: value,
          isExpanded: true,
          icon: const Icon(Icons.keyboard_arrow_down_rounded),
          borderRadius: BorderRadius.circular(Radii.xl),
          dropdownColor: p.surface,
          menuMaxHeight: 360,
          decoration: InputDecoration(labelText: label),
          items: [for (final h in choices) DropdownMenuItem(value: h, child: Text(AppStrings.clockHour(h)))],
          onChanged: (h) {
            if (h != null) onChanged(h);
          },
        );

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, Space.xl + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SheetTitle(AppStrings.setUpWeek),
          const SizedBox(height: Space.xs),
          const InfoNote(icon: Icons.auto_awesome_rounded, text: AppStrings.setUpWeekHint),
          const SizedBox(height: Space.lg),
          Row(
            children: [
              Expanded(child: hourField(AppStrings.opensAt, _opens, [for (var h = 0; h < 24; h++) h], _setOpens)),
              const SizedBox(width: Space.sm),
              Expanded(
                child: hourField(
                  AppStrings.closesAt,
                  _closes,
                  [for (var h = _opens + 1; h <= 24; h++) h],
                  (h) => setState(() => _closes = h),
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.lg),
          Text(AppStrings.eachBooking, style: text.titleSmall),
          const SizedBox(height: Space.xs),
          Wrap(
            spacing: Space.xs,
            runSpacing: Space.xs,
            children: [
              for (final length in _lengths)
                ChoiceChip(
                  label: Text(AppStrings.hoursCount(length)),
                  selected: _length == length,
                  onSelected: (_) => setState(() => _length = length),
                ),
            ],
          ),
          const SizedBox(height: Space.lg),
          Text(AppStrings.onTheseDays, style: text.titleSmall),
          const SizedBox(height: Space.xs),
          Wrap(
            spacing: Space.xs,
            runSpacing: Space.xs,
            children: [
              for (final day in TimeSlotsEditor.week)
                FilterChip(
                  label: Text(AppStrings.weekdayName(day)),
                  selected: _days.contains(day),
                  onSelected: (on) => setState(() => on ? _days.add(day) : _days.remove(day)),
                ),
            ],
          ),
          const SizedBox(height: Space.lg),
          // What it makes, before it's made.
          Container(
            padding: const EdgeInsets.all(Space.sm),
            decoration: BoxDecoration(color: p.surfaceSunken, borderRadius: BorderRadius.circular(Radii.lg)),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.schedule_rounded, size: 19, color: times.isEmpty ? p.danger : p.brand),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        AppStrings.setUpPreview(
                          times.length,
                          times.isEmpty ? '' : AppStrings.hoursShort(times.first.$1, times.first.$2),
                          times.isEmpty ? '' : AppStrings.hoursShort(times.last.$1, times.last.$2),
                        ),
                        style: TextStyle(color: times.isEmpty ? p.danger : p.ink, fontWeight: FontWeight.w600),
                      ),
                      if (times.isNotEmpty && lastEnd < _closes) ...[
                        const SizedBox(height: 2),
                        Text(
                          AppStrings.leftOut(AppStrings.hoursShort(lastEnd, _closes)),
                          style: TextStyle(color: p.muted, fontSize: 13),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: Space.lg),
          FilledButton(
            onPressed: times.isEmpty || days.isEmpty ? null : () => Navigator.pop(context, (days: days, times: times)),
            child: Text(AppStrings.setDays(days.length)),
          ),
        ],
      ),
    );
  }
}
