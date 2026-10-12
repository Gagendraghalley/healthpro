import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../core/constants/app_constants.dart';
import '../../../core/router/route_names.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/email_utils.dart';
import '../../../core/utils/error_messages.dart';
import '../../../core/utils/phone_utils.dart';
import '../../../core/utils/price_utils.dart';
import '../../../core/utils/text_utils.dart';
import '../../../shared/models/profile.dart';
import '../../../shared/models/tournament_team.dart';
import '../../../shared/widgets/async_view.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/form_error.dart';
import '../../../shared/widgets/info_note.dart';
import '../../../shared/widgets/photo_picker.dart';
import '../../../shared/widgets/primary_button.dart';
import '../../../shared/widgets/required_label.dart';
import '../../../shared/widgets/section_header.dart';
import '../../auth/data/auth_repository.dart';
import '../../auth/providers/auth_providers.dart';
import '../../grounds/widgets/fact_row.dart';
import '../../profile/data/profile_repository.dart';
import '../../profile/providers/profile_providers.dart';
import '../data/tournament_repository.dart';
import '../providers/tournament_page.dart';
import '../providers/tournament_providers.dart';
import '../widgets/tournament_widgets.dart';

/// Register a team (players), change an entry, or add a team (the manager)
/// Purpose: The team's name and logo, its captain and how to reach them, its
/// squad, the optional fees it wants, and the terms it accepts. Visitors
/// log in or sign up first (as players), then come back here.
/// Backend: Uploads the logo to tournament-files; save_team.
/// Done when: The manager is told, and the team sees its entry waiting.
class RegisterTeamScreen extends ConsumerWidget {
  final String tournamentId;
  final String? teamId; // changing this entry

  const RegisterTeamScreen({super.key, required this.tournamentId, this.teamId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final loggedIn = ref.watch(authRepositoryProvider).isLoggedIn;
    final teamId = this.teamId;
    return Scaffold(
      appBar: AppBar(title: Text(teamId == null ? AppStrings.registerTeam : AppStrings.editEntry)),
      body: SafeArea(
        child: AsyncView(
          value: ref.watch(tournamentPageProvider(tournamentId)),
          onRetry: () => ref.invalidate(tournamentPageProvider(tournamentId)),
          data: (page) {
            if (page == null) return const EmptyState(icon: tournamentIcon, message: AppStrings.tournamentNotFound);
            if (!loggedIn) return _LogInFirst(page: page);
            if (teamId != null) {
              return AsyncView(
                value: ref.watch(teamProvider(teamId)),
                onRetry: () => ref.invalidate(teamProvider(teamId)),
                data: (team) => team == null
                    ? const EmptyState(icon: Icons.groups_outlined, message: AppStrings.teamNotFound)
                    : _Gate(page: page, existing: team),
              );
            }
            return _Gate(page: page);
          },
        ),
      ),
    );
  }
}

/// Before the form: a player account, registration open, one entry each.
class _Gate extends ConsumerWidget {
  final TournamentPage page;
  final TournamentTeam? existing;

  const _Gate({required this.page, this.existing});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = page.tournament;
    final profile = ref.watch(myProfileProvider).valueOrNull;
    if (profile == null) return const Center(child: CircularProgressIndicator());
    if (page.canManage) return _TeamForm(page: page, existing: existing, profile: profile);

    if (!profile.hasRole(UserRole.player)) return _AddGrounds(page: page);
    if (!t.registrationOpen()) {
      return EmptyState(
        icon: Icons.event_busy_outlined,
        message: t.registrationNotYetOpen()
            ? AppStrings.registrationOpensOn(t.registrationOpensAt!)
            : AppStrings.registrationClosed,
      );
    }
    final mine = existing == null ? ref.watch(myTeamProvider(t.id)) : null;
    if (mine != null && mine.isLoading) return const Center(child: CircularProgressIndicator());
    final current = mine?.valueOrNull;
    if (current != null && current.isActive) {
      return EmptyState(
        icon: Icons.groups_outlined,
        message: AppStrings.alreadyRegistered(current.name),
        actionLabel: AppStrings.seeYourTeam,
        onAction: () => context.pushReplacement(Routes.tournamentTeamFor(t.id, current.id)),
      );
    }
    return _TeamForm(page: page, existing: existing, profile: profile);
  }
}

class _LogInFirst extends ConsumerWidget {
  final TournamentPage page;

  const _LogInFirst({required this.page});

