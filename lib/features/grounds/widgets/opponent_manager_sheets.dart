import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../core/constants/app_constants.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/bhutan_time.dart';
import '../../../core/utils/error_messages.dart';
import '../../../core/utils/launcher_utils.dart';
import '../../../core/utils/phone_utils.dart';
import '../../../core/utils/text_utils.dart';
import '../../../shared/models/ground.dart';
import '../../../shared/models/ground_booking.dart';
import '../../../shared/models/opponent_post.dart';
import '../../../shared/widgets/app_sheet.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../../../shared/widgets/form_error.dart';
import '../../../shared/widgets/icon_tile.dart';
import '../../../shared/widgets/info_note.dart';
import '../../../shared/widgets/primary_button.dart';
import '../../../shared/widgets/required_label.dart';
import '../../../shared/widgets/section_header.dart';
import '../../../shared/widgets/sheet_title.dart';
import '../../../shared/widgets/text_dialog.dart';
import '../data/opponent_repository.dart';
import '../providers/opponent_providers.dart';
import 'contact_row.dart';
import 'fact_row.dart';
import 'status_pill.dart';

// The ground's manager finds opponents (supabase/updates.sql, section 19):
// posting a game, then choosing from the teams that ask to play it.

/// Teams that need someone to play, and asking to play them.
const opponentIcon = Icons.handshake_outlined;

/// Where a search stands: orange while it needs the manager or waits for
/// teams, green once matched, grey when it's over.
class OpponentStatusPill extends StatelessWidget {
  final OpponentPost post;

  const OpponentStatusPill({super.key, required this.post});

  @override
  Widget build(BuildContext context) {
    final over = post.hasStarted();
    final p = context.palette;
    return StatusPill(
      label: AppStrings.opponentStatusLabel(post.status, over: over),
      color: switch (post.status) {
        _ when over => p.disabled,
        OpponentStatus.requested || OpponentStatus.open => p.brand,
        OpponentStatus.matched => p.success,
        _ => p.disabled,
      },
    );
  }
}

/// Phone fields' validator: empty is fine unless [required]; otherwise a
/// Bhutanese mobile number.
String? _mobileError(String? value, {bool required = false}) {
  final text = (value ?? '').trim();
  if (text.isEmpty) return required ? AppStrings.enterMobile : null;
  return PhoneUtils.isValidMobile(text) ? null : AppStrings.invalidMobile;
}

/// The manager posts that a game needs an opponent: one of the games in the
/// week ahead (bookings, and regular bookings' days), [booking]'s when opened
/// from it, or another time by hand. Then the team's name, who to call (only
/// the manager sees it) and a note for other teams.
class FindOpponentSheet extends ConsumerStatefulWidget {
  final String venueId;
  final Ground ground;
  final GroundBooking? booking; // opened from this booking: its game, nothing to choose

  const FindOpponentSheet({super.key, required this.venueId, required this.ground, this.booking});

  @override
  ConsumerState<FindOpponentSheet> createState() => _FindOpponentSheetState();
}

class _FindOpponentSheetState extends ConsumerState<FindOpponentSheet> {
  final _formKey = GlobalKey<FormState>();
  late final OpponentGame? _fromBooking = switch (widget.booking) {
    final b? => (
        team: switch (b.teamName?.trim()) { final t? when t.isNotEmpty => t, _ => b.contactName },
        contact: b.contactName,
        phone: b.contactPhone,
        startsAt: b.startsAt,
        endsAt: b.endsAt,
        bookingId: b.id,
        byPhone: b.isPhone,
      ),
    null => null,
  };
  late OpponentGame? _game = _fromBooking;
  bool _another = false; // another time, by hand
  DateTime _day = BhutanTime.today();
  late int _from = _firstHour(_day);
  late int _until = _from + 1;
  late final _team = TextEditingController(text: _fromBooking?.team);
  final _contact = TextEditingController();
  final _phone = TextEditingController();
  final _note = TextEditingController();
  bool _tried = false; // Post it was tapped once: show what's missing
  bool _saving = false;
  String? _error;

  /// The first hour a game can start on [day]: the next whole hour today.
  static int _earliestHour(DateTime day) =>
      day == BhutanTime.today() ? (BhutanTime.of(DateTime.now()).hour + 1).clamp(0, 23) : 0;

  /// To start with: 6 pm, when most teams play, unless that's gone today.
  static int _firstHour(DateTime day) => math.max(_earliestHour(day), 18);

