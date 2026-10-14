import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/error_messages.dart';
import '../../../core/utils/price_utils.dart';
import '../../../core/utils/text_utils.dart';
import '../../../shared/models/tournament.dart';
import '../../../shared/models/tournament_team.dart';
import '../../../shared/widgets/app_sheet.dart';
import '../../../shared/widgets/form_error.dart';
import '../../../shared/widgets/icon_tile.dart';
import '../../../shared/widgets/primary_button.dart';
import '../../../shared/widgets/required_label.dart';
import '../../../shared/widgets/sheet_title.dart';
import '../data/tournament_repository.dart';
import 'tournament_widgets.dart';

/// The manager's answer to an entry: approve, waitlist, reject, or back to
/// waiting (and withdraw a team that pulled out). Null if they close it.
Future<String?> showTeamStatusSheet(BuildContext context, {required String current}) {
  const choices = [
    TeamStatus.approved,
    TeamStatus.waitlisted,
    TeamStatus.rejected,
    TeamStatus.pending,
    TeamStatus.withdrawn
  ];
  return showAppSheet<String>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SheetTitle(AppStrings.answerEntry),
            for (final status in choices)
              if (status != current)
                ListTile(
                  leading: IconTile(icon: teamStatusIcon(status)),
                  title: Text(AppStrings.teamStatusAction(status)),
                  subtitle: Text(AppStrings.teamStatusHint(status)),
                  onTap: () => Navigator.pop(context, status),
                ),
          ],
        ),
      ),
    ),
  );
}

/// Records what a team paid: no more than it still owes, unless it's paying
/// for an extra too (an optional fee it hadn't taken, added as it pays).
/// True once it's saved.
Future<bool?> showRecordPaymentSheet(BuildContext context,
        {required TournamentTeam team, required Tournament tournament}) =>
    showAppSheet<bool>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _RecordPaymentSheet(team: team, tournament: tournament),
    );

class _RecordPaymentSheet extends ConsumerStatefulWidget {
  final TournamentTeam team;
  final Tournament tournament;

  const _RecordPaymentSheet({required this.team, required this.tournament});

  @override
  ConsumerState<_RecordPaymentSheet> createState() => _RecordPaymentSheetState();
}

class _RecordPaymentSheetState extends ConsumerState<_RecordPaymentSheet> {
  final _formKey = GlobalKey<FormState>();
  late final _amount = TextEditingController(text: widget.team.owedNu > 0 ? '${widget.team.owedNu}' : '');
  late final _reference = TextEditingController(text: widget.team.paymentReference);
  final _note = TextEditingController();
  final _extras = <String>{}; // optional fees it takes now
  String _method = BillingMethod.mbob;
  bool _saving = false;
  String? _error;

  /// The optional fees the team hasn't taken yet.
  late final List<TournamentFee> _available = [
    for (final f in widget.tournament.fees)
      if (f.optional && f.id != null && !widget.team.feeIds.contains(f.id)) f,
  ];

  /// What the team owes with the ticked extras.
  int get _owed {
    final extras = _available.where((f) => _extras.contains(f.id)).fold(0, (sum, f) => sum + f.amountNu);
    final owed = widget.team.feeDueNu + extras - widget.team.paidNu;
    return owed > 0 ? owed : 0;
  }

  @override
  void dispose() {
    _amount.dispose();
    _reference.dispose();
    _note.dispose();
    super.dispose();
  }

  void _toggle(TournamentFee fee, bool on) {
    final before = _owed;
    setState(() => on ? _extras.add(fee.id!) : _extras.remove(fee.id));
    // Still what was owed: now what's owed with the extra.
    final typed = _amount.text.trim();
    if (typed.isEmpty || typed == '$before') _amount.text = _owed > 0 ? '$_owed' : '';
    _formKey.currentState?.validate();
  }

  String? _validateAmount(String? value) {
    final amount = int.tryParse(value?.trim() ?? '');
    if (amount == null || amount < 1) return AppStrings.enterAmount;
    final owed = _owed;
    if (owed == 0) return AppStrings.paymentNothingOwed;
    if (amount > owed) return AppStrings.paymentTooMuch(owed);
    return null;
  }

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(tournamentRepositoryProvider).recordPayment(
            widget.team.id,
            amountNu: int.parse(_amount.text.trim()),
            method: _method,
            reference: _reference.text.orNull,
            note: _note.text.orNull,
            extraFeeIds: _extras,
          );
      navigator.pop(true);
      messenger.showSnackBar(const SnackBar(content: Text(AppStrings.teamPaymentRecorded)));
    } catch (e) {
      if (mounted) {
        setState(() => _error = switch (e) {
              // Someone recorded a payment meanwhile, or the fees changed.
              PostgrestException(code: 'KH413') => AppStrings.paymentTooMuch(_owed),
              _ => ErrorMessages.from(e),
            });
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final team = widget.team;
    final p = context.palette;
    final owed = _owed;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(24, 0, 24, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SheetTitle(AppStrings.recordPaymentFor(team.name)),
            const SizedBox(height: 4),
            Text(
              '${AppStrings.paidOf(team.paidNu, team.feeDueNu)} · ${AppStrings.stillOwed}: ${PriceUtils.nu(team.owedNu)}',
              style: TextStyle(color: p.inkSoft),
            ),
            if (_available.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(AppStrings.payingForExtras, style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(AppStrings.payingForExtrasHint, style: TextStyle(color: p.muted, fontSize: 13)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final f in _available)
                    FilterChip(
                      label: Text(AppStrings.extraFeeChip(f.name, f.amountNu)),
                      selected: _extras.contains(f.id),
                      onSelected: _saving ? null : (on) => _toggle(f, on),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 16),
            TextFormField(
              controller: _amount,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              autovalidateMode: AutovalidateMode.onUserInteraction,
              decoration: InputDecoration(
                label: const RequiredLabel(AppStrings.amount),
                prefixText: '${PriceUtils.currency} ',
                helperText: owed > 0 ? AppStrings.paymentUpTo(owed) : null,
                helperMaxLines: 2,
                errorMaxLines: 3,
              ),
              validator: _validateAmount,
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: _method,
              decoration: const InputDecoration(labelText: AppStrings.paidBy),
              items: [
                for (final m in BillingMethod.all)
                  DropdownMenuItem(value: m, child: Text(AppStrings.billingMethodLabel(m))),
              ],
              onChanged: (m) => setState(() => _method = m ?? BillingMethod.mbob),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _reference,
              maxLength: 60,
              decoration: const InputDecoration(labelText: AppStrings.journalNumber),
            ),
            TextFormField(
              controller: _note,
              maxLength: 300,
              decoration: const InputDecoration(labelText: AppStrings.noteOptional),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              FormError(_error!),
            ],
            const SizedBox(height: 16),
            PrimaryButton(label: AppStrings.recordPayment, isLoading: _saving, onPressed: _save),
          ],
        ),
      ),
    );
  }
}