  void _continue(BuildContext context, WidgetRef ref, {required bool signUp}) {
    ref.read(afterLoginRouteProvider.notifier).state = Routes.registerTeamFor(page.tournament.id);
    ref.read(chosenRoleProvider.notifier).state = signUp ? UserRole.player : null;
    context.push(Routes.login);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(page.tournament.name,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 16),
        const InfoNote(icon: Icons.person_outline_rounded, text: AppStrings.logInToRegisterNote),
        const SizedBox(height: 20),
        PrimaryButton(
            label: AppStrings.createAccountToRegister, onPressed: () => _continue(context, ref, signUp: true)),
        const SizedBox(height: 10),
        OutlinedButton(
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(54)),
          onPressed: () => _continue(context, ref, signUp: false),
          child: const Text(AppStrings.logInToBook),
        ),
      ],
    );
  }
}

/// Logged in without sports grounds (a customer, a worker): adds them, as
/// booking a ground does.
class _AddGrounds extends ConsumerStatefulWidget {
  final TournamentPage page;

  const _AddGrounds({required this.page});

  @override
  ConsumerState<_AddGrounds> createState() => _AddGroundsState();
}

class _AddGroundsState extends ConsumerState<_AddGrounds> {
  bool _saving = false;
  String? _error;

  Future<void> _add() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(profileRepositoryProvider).addRole(UserRole.player);
      ref.invalidate(myProfileProvider);
      messenger.showSnackBar(SnackBar(content: Text(AppStrings.serviceAdded(UserRole.player))));
    } catch (e) {
      if (mounted) setState(() => _error = ErrorMessages.from(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const InfoNote(icon: tournamentIcon, text: AppStrings.addGroundsToRegister),
        if (_error != null) ...[
          const SizedBox(height: 12),
          FormError(_error!),
        ],
        const SizedBox(height: 16),
        PrimaryButton(label: AppStrings.addService(UserRole.player), isLoading: _saving, onPressed: _add),
      ],
    );
  }
}

/// One row of the squad while it's being filled in.
class _PlayerRow {
  final String? id;
  final TextEditingController name;
  final TextEditingController number;
  bool isGoalkeeper;

  _PlayerRow({this.id, String name = '', int? number, this.isGoalkeeper = false})
      : name = TextEditingController(text: name),
        number = TextEditingController(text: number?.toString());

  void dispose() {
    name.dispose();
    number.dispose();
  }
}

class _TeamForm extends ConsumerStatefulWidget {
  final TournamentPage page;
  final TournamentTeam? existing;
  final Profile profile;

  const _TeamForm({required this.page, required this.existing, required this.profile});

  @override
  ConsumerState<_TeamForm> createState() => _TeamFormState();
}

class _TeamFormState extends ConsumerState<_TeamForm> {
  final _formKey = GlobalKey<FormState>();
  late final TournamentTeam? _team = widget.existing;
  late final bool _manager = widget.page.canManage;
  // A player filling in their own team starts with their own name and contacts.
  late final _name = TextEditingController(text: _team?.name);
  late final _captain = TextEditingController(text: _team?.captainName ?? (_manager ? '' : widget.profile.fullName));
  late final _phone = TextEditingController(
      text: (_team?.captainPhone ?? (_manager ? null : widget.profile.phone))
          ?.replaceFirst(AppConstants.countryCode, ''));
  late final _email = TextEditingController(text: _team?.captainEmail ?? (_manager ? '' : widget.profile.email));
  late final _reference = TextEditingController(text: _team?.paymentReference);
  late final List<_PlayerRow> _players = [
    for (final p in _team?.players ?? const <TournamentPlayer>[])
      _PlayerRow(id: p.id, name: p.name, number: p.shirtNumber, isGoalkeeper: p.isGoalkeeper),
  ];
  late final Set<String> _feeIds = {...?_team?.feeIds};
  late final String? _logoUrl = _team?.logoUrl;
  Uint8List? _logo;
  bool _accepted = false;
  bool _saving = false;
  String? _error;
  // What's wrong with the squad and the terms, shown under them.
  String? _squadError;
  bool _termsMissing = false;

  @override
  void initState() {
    super.initState();
    // Room for the smallest squad to start with.
    while (_players.length < widget.page.tournament.squadMin) {
      _players.add(_PlayerRow());
    }
  }