  @override
  void dispose() {
    _team.dispose();
    _contact.dispose();
    _phone.dispose();
    _note.dispose();
    super.dispose();
  }

  void _pick(OpponentGame game) => setState(() {
        _game = game;
        _another = false;
        _team.text = game.team;
        _error = null;
      });

  void _pickAnother() => setState(() {
        _game = null;
        _another = true;
        _error = null;
      });

  Future<void> _pickDay() async {
    DateTime local(DateTime day) => DateTime(day.year, day.month, day.day);
    final today = BhutanTime.today();
    final picked = await showDatePicker(
      context: context,
      initialDate: local(_day),
      firstDate: local(today),
      lastDate: local(today.add(const Duration(days: AppConstants.opponentDaysAhead))),
    );
    if (picked == null) return;
    setState(() {
      _day = DateTime.utc(picked.year, picked.month, picked.day);
      _from = _firstHour(_day);
      _until = _from + 1;
    });
  }

  Future<void> _post() async {
    if (_saving) return;
    setState(() => _tried = true);
    final formOk = _formKey.currentState!.validate();
    final game = _game;
    if (!formOk || (game == null && !_another)) {
      setState(() => _error = AppStrings.fixFieldsMarked);
      if (!formOk) revealFirstError(_formKey);
      return;
    }
    final start = game?.startsAt ?? BhutanTime.at(_day, _from);
    final end = game?.endsAt ?? BhutanTime.at(_day, _until);
    if (!start.isAfter(DateTime.now())) {
      setState(() => _error = AppStrings.gameOver);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final phone = _another ? _phone.text.orNull : null;
    try {
      await ref.read(opponentRepositoryProvider).post(
            groundId: widget.ground.id,
            start: start,
            end: end,
            team: _team.text.trim(),
            note: _note.text.orNull,
            bookingId: game?.bookingId,
            // A booking's own contact comes from it; a regular booking's from its row.
            contact: _another ? _contact.text.orNull : (game?.bookingId == null ? game?.contact : null),
            phone: _another ? (phone == null ? null : PhoneUtils.toInternational(phone)) : (game?.bookingId == null ? game?.phone : null),
          );
      invalidateOpponents(ref.invalidate, venueId: widget.venueId);
      ref.invalidate(opponentGamesProvider(widget.venueId));
      navigator.pop();
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(const SnackBar(content: Text(AppStrings.opponentPosted)));
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = switch (e) {
            PostgrestException(code: '23P01') => AppStrings.alreadySearching,
            PostgrestException(code: 'KH431') => AppStrings.gameOver,
            PostgrestException(code: '22023') => AppStrings.timeNotBookable,
            _ => ErrorMessages.from(e),
          });
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final games = widget.booking == null
        ? ref.watch(opponentGamesProvider(widget.venueId)).valueOrNull
        : null;

    Widget choice({required bool selected, required String title, String? subtitle, required VoidCallback onTap}) =>
        Card(
          color: selected ? p.brandTint : null,
          shape: selected
              ? RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                  side: BorderSide(color: p.brand.withValues(alpha: 0.5)),
                )
              : null,
          child: ListTile(
            selected: selected,
            leading: Icon(selected ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                color: selected ? p.brand : p.muted),
            title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: subtitle == null ? null : Text(subtitle),
            onTap: onTap,
          ),
        );

    DropdownButtonFormField<int> hourField(String label, int value, Iterable<int> hours, ValueChanged<int> onChanged) =>
        DropdownButtonFormField<int>(
          initialValue: value,
          icon: const Icon(Icons.keyboard_arrow_down_rounded),
          borderRadius: BorderRadius.circular(16),
          dropdownColor: p.surface,
          menuMaxHeight: 400,
          decoration: InputDecoration(labelText: label),
          items: [for (final h in hours) DropdownMenuItem(value: h, child: Text(AppStrings.hourLabel(h)))],
          onChanged: (h) {
            if (h != null) onChanged(h);
          },
        );

    final fromBooking = _fromBooking;
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(24, 0, 24, 16 + MediaQuery.viewInsetsOf(context).bottom),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SheetTitle(AppStrings.findOpponent),
              const SizedBox(height: 8),
              const InfoNote(icon: opponentIcon, text: AppStrings.findOpponentHint),
              const SizedBox(height: 12),
              const RequiredNote(),
              if (fromBooking != null)
                FactRow(
                  icon: Icons.schedule,
                  label: AppStrings.whenLabel,
                  value: AppStrings.bookingTime(fromBooking.startsAt, fromBooking.endsAt),
                )
              else ...[
                const SectionHeader(AppStrings.whichGame, required: true),
                const SizedBox(height: 8),
                if (games == null)
                  const Padding(padding: EdgeInsets.all(12), child: Center(child: CircularProgressIndicator()))
                else ...[
                  if (games.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(AppStrings.noGamesToPost, style: TextStyle(color: p.muted)),
                    ),
                  for (final g in games)
                    choice(
                      selected: _game == g,
                      title: AppStrings.bookingTime(g.startsAt, g.endsAt),
                      subtitle: [
                        g.team,
                        if (g.bookingId == null) AppStrings.regularBooking else if (g.byPhone) AppStrings.byPhone,
                      ].join(' · '),
                      onTap: () => _pick(g),
                    ),
                  choice(
                    selected: _another,
                    title: AppStrings.anotherTime,
                    subtitle: AppStrings.anotherTimeHint,
                    onTap: _pickAnother,
                  ),
                ],
                if (_tried && _game == null && !_another) const InlineError(AppStrings.chooseAGame),
              ],
              if (_another) ...[
                const SizedBox(height: 12),
                Card(
                  child: ListTile(
                    leading: const IconTile(icon: Icons.calendar_month_outlined),
                    title: Text(AppStrings.dayLabel(_day)),
                    subtitle: const Text(AppStrings.blockDay),
                    trailing: Icon(Icons.chevron_right_rounded, color: p.muted),
                    onTap: _pickDay,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: hourField(AppStrings.blockFrom, _from,
                          [for (var h = _earliestHour(_day); h < 24; h++) h], (h) {
                        setState(() {
                          _from = h;
                          if (_until <= h) _until = h + 1;
                        });
                      }),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      // Keyed by the start, so it resets when that moves past it.
                      child: KeyedSubtree(
                        key: ValueKey(_from),
                        child: hourField(AppStrings.blockUntil, _until, [for (var h = _from + 1; h <= 24; h++) h],
                            (h) => setState(() => _until = h)),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 16),
              TextFormField(
                controller: _team,
                maxLength: 60,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  label: RequiredLabel(AppStrings.teamNeedingOpponent),
                  hintText: AppStrings.teamNameHint,
                  counterText: '',
                ),
                validator: (v) => (v?.trim() ?? '').isEmpty ? AppStrings.enterGameTeam : null,
              ),
              if (_another) ...[
                const SizedBox(height: 8),
                TextFormField(
                  controller: _contact,
                  maxLength: 100,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: AppStrings.whoToCall, counterText: ''),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  inputFormatters: PhoneUtils.inputFormatters,
                  decoration: const InputDecoration(
                    labelText: AppStrings.callerPhone,
                    hintText: AppStrings.mobileHint,
                    prefixText: '${AppConstants.countryCode} ',
                  ),
                  validator: _mobileError,
                ),
              ],
              const SizedBox(height: 8),
              TextFormField(
                controller: _note,
                maxLength: 300,
                minLines: 2,
                maxLines: 4,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: AppStrings.noteForTeams, hintText: AppStrings.noteForTeamsHint),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                FormError(_error!),
              ],
              const SizedBox(height: 16),
              PrimaryButton(label: AppStrings.postIt, isLoading: _saving, onPressed: _post),
            ],
          ),
        ),
      ),
    );
  }
}

