import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/bhutan_time.dart';
import '../../../core/utils/error_messages.dart';
import '../../../shared/models/tournament_extras.dart';
import '../../../shared/models/tournament_match.dart';
import '../../../shared/widgets/app_sheet.dart';
import '../../../shared/widgets/form_error.dart';
import '../../../shared/widgets/info_note.dart';
import '../../../shared/widgets/primary_button.dart';
import '../../../shared/widgets/sheet_title.dart';
import '../data/tournament_repository.dart';
import '../logic/knockout_filler.dart';
import '../logic/match_move_check.dart';
import '../providers/tournament_page.dart';

// The manager's sheets for matches: move or postpone one (from its page,
// the fixtures list, or a plan not published yet), swap it with another,
// choose its teams, and assign its officials. Each closes with true once
// saved.

Future<T?> _sheet<T>(BuildContext context, Widget child) => showAppSheet<T>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => child,
    );

/// What the database says when a match can't go there.
String _moveError(Object e) => switch (e) {
      PostgrestException(code: '23P01', :final message) => message,
      _ => ErrorMessages.from(e),
    };

/// A match's new ground and kick-off (no time: postponed), as the manager
/// set it by hand.
typedef MatchMove = ({String? groundId, DateTime? startsAt, DateTime? endsAt});

/// Busy times on a tournament's grounds on one Bhutan day (bookings,
/// blocked time and other tournaments' matches), for checking a move.
final dayBusyProvider = FutureProvider.autoDispose.family<List<BusySpan>, ({String tournamentId, DateTime day})>(
    (ref, key) => ref.watch(tournamentRepositoryProvider).getBusyTimes(key.tournamentId, key.day, key.day));

/// Moves [match] to another day, kick-off or ground, or postpones it. By
/// default it's saved straight away (its teams are told); with [onMove] the
/// new time goes there instead (a planned match, not published yet). The
/// move is checked as it's chosen: clashes can't be saved, the rest are
/// warnings. True once moved.
Future<bool?> showMoveMatchSheet(
  BuildContext context, {
  required TournamentPage page,
  required TournamentMatch match,
  Future<void> Function(MatchMove move)? onMove,
}) =>
    _sheet(context, _MoveMatchSheet(page: page, match: match, onMove: onMove));

class _MoveMatchSheet extends ConsumerStatefulWidget {
  final TournamentPage page;
  final TournamentMatch match;
  final Future<void> Function(MatchMove move)? onMove;

  const _MoveMatchSheet({required this.page, required this.match, this.onMove});

  @override
  ConsumerState<_MoveMatchSheet> createState() => _MoveMatchSheetState();
}

class _MoveMatchSheetState extends ConsumerState<_MoveMatchSheet> {
  late DateTime _day =
      widget.match.startsAt == null ? widget.page.tournament.startsOn : BhutanTime.dayOf(widget.match.startsAt!);
  late int _minute = switch (widget.match.startsAt) {
    final start? => BhutanTime.of(start).hour * 60 + BhutanTime.of(start).minute,
    null => widget.page.tournament.dayStartMinute,
  };
  late String? _ground = widget.match.groundId ?? widget.page.tournament.pitches.firstOrNull?.groundId;
  bool _saving = false;
  String? _error;

  DateTime get _start => BhutanTime.at(_day, 0).add(Duration(minutes: _minute));

  TournamentMatch get _moved {
    final start = _start;
    return widget.match.copyWith(
      groundId: _ground,
      startsAt: start,
      endsAt: start.add(widget.page.tournament.lengthOf(widget.match.stage)),
    );
  }