  @override
  void dispose() {
    for (final c in [_name, _captain, _phone, _email, _reference]) {
      c.dispose();
    }
    for (final p in _players) {
      p.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final t = widget.page.tournament;
    final players = [
      for (final p in _players)
        if (p.name.text.trim().isNotEmpty)
          TournamentPlayer(
            id: p.id,
            name: p.name.text.trim(),
            shirtNumber: int.tryParse(p.number.text.trim()),
            isGoalkeeper: p.isGoalkeeper,
          ),
    ];
    final isNew = _team == null;
    // Every field is checked, and each problem shows where it is. The
    // organiser may add a team before it has its whole squad.
    final fieldsOk = _formKey.currentState!.validate();
    final squadOk =
        _manager ? players.length <= t.squadMax : players.length >= t.squadMin && players.length <= t.squadMax;
    setState(() {
      _squadError = squadOk ? null : AppStrings.squadSize(t.squadMin, t.squadMax, players.length);
      _termsMissing = !_manager && isNew && !_accepted;
    });
    if (!fieldsOk || !squadOk || _termsMissing) {
      setState(() => _error = AppStrings.fixFieldsMarked);
      revealFirstError(_formKey);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final repo = ref.read(tournamentRepositoryProvider);
    final phone = _phone.text.orNull;
    try {
      final logo = _logo;
      final logoUrl = logo == null ? _logoUrl : await repo.uploadFile(logo);
      final id = await repo.saveTeam(
        teamId: _team?.id,
        tournamentId: t.id,
        draft: TeamDraft(
          name: _name.text.trim(),
          logoUrl: logoUrl,
          captainName: _captain.text.trim(),
          captainPhone: phone == null ? null : PhoneUtils.toInternational(phone),
          captainEmail: _email.text.orNull?.toLowerCase(),
          players: players,
          feeIds: _feeIds,
          acceptTerms: _accepted,
          paymentReference: _manager ? null : _reference.text.orNull,
        ),
      );
      ref.invalidate(tournamentPageProvider(t.id));
      ref.invalidate(myTeamProvider(t.id));
      ref.invalidate(teamProvider(id));
      ref.invalidate(tournamentsProvider);
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      if (isNew) {
        context.pushReplacement(Routes.tournamentTeamFor(t.id, id));
      } else {
        context.pop();
      }
      messenger.showSnackBar(SnackBar(
        content: Text(isNew ? (_manager ? AppStrings.teamAdded : AppStrings.registrationSent) : AppStrings.entrySaved),
      ));
    } catch (e) {
      if (mounted) {
        setState(() => _error = switch (e) {
              PostgrestException(code: 'KH423') => AppStrings.registrationClosed,
              PostgrestException(code: '23505', :final message) when message.contains('name') =>
                AppStrings.teamNameTaken,
              PostgrestException(code: '23505') => AppStrings.alreadyRegisteredShort,
              PostgrestException(code: '22023', :final message) => message,
              _ => ErrorMessages.from(e),
            });
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.page.tournament;
    final p = context.palette;
    final isNew = _team == null;
    final optional = [
      for (final f in t.fees)
        if (f.optional) f
    ];
    final terms = t.terms?.trim() ?? '';
    final info = t.paymentInfo?.trim() ?? '';
    final logo = _logo;

    // A column, not a lazy list: every field is built, so every one is checked on save.
    return Form(
      key: _formKey,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(t.name, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
            Text(AppStrings.tournamentDates(t.startsOn, t.endsOn), style: TextStyle(color: p.muted)),
            const SizedBox(height: 16),
            const RequiredNote(),
            if (isNew && !_manager) ...[
              const InfoNote(icon: Icons.how_to_reg_outlined, text: AppStrings.registerHint),
              const SizedBox(height: 16),
            ],
            Card(
              child: ListTile(
                contentPadding: const EdgeInsets.all(12),
                leading: logo != null
                    ? ClipOval(child: Image.memory(logo, width: 56, height: 56, fit: BoxFit.cover))
                    : TeamLogo(
                        team: TournamentTeam(
                            id: '', tournamentId: '', name: _name.text, logoUrl: _logoUrl, createdAt: DateTime(2026)),
                        size: 56),
                title: const Text(AppStrings.teamLogo),
                subtitle: const Text(AppStrings.teamLogoHint),
                onTap: () async {
                  final picked = await pickPhoto(context);
                  if (picked != null) setState(() => _logo = picked);
                },
              ),
            ),
            const SizedBox(height: 20),
            TextFormField(
              controller: _name,
              maxLength: 60,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(label: RequiredLabel(AppStrings.tournamentTeamName)),
              validator: (v) => (v?.trim().length ?? 0) < 2 ? AppStrings.enterTeamName : null,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 8),
            const SectionHeader(AppStrings.captain),
            const SizedBox(height: 10),
            TextFormField(
              controller: _captain,
              maxLength: 100,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(label: RequiredLabel(AppStrings.captainName)),
              validator: (v) => (v?.trim() ?? '').isEmpty ? AppStrings.enterCaptainName : null,
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              inputFormatters: PhoneUtils.inputFormatters,
              decoration: InputDecoration(
                label: _manager ? const Text(AppStrings.captainPhone) : const RequiredLabel(AppStrings.captainPhone),
                hintText: AppStrings.mobileHint,
                prefixText: '${AppConstants.countryCode} ',
              ),
              validator: (v) => (v ?? '').trim().isEmpty
                  ? (_manager ? null : AppStrings.invalidMobile)
                  : PhoneUtils.isValidMobile(v!)
                      ? null
                      : AppStrings.invalidMobile,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              decoration:
                  const InputDecoration(labelText: AppStrings.captainEmail, helperText: AppStrings.captainEmailHint),
              validator: (v) =>
                  (v ?? '').trim().isEmpty || EmailUtils.isValid(v!.trim()) ? null : AppStrings.invalidEmail,
            ),
            const SizedBox(height: Space.section),
            SectionHeader(AppStrings.squadOf(t.squadMin, t.squadMax), required: !_manager),
            const SizedBox(height: 10),
            for (final (i, row) in _players.indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 64,
                      child: TextField(
                        controller: row.number,
                        keyboardType: TextInputType.number,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(2)],
                        decoration: const InputDecoration(labelText: AppStrings.shirtNumberShort),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: row.name,
                        maxLength: 80,
                        textCapitalization: TextCapitalization.words,
                        decoration: InputDecoration(labelText: AppStrings.playerNumbered(i + 1), counterText: ''),
                      ),
                    ),
                    IconButton(
                      tooltip: AppStrings.goalkeeper,
                      isSelected: row.isGoalkeeper,
                      icon: const Icon(Icons.sports_handball_outlined),
                      selectedIcon: Icon(Icons.sports_handball_rounded, color: p.brand),
                      onPressed: () => setState(() => row.isGoalkeeper = !row.isGoalkeeper),
                    ),
                    IconButton(
                      tooltip: AppStrings.remove,
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => setState(() => _players.removeAt(i).dispose()),
                    ),
                  ],
                ),
              ),
            if (_squadError != null) InlineError(_squadError!),
            if (_players.length < t.squadMax)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  icon: const Icon(Icons.person_add_alt_1_outlined),
                  label: const Text(AppStrings.addPlayer),
                  onPressed: () => setState(() => _players.add(_PlayerRow())),
                ),
              ),
            if (t.hasFees) ...[
              const SizedBox(height: Space.section),
              const SectionHeader(AppStrings.fees),
              const SizedBox(height: 10),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      title: const Text(AppStrings.entryFee),
                      trailing: Text(PriceUtils.nu(t.entryFeeNu + t.requiredFeesNu),
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                    ),
                    for (final f in optional)
                      CheckboxListTile(
                        value: _feeIds.contains(f.id),
                        title: Text(f.name),
                        subtitle: Text(PriceUtils.nu(f.amountNu)),
                        onChanged: (on) => setState(() => on == true ? _feeIds.add(f.id!) : _feeIds.remove(f.id)),
                      ),
                    const Divider(indent: 16, endIndent: 16),
                    ListTile(
                      title: const Text(AppStrings.total, style: TextStyle(fontWeight: FontWeight.w800)),
                      trailing: Text(PriceUtils.nu(t.feeFor(_feeIds)),
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                    ),
                  ],
                ),
              ),
              if (t.feeRequired) ...[
                const SizedBox(height: 8),
                Text(AppStrings.feeRequiredNote, style: TextStyle(color: p.inkSoft)),
              ],
              if (!_manager) ...[
                if (info.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  MessageBox(title: AppStrings.howToPay, message: info),
                ],
                const SizedBox(height: 12),
                TextFormField(
                  controller: _reference,
                  maxLength: 60,
                  decoration: const InputDecoration(
                      labelText: AppStrings.journalNumber, hintText: AppStrings.journalNumberLater),
                ),
              ],
            ],
            if (isNew && !_manager) ...[
              const SizedBox(height: Space.section),
              const SectionHeader(AppStrings.termsAndConditions),
              const SizedBox(height: 10),
              if (terms.isNotEmpty || (t.rules?.trim() ?? '').isNotEmpty)
                Card(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 220),
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        [if (terms.isNotEmpty) terms, if ((t.rules?.trim() ?? '').isNotEmpty) t.rules!.trim()]
                            .join('\n\n'),
                        style: TextStyle(color: p.inkSoft, height: 1.45),
                      ),
                    ),
                  ),
                ),
              if (widget.page.documents.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(AppStrings.documentsOnPage, style: TextStyle(color: p.muted)),
                ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _accepted,
                title: const RequiredLabel(AppStrings.acceptTerms),
                onChanged: (on) => setState(() {
                  _accepted = on ?? false;
                  if (_accepted) _termsMissing = false;
                }),
              ),
              if (_termsMissing) const InlineError(AppStrings.acceptTermsFirst),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              FormError(_error!),
            ],
            const SizedBox(height: 20),
            PrimaryButton(
              label: !isNew
                  ? AppStrings.save
                  : _manager
                      ? AppStrings.addTeam
                      : AppStrings.sendRegistration,
              isLoading: _saving,
              onPressed: _save,
            ),
          ],
        ),
      ),
    );
  }
}
