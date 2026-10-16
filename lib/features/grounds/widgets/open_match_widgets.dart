import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../core/constants/app_constants.dart';
import '../../../core/router/route_names.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/error_messages.dart';
import '../../../core/utils/phone_utils.dart';
import '../../../core/utils/text_utils.dart';
import '../../../shared/models/ground_booking.dart';
import '../../../shared/models/opponent_post.dart';
import '../../../shared/models/profile.dart';
import '../../../shared/widgets/app_sheet.dart';
import '../../../shared/widgets/form_error.dart';
import '../../../shared/widgets/icon_tile.dart';
import '../../../shared/widgets/info_note.dart';
import '../../../shared/widgets/primary_button.dart';
import '../../../shared/widgets/required_label.dart';
import '../../../shared/widgets/sheet_title.dart';
import '../../auth/data/auth_repository.dart';
import '../../auth/providers/auth_providers.dart';
import '../../profile/data/profile_repository.dart';
import '../../profile/providers/profile_providers.dart';
import '../data/opponent_repository.dart';
import '../providers/opponent_providers.dart';
import 'fact_row.dart';
import 'opponent_manager_sheets.dart' show opponentIcon;
import 'sport_icon.dart';
import 'status_pill.dart';

// Players and visitors (supabase/updates.sql, section 19): teams that need
// an opponent, asking to play them, and asking the ground to find one.

/// A match that needs an opponent: the team, when and where, the note, how
/// many have asked, and "We'll play" (or where the viewer stands). Tapping
/// it opens the ground's page. [returnTo]: where a visitor comes back to
/// after logging in.
class OpenMatchCard extends ConsumerWidget {
  final OpenMatch match;
  final bool showVenue; // false on the ground's own page
  final String returnTo;

  const OpenMatchCard({super.key, required this.match, this.showVenue = true, this.returnTo = Routes.findMatch});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final note = match.note?.trim() ?? '';
    final location = [match.venueName, if (match.venueLocation.isNotEmpty) match.venueLocation].join(' · ');

    final Widget action;
    if (match.isMine) {
      action = StatusPill(label: AppStrings.yourGame, color: p.disabled);
    } else if (match.myReplyStatus case final status?) {
      action = StatusPill(
        label: AppStrings.askedToPlayLabel(status),
        color: status == OpponentReplyStatus.accepted ? p.success : p.brand,
      );
    } else {
      action = FilledButton.icon(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 16),
        ),
        icon: const Icon(opponentIcon, size: 20),
        label: const Text(AppStrings.willPlay),
        onPressed: () => startWillPlay(context, ref, match, returnTo: returnTo),
      );
    }

    return Card(
      child: InkWell(
        onTap: showVenue ? () => context.push(Routes.venueDetailsFor(match.venueId)) : null,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  IconTile(icon: sportIcon(match.sport), size: 44),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(AppStrings.needsAnOpponent(match.teamName),
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                        const SizedBox(height: 2),
                        Text(AppStrings.bookingTime(match.startsAt, match.endsAt),
                            style: TextStyle(color: p.brand, fontWeight: FontWeight.w700)),
                        if (showVenue) ...[
                          const SizedBox(height: 2),
                          Text(location, style: TextStyle(color: p.inkSoft)),
                        ],
                        if (match.groundFormat?.trim() case final format? when format.isNotEmpty)
                          Text('${AppStrings.sportLabel(match.sport)} · $format', style: TextStyle(color: p.muted)),
                      ],
                    ),
                  ),
                ],
              ),
              if (note.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(note, style: TextStyle(color: p.inkSoft)),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Text(AppStrings.teamsAsked(match.replyCount), style: TextStyle(color: p.muted, fontSize: 13.5)),
                  ),
                  action,
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "We'll play": visitors log in or sign up first (and come back to
/// [returnTo]); an account without sports grounds adds them; then the
/// request to play.
Future<void> startWillPlay(BuildContext context, WidgetRef ref, OpenMatch match, {String returnTo = Routes.findMatch}) async {
  if (!ref.read(authRepositoryProvider).isLoggedIn) {
    await showAppSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => _LogInToPlaySheet(returnTo: returnTo),
    );
    return;
  }
  final Profile? profile;
  try {
    profile = await ref.read(profileRepositoryProvider).getMyProfile();
  } catch (e) {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ErrorMessages.from(e))));
    return;
  }
  if (profile == null || !context.mounted) return;
  if (!profile.hasRole(UserRole.player)) {
    final added = await showAppSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (_) => const _AddGroundsSheet(),
    );
    if (added != true || !context.mounted) return;
  }
  await showAppSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => WillPlaySheet(match: match, profile: profile!),
  );
}

