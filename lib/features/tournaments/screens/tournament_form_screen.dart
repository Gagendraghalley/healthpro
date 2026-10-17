import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../core/constants/app_constants.dart';
import '../../../core/router/route_names.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/bhutan_time.dart';
import '../../../core/utils/error_messages.dart';
import '../../../core/utils/phone_utils.dart';
import '../../../core/utils/price_utils.dart';
import '../../../core/utils/text_utils.dart';
import '../../../shared/models/tournament.dart';
import '../../../shared/widgets/async_view.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/form_error.dart';
import '../../../shared/widgets/info_note.dart';
import '../../../shared/widgets/photo_picker.dart';
import '../../../shared/widgets/primary_button.dart';
import '../../../shared/widgets/required_label.dart';
import '../../../shared/widgets/section_header.dart';
import '../../profile/providers/profile_providers.dart';
import '../data/tournament_repository.dart';
import '../providers/tournament_providers.dart';
import '../widgets/tournament_widgets.dart';

/// A new tournament (from a venue), or changes to one (its organizer, and admins)
/// Purpose: What it is (name, sport, banner, logo), when (days and daily
/// times), how it's played (format, match length, breaks, rest), how many
/// teams, on which grounds, when registration opens and closes, its fees,
/// rules and terms, and card bans. A season of a tournament played every
/// year keeps these for the next one. A player organizing one at someone
/// else's ground also gives their mobile and a message: saving asks the
/// ground's manager for the ground on those days and times.
/// Backend: Uploads the banner and logo to tournament-files; save_tournament.
/// Done when: The new draft opens, ready to publish (a player's, once the
/// ground's manager agrees).
class TournamentFormScreen extends ConsumerWidget {
  final String? venueId; // a new tournament at this venue
  final String? tournamentId; // changes to this one

  const TournamentFormScreen({super.key, this.venueId, this.tournamentId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = tournamentId;
    final asPlayer = id == null ? ref.watch(organizesAsPlayerProvider(venueId!)).valueOrNull ?? false : null;
    return Scaffold(
      appBar: AppBar(
        title: Text(id != null
            ? AppStrings.editTournament
            : asPlayer!
                ? AppStrings.organizeTournament
                : AppStrings.newTournament),
      ),
      body: SafeArea(
        child: id == null
            ? AsyncView(
                value: ref.watch(organizesAsPlayerProvider(venueId!)),
                onRetry: () => ref.invalidate(organizesAsPlayerProvider(venueId!)),
                data: (asPlayer) => _Choices(venueId: venueId!, existing: null, asPlayer: asPlayer),
              )
            : AsyncView(
                value: ref.watch(tournamentPageProvider(id)),
                onRetry: () => ref.invalidate(tournamentPageProvider(id)),
                data: (page) => page == null || !page.canManage
                    ? const EmptyState(icon: tournamentIcon, message: AppStrings.tournamentNotFound)
                    : _Choices(
                        venueId: page.tournament.venueId,
                        existing: page.tournament,
                        asPlayer: page.tournament.isPlayerRun,
                        groundRequest: page.groundRequest,
                      ),
              ),
      ),
    );
  }
}

/// Loads the grounds to choose from (and a player's profile, for their
/// mobile), then the form.
class _Choices extends ConsumerWidget {
  final String venueId;
  final Tournament? existing;
  final bool asPlayer;
  final GroundRequest? groundRequest;

  const _Choices({required this.venueId, required this.existing, required this.asPlayer, this.groundRequest});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AsyncView(
      value: ref.watch(pitchChoicesProvider(venueId)),
      onRetry: () => ref.invalidate(pitchChoicesProvider(venueId)),
      data: (choices) => _TournamentForm(
        venueId: venueId,
        existing: existing,
        asPlayer: asPlayer,
        groundRequest: groundRequest,
        myPhone: asPlayer ? ref.watch(myProfileProvider).valueOrNull?.phone : null,
        // The grounds it's on already stay choosable, whoever is editing.
        choices: [
          ...choices,
          for (final p in existing?.pitches ?? const <TournamentPitch>[])
            if (!choices.any((c) => c.groundId == p.groundId)) p,
        ],
      ),
    );
  }
}

