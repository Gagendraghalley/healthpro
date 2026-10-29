import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FunctionException, PostgrestException;

import '../../../core/constants/app_constants.dart';
import '../../../core/constants/dzongkhags.dart';
import '../../../core/location/location_service.dart';
import '../../../core/location/my_position.dart';
import '../../../core/router/route_names.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/email_utils.dart';
import '../../../core/utils/error_messages.dart';
import '../../../core/utils/geo_utils.dart';
import '../../../core/utils/launcher_utils.dart';
import '../../../core/utils/phone_utils.dart';
import '../../../core/utils/price_utils.dart';
import '../../../core/utils/text_utils.dart';
import '../../../shared/models/ground.dart';
import '../../../shared/models/ground_lead.dart';
import '../../../shared/models/venue.dart';
import '../../../shared/widgets/app_sheet.dart';
import '../../../shared/widgets/async_view.dart';
import '../../../shared/widgets/dzongkhag_field.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/form_error.dart';
import '../../../shared/widgets/info_note.dart';
import '../../../shared/widgets/location_problem.dart';
import '../../../shared/widgets/photo_picker.dart';
import '../../../shared/widgets/primary_button.dart';
import '../../../shared/widgets/required_label.dart';
import '../../../shared/widgets/section_header.dart';
import '../../../shared/widgets/sheet_title.dart';
import '../../../shared/widgets/text_dialog.dart';
import '../../admin/data/admin_repository.dart';
import '../../admin/providers/admin_providers.dart';
import '../../profile/providers/profile_providers.dart';
import '../data/venue_application_repository.dart';
import '../data/venue_repository.dart';
import '../providers/venue_providers.dart';
import '../widgets/manager_fields.dart';
import '../widgets/week_timings.dart';

/// Register a venue with its manager (admins), or edit one (its manager,
/// and admins)
/// Purpose: What customers see about a venue, how it takes bookings, and,
/// when it's new, the one person who runs it.
/// Backend: Uploads the cover photo to venue-photos. New: makes (or finds)
/// the manager's account with the create-venue-manager Edge Function, then
/// add_venue saves the venue and its manager together. Editing updates the
/// venues row.
/// Both include the ground's type and price (a grounds row: added with
/// the venue, or the first time they're saved); editing also shows its
/// timings, with the way to set them.
/// Done when: A new venue opens ready for its grounds, and its manager can
/// log in to run it.
class VenueFormScreen extends ConsumerWidget {
  final String? venueId; // null: a new venue
  final String? leadId; // a new venue: filled in from this ground to invite

  const VenueFormScreen({super.key, this.venueId, this.leadId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final venueId = this.venueId;
    final leadId = this.leadId;
    final ownDzongkhag = ref.watch(myProfileProvider).valueOrNull?.dzongkhag;
    return Scaffold(
      appBar: AppBar(title: Text(venueId == null ? AppStrings.addVenue : AppStrings.editVenue)),
      body: SafeArea(
        child: venueId == null
            ? leadId == null
                ? _VenueForm(existing: null, ownDzongkhag: ownDzongkhag)
                : AsyncView(
                    value: ref.watch(groundLeadProvider(leadId)),
                    onRetry: () => ref.invalidate(groundLeadProvider(leadId)),
                    data: (lead) => _VenueForm(existing: null, ownDzongkhag: ownDzongkhag, lead: lead),
                  )
            : AsyncView(
                value: ref.watch(venueDetailsProvider(venueId)),
                onRetry: () => ref.invalidate(venueDetailsProvider(venueId)),
                data: (details) => details == null
                    ? const EmptyState(icon: Icons.stadium_outlined, message: AppStrings.venueNotListed)
                    : _VenueForm(existing: details.venue, ground: details.grounds.firstOrNull),
              ),
      ),
    );
  }
}

/// Register your ground, for the person who runs it, with no account: the
/// same details as Register a ground, sent for an admin to approve
/// (submit_venue_application), with photos of the ground and its place on
/// the map, which the team needs to check it, and the sender's own name,
/// email and phone in place of a manager's: their login is emailed there
/// once it's approved. [onSent] gets the ground's name and that email.
class VenueApplicationForm extends StatelessWidget {
  final void Function(String venue, String email) onSent;

  const VenueApplicationForm({super.key, required this.onSent});

  // While only one dzongkhag is open, a new ground starts there.
  @override
  Widget build(BuildContext context) => _VenueForm(
        existing: null,
        ownDzongkhag: offersAllDzongkhags ? null : dzongkhagChoices.first,
        applying: (onSent: onSent),
      );
}

typedef _Applying = ({void Function(String venue, String email) onSent});

class _VenueForm extends ConsumerStatefulWidget {
  final Venue? existing;
  final Ground? ground; // its type, price and timings, once it has them
  final String? ownDzongkhag; // a new venue starts in the admin's dzongkhag
  final _Applying? applying; // sent for approval, not registered (VenueApplicationForm)
  final GroundLead? lead; // a new venue: what the research found, to start with; marked joined once it's registered