/// Visitors: create an account or log in, then back to [returnTo].
class _LogInToPlaySheet extends ConsumerWidget {
  final String returnTo;

  const _LogInToPlaySheet({required this.returnTo});

  void _continue(BuildContext context, WidgetRef ref, {required bool signUp}) {
    ref.read(afterLoginRouteProvider.notifier).state = returnTo;
    ref.read(chosenRoleProvider.notifier).state = signUp ? UserRole.player : null;
    final router = GoRouter.of(context); // before the sheet closes
    Navigator.of(context).pop();
    router.push(Routes.login);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SheetTitle(AppStrings.logInToPlay),
            const SizedBox(height: 8),
            const InfoNote(icon: Icons.person_outline_rounded, text: AppStrings.logInToPlayNote),
            const SizedBox(height: 16),
            PrimaryButton(label: AppStrings.createAccountToPlay, onPressed: () => _continue(context, ref, signUp: true)),
            const SizedBox(height: 10),
            OutlinedButton(
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(54)),
              onPressed: () => _continue(context, ref, signUp: false),
              child: const Text(AppStrings.logInToBook),
            ),
          ],
        ),
      ),
    );
  }
}

/// Logged in without sports grounds (a customer, a worker): adds them, as
/// booking a ground does. Closes with true once added.
class _AddGroundsSheet extends ConsumerStatefulWidget {
  const _AddGroundsSheet();

  @override
  ConsumerState<_AddGroundsSheet> createState() => _AddGroundsSheetState();
}

class _AddGroundsSheetState extends ConsumerState<_AddGroundsSheet> {
  bool _saving = false;
  String? _error;

  Future<void> _add() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      await ref.read(profileRepositoryProvider).addRole(UserRole.player);
      ref.invalidate(myProfileProvider);
      messenger.showSnackBar(SnackBar(content: Text(AppStrings.serviceAdded(UserRole.player))));
      navigator.pop(true);
    } catch (e) {
      if (mounted) setState(() => _error = ErrorMessages.from(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const InfoNote(icon: opponentIcon, text: AppStrings.addGroundsToPlay),
            if (_error != null) ...[
              const SizedBox(height: 12),
              FormError(_error!),
            ],
            const SizedBox(height: 16),
            PrimaryButton(label: AppStrings.addService(UserRole.player), isLoading: _saving, onPressed: _add),
          ],
        ),
      ),
    );
  }
}

/// Phone fields: a Bhutanese mobile number, needed or not.
String? _mobileError(String? value, {required bool required}) {
  final text = (value ?? '').trim();
  if (text.isEmpty) return required ? AppStrings.enterMobile : null;
  return PhoneUtils.isValidMobile(text) ? null : AppStrings.invalidMobile;
}

/// Asking to play [match]: the team, a mobile number for the ground's manager
/// (only they see it), and a message. Starts with the player's own number.
class WillPlaySheet extends ConsumerStatefulWidget {
  final OpenMatch match;
  final Profile profile;

  const WillPlaySheet({super.key, required this.match, required this.profile});

  @override
  ConsumerState<WillPlaySheet> createState() => _WillPlaySheetState();
}