/// What the manager does next from a search's sheet, in a sheet of its own.
enum _Next { publish, edit, setOpponent }

/// Opens [post]'s sheet for the ground's manager, then the next sheet it asks for.
Future<void> showOpponentPost(BuildContext context, String venueId, OpponentPost post) async {
  final next = await showAppSheet<_Next>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _OpponentPostSheet(venueId: venueId, post: post),
  );
  if (next == null || !context.mounted) return;
  await showAppSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => next == _Next.setOpponent
        ? _SetOpponentSheet(venueId: venueId, post: post)
        : _PostEditSheet(venueId: venueId, post: post, publish: next == _Next.publish),
  );
}

/// One search, for the ground's manager: the game, who to call, the teams
/// that asked to play it (each one tap from being chosen), and what can be
/// done with it now.
class _OpponentPostSheet extends ConsumerStatefulWidget {
  final String venueId;
  final OpponentPost post;

  const _OpponentPostSheet({required this.venueId, required this.post});

  @override
  ConsumerState<_OpponentPostSheet> createState() => _OpponentPostSheetState();
}

class _OpponentPostSheetState extends ConsumerState<_OpponentPostSheet> {
  bool _saving = false;

  /// Runs [action], then closes the sheet with [done], or shows the error.
  Future<void> _run(Future<void> Function(OpponentRepository repo) action, String done) async {
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      await action(ref.read(opponentRepositoryProvider));
      invalidateOpponents(ref.invalidate, venueId: widget.venueId);
      ref.invalidate(opponentGamesProvider(widget.venueId));
      navigator.pop();
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(SnackBar(content: Text(done)));
    } catch (e) {
      // Something changed meanwhile (a team took its request back): show it as it is now.
      if (e is PostgrestException && (e.code == 'KH431' || e.code == 'P0002')) {
        invalidateOpponents(ref.invalidate, venueId: widget.venueId);
      }
      messenger.showSnackBar(SnackBar(
        content: Text(e is PostgrestException && e.code == 'KH431' ? AppStrings.gameOver : ErrorMessages.from(e)),
      ));
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _choose(OpponentReply reply) async {
    final post = widget.post;
    final ok = await confirm(
      context,
      title: AppStrings.chooseOpponentTitle(reply.teamName),
      message: AppStrings.chooseOpponentMessage(reply.teamName, post.teamName),
      confirmLabel: AppStrings.choose,
    );
    if (!ok || !mounted) return;
    await _run((repo) => repo.choose(post.id, reply.id), AppStrings.opponentChosen(reply.teamName));
  }

  Future<void> _reopen() async {
    final post = widget.post;
    final ok = await confirm(
      context,
      title: AppStrings.lookAgainTitle,
      message: AppStrings.lookAgainMessage(post.opponentTeam ?? ''),
      confirmLabel: AppStrings.lookAgainConfirm,
    );
    if (!ok || !mounted) return;
    await _run((repo) => repo.reopen(post.id), AppStrings.lookingAgain);
  }

  Future<void> _close() async {
    final post = widget.post;
    final reason = await showTextDialog(
      context,
      title: switch (post.status) {
        OpponentStatus.requested => AppStrings.sayNoTitle,
        OpponentStatus.matched => AppStrings.callOffMatchTitle,
        _ => AppStrings.stopLookingTitle,
      },
      hint: AppStrings.stopReasonHint,
      confirmLabel: switch (post.status) {
        OpponentStatus.requested => AppStrings.sayNo,
        OpponentStatus.matched => AppStrings.callOffMatch,
        _ => AppStrings.stopLooking,
      },
      maxLength: 300,
    );
    if (reason == null || !mounted) return;
    await _run((repo) => repo.close(post.id, reason: reason.orNull),
        AppStrings.searchStopped(wasRequested: post.isRequested));
  }

  @override
  Widget build(BuildContext context) {
    final post = widget.post;
    final p = context.palette;
    final muted = TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant);
    final upcoming = post.isUpcoming();
    final note = post.note?.trim() ?? '';
    final contact = [
      if (post.contactName?.trim() case final name? when name.isNotEmpty) name,
      if (post.contactPhone case final phone?) phone,
    ];
    final opponent = [
      if (post.opponentTeam case final team?) team,
      if (post.opponentName?.trim() case final name? when name.isNotEmpty) name,
      if (post.opponentPhone case final phone?) phone,
    ];
    final waiting = post.waiting;
    const gap = SizedBox(height: 10);
    final outlined = OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(54));

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SheetTitle(post.isMatched && post.opponentTeam != null
                ? AppStrings.teamVersus(post.teamName, post.opponentTeam!)
                : post.teamName),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                OpponentStatusPill(post: post),
                if (post.askedInApp) Text(AppStrings.askedInApp, style: muted),
              ],
            ),
            const SizedBox(height: 16),
            FactRow(icon: Icons.schedule, label: AppStrings.whenLabel, value: AppStrings.bookingTime(post.startsAt, post.endsAt)),
            if (contact.isNotEmpty) FactRow(icon: Icons.person_outline, label: AppStrings.contactLabel, value: contact.join(' · ')),
            if (opponent.isNotEmpty && post.isMatched)
              FactRow(icon: opponentIcon, label: AppStrings.opponentLabel, value: opponent.join(' · ')),
            if (note.isNotEmpty) FactRow(icon: Icons.notes, label: AppStrings.noteLabel, value: note),
            if (post.managerNote?.trim() case final why? when why.isNotEmpty && !OpponentStatus.isLive(post.status))
              FactRow(icon: Icons.reply_rounded, label: AppStrings.yourMessage, value: why),
            if (post.isMatched && upcoming && post.opponentPhone != null) ...[
              const SizedBox(height: 4),
              ContactRow(phone: post.opponentPhone!),
            ],
            if (post.isOpen && upcoming) ...[
              const SizedBox(height: 12),
              SectionHeader(AppStrings.teamsWantToPlayTitle(waiting.length)),
              const SizedBox(height: 8),
              if (waiting.isEmpty)
                Text(AppStrings.noRepliesYet, style: muted)
              else
                for (final r in waiting)
                  _ReplyTile(reply: r, busy: _saving, onChoose: () => _choose(r)),
            ],
            const SizedBox(height: 16),
            if (_saving)
              const Center(child: CircularProgressIndicator())
            else if (upcoming) ...[
              if (post.isRequested) ...[
                FilledButton.icon(
                  icon: const Icon(Icons.campaign_outlined),
                  label: const Text(AppStrings.postIt),
                  onPressed: () => Navigator.of(context).pop(_Next.publish),
                ),
                gap,
              ],
              if (post.isRequested || post.isOpen) ...[
                OutlinedButton.icon(
                  style: outlined,
                  icon: const Icon(Icons.add_call),
                  label: const Text(AppStrings.setOpponentByHand),
                  onPressed: () => Navigator.of(context).pop(_Next.setOpponent),
                ),
                gap,
              ],
              if (post.isOpen) ...[
                OutlinedButton.icon(
                  style: outlined,
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text(AppStrings.editPost),
                  onPressed: () => Navigator.of(context).pop(_Next.edit),
                ),
                gap,
              ],
              if (post.isMatched) ...[
                OutlinedButton.icon(
                  style: outlined,
                  icon: const Icon(Icons.person_search_outlined),
                  label: const Text(AppStrings.lookAgain),
                  onPressed: _reopen,
                ),
                gap,
              ],
              // The team that booked: call them about it.
              if (post.contactPhone case final phone?) ...[
                ContactRow(phone: phone),
                gap,
              ],
              TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: p.danger),
                icon: const Icon(Icons.cancel_outlined),
                label: Text(switch (post.status) {
                  OpponentStatus.requested => AppStrings.sayNo,
                  OpponentStatus.matched => AppStrings.callOffMatch,
                  _ => AppStrings.stopLooking,
                }),
                onPressed: _close,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// A team that asked to play: who, how to reach them, their message, and