  const _VenueForm({required this.existing, this.ground, this.ownDzongkhag, this.applying, this.lead});

  @override
  ConsumerState<_VenueForm> createState() => _VenueFormState();
}

class _VenueFormState extends ConsumerState<_VenueForm> {
  static const _cancelOptions = [0, 2, 6, 12, 24, 48];
  static const _maxPhotos = 5; // as venue_applications.photo_paths allows

  final _formKey = GlobalKey<FormState>();
  late final _Applying? _applying = widget.applying;
  late final Venue? _venue = widget.existing;
  late final GroundLead? _lead = widget.lead;
  late final _name = TextEditingController(text: _venue?.name ?? _lead?.name);
  late String? _dzongkhag = _venue?.dzongkhag ?? _lead?.dzongkhag ?? widget.ownDzongkhag;
  late final _town = TextEditingController(text: _venue?.town ?? _lead?.town);
  late final _address = TextEditingController(text: _venue?.address ?? _lead?.address);
  late final _phone =
      TextEditingController(text: (_venue?.phone ?? _lead?.phone)?.replaceFirst(AppConstants.countryCode, ''));
  late final _whatsapp =
      TextEditingController(text: _venue?.whatsappNumber?.replaceFirst(AppConstants.countryCode, ''));
  late final _about = TextEditingController(text: _venue?.description);
  late bool _autoConfirm = _venue?.autoConfirm ?? false;
  late int _freeCancelHours = _venue?.freeCancelHours ?? 24;
  late final _policy = TextEditingController(text: _venue?.cancellationPolicy);
  late final _paymentInfo = TextEditingController(text: _venue?.paymentInfo);
  // From a ground to invite: where its research put it, when a link said.
  late GeoPoint? _coordinates = _venue?.coordinates ?? _lead?.mapPlace;
  // Type and price (the grounds row).
  late final Ground? _ground = widget.ground;
  late String _sport = _ground?.sport ?? _lead?.sports.where(Sport.all.contains).firstOrNull ?? Sport.futsal;
  late final _format = TextEditingController(text: _ground?.format);
  late final _surface = TextEditingController(text: _ground?.surface);
  late bool _indoor = _ground?.isIndoor ?? _lead?.isIndoor ?? false;
  late bool _floodlights = _ground?.hasFloodlights ?? true;
  late final _price =
      TextEditingController(text: (_ground?.pricePerHourNu ?? _lead?.pricePerHourNu)?.toString());
  // Usually one price all day; some grounds charge more at night, for the lights.
  late bool _nightPrice = _ground?.eveningPriceNu != null;
  late final _eveningPrice = TextEditingController(text: _ground?.eveningPriceNu?.toString());
  late int _eveningFrom = _ground?.eveningFromHour ?? 18;
  // The manager, when registering a new venue; the sender, when applying.
  // From a ground to invite, its mobile is likely the manager's.
  final _managerName = TextEditingController();
  final _managerEmail = TextEditingController();
  late final _managerPhone = TextEditingController(
      text: switch (_lead?.phone?.replaceFirst(AppConstants.countryCode, '')) {
    final local? when PhoneUtils.isValidMobile(local) => local,
    _ => null,
  });
  // Registering without the manager's email: players see it meanwhile, WhatsApp only.
  bool _showToPlayers = true;
  Uint8List? _cover;
  // The cover picked: how many pixels wide. A small one (often one saved
  // from the web) looks blurry across a computer's screen, which says so.
  int? _coverWidth;
  static const _sharpCoverWidth = 1200;
  // Applying: photos of the ground in place of the cover; the first becomes it.
  final _photos = <Uint8List>[];
  bool _saving = false;
  String? _error;

  /// A field's label, with a red * when applying and it must be filled in
  /// (Register a ground and Edit ground keep their plain labels).
  Widget _label(String text, {bool required = false}) =>
      required && _applying != null ? RequiredLabel(text) : Text(text);

  /// No manager yet (one registered by an admin, or being): its price can
  /// wait for them.
  bool get _priceOptional => _applying == null && !(_venue?.hasManager ?? false);

  /// Shown to players before it has a manager, so it needs its photo and
  /// place on the map, for them to find it (its phone and dzongkhag are needed anyway).
  bool get _shownWithoutManager => switch (_venue) {
        null => _applying == null && _managerEmail.text.trim().isEmpty && _showToPlayers,
        final venue => venue.shownBeforeManager,
      };

  @override
  void initState() {
    super.initState();
    // Its research found it on OpenStreetMap (Mapcarta): where that says,
    // unless the form has a place by the time it answers. Failing leaves the
    // place to set by hand.
    final link = _lead?.osmLink;
    if (_coordinates == null && link != null) {
      ref.read(locationServiceProvider).osmPlace(link).then((place) {
        if (mounted && _coordinates == null && place != null && place.isInBhutan) setState(() => _coordinates = place);
      }, onError: (_) {});
    }
  }