class _WillPlaySheetState extends ConsumerState<WillPlaySheet> {
  final _formKey = GlobalKey<FormState>();
  final _team = TextEditingController();
  late final _phone = TextEditingController(text: widget.profile.phone?.replaceFirst(AppConstants.countryCode, ''));
  final _note = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _team.dispose();
    _phone.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _send() async {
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
    try {
      await ref.read(opponentRepositoryProvider).reply(
            postId: widget.match.id,
            team: _team.text.trim(),
            phone: PhoneUtils.toInternational(_phone.text.trim()),
            note: _note.text.orNull,
          );
      invalidateOpponents(ref.invalidate, venueId: widget.match.venueId);
      navigator.pop();
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(const SnackBar(content: Text(AppStrings.askedToPlay)));
    } catch (e) {
      if (!mounted) return;
      final gone = e is PostgrestException && (e.code == 'KH431' || e.code == 'P0002');
      if (gone || (e is PostgrestException && e.code == '23505')) {
        invalidateOpponents(ref.invalidate, venueId: widget.match.venueId);
      }
      setState(() => _error = switch (e) {
            _ when gone => AppStrings.matchTaken,
            PostgrestException(code: '23505') => AppStrings.askedAlready,
            PostgrestException(code: '22023') => AppStrings.ownGame,
            _ => ErrorMessages.from(e),
          });
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final match = widget.match;
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(24, 0, 24, 16 + MediaQuery.viewInsetsOf(context).bottom),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SheetTitle(AppStrings.willPlay),
              const SizedBox(height: 8),
              FactRow(icon: Icons.groups_outlined, label: AppStrings.opponentLabel, value: match.teamName),
              FactRow(
                icon: Icons.schedule,
                label: AppStrings.whenLabel,
                value: AppStrings.bookingTime(match.startsAt, match.endsAt),
              ),
              FactRow(
                icon: Icons.location_on_outlined,
                label: AppStrings.whereLabel,
                value: [match.venueName, if (match.venueLocation.isNotEmpty) match.venueLocation].join(', '),
              ),
              const SizedBox(height: 4),
              const InfoNote(icon: Icons.phone_in_talk_outlined, text: AppStrings.willPlayHint),
              const SizedBox(height: 12),
              const RequiredNote(),
              TextFormField(
                controller: _team,
                maxLength: 60,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  label: RequiredLabel(AppStrings.ourTeam),
                  hintText: AppStrings.teamNameHint,
                  counterText: '',
                ),
                validator: (v) => (v?.trim() ?? '').isEmpty ? AppStrings.enterGameTeam : null,
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                inputFormatters: PhoneUtils.inputFormatters,
                decoration: const InputDecoration(
                  label: RequiredLabel(AppStrings.phoneForManager),
                  hintText: AppStrings.mobileHint,
                  prefixText: '${AppConstants.countryCode} ',
                ),
                validator: (v) => _mobileError(v, required: true),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _note,
                maxLength: 300,
                minLines: 2,
                maxLines: 4,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: AppStrings.noteForManager, hintText: AppStrings.willPlayNoteHint),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                FormError(_error!),
              ],
              const SizedBox(height: 16),
              PrimaryButton(label: AppStrings.askToPlay, isLoading: _saving, onPressed: _send),
            ],
          ),
        ),
      ),
    );
  }
}

/// A player asks the ground's manager to find an opponent for [booking]:
/// their team's name (starting with the booking's) and a message.
class AskForOpponentSheet extends ConsumerStatefulWidget {
  final GroundBooking booking;

  const AskForOpponentSheet({super.key, required this.booking});

  @override
  ConsumerState<AskForOpponentSheet> createState() => _AskForOpponentSheetState();
}

class _AskForOpponentSheetState extends ConsumerState<AskForOpponentSheet> {
  final _formKey = GlobalKey<FormState>();
  late final _team = TextEditingController(text: widget.booking.teamName);
  final _note = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _team.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _ask() async {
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
      await ref
          .read(opponentRepositoryProvider)
          .askForOpponent(bookingId: widget.booking.id, team: _team.text.trim(), note: _note.text.orNull);
      invalidateOpponents(ref.invalidate, venueId: widget.booking.venueId);
      navigator.pop();
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(const SnackBar(content: Text(AppStrings.askedForOpponent)));
    } catch (e) {
      if (!mounted) return;
      if (e is PostgrestException && e.code == '23P01') invalidateOpponents(ref.invalidate);
      setState(() => _error = switch (e) {
            PostgrestException(code: '23P01') => AppStrings.alreadySearching,
            PostgrestException(code: 'KH431') => AppStrings.gameOver,
            _ => ErrorMessages.from(e),
          });
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final booking = widget.booking;
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(24, 0, 24, 16 + MediaQuery.viewInsetsOf(context).bottom),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SheetTitle(AppStrings.findUsOpponent),
              const SizedBox(height: 8),
              FactRow(
                icon: Icons.schedule,
                label: AppStrings.whenLabel,
                value: '${booking.venueName} · ${AppStrings.bookingTime(booking.startsAt, booking.endsAt)}',
              ),
              const InfoNote(icon: opponentIcon, text: AppStrings.findUsOpponentHint),
              const SizedBox(height: 12),
              const RequiredNote(),
              TextFormField(
                controller: _team,
                maxLength: 60,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  label: RequiredLabel(AppStrings.ourTeam),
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
                decoration: const InputDecoration(labelText: AppStrings.noteForManager, hintText: AppStrings.noteForManagerHint),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                FormError(_error!),
              ],
              const SizedBox(height: 16),
              PrimaryButton(label: AppStrings.askTheGround, isLoading: _saving, onPressed: _ask),
            ],
          ),
        ),
      ),
    );
  }
}
