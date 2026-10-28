import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../core/router/route_names.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/error_messages.dart';
import '../../../core/utils/price_utils.dart';
import '../../../core/utils/text_utils.dart';
import '../../../shared/models/tournament.dart';
import '../../../shared/models/venue.dart';
import '../../../shared/widgets/app_sheet.dart';
import '../../../shared/widgets/async_view.dart';
import '../../../shared/widgets/form_error.dart';
import '../../../shared/widgets/icon_tile.dart';
import '../../../shared/widgets/info_note.dart';
import '../../../shared/widgets/primary_button.dart';
import '../../../shared/widgets/sheet_title.dart';
import '../../grounds/providers/booking_providers.dart';
import '../../grounds/providers/venue_providers.dart';
import '../../grounds/widgets/contact_row.dart';
import '../../grounds/widgets/fact_row.dart';
import '../../grounds/widgets/open_match_widgets.dart' show PlayerGate, ensurePlayer;
import '../data/tournament_repository.dart';
import '../providers/tournament_page.dart';
import '../providers/tournament_providers.dart';

// A player's tournament and its ground (supabase/updates.sql, section 16):
// starting one, where its request for the ground stands for the player, and
// the ground's manager agreeing or declining.

const PlayerGate _organizerGate = (
  logInTitle: AppStrings.logInToOrganize,
  logInNote: AppStrings.logInToOrganizeNote,
  createAccount: AppStrings.createAccountToOrganize,
  addGrounds: AppStrings.addGroundsToOrganize,
);

/// Organize a tournament: visitors log in first (and come back to
/// [returnTo]), an account without sports grounds adds them, then the player
/// chooses the ground (unless it's [venueId]) and fills in the tournament.
Future<void> startOrganizing(BuildContext context, WidgetRef ref, {String? venueId, required String returnTo}) async {
  final profile = await ensurePlayer(context, ref, returnTo: returnTo, gate: _organizerGate);
  if (profile == null || !context.mounted) return;
  final venue = venueId ??
      await showAppSheet<String>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => const _ChooseGroundSheet(),
      );
  if (venue != null && context.mounted) context.push(Routes.addTournamentFor(venue));
}

/// The listed grounds in the chosen area where football or futsal is played,
/// to search by name or place. Closes with the chosen venue's ID.
class _ChooseGroundSheet extends ConsumerStatefulWidget {
  const _ChooseGroundSheet();

  @override
  ConsumerState<_ChooseGroundSheet> createState() => _ChooseGroundSheetState();
}

class _ChooseGroundSheetState extends ConsumerState<_ChooseGroundSheet> {
  String _query = '';