  @override
  void dispose() {
    for (final c in [
      _name, _town, _address, _phone, _whatsapp, _about, _policy, _paymentInfo, //
      _format, _surface, _price, _eveningPrice, _managerName, _managerEmail, _managerPhone,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  static String? _priceError(String? value, {bool optional = false}) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return optional ? null : AppStrings.enterPrice;
    final price = int.tryParse(text);
    return price == null || price < 1 || price > 100000 ? AppStrings.enterPrice : null;
  }

  Future<void> _save() async {
    if (_saving) return;
    if (!_formKey.currentState!.validate()) {
      if (_applying != null) {
        setState(() => _error = AppStrings.fixFieldsMarked);
        revealFirstError(_formKey);
      }
      return;
    }

    final whatsapp = _whatsapp.text.orNull;
    final draft = VenueDraft(
      name: _name.text.trim(),
      dzongkhag: _dzongkhag!,
      town: _town.text.orNull,
      address: _address.text.orNull,
      phone: PhoneUtils.toInternational(_phone.text),
      whatsappNumber: whatsapp == null ? null : PhoneUtils.toInternational(whatsapp),
      description: _about.text.orNull,
      autoConfirm: _autoConfirm,
      freeCancelHours: _freeCancelHours,
      cancellationPolicy: _policy.text.orNull,
      paymentInfo: _paymentInfo.text.orNull,
      coordinates: _coordinates,
    );
    final ground = GroundDraft(
      id: _ground?.id,
      name: draft.name,
      sport: _sport,
      format: _format.text.orNull,
      surface: _surface.text.orNull,
      isIndoor: _indoor,
      hasFloodlights: _floodlights,
      pricePerHourNu: int.tryParse(_price.text.trim()),
      eveningPriceNu: _nightPrice ? int.parse(_eveningPrice.text.trim()) : null,
      eveningFromHour: _eveningFrom,
    );
    setState(() {
      _saving = true;
      _error = null;
    });
    final repo = ref.read(venueRepositoryProvider);
    try {
      if (_applying case final applying?) {
        final email = _managerEmail.text.trim().toLowerCase();
        await ref.read(venueApplicationRepositoryProvider).submit(
              venue: draft,
              ground: ground,
              managerName: _managerName.text.trim(),
              managerEmail: email,
              managerPhone: PhoneUtils.toInternational(_managerPhone.text),
              photos: _photos,
            );
        if (mounted) applying.onSent(draft.name, email);
        return;
      }
      final venue = _venue;
      if (venue == null) {
        final managerName = _managerName.text.trim();
        final managerEmail = _managerEmail.text.trim().toLowerCase();
        final managerPhone = _managerPhone.text.trim().isEmpty ? null : PhoneUtils.toInternational(_managerPhone.text);
        // No email yet: registered without a manager, who is added later.
        final account = managerEmail.isEmpty
            ? null
            : await repo.createManagerAccount(email: managerEmail, fullName: managerName, phone: managerPhone);
        final id = await repo.addVenue(
          draft,
          managerId: account?.userId,
          ground: ground,
          cover: _cover,
          pendingManagerName: managerName.orNull,
          pendingManagerPhone: managerPhone,
          listedBeforeManager: _showToPlayers,
        );
        ref.invalidate(allVenuesProvider);
        ref.invalidate(venuesProvider);
        if (_lead case final lead?) {
          // The ground is registered either way; failing this only leaves
          // the ground to invite unmarked, which an admin can set by hand.
          // Without its manager, it keeps where the team is with it.
          final leads = ref.read(adminRepositoryProvider);
          try {
            account == null ? await leads.linkGroundLead(lead.id, id) : await leads.markGroundLeadJoined(lead.id, id);
          } catch (_) {}
          ref.invalidate(groundLeadsProvider);
          ref.invalidate(groundLeadProvider(lead.id));
        }
        if (!mounted) return;
        final messenger = ScaffoldMessenger.of(context);
        // On to the venue itself, to add its grounds.
        context.pushReplacement(Routes.venueManageFor(id));
        messenger.showSnackBar(SnackBar(
          duration: const Duration(seconds: 8),
          content: Text(account == null
              ? AppStrings.venueRegisteredWithoutManager(draft.name, shown: _showToPlayers)
              : AppStrings.venueRegistered(draft.name, managerName, managerEmail, created: account.created)),
        ));
      } else {
        await repo.updateVenue(venue.id, draft, cover: _cover);
        await repo.saveGround(venue.id, ground);
        ref.invalidate(venuesProvider);
        ref.invalidate(myVenuesProvider);
        ref.invalidate(allVenuesProvider);
        ref.invalidate(venueDetailsProvider(venue.id));
        if (!mounted) return;
        final messenger = ScaffoldMessenger.of(context);
        context.pop();
        messenger.showSnackBar(const SnackBar(content: Text(AppStrings.venueSaved)));
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = switch (e) {
              // Applying: the database says what's missing, that one sent with
              // this email is waiting already, or that many were sent lately.
              PostgrestException(code: '22023' || '23505' || 'KH429', :final message) when _applying != null =>
                message,
              PostgrestException(code: '22023') => AppStrings.managerNotAllowed,
              FunctionException(status: 404) => AppStrings.managerSetupMissing,
              _ => ErrorMessages.from(e),
            });
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isNew = _venue == null;
    final cover = _cover;
    final coverUrl = _venue?.coverUrl;

    return Form(
      key: _formKey,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_lead != null) ...[
              const InfoNote(icon: Icons.travel_explore_outlined, text: AppStrings.fromGroundLead),
              const SizedBox(height: 16),
            ],
            if (_applying != null) ...[
              const InfoNote(icon: Icons.verified_outlined, text: AppStrings.registerGroundIntro),
              const SizedBox(height: 16),
              const RequiredNote(),
              // The team checks the ground from them; the first is its cover.
              FormField<int>(
                validator: (_) => _photos.isEmpty ? AppStrings.addGroundPhotos : null,
                builder: (field) => _GroundPhotos(
                  photos: _photos,
                  max: _maxPhotos,
                  errorText: field.errorText,
                  onAdd: () async {
                    final picked = await pickPhoto(context, large: true); // the first becomes its cover
                    if (picked == null) return;
                    setState(() => _photos.add(picked));
                    _measureCover(_photos.first);
                    _recheck(field);
                  },
                  onRemove: (i) {
                    setState(() => _photos.removeAt(i));
                    _measureCover(_photos.firstOrNull);
                    _recheck(field);
                  },
                ),
              ),
              ..._smallCoverNote(),
            ] else
              FormField<void>(
                // Shown before it has a manager: players find it by its photo.
                validator: (_) =>
                    _shownWithoutManager && _cover == null && _venue?.coverUrl == null ? AppStrings.addPhotoToShow : null,
                builder: (field) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _PhotoCard(
                      title: AppStrings.coverPhoto,
                      hint: AppStrings.coverPhotoHint,
                      icon: Icons.add_a_photo_outlined,
                      preview: cover != null
                          ? Image.memory(cover, fit: BoxFit.cover)
                          : coverUrl != null
                              ? Image.network(coverUrl, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox())
                              : null,
                      onTap: () async {
                        final picked = await pickPhoto(context, large: true); // a cover, on computers too
                        if (picked != null) {
                          setState(() => _cover = picked);
                          _measureCover(picked);
                        }
                        _recheck(field);
                      },
                    ),
                    if (field.errorText case final error?) InlineError(error),
                    ..._smallCoverNote(),
                  ],
                ),
              ),
            const SizedBox(height: 20),
            TextFormField(
              controller: _name,
              maxLength: 80,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(label: _label(AppStrings.venueName, required: true), hintText: AppStrings.venueNameHint),
              validator: (v) => (v?.trim().length ?? 0) < 2 ? AppStrings.enterVenueName : null,
            ),
            const SizedBox(height: 8),
            DzongkhagField(
              initialValue: _dzongkhag,
              required: true,
              markRequired: _applying != null,
              onChanged: (value) => setState(() => _dzongkhag = value),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _town,
              maxLength: 80,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: AppStrings.town),
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: _address,
              maxLength: 200,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: AppStrings.venueAddress, hintText: AppStrings.venueAddressHint),
            ),
            const SizedBox(height: 4),
            FormField<GeoPoint>(
              // Applying: the team needs to see where the ground is; shown
              // before it has a manager: players do, to find it.
              validator: (_) =>
                  (_applying != null || _shownWithoutManager) && _coordinates == null ? AppStrings.putOnMap : null,
              builder: (field) => _MapLocation(
                value: _coordinates,
                required: _applying != null,
                errorText: field.errorText,
                // Admins, often far from the ground: OpenStreetMap by its name.
                findQueries: _applying != null ? null : _findQueries,
                osmLink: _lead?.osmLink,
                onChanged: (place) {
                  setState(() => _coordinates = place);
                  _recheck(field);
                },
              ),
            ),
            const SizedBox(height: 20),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              inputFormatters: PhoneUtils.inputFormatters,
              decoration: InputDecoration(
                label: _label(AppStrings.venuePhone, required: true),
                hintText: AppStrings.mobileHint,
                prefixText: '${AppConstants.countryCode} ',
              ),
              validator: (v) => PhoneUtils.isValidMobile(v ?? '') ? null : AppStrings.invalidMobile,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _whatsapp,
              keyboardType: TextInputType.phone,
              inputFormatters: PhoneUtils.inputFormatters,
              decoration: const InputDecoration(
                labelText: AppStrings.venueWhatsapp,
                hintText: AppStrings.mobileHint,
                prefixText: '${AppConstants.countryCode} ',
              ),
              validator: (v) =>
                  (v ?? '').trim().isEmpty || PhoneUtils.isValidMobile(v!) ? null : AppStrings.invalidMobile,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _about,
              minLines: 3,
              maxLines: 6,
              maxLength: 1000,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: AppStrings.venueAbout,
                hintText: AppStrings.venueAboutHint,
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 20),
            const SectionHeader(AppStrings.typeAndPrice),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: _sport,
              icon: const Icon(Icons.keyboard_arrow_down_rounded),
              borderRadius: BorderRadius.circular(16),
              dropdownColor: context.palette.surface,
              decoration: const InputDecoration(labelText: AppStrings.sport),
              items: [for (final s in Sport.all) DropdownMenuItem(value: s, child: Text(AppStrings.sportLabel(s)))],
              onChanged: (s) => setState(() => _sport = s ?? Sport.futsal),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _format,
              maxLength: 40,
              decoration: const InputDecoration(labelText: AppStrings.groundFormat, hintText: AppStrings.groundFormatHint),
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: _surface,
              maxLength: 40,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: AppStrings.groundSurface, hintText: AppStrings.groundSurfaceHint),
            ),
            const SizedBox(height: 8),
            Card(
              child: Column(
                children: [
                  SwitchListTile(
                    title: const Text(AppStrings.indoorLabel),
                    value: _indoor,
                    onChanged: (on) => setState(() => _indoor = on),
                  ),
                  const Divider(indent: 16, endIndent: 16),
                  SwitchListTile(
                    title: const Text(AppStrings.floodlightsLabel),
                    value: _floodlights,
                    onChanged: (on) => setState(() => _floodlights = on),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            TextFormField(
              controller: _price,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                label: _label(AppStrings.pricePerHour, required: true),
                prefixText: '${PriceUtils.currency} ',
                helperText: _priceOptional ? AppStrings.priceLaterHint : null,
                helperMaxLines: 2,
              ),
              validator: (v) => _priceError(v, optional: _priceOptional),
            ),
            const SizedBox(height: 8),
            Card(
              child: SwitchListTile(
                title: const Text(AppStrings.nightPriceLabel),
                subtitle: const Text(AppStrings.nightPriceHint),
                value: _nightPrice,
                onChanged: (on) => setState(() => _nightPrice = on),
              ),
            ),
            if (_nightPrice) ...[
              const SizedBox(height: 16),
              TextFormField(
                controller: _eveningPrice,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  label: _label(AppStrings.eveningPrice, required: true),
                  prefixText: '${PriceUtils.currency} ',
                ),
                validator: _priceError,
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<int>(
                initialValue: _eveningFrom,
                icon: const Icon(Icons.keyboard_arrow_down_rounded),
                borderRadius: BorderRadius.circular(16),
                dropdownColor: context.palette.surface,
                menuMaxHeight: 400,
                decoration: const InputDecoration(labelText: AppStrings.eveningFrom),
                items: [
                  for (var h = 12; h <= 23; h++) DropdownMenuItem(value: h, child: Text(AppStrings.hourLabel(h))),
                ],
                onChanged: (h) => setState(() => _eveningFrom = h ?? 18),
              ),
            ],
            // Timings once it has a price (set_ground_time_slots needs one).
            if ((_venue, _ground) case (final venue?, final ground?) when ground.pricePerHourNu != null) ...[
              const SizedBox(height: 20),
              _Timings(venueId: venue.id, ground: ground),
            ],
            const SizedBox(height: 20),
            const SectionHeader(AppStrings.bookings),
            const SizedBox(height: 8),
            Card(
              child: SwitchListTile(
                title: const Text(AppStrings.autoConfirm),
                subtitle: const Text(AppStrings.autoConfirmHint),
                value: _autoConfirm,
                onChanged: (value) => setState(() => _autoConfirm = value),
              ),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<int>(
              initialValue: _cancelOptions.contains(_freeCancelHours) ? _freeCancelHours : 24,
              isExpanded: true, // long choices shorten instead of running off the screen
              icon: const Icon(Icons.keyboard_arrow_down_rounded),
              borderRadius: BorderRadius.circular(16),
              dropdownColor: context.palette.surface,
              decoration: const InputDecoration(labelText: AppStrings.freeCancellation),
              items: [
                for (final hours in _cancelOptions)
                  DropdownMenuItem(value: hours, child: Text(AppStrings.freeCancelOption(hours))),
              ],
              onChanged: (hours) => setState(() => _freeCancelHours = hours ?? 24),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _policy,
              maxLength: 500,
              maxLines: 3,
              minLines: 1,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: AppStrings.cancellationRules,
                hintText: AppStrings.cancellationRulesHint,
              ),
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: _paymentInfo,
              maxLength: 300,
              maxLines: 3,
              minLines: 1,
              decoration: const InputDecoration(labelText: AppStrings.paymentInfo, hintText: AppStrings.paymentInfoHint),
            ),
            if (_applying != null) ...[
              // They will run it: their name, and where their login is emailed.
              const SizedBox(height: 20),
              const SectionHeader(AppStrings.aboutYou),
              const SizedBox(height: 10),
              const InfoNote(icon: Icons.key_outlined, text: AppStrings.aboutYouHint),
              const SizedBox(height: 16),
              TextFormField(
                controller: _managerName,
                maxLength: 100,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(label: _label(AppStrings.yourName, required: true)),
                validator: (v) => (v?.trim() ?? '').isEmpty ? AppStrings.enterYourName : null,
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _managerEmail,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                decoration: InputDecoration(label: _label(AppStrings.yourEmail, required: true)),
                validator: (v) => EmailUtils.isValid(v ?? '') ? null : AppStrings.invalidEmail,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _managerPhone,
                keyboardType: TextInputType.phone,
                inputFormatters: PhoneUtils.inputFormatters,
                decoration: InputDecoration(
                  label: _label(AppStrings.yourMobile, required: true),
                  hintText: AppStrings.mobileHint,
                  prefixText: '${AppConstants.countryCode} ',
                ),
                validator: (v) => PhoneUtils.isValidMobile(v ?? '') ? null : AppStrings.invalidMobile,
              ),
            ] else if (isNew) ...[
              const SizedBox(height: 20),
              const SectionHeader(AppStrings.groundManager),
              const SizedBox(height: 10),
              ManagerFields(name: _managerName, email: _managerEmail, phone: _managerPhone, emailLater: true),
              // Without the email: whether players see it meanwhile.
              ValueListenableBuilder(
                valueListenable: _managerEmail,
                builder: (context, email, _) => email.text.trim().isNotEmpty
                    ? const SizedBox.shrink()
                    : Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Card(
                          child: SwitchListTile(
                            title: const Text(AppStrings.showToPlayersNow),
                            subtitle: Text(_showToPlayers
                                ? '${AppStrings.shownBeforeManagerHint} ${AppStrings.showNeedsPhotoAndMap}'
                                : AppStrings.hiddenBeforeManagerHint),
                            value: _showToPlayers,
                            onChanged: (on) => setState(() => _showToPlayers = on),
                          ),
                        ),
                      ),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              FormError(_error!),
            ],
            const SizedBox(height: 24),
            PrimaryButton(
              label: _applying != null
                  ? AppStrings.sendForApproval
                  : isNew
                      ? AppStrings.registerVenue
                      : AppStrings.save,
              isLoading: _saving,
              onPressed: _save,
            ),
          ],
        ),
      ),
    );
  }

  /// After a change, a field showing what's wrong checks itself again, so
  /// the message goes once it's put right.
  void _recheck(FormFieldState<Object?> field) {
    if (field.hasError) field.validate();
  }

  /// Notes how wide [photo], the cover, is (null: none now). One that can't
  /// be read is left unsaid: the upload says if it's no good.
  Future<void> _measureCover(Uint8List? photo) async {
    if (photo == null) {
      setState(() => _coverWidth = null);
      return;
    }
    try {
      final image = await decodeImageFromList(photo);
      final width = image.width;
      image.dispose();
      if (mounted) setState(() => _coverWidth = width);
    } catch (_) {}
  }

  /// Under the photos: the cover is too small to look sharp on a computer.
  List<Widget> _smallCoverNote() => switch (_coverWidth) {
        final width? when width < _sharpCoverWidth => [
            const SizedBox(height: 10),
            InfoNote(icon: Icons.photo_size_select_large_rounded, text: AppStrings.smallCoverPhoto(width)),
          ],
        _ => const [],
      };

  /// What to look the ground up by on the map, in turn until one finds it:
  /// its name as typed, without a short form in brackets ('Babesa Futsal
  /// Ground (BFG)'), with its dzongkhag; the name alone; and the part
  /// before an '&' or a dash ('Debsi Futsal & Bubbles' is 'Debsi Futsal' on
  /// the map), with its dzongkhag. None until it has a name.
  List<String> _findQueries() {
    final name = _name.text.replaceAll(RegExp(r'\s*\([^)]*\)'), '').trim();
    if (name.length < 2) return const [];
    final short = name.split(RegExp(r'\s+[&–—-]\s+|\s*\|\s*')).first.trim();
    String inDzongkhag(String n) => [n, if (_dzongkhag case final dzongkhag?) dzongkhag].join(', ');
    return {inDzongkhag(name), name, if (short.length >= 2) inDzongkhag(short)}.toList();
  }
}