/// An extra fee while it's being filled in.
class _FeeRow {
  final String? id;
  final TextEditingController name;
  final TextEditingController amount;
  bool optional;

  _FeeRow({this.id, String name = '', int? amount, this.optional = false})
      : name = TextEditingController(text: name),
        amount = TextEditingController(text: amount?.toString());

  void dispose() {
    name.dispose();
    amount.dispose();
  }
}

class _TournamentForm extends ConsumerStatefulWidget {
  final String venueId;
  final Tournament? existing;
  final List<TournamentPitch> choices;
  final bool asPlayer; // a player's: asks the ground's manager for the ground
  final GroundRequest? groundRequest;
  final String? myPhone; // the player's, to start with

  const _TournamentForm({
    required this.venueId,
    required this.existing,
    required this.choices,
    required this.asPlayer,
    this.groundRequest,
    this.myPhone,
  });

  @override
  ConsumerState<_TournamentForm> createState() => _TournamentFormState();
}

class _TournamentFormState extends ConsumerState<_TournamentForm> {
  static const _halves = [10, 12, 15, 20, 25, 30, 35, 40, 45];
  static const _halfTimes = [0, 5, 10, 15];
  static const _breaks = [0, 5, 10, 15, 20, 30, 45, 60];
  static const _rests = [0, 30, 45, 60, 90, 120, 180, 240];
  static const _extraTimes = [0, 5, 10, 15];
  static const _teamCounts = [4, 6, 8, 10, 12, 16, 20, 24, 32, 48, 64];
  static final _squadSizes = [for (var i = 1; i <= 30; i++) i];
  static const _yellowLimits = [0, 2, 3, 4, 5];
  static const _redBans = [0, 1, 2, 3];

  final _formKey = GlobalKey<FormState>();
  late final Tournament? _t = widget.existing;
  late final _name = TextEditingController(text: _t?.name);
  late final _season = TextEditingController(text: _t?.season ?? '${BhutanTime.today().year}');
  late final _about = TextEditingController(text: _t?.description);
  late final _entryFee = TextEditingController(text: _t == null || _t.entryFeeNu == 0 ? '' : '${_t.entryFeeNu}');
  late final _paymentInfo = TextEditingController(text: _t?.paymentInfo);
  late final _rules = TextEditingController(text: _t?.rules);
  late final _terms = TextEditingController(text: _t?.terms);
  late String _sport = _t?.sport ?? TournamentSport.futsal;
  late bool _recurring = _t?.isRecurring ?? false;
  late DateTime _startsOn = _t?.startsOn ?? BhutanTime.today().add(const Duration(days: 14));
  late DateTime _endsOn = _t?.endsOn ?? _startsOn.add(const Duration(days: 1));
  late int _dayStart = _t?.dayStartMinute ?? 9 * 60;
  late int _dayEnd = _t?.dayEndMinute ?? 18 * 60;
  late String _format = _t?.format ?? TournamentFormat.groupsKnockout;
  late int _groupCount = _t?.groupCount ?? 4;
  late int _advance = _t?.advancePerGroup ?? 2;
  late int _leagueRounds = _t?.leagueRounds ?? 1;
  late bool _thirdPlace = _t?.thirdPlaceMatch ?? false;
  late int _half = _t?.halfMinutes ?? 20;
  late int _halfTime = _t?.halfTimeMinutes ?? 5;
  late int _break = _t?.breakMinutes ?? 10;
  late int _rest = _t?.restMinutes ?? 60;
  late int _extraTime = _t?.extraTimeMinutes ?? 0;
  late int _maxTeams = _t?.maxTeams ?? 16;
  late int _squadMin = _t?.squadMin ?? 5;
  late int _squadMax = _t?.squadMax ?? 12;
  // A manager's new tournament starts on all their venue's grounds; a
  // player's chooses, unless the venue has just the one.
  late final Set<String> _pitches = {
    ...?_t?.pitches.map((p) => p.groundId),
    if (_t == null && (!widget.asPlayer || widget.choices.length == 1))
      for (final c in widget.choices)
        if (c.venueId == widget.venueId) c.groundId,
  };
  late final _phone = TextEditingController(
      text: (_t?.organizerPhone ?? widget.myPhone)?.replaceFirst(AppConstants.countryCode, ''));
  late final _groundMessage = TextEditingController(text: widget.groundRequest?.message);
  // A player's published tournament keeps the days, times and grounds its
  // ground's manager agreed to.
  late final bool _groundLocked = widget.asPlayer && _t != null && !_t.isDraft;
  late final String _venueName = _t?.venueName ?? widget.choices.firstOrNull?.venueName ?? '';
  late DateTime? _opensOn = _t?.registrationOpensAt == null ? null : BhutanTime.dayOf(_t!.registrationOpensAt!);
  // Registration closes at the end of this day.
  late DateTime? _closesAfter = _t?.registrationClosesAt == null
      ? null
      : BhutanTime.dayOf(_t!.registrationClosesAt!.subtract(const Duration(seconds: 1)));
  late bool _feeRequired = _t?.feeRequired ?? false;
  late final List<_FeeRow> _fees = [
    for (final f in _t?.fees ?? const <TournamentFee>[])
      _FeeRow(id: f.id, name: f.name, amount: f.amountNu, optional: f.optional),
  ];
  late int _yellowLimit = _t?.yellowCardLimit ?? 2;
  late int _redBan = _t?.redCardBan ?? 1;
  late final String? _bannerUrl = _t?.bannerUrl;
  late final String? _logoUrl = _t?.logoUrl;
  Uint8List? _banner;
  Uint8List? _logo;
  bool _saving = false;
  String? _error;
  // What's wrong with the parts that aren't text fields, shown under them.
  bool _groundsMissing = false;
  String? _datesError;
  String? _registrationError;