  bool _matches(Venue v) {
    final q = _query.trim().toLowerCase();
    return q.isEmpty || v.name.toLowerCase().contains(q) || v.location.toLowerCase().contains(q);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.8,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SheetTitle(AppStrings.chooseGroundTitle),
            const SizedBox(height: 4),
            Text(AppStrings.chooseGroundHint, style: TextStyle(color: p.muted)),
            const SizedBox(height: 12),
            TextField(
              decoration: const InputDecoration(
                hintText: AppStrings.searchGroundsField,
                prefixIcon: Icon(Icons.search_rounded),
              ),
              onChanged: (q) => setState(() => _query = q),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: AsyncView(
                value: ref.watch(venuesProvider),
                onRetry: () => ref.invalidate(venuesProvider),
                data: (venues) {
                  final shown = venues.where((v) => v.hostsTournaments && _matches(v)).toList();
                  if (shown.isEmpty) {
                    return Center(child: Text(AppStrings.noGroundsMatch, style: TextStyle(color: p.muted)));
                  }
                  return ListView.separated(
                    padding: const EdgeInsets.only(bottom: 16),
                    itemCount: shown.length,
                    separatorBuilder: (_, __) => const Divider(indent: 56),
                    itemBuilder: (context, i) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const IconTile(icon: Icons.stadium_outlined),
                      title: Text(shown[i].name, style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: shown[i].location.isEmpty ? null : Text(shown[i].location),
                      trailing: Icon(Icons.chevron_right_rounded, color: p.muted),
                      onTap: () => Navigator.of(context).pop(shown[i].id),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The days, daily times and grounds a player's tournament asks for.
List<Widget> _askedFor(Tournament t) => [
      FactRow(icon: Icons.event_outlined, label: AppStrings.whenLabel, value: AppStrings.tournamentDates(t.startsOn, t.endsOn)),
      FactRow(
        icon: Icons.schedule_rounded,
        label: AppStrings.dailyTimes,
        value: '${AppStrings.minuteOfDay(t.dayStartMinute)} – ${AppStrings.minuteOfDay(t.dayEndMinute)}',
      ),
      FactRow(
        icon: Icons.stadium_outlined,
        label: AppStrings.groundsLabel,
        value: [for (final pitch in t.pitches) pitch.groundName].join(', '),
      ),
    ];

/// For the player who runs it: where their request for the ground stands,
/// what they and the manager said, and (once declined) the way to ask again.
class OrganizerGroundCard extends StatelessWidget {
  final TournamentPage page;

  const OrganizerGroundCard({super.key, required this.page});

  @override
  Widget build(BuildContext context) {
    final t = page.tournament;
    final request = page.groundRequest;
    final p = context.palette;
    final (icon, color, title, hint) = switch (t.groundRequest) {
      _ when t.groundApproved =>
        (Icons.check_circle_rounded, p.success, AppStrings.groundBookedTitle(t.venueName), AppStrings.groundApprovedHint),
      _ when t.groundDeclined =>
        (Icons.event_busy_rounded, p.danger, AppStrings.groundDeclinedTitle(t.venueName), AppStrings.groundDeclinedHint),
      _ => (Icons.hourglass_top_rounded, p.brand, AppStrings.groundPendingTitle(t.venueName), AppStrings.groundPendingHint),
    };
    final note = request?.note?.trim() ?? '';
    final message = request?.message?.trim() ?? '';
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.xl),
        side: BorderSide(color: color.withValues(alpha: 0.45)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                IconTile(icon: icon, color: color, size: 44),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(AppStrings.bookingTheGround, style: TextStyle(color: p.muted, fontSize: 13)),
                      Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(hint, style: TextStyle(color: p.inkSoft)),
            const SizedBox(height: 12),
            ..._askedFor(t),
            if (t.groundApproved && request?.priceNu != null)
              FactRow(icon: Icons.payments_outlined, label: AppStrings.groundCostLabel, value: PriceUtils.nu(request!.priceNu!)),
            if (note.isNotEmpty) FactRow(icon: Icons.sticky_note_2_outlined, label: AppStrings.managerNote, value: note),
            if (message.isNotEmpty) FactRow(icon: Icons.chat_bubble_outline_rounded, label: AppStrings.yourMessage, value: message),
            if (t.groundDeclined && t.isDraft) ...[
              const SizedBox(height: 4),
              FilledButton.icon(
                icon: const Icon(Icons.edit_calendar_outlined),
                label: const Text(AppStrings.changeAndAskAgain),
                onPressed: () => context.push(Routes.editTournamentFor(t.id)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// For the ground's manager, on a player's tournament: who asks, for which
/// days and times, their message and number, and Agree or Decline while it
/// waits; then what they answered.
class GroundRequestReviewCard extends ConsumerWidget {
  final TournamentPage page;

  const GroundRequestReviewCard({super.key, required this.page});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = page.tournament;
    final request = page.groundRequest;
    final p = context.palette;
    final waiting = t.groundPending && !t.isCancelled;
    final message = request?.message?.trim() ?? '';
    final note = request?.note?.trim() ?? '';
    final phone = t.organizerPhone;
    return Card(
      color: waiting ? p.highlight : null,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.xl),
        side: BorderSide(color: (waiting ? p.accent : p.line).withValues(alpha: 0.5)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const IconTile(icon: Icons.stadium_rounded, size: 44),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(AppStrings.asksForYourGround, style: TextStyle(color: p.muted, fontSize: 13)),
                      Text(AppStrings.groundRequestFrom(t.organizerName),
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ..._askedFor(t),
            if (message.isNotEmpty)
              FactRow(icon: Icons.chat_bubble_outline_rounded, label: AppStrings.theirMessage, value: message),
            if (phone != null) ...[
              const SizedBox(height: 4),
              ContactRow(phone: phone, greeting: AppStrings.aboutYourTournament(t.name)),
              const SizedBox(height: 12),
            ],
            if (waiting) ...[
              Text(AppStrings.groundRequestHint, style: TextStyle(color: p.inkSoft)),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(foregroundColor: p.danger, minimumSize: const Size.fromHeight(48)),
                      onPressed: () => _answer(context, approve: false),
                      child: const Text(AppStrings.decline),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                      onPressed: () => _answer(context, approve: true),
                      child: const Text(AppStrings.agree),
                    ),
                  ),
                ],
              ),
            ] else ...[
              FactRow(
                icon: t.groundApproved ? Icons.check_circle_outline_rounded : Icons.block_rounded,
                label: AppStrings.yourAnswer,
                value: t.isCancelled
                    ? AppStrings.tournamentCancelledNote
                    : t.groundApproved
                        ? [
                            AppStrings.agreed,
                            if (request?.priceNu case final price?) AppStrings.groundCost(price),
                          ].join(' · ')
                        : AppStrings.declined,
              ),
              if (note.isNotEmpty) FactRow(icon: Icons.sticky_note_2_outlined, label: AppStrings.noteForOrganizer, value: note),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _answer(BuildContext context, {required bool approve}) => showAppSheet<void>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => _AnswerGroundSheet(tournament: page.tournament, approve: approve),
      );
}

/// Agreeing (with what the ground costs, if they like, and a message) or
/// declining (with why) a player's request for the ground.
class _AnswerGroundSheet extends ConsumerStatefulWidget {
  final Tournament tournament;
  final bool approve;

  const _AnswerGroundSheet({required this.tournament, required this.approve});

  @override
  ConsumerState<_AnswerGroundSheet> createState() => _AnswerGroundSheetState();
}

class _AnswerGroundSheetState extends ConsumerState<_AnswerGroundSheet> {
  final _formKey = GlobalKey<FormState>();
  final _cost = TextEditingController();
  final _note = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _cost.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final t = widget.tournament;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      await ref.read(tournamentRepositoryProvider).answerGroundRequest(
            t.id,
            approve: widget.approve,
            note: _note.text.orNull,
            priceNu: widget.approve ? int.tryParse(_cost.text.trim()) : null,
          );
      ref.invalidate(tournamentPageProvider(t.id));
      ref.invalidate(venueTournamentsProvider(t.venueId));
      ref.invalidate(venueBookingsProvider(t.venueId));
      navigator.pop();
      messenger.showSnackBar(
          SnackBar(content: Text(widget.approve ? AppStrings.requestAgreed : AppStrings.requestDeclined)));
    } catch (e) {
      if (!mounted) return;
      if (e is PostgrestException && e.code == 'KH409') ref.invalidate(tournamentPageProvider(t.id));
      setState(() => _error = switch (e) {
            // The database's own reason: the times are booked, or it was answered or cancelled.
            PostgrestException(code: '23P01' || 'KH409' || '22023', :final message) => message,
            _ => ErrorMessages.from(e),
          });
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final approve = widget.approve;
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(24, 0, 24, 16 + MediaQuery.viewInsetsOf(context).bottom),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SheetTitle(approve ? AppStrings.agreeTitle : AppStrings.declineTitle),
              const SizedBox(height: 8),
              if (approve) ...[
                const InfoNote(icon: Icons.event_available_outlined, text: AppStrings.groundRequestHint),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _cost,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(
                    labelText: AppStrings.groundCostLabel,
                    hintText: AppStrings.groundCostHint,
                    prefixText: '${PriceUtils.currency} ',
                  ),
                  validator: (v) => (int.tryParse(v?.trim() ?? '') ?? 0) > 10000000 ? AppStrings.enterGroundCost : null,
                ),
                const SizedBox(height: 8),
              ],
              TextFormField(
                controller: _note,
                maxLength: 500,
                minLines: 2,
                maxLines: 4,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: AppStrings.noteForOrganizer,
                  hintText: approve ? AppStrings.agreeNoteHint : AppStrings.declineNoteHint,
                  alignLabelWithHint: true,
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                FormError(_error!),
              ],
              const SizedBox(height: 16),
              PrimaryButton(
                label: approve ? AppStrings.agree : AppStrings.decline,
                isLoading: _saving,
                onPressed: _send,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