/// Photos of the ground sent for approval: those added so far, the first
/// marked as the cover, each with a way to take it off; then 'Add a photo'
/// until there are [max]. [errorText]: none added yet.
class _GroundPhotos extends StatelessWidget {
  final List<Uint8List> photos;
  final int max;
  final String? errorText;
  final VoidCallback onAdd;
  final ValueChanged<int> onRemove;

  const _GroundPhotos({
    required this.photos,
    required this.max,
    required this.errorText,
    required this.onAdd,
    required this.onRemove,
  });

  static const _size = 96.0;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final errorText = this.errorText;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeader(AppStrings.groundPhotos, required: true),
        const SizedBox(height: 6),
        Text(AppStrings.groundPhotosHint(max), style: TextStyle(color: p.muted)),
        const SizedBox(height: 12),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final (i, photo) in photos.indexed)
              SizedBox.square(
                dimension: _size,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ClipRRect(borderRadius: BorderRadius.circular(14), child: Image.memory(photo, fit: BoxFit.cover)),
                    if (i == 0)
                      Positioned(
                        left: 6,
                        bottom: 6,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(color: p.gold, borderRadius: BorderRadius.circular(Radii.sm)),
                          // Dark ink on gold in both modes.
                          child: Text(
                            AppStrings.coverLabel,
                            style: TextStyle(color: AppPalette.light.ink, fontWeight: FontWeight.w700, fontSize: 12),
                          ),
                        ),
                      ),
                    Positioned(
                      top: 2,
                      right: 2,
                      child: IconButton.filledTonal(
                        tooltip: AppStrings.removePhoto,
                        visualDensity: VisualDensity.compact,
                        iconSize: 18,
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => onRemove(i),
                      ),
                    ),
                  ],
                ),
              ),
            if (photos.length < max)
              SizedBox.square(
                dimension: _size,
                child: Material(
                  color: p.brandTint,
                  borderRadius: BorderRadius.circular(14),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: onAdd,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.add_a_photo_outlined, color: p.brand),
                        const SizedBox(height: 6),
                        Text(
                          AppStrings.addGroundPhoto,
                          textAlign: TextAlign.center,
                          style: TextStyle(color: p.onBrandTint, fontSize: 13, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
        if (errorText != null) InlineError(errorText),
      ],
    );
  }
}