  Future<void> _pickOtherDay() async {
    final t = widget.page.tournament;
    final today = BhutanTime.today();
    final first = today.isBefore(t.startsOn) ? today : t.startsOn;
    final d = await showDatePicker(
      context: context,
      initialDate: _day.isBefore(first) ? first : _day,
      firstDate: first,
      lastDate: t.endsOn.add(const Duration(days: 180)),
    );
    if (d != null) setState(() => _day = DateTime.utc(d.year, d.month, d.day));
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: _minute ~/ 60 % 24, minute: _minute % 60),
    );
    if (picked != null) setState(() => _minute = picked.hour * 60 + picked.minute);
  }

  Future<void> _save({required bool postpone}) async {
    setState(() {
      _saving = true;
      _error = null;
    });
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final moved = _moved;
    final move = (
      groundId: postpone ? widget.match.groundId : _ground,
      startsAt: postpone ? null : moved.startsAt,
      endsAt: postpone ? null : moved.endsAt,
    );
    try {
      final onMove = widget.onMove;
      if (onMove != null) {
        await onMove(move);
      } else {
        await ref.read(tournamentRepositoryProvider).updateMatch(
              widget.match.id,
              moveTo: true,
              groundId: move.groundId,
              startsAt: move.startsAt,
              endsAt: move.endsAt,
            );
        messenger.showSnackBar(SnackBar(content: Text(postpone ? AppStrings.matchPostponed : AppStrings.matchMoved)));
      }
      navigator.pop(true);
    } catch (e) {
      if (mounted) setState(() => _error = _moveError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// What a problem means, in words.
  String _say(MoveProblem problem) {
    final t = widget.page.tournament;
    return switch (problem) {
      GroundTaken(:final matchNumber) => AppStrings.groundTaken(matchNumber),
      TeamBusy(:final teamId, :final matchNumber) => AppStrings.teamBusy(widget.page.teamName(teamId), matchNumber),
      BookingClash(:final start, :final end) => AppStrings.bookingClash(start, end),
      ShortBreak(:final matchNumber, :final minutes) => AppStrings.shortBreak(matchNumber, minutes, t.breakMinutes),
      ShortRest(:final teamId, :final matchNumber, :final minutes) =>
        AppStrings.shortRest(widget.page.teamName(teamId), matchNumber, minutes, t.restMinutes),
      OutsideHours() => AppStrings.outsideHours(t.dayStartMinute, t.dayEndMinute),
      OutsideDays() => AppStrings.outsideDays,
      BeforeItsTeamsAreKnown(:final matchNumber?) => AppStrings.beforeMatchDone(matchNumber),
      BeforeItsTeamsAreKnown(:final groupId) =>
        AppStrings.beforeGroupDone(widget.page.group(groupId)?.name ?? ''),
      LaterRoundFirst(:final matchNumber) => AppStrings.laterRoundFirst(matchNumber),
      InThePast() => AppStrings.inThePast,
    };
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.page.tournament;
    final p = context.palette;
    final busy = ref.watch(dayBusyProvider((tournamentId: t.id, day: _day))).valueOrNull ?? const <BusySpan>[];
    final problems = MatchMoveCheck.check(t, _moved, widget.page.matches, busy: busy);
    final blocked = problems.any((x) => x.blocking);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetTitle(AppStrings.moveMatchTitle(widget.match.number)),
          const SizedBox(height: 4),
          Text(widget.page.matchTitle(widget.match), style: TextStyle(color: p.inkSoft)),
          const SizedBox(height: 16),
          Text(AppStrings.day, style: TextStyle(color: p.muted, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final d in t.days)
                ChoiceChip(
                  label: Text(AppStrings.dayLabel(d)),
                  selected: _day == d,
                  onSelected: (_) => setState(() => _day = d),
                ),
              if (!t.days.contains(_day))
                ChoiceChip(label: Text(AppStrings.dayLabel(_day)), selected: true, onSelected: (_) {}),
              ActionChip(
                avatar: const Icon(Icons.calendar_month_outlined, size: 18),
                label: const Text(AppStrings.anotherDay),
                onPressed: _pickOtherDay,
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.schedule_rounded),
                  label: Text(AppStrings.kickOffAt(_minute ~/ 60, _minute % 60)),
                  onPressed: _pickTime,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            AppStrings.endsAt(AppStrings.clockTime(_moved.endsAt!)),
            style: TextStyle(color: p.muted, fontSize: 13),
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            initialValue: _ground,
            decoration: const InputDecoration(labelText: AppStrings.ground),
            items: [
              for (final pitch in t.pitches) DropdownMenuItem(value: pitch.groundId, child: Text(pitch.groundName)),
            ],
            onChanged: (g) => setState(() => _ground = g),
          ),
          for (final problem in problems) ...[
            const SizedBox(height: 10),
            InfoNote(
              icon: problem.blocking ? Icons.block_rounded : Icons.warning_amber_rounded,
              iconColor: problem.blocking ? p.danger : p.brand,
              text: _say(problem),
            ),
          ],
          if (problems.isNotEmpty && !blocked) ...[
            const SizedBox(height: 6),
            Text(AppStrings.warningsCanSave, style: TextStyle(color: p.muted, fontSize: 13)),
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            FormError(_error!),
          ],
          const SizedBox(height: 20),
          PrimaryButton(
            label: AppStrings.moveMatchSave,
            isLoading: _saving,
            onPressed: blocked ? null : () => _save(postpone: false),
          ),
          if (widget.match.startsAt != null) ...[
            const SizedBox(height: 8),
            TextButton(
              onPressed: _saving ? null : () => _save(postpone: true),
              child: const Text(AppStrings.postponeNoTime),
            ),
          ],
        ],
      ),
    );
  }
}

/// Another match not played yet, to swap places with. Null if they close it.
Future<TournamentMatch?> showSwapMatchSheet(BuildContext context,
    {required TournamentPage page, required TournamentMatch match}) {
  final others = [for (final m in page.matches) if (m.id != match.id && !m.isCompleted) m];
  return showAppSheet<TournamentMatch>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      builder: (context, controller) => ListView(
        controller: controller,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          SheetTitle(AppStrings.swapWithTitle(match.number)),
          const SizedBox(height: 4),
          Text(AppStrings.swapHint, style: TextStyle(color: context.palette.inkSoft)),
          const SizedBox(height: 8),
          for (final m in others)
            ListTile(
              title: Text('${AppStrings.matchNumber(m.number)} · ${page.matchTitle(m)}'),
              subtitle: Text([
                m.startsAt == null ? AppStrings.timeToBeConfirmed : AppStrings.matchDayTime(m.startsAt!),
                if (page.tournament.pitch(m.groundId) case final pitch?) pitch.groundName,
              ].join(' · ')),
              onTap: () => Navigator.pop(context, m),
            ),
        ],
      ),
    ),
  );
}

