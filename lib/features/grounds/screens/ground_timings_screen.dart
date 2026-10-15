import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/error_messages.dart';
import '../../../shared/models/ground.dart';
import '../../../shared/widgets/async_view.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/form_error.dart';
import '../../../shared/widgets/form_footer.dart';
import '../../../shared/widgets/icon_tile.dart';
import '../../../shared/widgets/info_note.dart';
import '../../../shared/widgets/primary_button.dart';
import '../data/venue_repository.dart';
import '../providers/venue_providers.dart';
import '../widgets/time_slots_editor.dart';
import '../widgets/week_at_a_glance.dart';
import '../widgets/week_setup_sheet.dart';

/// A ground's timings (its ground manager, and admins)
/// Purpose: The times people can book on each day, Monday to Sunday, as many
/// a day as the manager likes. Set once; changed here whenever needed: the
/// whole week in one go from opening hours and a booking's length, a day
/// copied to others, or a time at a time.
/// Backend: set_ground_time_slots replaces the ground's time slots.
/// Done when: The ground's page shows the new times, and customers book them.
class GroundTimingsScreen extends ConsumerWidget {
  final String venueId;

  const GroundTimingsScreen({super.key, required this.venueId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.setTimings)),
      body: SafeArea(
        child: AsyncView(
          value: ref.watch(venueDetailsProvider(venueId)),
          onRetry: () => ref.invalidate(venueDetailsProvider(venueId)),
          data: (details) {
            final ground = details?.grounds.firstOrNull;
            if (ground == null) {
              return const EmptyState(icon: Icons.schedule_rounded, message: AppStrings.typeAndPriceFirst);
            }
            return _TimingsForm(venueId: venueId, ground: ground);
          },
        ),
      ),
    );
  }
}

class _TimingsForm extends ConsumerStatefulWidget {
  final String venueId;
  final Ground ground;

  const _TimingsForm({required this.venueId, required this.ground});

  @override
  ConsumerState<_TimingsForm> createState() => _TimingsFormState();
}

class _TimingsFormState extends ConsumerState<_TimingsForm> {
  // By weekday (0 = Sunday); empty: closed that day.
  late final Map<int, List<TimeSlot>> _slots = {
    for (var day = 0; day < 7; day++) day: widget.ground.slotsOnWeekday(day),
  };
  bool _changed = false;
  bool _saving = false;
  String? _error;

  void _change(VoidCallback change) => setState(() {
        change();
        _changed = true;
        _error = null;
      });

  /// [from]'s times (or closed) on each of [to] too.
  void _copy(int from, Iterable<int> to) => _change(() {
        final times = _slots[from] ?? const [];
        for (final day in to) {
          if (day != from) _slots[day] = [for (final slot in times) slot.on(day)];
        }
      });

  /// Monday's times (or closed) for the whole week, to change a day or two after.
  void _copyMonday() => _copy(1, TimeSlotsEditor.week);

  Future<void> _setUpWeek() async {
    final setup = await showWeekSetup(context, _slots);
    if (setup == null) return;
    _change(() {
      for (final day in setup.days) {
        _slots[day] = [for (final (start, end) in setup.times) TimeSlot(weekday: day, startHour: start, endHour: end)];
      }
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    // Each day's times in order, as they read on the ground's page.
    final slots = [
      for (final day in _slots.values) ...([...day]..sort(TimeSlot.byTime)),
    ];
    if (slots.isEmpty) {
      setState(() => _error = AppStrings.addAtLeastOneTime);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(venueRepositoryProvider).saveTimeSlots(widget.ground.id, slots);
      ref.invalidate(venueDetailsProvider(widget.venueId));
      ref.invalidate(venuesProvider);
      if (!mounted) return;
      _changed = false;
      final messenger = ScaffoldMessenger.of(context);
      context.pop();
      messenger.showSnackBar(const SnackBar(content: Text(AppStrings.timingsSaved)));
    } catch (e) {
      if (mounted) setState(() => _error = ErrorMessages.from(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Back with changes not saved: asks first.
  Future<void> _leave() async {
    final leave = await confirm(
      context,
      title: AppStrings.leaveTimingsTitle,
      message: AppStrings.leaveTimingsMessage,
      confirmLabel: AppStrings.leave,
      destructive: true,
    );
    if (leave && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final editor = TimeSlotsEditor(
      slots: _slots,
      onChanged: (day, slots) => _change(() => _slots[day] = slots),
      onCopyMonday: _copyMonday,
      onCopy: _copy,
      priceOf: widget.ground.priceOf,
    );
    const hint = InfoNote(icon: Icons.schedule_rounded, text: AppStrings.timingsHint);
    final setUp = _SetUpWeekTile(onTap: _setUpWeek);

    return PopScope(
      canPop: !_changed,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Wide (a browser): the days beside the week's set-up and the week
          // at a glance, so the page is used across; narrow, one column.
          final wide = constraints.maxWidth >= 1000;
          return Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(Space.lg, Space.lg, Space.lg, Space.xl),
                  child: wide
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [hint, const SizedBox(height: Space.md), editor],
                              ),
                            ),
                            const SizedBox(width: Space.xl),
                            SizedBox(
                              width: 360,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  setUp,
                                  const SizedBox(height: Space.md),
                                  WeekAtAGlance(slots: _slots, priceOf: widget.ground.priceOf),
                                ],
                              ),
                            ),
                          ],
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            hint,
                            const SizedBox(height: Space.md),
                            setUp,
                            const SizedBox(height: Space.md),
                            editor,
                          ],
                        ),
                ),
              ),
              _footer(),
            ],
          );
        },
      ),
    );
  }

  /// Save in reach however far down the week is, beside what went wrong.
  Widget _footer() {
    final error = _error;
    return FormFooter.button(
      PrimaryButton(label: AppStrings.saveTimings, isLoading: _saving, onPressed: _save),
      leading: error == null ? null : FormError(error),
    );
  }
}

/// The way to set the whole week in one go (showWeekSetup).
class _SetUpWeekTile extends StatelessWidget {
  final VoidCallback onTap;

  const _SetUpWeekTile({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Material(
      color: Color.alphaBlend(p.brand.withValues(alpha: p.isDark ? 0.10 : 0.05), p.surface),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.xl),
        side: BorderSide(color: p.brand.withValues(alpha: 0.35)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(Space.md),
          child: Row(
            children: [
              const IconTile(icon: Icons.auto_awesome_rounded, size: 42),
              const SizedBox(width: Space.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(AppStrings.setUpWeek, style: TextStyle(color: p.ink, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Text(AppStrings.setUpWeekInfo, style: TextStyle(color: p.muted, fontSize: 13, height: 1.35)),
                  ],
                ),
              ),
              const SizedBox(width: Space.xs),
              Icon(Icons.arrow_forward_rounded, size: 20, color: p.brand),
            ],
          ),
        ),
      ),
    );
  }
}