/// The ground's timings, and 'Set timings'. They save on their own screen,
/// not with this form.
class _Timings extends StatelessWidget {
  final String venueId;
  final Ground ground;

  const _Timings({required this.venueId, required this.ground});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeader(AppStrings.timings),
        const SizedBox(height: 10),
        if (ground.slots.isEmpty)
          const InfoNote(icon: Icons.schedule_rounded, text: AppStrings.noTimingsYet)
        else
          WeekTimings(ground: ground),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          icon: const Icon(Icons.schedule_rounded),
          label: const Text(AppStrings.setTimings),
          onPressed: () => context.push(Routes.venueTimingsFor(venueId)),
        ),
      ],
    );
  }
}

/// Where the ground is on the map, for customers' distances and directions:
/// from the phone's location while standing at the ground, or a pasted
/// Google Maps link. Saved with the form. [required] when applying, with
/// [errorText] while it's missing. [findQueries] (admins): what to look it
/// up by, to choose it from what OpenStreetMap knows ('Find it on the
/// map'), with its research's OpenStreetMap page ([osmLink]) first.
class _MapLocation extends ConsumerStatefulWidget {
  final GeoPoint? value;
  final ValueChanged<GeoPoint?> onChanged;
  final bool required;
  final String? errorText;
  final List<String> Function()? findQueries;
  final String? osmLink;