Future<bool?> showMatchTeamsSheet(BuildContext context, {required TournamentPage page, required TournamentMatch match}) =>
    _sheet(context, _MatchTeamsSheet(page: page, match: match));

/// A knockout's teams when nothing decides them (level in a group: lots).
class _MatchTeamsSheet extends ConsumerStatefulWidget {
  final TournamentPage page;
  final TournamentMatch match;

  const _MatchTeamsSheet({required this.page, required this.match});

  @override
  ConsumerState<_MatchTeamsSheet> createState() => _MatchTeamsSheetState();
}

class _MatchTeamsSheetState extends ConsumerState<_MatchTeamsSheet> {
  late String? _home = widget.match.homeTeamId;
  late String? _away = widget.match.awayTeamId;
  bool _saving = false;
  String? _error;

  bool _choosable(String? source) {
    final answer = KnockoutFiller.answer(MatchSource.parse(source), widget.page.matches, widget.page.groupTeams);
    return answer == null || answer is Undecided;
  }

  Future<void> _save() async {
    if (_home != null && _home == _away) {
      setState(() => _error = AppStrings.sameTeamTwice);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final navigator = Navigator.of(context);
    try {
      await ref
          .read(tournamentRepositoryProvider)
          .updateMatch(widget.match.id, setTeams: true, homeTeamId: _home, awayTeamId: _away);
      navigator.pop(true);
    } catch (e) {
      if (mounted) setState(() => _error = _moveError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final page = widget.page;
    final m = widget.match;
    final teams = page.confirmedTeams;
    Widget picker(bool home) {
      final source = home ? m.homeSource : m.awaySource;
      final value = home ? _home : _away;
      return DropdownButtonFormField<String?>(
        initialValue: teams.any((t) => t.id == value) ? value : null,
        isExpanded: true,
        // Where the place's team comes from: 'Winner Group A', or 'To be decided'.
        decoration: InputDecoration(
          labelText: page.sideLabel(
            TournamentMatch(number: m.number, stage: m.stage, homeSource: m.homeSource, awaySource: m.awaySource),
            home: home,
          ),
        ),
        items: [
          const DropdownMenuItem<String?>(value: null, child: Text(AppStrings.toBeDecided)),
          for (final t in teams) DropdownMenuItem<String?>(value: t.id, child: Text(t.name)),
        ],
        onChanged: _choosable(source) ? (id) => setState(() => home ? _home = id : _away = id) : null,
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SheetTitle(AppStrings.chooseTeams),
          const SizedBox(height: 4),
          Text(AppStrings.chooseTeamsHint, style: TextStyle(color: context.palette.inkSoft)),
          const SizedBox(height: 16),
          picker(true),
          const SizedBox(height: 16),
          picker(false),
          if (_error != null) ...[
            const SizedBox(height: 12),
            FormError(_error!),
          ],
          const SizedBox(height: 20),
          PrimaryButton(label: AppStrings.save, isLoading: _saving, onPressed: _save),
        ],
      ),
    );
  }
}

Future<bool?> showMatchOfficialsSheet(BuildContext context,
        {required TournamentPage page, required TournamentMatch match}) =>
    _sheet(context, _OfficialsSheet(page: page, match: match));

class _OfficialsSheet extends ConsumerStatefulWidget {
  final TournamentPage page;
  final TournamentMatch match;

  const _OfficialsSheet({required this.page, required this.match});

  @override
  ConsumerState<_OfficialsSheet> createState() => _OfficialsSheetState();
}

class _OfficialsSheetState extends ConsumerState<_OfficialsSheet> {
  late final Set<String> _chosen = {...widget.match.officialIds};
  bool _saving = false;
  String? _error;

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    final navigator = Navigator.of(context);
    try {
      await ref.read(tournamentRepositoryProvider).updateMatch(widget.match.id, officialIds: _chosen.toList());
      navigator.pop(true);
    } catch (e) {
      if (mounted) setState(() => _error = ErrorMessages.from(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final officials = widget.page.officials;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SheetTitle(AppStrings.assignOfficials),
          if (officials.isEmpty)
            const Padding(padding: EdgeInsets.all(8), child: Text(AppStrings.noOfficialsYet))
          else
            for (final o in officials)
              CheckboxListTile(
                value: _chosen.contains(o.id),
                title: Text(o.name),
                subtitle: Text(AppStrings.officialRoleLabel(o.role)),
                onChanged: (on) => setState(() => on == true ? _chosen.add(o.id!) : _chosen.remove(o.id)),
              ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            FormError(_error!),
          ],
          const SizedBox(height: 16),
          PrimaryButton(label: AppStrings.save, isLoading: _saving, onPressed: officials.isEmpty ? null : _save),
        ],
      ),
    );
  }
}