  @override
  void dispose() {
    for (final c in [_name, _season, _about, _entryFee, _paymentInfo, _rules, _terms, _phone, _groundMessage]) {
      c.dispose();
    }
    for (final f in _fees) {
      f.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    // Every field is checked, and each problem shows where it is.
    final fieldsOk = _formKey.currentState!.validate();
    final opens = _opensOn == null ? null : BhutanTime.at(_opensOn!, 0);
    final closes = _closesAfter == null ? null : BhutanTime.at(_closesAfter!.add(const Duration(days: 1)), 0);
    setState(() {
      _groundsMissing = _pitches.isEmpty;
      _datesError = _endsOn.isBefore(_startsOn)
          ? AppStrings.endBeforeStart
          : _endsOn.difference(_startsOn).inDays > 60
              ? AppStrings.tooManyDays
              : _dayEnd <= _dayStart
                  ? AppStrings.dayEndsBeforeStart
                  : null;
      _registrationError =
          opens != null && closes != null && !closes.isAfter(opens) ? AppStrings.registrationClosesBeforeOpening : null;
    });
    if (!fieldsOk || _groundsMissing || _datesError != null || _registrationError != null) {
      setState(() => _error = AppStrings.fixFieldsMarked);
      revealFirstError(_formKey);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final repo = ref.read(tournamentRepositoryProvider);
    final existing = _t;
    try {
      final banner = _banner, logo = _logo;
      final bannerUrl = banner == null ? _bannerUrl : await repo.uploadFile(banner);
      final logoUrl = logo == null ? _logoUrl : await repo.uploadFile(logo);
      final draft = TournamentDraft(
        venueId: widget.venueId,
        name: _name.text.trim(),
        sport: _sport,
        description: _about.text.orNull,
        bannerUrl: bannerUrl,
        logoUrl: logoUrl,
        format: _format,
        startsOn: _startsOn,
        endsOn: _endsOn,
        dayStartMinute: _dayStart,
        dayEndMinute: _dayEnd,
        halfMinutes: _half,
        halfTimeMinutes: _halfTime,
        breakMinutes: _break,
        restMinutes: _rest,
        extraTimeMinutes: _extraTime,
        maxTeams: _maxTeams,
        squadMin: _squadMin,
        squadMax: _squadMax < _squadMin ? _squadMin : _squadMax,
        groupCount: _groupCount,
        advancePerGroup: _advance,
        leagueRounds: _leagueRounds,
        thirdPlaceMatch: _thirdPlace,
        registrationOpensAt: opens,
        registrationClosesAt: closes,
        entryFeeNu: int.tryParse(_entryFee.text.trim()) ?? 0,
        feeRequired: _feeRequired,
        paymentInfo: _paymentInfo.text.orNull,
        terms: _terms.text.orNull,
        rules: _rules.text.orNull,
        yellowCardLimit: _yellowLimit,
        redCardBan: _redBan,
        isRecurring: _recurring,
        season: _season.text.orNull,
        pitchIds: [
          for (final c in widget.choices)
            if (_pitches.contains(c.groundId)) c.groundId
        ],
        fees: [
          for (final f in _fees)
            if (f.name.text.trim().isNotEmpty && (int.tryParse(f.amount.text.trim()) ?? 0) > 0)
              TournamentFee(
                  id: f.id, name: f.name.text.trim(), amountNu: int.parse(f.amount.text.trim()), optional: f.optional),
        ],
        organizerPhone: widget.asPlayer ? PhoneUtils.toInternational(_phone.text.trim()) : null,
        groundMessage: widget.asPlayer ? _groundMessage.text.trim() : null,
      );
      final id = await repo.saveTournament(existing?.id, draft);
      ref.invalidate(venueTournamentsProvider(widget.venueId));
      ref.invalidate(tournamentPageProvider(id));
      ref.invalidate(tournamentsProvider);
      ref.invalidate(myTournamentsProvider);
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      if (existing == null) {
        context.pushReplacement(Routes.manageTournamentFor(id));
      } else {
        context.pop();
      }
      messenger.showSnackBar(SnackBar(
        content: Text(switch (existing) {
          null when widget.asPlayer => AppStrings.requestSentTo(_venueName),
          null => AppStrings.tournamentCreated,
          _ => AppStrings.tournamentSaved,
        }),
      ));
    } catch (e) {
      if (mounted) {
        setState(() => _error = switch (e) {
              // The database's own reason, in plain words.
              PostgrestException(code: '22023' || '42501' || 'KH402' || 'KH409', :final message) => message,
              _ => ErrorMessages.from(e),
            });
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // A player asks for days from today on.
  Future<DateTime?> _pickDay(DateTime initial, {DateTime? first}) {
    final earliest = first ?? (widget.asPlayer ? BhutanTime.today() : DateTime.utc(2024));
    return showDatePicker(
      context: context,
      initialDate: initial.isBefore(earliest) ? earliest : initial,
      firstDate: earliest,
      lastDate: BhutanTime.today().add(const Duration(days: 730)),
    ).then((d) => d == null ? null : DateTime.utc(d.year, d.month, d.day));
  }

  Future<int?> _pickMinute(int minute) => showTimePicker(
        context: context,
        initialTime: TimeOfDay(hour: minute ~/ 60 % 24, minute: minute % 60),
      ).then((t) => t == null ? null : t.hour * 60 + t.minute);

  Widget _dropdown(
          String label, int value, List<int> options, String Function(int) show, ValueChanged<int> onChanged) =>
      DropdownButtonFormField<int>(
        initialValue: options.contains(value) ? value : options.first,
        isExpanded: true,
        icon: const Icon(Icons.keyboard_arrow_down_rounded),
        borderRadius: BorderRadius.circular(16),
        dropdownColor: context.palette.surface,
        menuMaxHeight: 400,
        decoration: InputDecoration(labelText: label),
        items: [for (final o in options) DropdownMenuItem(value: o, child: Text(show(o)))],
        onChanged: (v) => setState(() => onChanged(v ?? value)),
      );

  Widget _picker(IconData icon, String label, String value, VoidCallback? onTap, {VoidCallback? onClear}) => Card(
        child: ListTile(
          enabled: onTap != null,
          leading: Icon(icon, color: context.palette.brand),
          title: Text(label),
          subtitle: Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
          trailing: onClear == null
              ? null
              : IconButton(tooltip: AppStrings.clear, icon: const Icon(Icons.close_rounded), onPressed: onClear),
          onTap: onTap,
        ),
      );

  Widget _photo(String title, String hint, Uint8List? picked, String? url, ValueChanged<Uint8List> onPicked) => Card(
        child: ListTile(
          contentPadding: const EdgeInsets.all(12),
          leading: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: SizedBox.square(
              dimension: 56,
              child: picked != null
                  ? Image.memory(picked, fit: BoxFit.cover)
                  : url != null
                      ? Image.network(url, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox())
                      : ColoredBox(
                          color: context.palette.brandTint,
                          child: Icon(Icons.add_a_photo_outlined, color: context.palette.brand)),
            ),
          ),
          title: Text(title),
          subtitle: Text(hint),
          onTap: () async {
            final photo = await pickPhoto(context);
            if (photo != null) setState(() => onPicked(photo));
          },
        ),
      );

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 16);
    const section = SizedBox(height: Space.section);
    String minutes(int m) => AppStrings.minutesLabel(m);

    // A column, not a lazy list: every field is built, so every one is checked on save.
    return Form(
      key: _formKey,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // A player's: what saving does with the ground.
            if (widget.asPlayer) ...[
              InfoNote(
                icon: Icons.stadium_outlined,
                text: _groundLocked
                    ? AppStrings.groundLockedNote
                    : _t?.groundApproved ?? false
                        ? AppStrings.changeAsksAgain
                        : AppStrings.askGroundNote(_venueName),
              ),
              const SizedBox(height: 12),
            ],
            const RequiredNote(),
            _photo(AppStrings.banner, AppStrings.bannerHint, _banner, _bannerUrl, (b) => _banner = b),
            const SizedBox(height: 8),
            _photo(AppStrings.logo, AppStrings.logoHint, _logo, _logoUrl, (b) => _logo = b),
            const SizedBox(height: 20),
            TextFormField(
              controller: _name,
              maxLength: 80,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                  label: RequiredLabel(AppStrings.tournamentName), hintText: AppStrings.tournamentNameHint),
              validator: (v) => (v?.trim().length ?? 0) < 2 ? AppStrings.enterTournamentName : null,
            ),
            const SizedBox(height: 8),
            SegmentedButton<String>(
              segments: [
                for (final s in TournamentSport.all) ButtonSegment(value: s, label: Text(AppStrings.sportLabel(s))),
              ],
              selected: {_sport},
              onSelectionChanged: (s) => setState(() => _sport = s.first),
            ),
            gap,
            TextFormField(
              controller: _about,
              minLines: 3,
              maxLines: 6,
              maxLength: 2000,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                  labelText: AppStrings.tournamentAbout,
                  hintText: AppStrings.tournamentAboutHint,
                  alignLabelWithHint: true),
            ),
            Card(
              child: SwitchListTile(
                title: const Text(AppStrings.everyYear),
                subtitle: const Text(AppStrings.everyYearHint),
                value: _recurring,
                onChanged: (on) => setState(() => _recurring = on),
              ),
            ),
            gap,
            TextFormField(
              controller: _season,
              maxLength: 20,
              decoration: const InputDecoration(labelText: AppStrings.seasonName, hintText: AppStrings.seasonNameHint),
            ),
            section,
            const SectionHeader(AppStrings.whenLabel),
            const SizedBox(height: 10),
            _picker(Icons.event_outlined, AppStrings.firstDay, AppStrings.dayLabel(_startsOn),
                _groundLocked
                    ? null
                    : () async {
                        final d = await _pickDay(_startsOn);
                        if (d != null) {
                          setState(() {
                            final length = _endsOn.difference(_startsOn);
                            _startsOn = d;
                            _endsOn = d.add(length.isNegative ? Duration.zero : length);
                          });
                        }
                      }),
            _picker(Icons.event_available_outlined, AppStrings.lastDay, AppStrings.dayLabel(_endsOn),
                _groundLocked
                    ? null
                    : () async {
                        final d = await _pickDay(_endsOn.isBefore(_startsOn) ? _startsOn : _endsOn, first: _startsOn);
                        if (d != null) setState(() => _endsOn = d);
                      }),
            Row(
              children: [
                Expanded(
                  child: _picker(Icons.wb_sunny_outlined, AppStrings.firstKickOff, AppStrings.minuteOfDay(_dayStart),
                      _groundLocked
                          ? null
                          : () async {
                              final m = await _pickMinute(_dayStart);
                              if (m != null) setState(() => _dayStart = m);
                            }),
                ),
                Expanded(
                  child: _picker(Icons.nights_stay_outlined, AppStrings.lastWhistle, AppStrings.minuteOfDay(_dayEnd),
                      _groundLocked
                          ? null
                          : () async {
                              final m = await _pickMinute(_dayEnd);
                              if (m != null) setState(() => _dayEnd = m == 0 ? 24 * 60 : m);
                            }),
                ),
              ],
            ),
            if (_datesError != null) InlineError(_datesError!),
            section,
            const SectionHeader(AppStrings.formatLabel),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: _format,
              isExpanded: true,
              decoration: const InputDecoration(labelText: AppStrings.formatLabel),
              items: [
                for (final f in TournamentFormat.all)
                  DropdownMenuItem(value: f, child: Text(AppStrings.formatLabelOf(f))),
              ],
              onChanged: (f) => setState(() => _format = f ?? _format),
            ),
            const SizedBox(height: 8),
            Text(AppStrings.formatHint(_format), style: TextStyle(color: context.palette.muted)),
            gap,
            if (_format == TournamentFormat.groupsKnockout) ...[
              Row(
                children: [
                  Expanded(
                    child: _dropdown(AppStrings.groupsLabel, _groupCount, [for (var i = 1; i <= 16; i++) i],
                        (n) => '$n', (v) => _groupCount = v),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _dropdown(AppStrings.goThroughLabel, _advance, [1, 2, 3, 4], AppStrings.topOfEachGroup,
                        (v) => _advance = v),
                  ),
                ],
              ),
              gap,
            ],
            if (_format == TournamentFormat.league)
              _dropdown(AppStrings.legsLabel, _leagueRounds, [1, 2], AppStrings.legsOption, (v) => _leagueRounds = v),
            if (_format != TournamentFormat.league)
              Card(
                child: SwitchListTile(
                  title: const Text(AppStrings.thirdPlaceMatch),
                  subtitle: const Text(AppStrings.thirdPlaceHint),
                  value: _thirdPlace,
                  onChanged: (on) => setState(() => _thirdPlace = on),
                ),
              ),
            section,
            const SectionHeader(AppStrings.matchesLabel),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(child: _dropdown(AppStrings.halfLength, _half, _halves, minutes, (v) => _half = v)),
                const SizedBox(width: 12),
                Expanded(child: _dropdown(AppStrings.halfTime, _halfTime, _halfTimes, minutes, (v) => _halfTime = v)),
              ],
            ),
            gap,
            Row(
              children: [
                Expanded(child: _dropdown(AppStrings.breakBetween, _break, _breaks, minutes, (v) => _break = v)),
                const SizedBox(width: 12),
                Expanded(child: _dropdown(AppStrings.teamRest, _rest, _rests, minutes, (v) => _rest = v)),
              ],
            ),
            gap,
            if (_format != TournamentFormat.league)
              _dropdown(AppStrings.extraTimeLabel, _extraTime, _extraTimes, AppStrings.extraTimeOption,
                  (v) => _extraTime = v),
            const SizedBox(height: 8),
            Text(AppStrings.matchSlotNote(2 * _half + _halfTime, _break),
                style: TextStyle(color: context.palette.muted)),
            section,
            const SectionHeader(AppStrings.teams),
            const SizedBox(height: 10),
            _dropdown(AppStrings.maxTeams, _maxTeams, _teamCounts, (n) => '$n', (v) => _maxTeams = v),
            gap,
            Row(
              children: [
                Expanded(
                    child: _dropdown(AppStrings.squadMin, _squadMin, _squadSizes, (n) => '$n', (v) => _squadMin = v)),
                const SizedBox(width: 12),
                Expanded(
                    child: _dropdown(AppStrings.squadMax, _squadMax, _squadSizes, (n) => '$n', (v) => _squadMax = v)),
              ],
            ),
            section,
            const SectionHeader(AppStrings.groundsLabel, required: true),
            const SizedBox(height: 4),
            Text(widget.asPlayer ? AppStrings.playerGroundsHint : AppStrings.groundsHint,
                style: TextStyle(color: context.palette.muted)),
            const SizedBox(height: 10),
            if (widget.choices.isEmpty)
              const InfoNote(icon: Icons.stadium_outlined, text: AppStrings.noGroundsToUse)
            else
              Card(
                child: Column(
                  children: [
                    for (final c in widget.choices)
                      CheckboxListTile(
                        value: _pitches.contains(c.groundId),
                        title: Text(c.groundName),
                        subtitle: c.venueName == null || c.venueName == c.groundName ? null : Text(c.venueName!),
                        onChanged: _groundLocked
                            ? null
                            : (on) => setState(() => on == true ? _pitches.add(c.groundId) : _pitches.remove(c.groundId)),
                      ),
                  ],
                ),
              ),
            if (_groundsMissing && _pitches.isEmpty) const InlineError(AppStrings.chooseAGround),
            // A player's: how the ground's manager reaches them, and what they'd like to say.
            if (widget.asPlayer) ...[
              section,
              const SectionHeader(AppStrings.bookingTheGround),
              const SizedBox(height: 10),
              TextFormField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                inputFormatters: PhoneUtils.inputFormatters,
                decoration: const InputDecoration(
                  label: RequiredLabel(AppStrings.yourMobile),
                  hintText: AppStrings.mobileHint,
                  helperText: AppStrings.organizerPhoneHint,
                  helperMaxLines: 2,
                  prefixText: '${AppConstants.countryCode} ',
                ),
                validator: (v) {
                  final text = v?.trim() ?? '';
                  if (text.isEmpty) return AppStrings.enterMobile;
                  return PhoneUtils.isValidMobile(text) ? null : AppStrings.invalidMobile;
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _groundMessage,
                maxLength: 500,
                minLines: 2,
                maxLines: 4,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: AppStrings.groundMessageLabel,
                  hintText: AppStrings.groundMessageHint,
                  alignLabelWithHint: true,
                ),
              ),
            ],
            section,
            const SectionHeader(AppStrings.registration),
            const SizedBox(height: 10),
            _picker(
              Icons.lock_open_rounded,
              AppStrings.registrationOpens,
              _opensOn == null ? AppStrings.whenPublished : AppStrings.dayLabel(_opensOn!),
              () async {
                final d = await _pickDay(_opensOn ?? BhutanTime.today());
                if (d != null) setState(() => _opensOn = d);
              },
              onClear: _opensOn == null ? null : () => setState(() => _opensOn = null),
            ),
            _picker(
              Icons.lock_outline_rounded,
              AppStrings.registrationClosesAfter,
              _closesAfter == null ? AppStrings.whenFirstDayStarts : AppStrings.dayLabel(_closesAfter!),
              () async {
                final d = await _pickDay(_closesAfter ?? _startsOn.subtract(const Duration(days: 1)));
                if (d != null) setState(() => _closesAfter = d);
              },
              onClear: _closesAfter == null ? null : () => setState(() => _closesAfter = null),
            ),
            if (_registrationError != null) InlineError(_registrationError!),
            section,
            const SectionHeader(AppStrings.fees),
            const SizedBox(height: 10),
            TextFormField(
              controller: _entryFee,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                  labelText: AppStrings.entryFeePerTeam,
                  hintText: AppStrings.freeIfEmpty,
                  prefixText: '${PriceUtils.currency} '),
              validator: (v) => (int.tryParse(v?.trim() ?? '') ?? 0) > 1000000 ? AppStrings.enterAmount : null,
            ),
            const SizedBox(height: 8),
            for (final (i, f) in _fees.indexed)
              Card(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 4, 4),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: TextFormField(
                              controller: f.name,
                              maxLength: 60,
                              decoration:
                                  const InputDecoration(label: RequiredLabel(AppStrings.feeName), counterText: ''),
                              validator: (v) => (v ?? '').trim().isEmpty ? AppStrings.feeNameNeeded : null,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 2,
                            child: TextFormField(
                              controller: f.amount,
                              keyboardType: TextInputType.number,
                              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                              decoration: const InputDecoration(
                                  label: RequiredLabel(AppStrings.amount), prefixText: '${PriceUtils.currency} '),
                              validator: (v) {
                                final amount = int.tryParse(v?.trim() ?? '');
                                return amount == null || amount < 1 || amount > 1000000
                                    ? AppStrings.feeAmountNeeded
                                    : null;
                              },
                            ),
                          ),
                          IconButton(
                            tooltip: AppStrings.remove,
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () => setState(() => _fees.removeAt(i).dispose()),
                          ),
                        ],
                      ),
                      SwitchListTile(
                        contentPadding: const EdgeInsets.only(right: 8),
                        title: const Text(AppStrings.optionalFeeSwitch),
                        value: f.optional,
                        onChanged: (on) => setState(() => f.optional = on),
                      ),
                    ],
                  ),
                ),
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                icon: const Icon(Icons.add_rounded),
                label: const Text(AppStrings.addFee),
                onPressed: () => setState(() => _fees.add(_FeeRow())),
              ),
            ),
            Card(
              child: SwitchListTile(
                title: const Text(AppStrings.feeRequiredSwitch),
                subtitle: const Text(AppStrings.feeRequiredHint),
                value: _feeRequired,
                onChanged: (on) => setState(() => _feeRequired = on),
              ),
            ),
            gap,
            TextFormField(
              controller: _paymentInfo,
              maxLength: 300,
              minLines: 1,
              maxLines: 3,
              decoration: const InputDecoration(labelText: AppStrings.howToPay, hintText: AppStrings.paymentInfoHint),
            ),
            section,
            const SectionHeader(AppStrings.rulesAndTerms),
            const SizedBox(height: 10),
            TextFormField(
              controller: _rules,
              minLines: 3,
              maxLines: 10,
              maxLength: 5000,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                  labelText: AppStrings.rules, hintText: AppStrings.rulesHint, alignLabelWithHint: true),
            ),
            TextFormField(
              controller: _terms,
              minLines: 3,
              maxLines: 10,
              maxLength: 5000,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                  labelText: AppStrings.termsAndConditions, hintText: AppStrings.termsHint, alignLabelWithHint: true),
            ),
            const SizedBox(height: 4),
            Text(AppStrings.documentsLater, style: TextStyle(color: context.palette.muted)),
            section,
            const SectionHeader(AppStrings.cardsLabel),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _dropdown(AppStrings.yellowLimit, _yellowLimit, _yellowLimits, AppStrings.yellowLimitOption,
                      (v) => _yellowLimit = v),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _dropdown(AppStrings.redBan, _redBan, _redBans, AppStrings.redBanOption, (v) => _redBan = v),
                ),
              ],
            ),
            if (_error != null) ...[
              const SizedBox(height: 16),
              FormError(_error!),
            ],
            const SizedBox(height: 24),
            PrimaryButton(
              label: _t != null
                  ? AppStrings.save
                  : widget.asPlayer
                      ? AppStrings.sendRequest
                      : AppStrings.createTournament,
              isLoading: _saving,
              onPressed: _save,
            ),
          ],
        ),
      ),
    );
  }
}
