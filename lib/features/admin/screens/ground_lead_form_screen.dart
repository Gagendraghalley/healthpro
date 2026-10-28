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
import '../../../core/utils/price_utils.dart';
import '../../../core/utils/text_utils.dart';
import '../../../shared/models/ground_lead.dart';
import '../../../shared/widgets/async_view.dart';
import '../../../shared/widgets/dzongkhag_field.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/form_error.dart';
import '../../../shared/widgets/form_footer.dart';
import '../../../shared/widgets/primary_button.dart';
import '../../../shared/widgets/required_label.dart';
import '../../../shared/widgets/section_header.dart';
import '../data/admin_repository.dart';
import '../providers/admin_providers.dart';

/// Admin: puts a ground to invite's details right, as the calls find them:
/// its name (the only one needed), kind, sports, area, address, phone for
/// bookings (a mobile, or a landline), indoor or outdoor, price, and the
/// research's notes. Where it was found, and its dzongkhag, stay.
/// No [leadId]: adds one the research missed, with its dzongkhag too.
class GroundLeadFormScreen extends ConsumerWidget {
  final String? leadId;

  const GroundLeadFormScreen({super.key, this.leadId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final leadId = this.leadId;
    return Scaffold(
      appBar: AppBar(title: Text(leadId == null ? AppStrings.addGroundLead : AppStrings.correctDetails)),
      // The footer keeps clear of the home indicator itself.
      body: SafeArea(
        bottom: false,
        child: leadId == null
            ? const _LeadForm(lead: null)
            : AsyncView(
                value: ref.watch(groundLeadProvider(leadId)),
                onRetry: () => ref.invalidate(groundLeadProvider(leadId)),
                data: (lead) => lead == null
                    ? const EmptyState(icon: Icons.travel_explore_outlined, message: AppStrings.groundLeadNotFound)
                    : _LeadForm(lead: lead),
              ),
      ),
    );
  }
}

class _LeadForm extends ConsumerStatefulWidget {
  final GroundLead? lead; // null: a new one

  const _LeadForm({required this.lead});

  @override
  ConsumerState<_LeadForm> createState() => _LeadFormState();
}

class _LeadFormState extends ConsumerState<_LeadForm> {
  static const _unknown = 'unknown';
  static const _indoor = 'indoor';
  static const _outdoor = 'outdoor';

  final _formKey = GlobalKey<FormState>();
  late final GroundLead? _lead = widget.lead;
  late final _name = TextEditingController(text: _lead?.name);
  late String? _dzongkhag = _lead?.dzongkhag; // chosen for a new one; stays for one found
  late String _kind = _lead?.kind ?? GroundLeadKind.business;
  late final Set<String> _sports = {...?_lead?.sports};
  late final _town = TextEditingController(text: _lead?.town);
  late final _address = TextEditingController(text: _lead?.address);
  late final _phone = TextEditingController(text: _lead?.phone?.replaceFirst(AppConstants.countryCode, ''));
  late String _place = switch (_lead?.isIndoor) { true => _indoor, false => _outdoor, null => _unknown };
  late final _price = TextEditingController(text: _lead?.pricePerHourNu?.toString());
  late final _notes = TextEditingController(text: _lead?.notes);
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_name, _town, _address, _phone, _price, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Empty, or a Bhutan number: a mobile's 8 digits or a landline's 7.
  static String? _phoneError(String? value) {
    final digits = (value ?? '').replaceAll(RegExp(r'[^0-9]'), '');
    return digits.isEmpty || digits.length == 7 || digits.length == 8 ? null : AppStrings.invalidLeadPhone;
  }

  static String? _priceError(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return null;
    final price = int.tryParse(text);
    return price == null || price < 1 || price > 100000 ? AppStrings.invalidLeadPrice : null;
  }