  const _MapLocation({
    required this.value,
    required this.onChanged,
    this.required = false,
    this.errorText,
    this.findQueries,
    this.osmLink,
  });

  @override
  ConsumerState<_MapLocation> createState() => _MapLocationState();
}

class _MapLocationState extends ConsumerState<_MapLocation> {
  bool _locating = false;
  bool _readingLink = false;
  bool _finding = false;

  void _say(String message) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));

  void _use(GeoPoint place) {
    if (place.isInBhutan) {
      widget.onChanged(place);
    } else {
      _say(AppStrings.notInBhutan);
    }
  }

  Future<void> _useMyLocation() async {
    final service = ref.read(locationServiceProvider);
    setState(() => _locating = true);
    try {
      final here = await service.current(precise: true);
      // The app may use the location now: distances to grounds can show too.
      ref.invalidate(myPositionProvider);
      if (mounted) _use(here);
    } on LocationUnavailable catch (e) {
      if (mounted) showLocationProblem(context, service, e.problem);
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _pasteLink() async {
    final text = await showTextDialog(
      context,
      title: AppStrings.mapsLinkTitle,
      hint: AppStrings.mapsLinkHint,
      confirmLabel: AppStrings.useLink,
      requiredMessage: AppStrings.pasteLinkFirst,
      maxLength: 2000,
    );
    if (text == null || text.isEmpty || !mounted) return;
    // A browser can't follow a short link: Google doesn't let a page read where it leads.
    if (kIsWeb && MapsLink.parse(text) == null && MapsLink.isShortLink(text)) {
      _say(AppStrings.shortLinkOnComputer);
      return;
    }
    setState(() => _readingLink = true);
    try {
      final place = await ref.read(locationServiceProvider).resolveMapsLink(text);
      if (!mounted) return;
      if (place == null) {
        _say(AppStrings.mapsLinkNoPlace);
      } else {
        _use(place);
      }
    } catch (e) {
      if (mounted) _say(ErrorMessages.from(e));
    } finally {
      if (mounted) setState(() => _readingLink = false);
    }
  }

  /// The places OpenStreetMap has for the ground, to choose one: its
  /// research's page first, then those the first of [findQueries] that
  /// finds any finds.
  Future<void> _find(List<String> Function() findQueries) async {
    final queries = findQueries();
    if (queries.isEmpty) {
      _say(AppStrings.nameGroundFirst);
      return;
    }
    final service = ref.read(locationServiceProvider);
    setState(() => _finding = true);
    final List<FoundPlace> places;
    try {
      final fromResearch = switch (widget.osmLink) {
        final link? => await service.osmPlace(link).catchError((_) => null),
        null => null,
      };
      var found = const <FoundPlace>[];
      for (final query in queries) {
        found = await service.searchPlaces(query);
        if (found.isNotEmpty) break;
      }
      places = [
        if (fromResearch != null) (name: AppStrings.fromGroundLeadPlace, address: fromResearch.label, place: fromResearch),
        ...found,
      ].where((p) => p.place.isInBhutan).toList();
    } catch (e) {
      if (mounted) _say(ErrorMessages.from(e));
      return;
    } finally {
      if (mounted) setState(() => _finding = false);
    }
    if (!mounted) return;
    if (places.isEmpty) {
      _say(AppStrings.notFoundOnMap);
      return;
    }
    final chosen = await showAppSheet<GeoPoint>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _FoundPlaces(places: places),
    );
    if (chosen != null && mounted) _use(chosen);
  }

  @override
  Widget build(BuildContext context) {
    final place = widget.value;
    final busy = _locating || _readingLink || _finding;
    final findQueries = widget.findQueries;
    const spinner = SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        widget.required
            ? const SectionHeader(AppStrings.mapLocationNeeded, required: true)
            : const SectionHeader(AppStrings.mapLocation),
        const SizedBox(height: 8),
        // On a computer, Google Maps copies a place's coordinates with a right-click.
        const InfoNote(
            icon: Icons.near_me_outlined, text: kIsWeb ? AppStrings.mapLocationHintComputer : AppStrings.mapLocationHint),
        const SizedBox(height: 10),
        Card(
          child: ListTile(
            leading: Icon(
              place == null ? Icons.location_off_outlined : Icons.location_on_rounded,
              color: place == null ? context.palette.muted : context.palette.success,
            ),
            title: Text(place == null ? AppStrings.notOnMapYet : AppStrings.onTheMap),
            subtitle: place == null ? null : Text(place.label),
            trailing: place == null
                ? null
                : IconButton(
                    tooltip: AppStrings.removeFromMap,
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => widget.onChanged(null),
                  ),
          ),
        ),
        if (widget.errorText case final error?) InlineError(error),
        if (place != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              icon: const Icon(Icons.map_outlined),
              label: const Text(AppStrings.checkOnMap),
              onPressed: () => LauncherUtils.showOnMap(place),
            ),
          ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          icon: _locating ? spinner : const Icon(Icons.my_location_rounded),
          label: const Text(AppStrings.useMyLocation),
          onPressed: busy ? null : _useMyLocation,
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          icon: _readingLink ? spinner : const Icon(Icons.link_rounded),
          label: const Text(AppStrings.pasteMapsLink),
          onPressed: busy ? null : _pasteLink,
        ),
        if (findQueries != null) ...[
          const SizedBox(height: 10),
          OutlinedButton.icon(
            icon: _finding ? spinner : const Icon(Icons.travel_explore_outlined),
            label: const Text(AppStrings.findOnMap),
            onPressed: busy ? null : () => _find(findQueries),
          ),
        ],
      ],
    );
  }
}

