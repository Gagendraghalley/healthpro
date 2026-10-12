import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/utils/error_messages.dart';
import '../../../core/utils/phone_utils.dart';
import '../../../core/utils/text_utils.dart';
import '../../../shared/models/tournament_extras.dart';
import '../../../shared/widgets/async_view.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/form_error.dart';
import '../../../shared/widgets/info_note.dart';
import '../../../shared/widgets/primary_button.dart';
import '../../../shared/widgets/required_label.dart';
import '../data/tournament_repository.dart';
import '../providers/tournament_page.dart';
import '../providers/tournament_providers.dart';
import '../widgets/tournament_widgets.dart';

/// Officials (the manager)
/// Purpose: The referees and other officials of a tournament, with their
/// roles and phone numbers; each match's are chosen on its page. Everyone
/// sees their names and roles, only the manager their numbers.
/// Backend: save_officials, get_tournament_officials.
/// Done when: Officials can be given matches.
class TournamentOfficialsScreen extends ConsumerWidget {
  final String tournamentId;

  const TournamentOfficialsScreen({super.key, required this.tournamentId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.officials)),
      body: SafeArea(
        child: AsyncView(
          value: ref.watch(tournamentPageProvider(tournamentId)),
          onRetry: () => ref.invalidate(tournamentPageProvider(tournamentId)),
          data: (page) => page == null || !page.canManage
              ? const EmptyState(icon: tournamentIcon, message: AppStrings.tournamentNotFound)
              : _OfficialsForm(page: page),
        ),
      ),
    );
  }
}

/// One official while being filled in.
class _OfficialRow {
  final String? id;
  final TextEditingController name;
  final TextEditingController phone;
  String role;

  _OfficialRow({this.id, String name = '', String? phone, this.role = OfficialRole.referee})
      : name = TextEditingController(text: name),
        phone = TextEditingController(text: phone?.replaceFirst(AppConstants.countryCode, ''));

  void dispose() {
    name.dispose();
    phone.dispose();
  }
}

class _OfficialsForm extends ConsumerStatefulWidget {
  final TournamentPage page;

  const _OfficialsForm({required this.page});

  @override
  ConsumerState<_OfficialsForm> createState() => _OfficialsFormState();
}

class _OfficialsFormState extends ConsumerState<_OfficialsForm> {
  final _formKey = GlobalKey<FormState>();
  late final List<_OfficialRow> _rows = [
    for (final o in widget.page.officials) _OfficialRow(id: o.id, name: o.name, phone: o.phone, role: o.role),
  ];
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    for (final r in _rows) {
      r.dispose();
    }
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
    final t = widget.page.tournament;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(tournamentRepositoryProvider).saveOfficials(t.id, [
        for (final r in _rows)
          if (r.name.text.trim().isNotEmpty)
            TournamentOfficial(
              id: r.id,
              name: r.name.text.trim(),
              phone: switch (r.phone.text.orNull) { final phone? => PhoneUtils.toInternational(phone), null => null },
              role: r.role,
            ),
      ]);
      ref.invalidate(tournamentPageProvider(t.id));
      messenger.showSnackBar(const SnackBar(content: Text(AppStrings.officialsSaved)));
    } catch (e) {
      if (mounted) setState(() => _error = ErrorMessages.from(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // A column, not a lazy list: every field is built, so every one is checked on save.
    return Form(
      key: _formKey,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const InfoNote(icon: Icons.sports_outlined, text: AppStrings.officialsHint),
            const SizedBox(height: 16),
            const RequiredNote(),
            for (final (i, r) in _rows.indexed)
              Card(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 4, 12),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: r.name,
                              maxLength: 80,
                              textCapitalization: TextCapitalization.words,
                              decoration: const InputDecoration(label: RequiredLabel(AppStrings.name), counterText: ''),
                              // A row left blank is skipped; one with a phone needs its name.
                              validator: (v) => (v ?? '').trim().isEmpty && r.phone.text.trim().isNotEmpty
                                  ? AppStrings.officialNameNeeded
                                  : null,
                            ),
                          ),
                          IconButton(
                            tooltip: AppStrings.remove,
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () => setState(() => _rows.removeAt(i).dispose()),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: TextFormField(
                                controller: r.phone,
                                keyboardType: TextInputType.phone,
                                inputFormatters: PhoneUtils.inputFormatters,
                                decoration: const InputDecoration(
                                    labelText: AppStrings.phone, prefixText: '${AppConstants.countryCode} '),
                                validator: (v) => (v ?? '').trim().isEmpty || PhoneUtils.isValidMobile(v!)
                                    ? null
                                    : AppStrings.invalidMobile,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: DropdownButtonFormField<String>(
                                initialValue: r.role,
                                isExpanded: true,
                                decoration: const InputDecoration(labelText: AppStrings.officialRole),
                                items: [
                                  for (final role in OfficialRole.all)
                                    DropdownMenuItem(value: role, child: Text(AppStrings.officialRoleLabel(role))),
                                ],
                                onChanged: (role) => setState(() => r.role = role ?? r.role),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                icon: const Icon(Icons.person_add_alt_1_outlined),
                label: const Text(AppStrings.addOfficial),
                onPressed: () => setState(() => _rows.add(_OfficialRow())),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              FormError(_error!),
            ],
            const SizedBox(height: 16),
            PrimaryButton(label: AppStrings.saveOfficials, isLoading: _saving, onPressed: _save),
          ],
        ),
      ),
    );
  }
}
