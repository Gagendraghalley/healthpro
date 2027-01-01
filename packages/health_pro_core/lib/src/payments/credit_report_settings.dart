import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../supabase/supabase_provider.dart';
import '../theme/brand.dart';
import '../widgets/app_dialog.dart';
import '../widgets/feedback.dart';
import '../widgets/form_fields.dart';
import '../widgets/shortcuts.dart';

/// One of the organisation's open bank accounts: 'BoB · Peak Fitness · 2333'.
typedef CreditAccount = ({String id, String label});

/// How an organisation's Receivables and Payables show (the database's
/// credit_report_settings): every bank account together, or each on its own
/// ([byAccount]); and the account each business uses, null for the one that
/// takes the bank transfers.
class CreditReportSettings {
  final bool byAccount;
  final bool canEdit;
  final String? salesAccountId;
  final String? membershipAccountId;
  final String? expensesAccountId;
  final List<CreditAccount> accounts;

  const CreditReportSettings({
    this.byAccount = false,
    this.canEdit = false,
    this.salesAccountId,
    this.membershipAccountId,
    this.expensesAccountId,
    this.accounts = const [],
  });

  factory CreditReportSettings.fromJson(Map<String, dynamic> json) => CreditReportSettings(
        byAccount: json['by_account'] as bool? ?? false,
        canEdit: json['can_edit'] as bool? ?? false,
        salesAccountId: json['sales_account_id'] as String?,
        membershipAccountId: json['membership_account_id'] as String?,
        expensesAccountId: json['expenses_account_id'] as String?,
        accounts: [
          for (final a in (json['accounts'] as List? ?? const []).cast<Map>()) (id: a['id'] as String, label: a['label'] as String),
        ],
      );
}

/// An organisation's setting; for those who see its income, keep its bank
/// book, or manage organisations.
final creditReportSettingsProvider = FutureProvider.autoDispose.family<CreditReportSettings, String>((ref, organisationId) async {
  final row = await ref.watch(supabaseProvider).rpc('credit_report_settings', params: {'org_id': organisationId});
  return CreditReportSettings.fromJson(Map<String, dynamic>.from(row as Map));
});

/// Changes how [organisationId]'s receivables and payables show. True once saved.
Future<bool> showCreditReportSettings(BuildContext context, {required String organisationId, required CreditReportSettings settings}) async =>
    await showAppDialog<bool>(
        context: context, builder: (_) => _CreditReportSettingsDialog(organisationId: organisationId, settings: settings)) ??
    false;

class _CreditReportSettingsDialog extends ConsumerStatefulWidget {
  final String organisationId;
  final CreditReportSettings settings;

  const _CreditReportSettingsDialog({required this.organisationId, required this.settings});

  @override
  ConsumerState<_CreditReportSettingsDialog> createState() => _CreditReportSettingsDialogState();
}

class _CreditReportSettingsDialogState extends ConsumerState<_CreditReportSettingsDialog> {
  late bool _byAccount = widget.settings.byAccount;
  late String? _sales = widget.settings.salesAccountId;
  late String? _membership = widget.settings.membershipAccountId;
  late String? _expenses = widget.settings.expensesAccountId;
  bool _saving = false;

  Future<void> _save() async {
    setState(() => _saving = true);
    final ok = await runAction(
      context,
      () => ref.read(supabaseProvider).rpc('save_credit_report_settings', params: {
        'org_id': widget.organisationId,
        'details': {
          'by_account': _byAccount,
          'sales_account_id': _sales,
          'membership_account_id': _membership,
          'expenses_account_id': _expenses,
        },
      }),
      success: 'Saved',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (!ok) return;
    ref.invalidate(creditReportSettingsProvider(widget.organisationId));
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final accounts = widget.settings.accounts;
    Widget heading(String text) =>
        Padding(padding: const EdgeInsets.only(top: 18, bottom: 8), child: Text(text, style: TextStyle(fontWeight: FontWeight.w700, color: brand.ink)));
    Widget account(String label, String? value, ValueChanged<String?> onChanged) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: CreditAccountField(
              label: label, none: 'The account that takes bank transfers', accounts: accounts, value: value, onChanged: _saving ? null : onChanged),
        );
    return AppDialog(
      icon: Icons.account_balance_outlined,
      title: const Text('Receivables and payables'),
      subtitle: 'How the reports show the bank accounts',
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              heading('Show the bank accounts'),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final (by, label) in [(false, 'Together'), (true, 'Separately')])
                  ChoiceChip(label: Text(label), selected: _byAccount == by, onSelected: _saving ? null : (_) => setState(() => _byAccount = by)),
              ]),
              const SizedBox(height: 8),
              FormHint(_byAccount
                  ? 'Each bank account has its own list and total, with all of them added up at the top.'
                  : 'One list and one total, whichever account the money goes through.'),
              heading('Which account each uses'),
              if (accounts.isEmpty)
                const FormHint('No open bank account yet. The organisation adds them in Office → Bank book.')
              else ...[
                account('Counter sales', _sales, (v) => setState(() => _sales = v)),
                account('Memberships and packages', _membership, (v) => setState(() => _membership = v)),
                account('Expenses and what is bought', _expenses, (v) => setState(() => _expenses = v)),
                const FormHint('From now on, bank transfers go into these accounts in the bank book too. '
                    'What is already in the bank book stays where it is.'),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.of(context).pop(false), child: const ShortcutLabel('Cancel', WindowKeys.close)),
        SubmitButton('Save', onPressed: _saving ? null : _save),
      ],
    );
  }
}

/// Chooses one of [accounts], or [none] (null).
class CreditAccountField extends StatelessWidget {
  final String label;
  final String none;
  final List<CreditAccount> accounts;
  final String? value;
  final ValueChanged<String?>? onChanged;

  const CreditAccountField(
      {super.key, required this.label, required this.none, required this.accounts, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) => DropdownButtonFormField<String?>(
        // An account closed since is none of the choices.
        initialValue: accounts.any((a) => a.id == value) ? value : null,
        isExpanded: true,
        decoration: InputDecoration(labelText: label),
        items: [
          DropdownMenuItem(child: Text(none, maxLines: 1, overflow: TextOverflow.ellipsis)),
          for (final a in accounts) DropdownMenuItem(value: a.id, child: Text(a.label, maxLines: 1, overflow: TextOverflow.ellipsis)),
        ],
        onChanged: onChanged,
      );
}