/// The places found for 'Find it on the map', each with a way to check it on
/// Google Maps first; tapping one closes the sheet with its place.
class _FoundPlaces extends StatelessWidget {
  final List<FoundPlace> places;

  const _FoundPlaces({required this.places});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(padding: EdgeInsets.symmetric(horizontal: 8), child: SheetTitle(AppStrings.placesFound)),
          const SizedBox(height: 4),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 8),
            child: InfoNote(icon: Icons.map_outlined, text: AppStrings.placesFoundHint),
          ),
          const SizedBox(height: 8),
          for (final p in places)
            ListTile(
              leading: const Icon(Icons.location_on_outlined),
              title: Text(p.name),
              subtitle: Text(p.address, maxLines: 2, overflow: TextOverflow.ellipsis),
              trailing: IconButton(
                tooltip: AppStrings.checkOnMap,
                icon: const Icon(Icons.open_in_new_rounded),
                onPressed: () => LauncherUtils.showOnMap(p.place),
              ),
              onTap: () => Navigator.of(context).pop(p.place),
            ),
        ],
      ),
    );
  }
}

/// A photo to add: its preview once there is one, and what it's for.
class _PhotoCard extends StatelessWidget {
  final String title;
  final String hint;
  final IconData icon;
  final Widget? preview;
  final VoidCallback onTap;

  const _PhotoCard({
    required this.title,
    required this.hint,
    required this.icon,
    required this.preview,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.all(12),
        leading: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: SizedBox.square(
            dimension: 56,
            child: preview ?? ColoredBox(color: context.palette.brandTint, child: Icon(icon, color: context.palette.brand)),
          ),
        ),
        title: Text(title),
        subtitle: Text(hint),
        onTap: onTap,
      ),
    );
  }
}