/// 'Choose'.
class _ReplyTile extends StatelessWidget {
  final OpponentReply reply;
  final bool busy;
  final VoidCallback onChoose;

  const _ReplyTile({required this.reply, required this.busy, required this.onChoose});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final note = reply.note?.trim() ?? '';
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const IconTile(icon: Icons.groups_outlined, size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(reply.teamName, style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(
                    [if (reply.contactName.isNotEmpty) reply.contactName, reply.phone].join(' · '),
                    style: TextStyle(color: p.inkSoft),
                  ),
                  if (note.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(note, style: TextStyle(color: p.muted, fontSize: 13.5)),
                  ],
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      FilledButton.tonal(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 40),
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: busy ? null : onChoose,
                        child: const Text(AppStrings.choose),
                      ),
                      const Spacer(),
                      if (LauncherUtils.canCall)
                        IconButton(
                          tooltip: AppStrings.call,
                          icon: Icon(Icons.call_rounded, color: p.brand),
                          onPressed: () => LauncherUtils.call(reply.phone),
                        ),
                      IconButton(
                        tooltip: AppStrings.whatsapp,
                        icon: Icon(Icons.chat_rounded, color: p.whatsapp),
                        onPressed: () => LauncherUtils.whatsapp(reply.phone),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Posting a search a team asked for ([publish]), or changing an open one:
/// the team's name and the note for other teams.
class _PostEditSheet extends ConsumerStatefulWidget {
  final String venueId;
  final OpponentPost post;
  final bool publish;

  const _PostEditSheet({required this.venueId, required this.post, required this.publish});

  @override
  ConsumerState<_PostEditSheet> createState() => _PostEditSheetState();
}

class _PostEditSheetState extends ConsumerState<_PostEditSheet> {
  final _formKey = GlobalKey<FormState>();
  late final _team = TextEditingController(text: widget.post.teamName);
  late final _note = TextEditingController(text: widget.post.note);
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _team.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    if (!_formKey.currentState!.validate()) {
      setState(() => _error = AppStrings.fixFieldsMarked);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      await ref.read(opponentRepositoryProvider).publish(widget.post.id, team: _team.text.trim(), note: _note.text.orNull);
      invalidateOpponents(ref.invalidate, venueId: widget.venueId);
      navigator.pop();
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(SnackBar(content: Text(widget.publish ? AppStrings.opponentPosted : AppStrings.postSaved)));
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e is PostgrestException && e.code == 'KH431' ? AppStrings.gameOver : ErrorMessages.from(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final post = widget.post;
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(24, 0, 24, 16 + MediaQuery.viewInsetsOf(context).bottom),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SheetTitle(widget.publish ? AppStrings.postIt : AppStrings.editPost),
              const SizedBox(height: 8),
              FactRow(icon: Icons.schedule, label: AppStrings.whenLabel, value: AppStrings.bookingTime(post.startsAt, post.endsAt)),
              if (widget.publish) ...[
                const InfoNote(icon: opponentIcon, text: AppStrings.findOpponentHint),
                const SizedBox(height: 12),
              ],
              const RequiredNote(),
              TextFormField(
                controller: _team,
                maxLength: 60,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  label: RequiredLabel(AppStrings.teamNeedingOpponent),
                  hintText: AppStrings.teamNameHint,
                  counterText: '',
                ),
                validator: (v) => (v?.trim() ?? '').isEmpty ? AppStrings.enterGameTeam : null,
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _note,
                maxLength: 300,
                minLines: 2,
                maxLines: 4,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: AppStrings.noteForTeams, hintText: AppStrings.noteForTeamsHint),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                FormError(_error!),
              ],
              const SizedBox(height: 16),
              PrimaryButton(
                label: widget.publish ? AppStrings.postIt : AppStrings.save,
                isLoading: _saving,
                onPressed: _save,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The opponent is a team that called: its name, and who to call.
class _SetOpponentSheet extends ConsumerStatefulWidget {
  final String venueId;
  final OpponentPost post;

  const _SetOpponentSheet({required this.venueId, required this.post});

  @override
  ConsumerState<_SetOpponentSheet> createState() => _SetOpponentSheetState();
}

class _SetOpponentSheetState extends ConsumerState<_SetOpponentSheet> {
  final _formKey = GlobalKey<FormState>();
  final _team = TextEditingController();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _team.dispose();
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    if (!_formKey.currentState!.validate()) {
      setState(() => _error = AppStrings.fixFieldsMarked);
      revealFirstError(_formKey);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final team = _team.text.trim();
    final phone = _phone.text.orNull;
    try {
      await ref.read(opponentRepositoryProvider).setOpponent(
            widget.post.id,
            team: team,
            contact: _name.text.orNull,
            phone: phone == null ? null : PhoneUtils.toInternational(phone),
          );
      invalidateOpponents(ref.invalidate, venueId: widget.venueId);
      navigator.pop();
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(SnackBar(content: Text(AppStrings.opponentSaved(team))));
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e is PostgrestException && e.code == 'KH431' ? AppStrings.gameOver : ErrorMessages.from(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final post = widget.post;
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(24, 0, 24, 16 + MediaQuery.viewInsetsOf(context).bottom),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SheetTitle(AppStrings.setOpponentByHand),
              const SizedBox(height: 8),
              FactRow(
                icon: Icons.schedule,
                label: AppStrings.whenLabel,
                value: '${post.teamName} · ${AppStrings.bookingTime(post.startsAt, post.endsAt)}',
              ),
              const RequiredNote(),
              TextFormField(
                controller: _team,
                maxLength: 60,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  label: RequiredLabel(AppStrings.opponentTeam),
                  hintText: AppStrings.teamNameHint,
                  counterText: '',
                ),
                validator: (v) => (v?.trim() ?? '').isEmpty ? AppStrings.enterOpponentTeam : null,
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _name,
                maxLength: 100,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: AppStrings.whoToCall, counterText: ''),
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                inputFormatters: PhoneUtils.inputFormatters,
                decoration: const InputDecoration(
                  labelText: AppStrings.callerPhone,
                  hintText: AppStrings.mobileHint,
                  prefixText: '${AppConstants.countryCode} ',
                ),
                validator: _mobileError,
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                FormError(_error!),
              ],
              const SizedBox(height: 16),
              PrimaryButton(label: AppStrings.saveOpponent, isLoading: _saving, onPressed: _save),
            ],
          ),
        ),
      ),
    );
  }
}