  Future<void> _save() async {
    if (_saving) return;
    if (!_formKey.currentState!.validate()) {
      setState(() => _error = AppStrings.fixFieldsMarked);
      revealFirstError(_formKey);
      return;
    }
    final phone = _phone.text.orNull;
    final price = _price.text.orNull;
    final lead = _lead;
    final dzongkhag = _dzongkhag!;
    // A new one starts from nothing found but its dzongkhag (its id isn't used).
    final corrected = (lead ?? GroundLead(id: '', name: '', dzongkhag: dzongkhag)).withDetails(
      name: _name.text.trim(),
      kind: _kind,
      sports: [for (final s in Sport.all) if (_sports.contains(s)) s],
      town: _town.text.orNull,
      address: _address.text.orNull,
      phone: phone == null ? null : PhoneUtils.toInternational(phone),
      isIndoor: switch (_place) { _indoor => true, _outdoor => false, _ => null },
      pricePerHourNu: price == null ? null : int.parse(price),
      notes: _notes.text.orNull,
    );
    setState(() {
      _saving = true;
      _error = null;
    });
    final repo = ref.read(adminRepositoryProvider);
    try {
      if (lead == null) {
        final added = await repo.addGroundLead(corrected);
        ref.invalidate(groundLeadsProvider);
        if (!mounted) return;
        final messenger = ScaffoldMessenger.of(context);
        // On to its page, to call it.
        context.pushReplacement(Routes.groundLeadFor(added.id));
        messenger.showSnackBar(SnackBar(content: Text(AppStrings.groundLeadAdded(added.name))));
        return;
      }
      await repo.saveGroundLead(corrected);
      ref.invalidate(groundLeadsProvider);
      ref.invalidate(groundLeadProvider(lead.id));
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      context.pop();
      messenger.showSnackBar(const SnackBar(content: Text(AppStrings.groundLeadSaved)));
    } catch (e) {
      if (mounted) {
        setState(() => _error = switch (e) {
              PostgrestException(code: '23505') => AppStrings.groundLeadNameTaken(dzongkhag),
              _ => ErrorMessages.from(e),
            });
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final error = _error;
    return Column(
      children: [
        Expanded(
          child: Form(
            key: _formKey,
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const RequiredNote(),
                  TextFormField(
                    controller: _name,
                    maxLength: 80,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(label: RequiredLabel(AppStrings.venueName)),
                    validator: (v) => (v?.trim().length ?? 0) < 2 ? AppStrings.enterVenueName : null,
                  ),
                  const SizedBox(height: 8),
                  if (_lead == null) ...[
                    DzongkhagField(
                      initialValue: _dzongkhag,
                      required: true,
                      markRequired: true,
                      anyDzongkhag: true,
                      onChanged: (d) => setState(() => _dzongkhag = d),
                    ),
                    const SizedBox(height: 16),
                  ],
                  DropdownButtonFormField<String>(
                    initialValue: _kind,
                    isExpanded: true,
                    icon: const Icon(Icons.keyboard_arrow_down_rounded),
                    borderRadius: BorderRadius.circular(16),
                    dropdownColor: context.palette.surface,
                    decoration: const InputDecoration(labelText: AppStrings.kindOfPlace),
                    items: [
                      for (final k in GroundLeadKind.all)
                        DropdownMenuItem(value: k, child: Text(AppStrings.groundLeadKindLabel(k))),
                    ],
                    onChanged: (k) => setState(() => _kind = k ?? GroundLeadKind.business),
                  ),
                  const SizedBox(height: 20),
                  const SectionHeader(AppStrings.sportsLabel),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final s in Sport.all)
                        FilterChip(
                          label: Text(AppStrings.sportLabel(s)),
                          selected: _sports.contains(s),
                          onSelected: (on) => setState(() => on ? _sports.add(s) : _sports.remove(s)),
                        ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  TextFormField(
                    controller: _town,
                    maxLength: 80,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(labelText: AppStrings.leadArea, hintText: AppStrings.leadAreaHint),
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _address,
                    maxLength: 200,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(labelText: AppStrings.venueAddress),
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _phone,
                    keyboardType: TextInputType.phone,
                    inputFormatters: PhoneUtils.inputFormatters,
                    decoration: const InputDecoration(
                      labelText: AppStrings.leadPhone,
                      hintText: AppStrings.leadPhoneHint,
                      prefixText: '${AppConstants.countryCode} ',
                    ),
                    validator: _phoneError,
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    initialValue: _place,
                    icon: const Icon(Icons.keyboard_arrow_down_rounded),
                    borderRadius: BorderRadius.circular(16),
                    dropdownColor: context.palette.surface,
                    decoration: const InputDecoration(labelText: AppStrings.indoorOrOutdoor),
                    items: const [
                      DropdownMenuItem(value: _unknown, child: Text(AppStrings.notKnown)),
                      DropdownMenuItem(value: _indoor, child: Text(AppStrings.indoor)),
                      DropdownMenuItem(value: _outdoor, child: Text(AppStrings.outdoor)),
                    ],
                    onChanged: (v) => setState(() => _place = v ?? _unknown),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _price,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: AppStrings.leadPrice,
                      prefixText: '${PriceUtils.currency} ',
                    ),
                    validator: _priceError,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _notes,
                    minLines: 3,
                    maxLines: 6,
                    maxLength: 1000,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(labelText: AppStrings.leadNotes, alignLabelWithHint: true),
                  ),
                ],
              ),
            ),
          ),
        ),
        FormFooter.button(
          PrimaryButton(label: AppStrings.save, isLoading: _saving, onPressed: _save),
          leading: error == null ? null : FormError(error),
        ),
      ],
    );
  }
}
