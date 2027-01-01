import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart' show LatLng;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../access/access.dart';
import '../auth/auth_repository.dart';
import '../module/module_providers.dart';
import '../module/health_pro_module.dart';
import '../org_plans/organisation_plans.dart';
import '../org_plans/venue_plan_screen.dart' show PlanOptionCard;
import '../router/core_routes.dart';
import '../shell/app_shell.dart';
import '../theme/brand.dart';
import '../utils/validators.dart';
import '../widgets/app_dialog.dart';
import '../widgets/app_page.dart';
import '../widgets/common.dart';
import '../widgets/data_grid.dart';
import '../widgets/feedback.dart';
import '../widgets/form_fields.dart';
import '../widgets/loader.dart';
import '../widgets/motion.dart';
import '../widgets/responsive.dart';
import '../widgets/shortcuts.dart';
import 'venue.dart';
import 'venue_repository.dart';
import 'venue_type.dart';
import 'venue_widgets.dart';
import 'opening_hours.dart';
import 'venue_map.dart';
import 'venue_profile_fields.dart';
import 'venue_profile_widgets.dart';

/// The organisation types someone can register now: in use, run by one of
/// [modules] (the enabled ones), in the team's order.
List<VenueType> registrableTypes(List<VenueType> types, List<HealthProModule> modules) => [
      for (final t in types)
        if (t.isActive && modules.any((m) => m.key == t.moduleKey || m.servesVenueType(t.key))) t,
    ];

/// 'Register your organisation': the types in the Service types master
/// that the enabled modules run (a gym, a pool, a wellness centre...), as a
/// grid of cards under a short header and what happens after registering.
class RegisterVenueScreen extends ConsumerWidget {
  /// The plan chosen on the Welcome page, carried to the form.
  final String? planId;

  const RegisterVenueScreen({super.key, this.planId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final signedIn = ref.watch(currentUserIdProvider) != null;
    // Opened from a link or the Welcome page there's no page under it in the
    // frame: Back goes where they came from, else to their start. A signed-in
    // phone keeps the menu button when there's nothing to go back to.
    final canGoBack = context.canPop();
    final menu = AppShellScope.maybeOf(context)?.openMenu != null;
    return AppPage(
      title: 'Register your organisation',
      leading: menu && !canGoBack
          ? null
          : IconButton(
              tooltip: 'Back',
              icon: const BackButtonIcon(),
              onPressed: () => canGoBack ? context.pop() : context.go(CoreRoutes.root),
            ),
      body: AsyncValueView<List<HealthProModule>>(
        value: ref.watch(enabledModulesProvider),
        onRetry: () => ref.invalidate(appModulesProvider),
        data: (modules) => AsyncValueView<List<VenueType>>(
          value: ref.watch(venueTypesProvider),
          onRetry: () => ref.invalidate(venueTypesProvider),
          data: (types) {
            final kinds = registrableTypes(types, modules);
            return ListView(
              padding: pagePadding(context, top: 20, bottom: 40),
              children: [
                Text(
                  'What kind of organisation do you run?',
                  style: context.text.headlineSmall?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.3),
                ),
                const SizedBox(height: 6),
                Text(
                  'Choose the one that fits best. You add its details on the next step.',
                  style: context.text.bodyLarge?.copyWith(color: context.brand.muted),
                ),
                const SizedBox(height: 18),
                const _RegisterSteps(),
                const SizedBox(height: 28),
                if (kinds.isEmpty)
                  const EmptyState(icon: Icons.storefront_rounded, title: 'Registration opens soon')
                else ...[
                  Text(
                    '${kinds.length} ${kinds.length == 1 ? 'type' : 'types'} of organisation',
                    style: context.text.titleSmall?.copyWith(color: context.brand.muted, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 12),
                  ResponsiveGrid(
                    minItemWidth: 340,
                    maxColumns: 4,
                    spacing: 14,
                    runSpacing: 14,
                    children: [
                      for (final kind in kinds)
                        _KindCard(
                          kind: kind,
                          onTap: () {
                            final form = CoreRoutes.registerVenueFor(kind.key, plan: planId);
                            context.push(signedIn ? form : CoreRoutes.signInFor(form));
                          },
                        ),
                    ],
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

/// What happens after registering, in three short points in one soft band.
class _RegisterSteps extends StatelessWidget {
  const _RegisterSteps();

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final tint = context.colors.primary;
    Widget point(IconData icon, String text) => Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(color: tint.withValues(alpha: 0.12), shape: BoxShape.circle),
              child: Icon(icon, size: 16, color: brand.accentText),
            ),
            const SizedBox(width: 10),
            Flexible(child: Text(text, style: context.text.bodyMedium?.copyWith(color: brand.body))),
          ],
        );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      decoration: BoxDecoration(
        color: tint.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: brand.pick(LightColors.border, brand.glassBorder)),
      ),
      // Three equal columns on a computer, one under another on a phone.
      child: LayoutBuilder(builder: (context, constraints) {
        final points = [
          point(Icons.verified_user_outlined, 'Checked by the Health Pro team before it goes live'),
          point(Icons.add_photo_alternate_outlined, 'Add photos and prices while you wait'),
          point(Icons.group_outlined, 'Members join with the Health Pro account they already have'),
        ];
        if (constraints.maxWidth < 720) {
          return Column(children: [for (final (i, p) in points.indexed) ...[if (i > 0) const SizedBox(height: 12), p]]);
        }
        return Row(children: [for (final (i, p) in points.indexed) ...[if (i > 0) const SizedBox(width: 24), Expanded(child: p)]]);
      }),
    );
  }
}

/// One type to register: its 3D picture on its own colour, name, what it
/// covers, and an arrow that fills in on hover.
class _KindCard extends StatefulWidget {
  final VenueType kind;
  final VoidCallback onTap;

  const _KindCard({required this.kind, required this.onTap});

  @override
  State<_KindCard> createState() => _KindCardState();
}

class _KindCardState extends State<_KindCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final kind = widget.kind;
    final accent = kind.colorOr(context.colors.primary);
    final onAccent = ThemeData.estimateBrightnessForColor(accent) == Brightness.dark ? Colors.white : Colors.black87;
    final still = reduceMotion(context);
    final speed = still ? Duration.zero : Motion.hover;
    final lift = _hover && !still;
    final radius = BorderRadius.circular(16);
    final line = brand.pick(LightColors.border, brand.glassBorder);
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: speed,
        curve: Motion.ease,
        transform: Matrix4.translationValues(0, lift ? -2 : 0, 0),
        decoration: BoxDecoration(
          color: brand.card,
          borderRadius: radius,
          border: Border.all(color: _hover ? accent.withValues(alpha: 0.6) : line),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: lift ? 0.08 : 0.03),
              blurRadius: lift ? 20 : 8,
              offset: Offset(0, lift ? 8 : 2),
            ),
          ],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: radius,
            onTap: widget.onTap,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Container(
                    width: 56,
                    height: 56,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: accent.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(14)),
                    child: Image.asset(
                      kind.artAsset,
                      package: 'health_pro_core',
                      width: 36,
                      height: 36,
                      filterQuality: FilterQuality.medium,
                      excludeFromSemantics: true,
                      errorBuilder: (_, __, ___) => Icon(kind.iconData, color: accent),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          kind.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        if (kind.description case final about? when about.trim().isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(
                            about,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.bodyMedium?.copyWith(color: brand.muted, height: 1.35),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  AnimatedContainer(
                    duration: speed,
                    curve: Motion.ease,
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(color: _hover ? accent : accent.withValues(alpha: 0.10), shape: BoxShape.circle),
                    child: Icon(Icons.arrow_forward_rounded, size: 18, color: _hover ? onAccent : accent),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Registers a venue of [type], or edits venue [venueId] (and its photos).
class VenueFormScreen extends ConsumerStatefulWidget {
  final String? type;
  final String? venueId;

  /// Registering: the plan chosen already (from the Welcome page).
  final String? planId;

  const VenueFormScreen({super.key, this.type, this.venueId, this.planId}) : assert(type != null || venueId != null);

  @override
  ConsumerState<VenueFormScreen> createState() => _VenueFormScreenState();
}

class _VenueFormScreenState extends ConsumerState<VenueFormScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _description = TextEditingController();
  final _town = TextEditingController();
  final _address = TextEditingController();
  final _phone = TextEditingController();
  final _whatsapp = TextEditingController();
  final _paymentInfo = TextEditingController();
  final _cancellation = TextEditingController();
  final _email = TextEditingController();
  final _contactPerson = TextEditingController();
  String? _dzongkhag;
  LatLng? _location;
  OpeningHours? _hours;
  List<String> _facilities = const [];
  List<String> _videos = const [];
  late String? _plan = widget.planId;

  /// Shown once they try to send it without a plan.
  bool _planMissing = false;
  bool _filled = false;
  bool _busy = false;

  bool get _editing => widget.venueId != null;

  @override
  void dispose() {
    for (final c in [_name, _description, _town, _address, _phone, _whatsapp, _paymentInfo, _cancellation, _email, _contactPerson]) {
      c.dispose();
    }
    super.dispose();
  }

  void _fill(Venue v) {
    if (_filled) return;
    _filled = true;
    _name.text = v.name;
    _description.text = v.description ?? '';
    _town.text = v.town ?? '';
    _address.text = v.address ?? '';
    _phone.text = v.phone ?? '';
    _whatsapp.text = v.whatsapp ?? '';
    _paymentInfo.text = v.paymentInfo ?? '';
    _cancellation.text = v.cancellationPolicy ?? '';
    _email.text = v.email ?? '';
    _contactPerson.text = v.contactPerson ?? '';
    _dzongkhag = v.dzongkhag;
    _location = v.hasLocation ? LatLng(v.latitude!, v.longitude!) : null;
    _hours = v.openingHours;
    _facilities = v.facilities;
    _videos = v.videos;
  }

  VenueDraft _draft(String type) => VenueDraft(
        type: type,
        name: _name.text,
        description: _description.text,
        dzongkhag: _dzongkhag!,
        town: _town.text,
        address: _address.text,
        phone: Validators.normalizePhone(_phone.text),
        whatsapp: _whatsapp.text.trim().isEmpty ? null : Validators.normalizePhone(_whatsapp.text),
        paymentInfo: _paymentInfo.text,
        cancellationPolicy: _cancellation.text,
        email: _email.text,
        contactPerson: _contactPerson.text,
        latitude: _location?.latitude,
        longitude: _location?.longitude,
        openingHours: _hours,
        facilities: _facilities,
        videos: _videos,
        planId: _editing ? null : _plan,
      );

  Future<void> _submit(String type) async {
    final plans = _editing ? const <OrganisationPlan>[] : ref.read(shownOrganisationPlansProvider).valueOrNull ?? const [];
    // A plan chosen once that's no longer offered is chosen again.
    if (_plan != null && plans.isNotEmpty && !plans.any((p) => p.id == _plan)) _plan = null;
    setState(() => _planMissing = plans.isNotEmpty && _plan == null);
    if (!_form.currentState!.validate()) return;
    if (_planMissing) {
      showFeedback(context, 'Choose your Health Pro plan.', problem: true);
      return;
    }
    if (!OpeningHoursEditor.valid(_hours)) {
      showFeedback(context, 'Check the opening hours: one closes before it opens.', problem: true);
      return;
    }
    setState(() => _busy = true);
    final repo = ref.read(venueRepositoryProvider);
    String? newId;
    final ok = await runAction(
      context,
      () async {
        if (_editing) {
          await repo.update(widget.venueId!, _draft(type));
        } else {
          newId = await repo.register(_draft(type));
        }
      },
      success: _editing ? 'Saved' : 'Sent to the Health Pro team for verification',
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) return;
    ref.invalidate(myVenuesProvider);
    if (_editing) {
      ref.invalidate(venueProvider(widget.venueId!));
      context.pop();
    } else {
      context.go(CoreRoutes.venueManageFor(newId!));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_editing) return _page(context, type: widget.type!, venue: null);
    return AsyncValueView<VenueAccess?>(
      value: ref.watch(venueAccessProvider(widget.venueId!)),
      data: (access) {
        if (access == null || !access.can(VenuePermission.edit)) {
          return const AppPage(
            title: 'Edit organisation',
            body: EmptyState(icon: Icons.lock_outline_rounded, title: "Your role here can't edit this organisation"),
          );
        }
        _fill(access.venue);
        return _page(context, type: access.venue.type, venue: access.venue);
      },
    );
  }

  Widget _page(BuildContext context, {required String type, required Venue? venue}) {
    final modules = ref.watch(enabledModulesProvider).valueOrNull ?? const <HealthProModule>[];
    final kind = [for (final m in modules) ...m.venueKinds].where((k) => k.key == type).firstOrNull;
    final master = venueTypeOf(ref.watch(venueTypesProvider).valueOrNull ?? const [], type);
    final label = (master?.name ?? kind?.label)?.toLowerCase() ?? 'organisation';
    final suggestions = master != null && master.facilities.isNotEmpty ? master.facilities : kind?.facilities ?? const <String>[];
    return AppPage(
      title: _editing ? 'Edit $label' : 'Register your $label',
      body: Form(
        key: _form,
        child: ListView(
          padding: pagePadding(context),
          children: [
            if (venue != null) ...[
              _PhotoEditor(venue: venue),
              const SizedBox(height: 20),
              _PromoVideoEditor(venue: venue),
              const SizedBox(height: 20),
            ],
            TextFormField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(labelText: 'Name of the $label *'),
              validator: (v) => (v ?? '').trim().length < 2 ? 'Enter the name' : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _description,
              maxLines: 4,
              minLines: 2,
              maxLength: 2000,
              decoration: const InputDecoration(labelText: 'About it', hintText: 'Equipment, classes, what makes it special...'),
            ),
            const SizedBox(height: 6),
            DzongkhagField(value: _dzongkhag, onChanged: (v) => setState(() => _dzongkhag = v)),
            const SizedBox(height: 14),
            TextFormField(controller: _town, decoration: const InputDecoration(labelText: 'Town or area')),
            const SizedBox(height: 14),
            TextFormField(controller: _address, decoration: const InputDecoration(labelText: 'Address or landmark')),
            const SectionTitle('On the map'),
            LocationPicker(value: _location, onChanged: (v) => setState(() => _location = v)),
            const SectionTitle('Contact'),
            TextFormField(
              controller: _contactPerson,
              textCapitalization: TextCapitalization.words,
              maxLength: 100,
              decoration: const InputDecoration(labelText: 'Contact person', hintText: 'Who people ask for', counterText: ''),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Phone number *'),
              validator: (v) => Validators.phone(v, required: true),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _whatsapp,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'WhatsApp number'),
              validator: Validators.phone,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'Email'),
              validator: (v) => (v ?? '').trim().isEmpty ? null : Validators.email(v),
            ),
            const SectionTitle('Opening hours'),
            OpeningHoursEditor(value: _hours, onChanged: (v) => setState(() => _hours = v)),
            const SectionTitle('Facilities'),
            FacilitiesEditor(
              value: _facilities,
              suggestions: suggestions,
              onChanged: (v) => setState(() => _facilities = v),
            ),
            const SectionTitle('Videos'),
            VideoLinksEditor(value: _videos, onChanged: (v) => setState(() => _videos = v)),
            const SectionTitle('Payments and policy'),
            TextFormField(
              controller: _paymentInfo,
              maxLines: 2,
              maxLength: 500,
              decoration: const InputDecoration(
                labelText: 'How to pay',
                hintText: 'e.g. bank account 200xxxxxx (Pema Wangmo), or cash at the front desk',
              ),
            ),
            const SizedBox(height: 6),
            TextFormField(
              controller: _cancellation,
              maxLines: 3,
              maxLength: 1000,
              decoration: const InputDecoration(labelText: 'Cancellation and refund policy'),
            ),
            if (!_editing) ..._planStep(context),
            const SizedBox(height: 16),
            SubmitButton(_editing ? 'Save' : 'Send for verification', onPressed: _busy ? null : () => _submit(type)),
          ],
        ),
      ),
    );
  }

  /// Registering: choose one of the plans Health Pro offers (when it offers
  /// any). The organisation goes on it from today; the team sends invoices.
  List<Widget> _planStep(BuildContext context) {
    final brand = context.brand;
    final plans = ref.watch(shownOrganisationPlansProvider).valueOrNull ?? const <OrganisationPlan>[];
    if (plans.isEmpty) return const [];
    return [
      const SectionTitle('Your Health Pro plan'),
      Text(
        'What Health Pro costs your organisation. The Health Pro team sends your invoices, and you are reminded before '
        'it runs out. To change it later, ask the team.',
        style: TextStyle(color: brand.muted, height: 1.4),
      ),
      const SizedBox(height: 12),
      for (final plan in plans)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: PlanOptionCard(
            plan: plan,
            selected: _plan == plan.id,
            onTap: _busy
                ? null
                : () => setState(() {
                      _plan = plan.id;
                      _planMissing = false;
                    }),
          ),
        ),
      if (_planMissing)
        Text('Choose your plan', style: TextStyle(color: brand.danger, fontSize: 12.5, fontWeight: FontWeight.w600)),
    ];
  }
}

class _PhotoEditor extends ConsumerStatefulWidget {
  final Venue venue;

  const _PhotoEditor({required this.venue});

  @override
  ConsumerState<_PhotoEditor> createState() => _PhotoEditorState();
}

class _PhotoEditorState extends ConsumerState<_PhotoEditor> {
  static const maxPhotos = 30;
  late List<String> _photos = [...widget.venue.photos];
  bool _busy = false;

  Future<void> _add() async {
    final photo = await pickPhoto(context);
    if (photo == null || !mounted) return;
    setState(() => _busy = true);
    final repo = ref.read(venueRepositoryProvider);
    await runAction(context, () async {
      final url = await repo.uploadPhoto(widget.venue.id, photo.bytes, contentType: photo.contentType);
      final next = [..._photos, url];
      await repo.setPhotos(widget.venue.id, next);
      if (mounted) setState(() => _photos = next);
    });
    if (mounted) setState(() => _busy = false);
    ref.invalidate(venueProvider(widget.venue.id));
  }

  Future<void> _remove(String url) async {
    final next = [..._photos]..remove(url);
    final ok = await runAction(context, () => ref.read(venueRepositoryProvider).setPhotos(widget.venue.id, next));
    if (ok && mounted) setState(() => _photos = next);
    ref.invalidate(venueProvider(widget.venue.id));
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Photos', style: context.text.titleMedium),
        const SizedBox(height: 4),
        const FormHint('The first photo is the cover. Up to 30.'),
        const SizedBox(height: 10),
        SizedBox(
          height: 96,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              for (final url in _photos)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Stack(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.network(url, width: 128, height: 96, fit: BoxFit.cover),
                      ),
                      Positioned(
                        top: 2,
                        right: 2,
                        child: IconButton.filledTonal(
                          visualDensity: VisualDensity.compact,
                          tooltip: 'Remove photo',
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () => _remove(url),
                        ),
                      ),
                    ],
                  ),
                ),
              if (_photos.length < maxPhotos)
                InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: _busy ? null : _add,
                  child: Container(
                    width: 128,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: context.brand.glassBorder, width: 1.5),
                      color: context.brand.card,
                    ),
                    child: Center(
                      child: _busy
                          ? const HealthProLoader(size: 36, semanticsLabel: 'Uploading')
                          : Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.add_a_photo_outlined, color: context.colors.primary),
                                const SizedBox(height: 4),
                                const Text('Add photo'),
                              ],
                            ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The venue's promotional video: one short clip, uploaded, replaced or
/// removed. Saved as soon as it's chosen, like the photos.
class _PromoVideoEditor extends ConsumerStatefulWidget {
  final Venue venue;

  const _PromoVideoEditor({required this.venue});

  @override
  ConsumerState<_PromoVideoEditor> createState() => _PromoVideoEditorState();
}

class _PromoVideoEditorState extends ConsumerState<_PromoVideoEditor> {
  late String? _path = widget.venue.promoVideo;
  bool _busy = false;

  Future<void> _upload() async {
    final repo = ref.read(venueRepositoryProvider);
    setState(() => _busy = true);
    await runAction(context, () async {
      final video = await pickVideo(context, maxBytes: VenueRepository.maxPromoVideoBytes);
      if (video == null) return;
      final path = await repo.setPromoVideo(widget.venue.id, video.bytes, contentType: video.contentType);
      if (mounted) setState(() => _path = path);
      ref.invalidate(venueProvider(widget.venue.id));
    });
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _remove() async {
    final sure = await showAppDialog<bool>(
      context: context,
      builder: (context) => AppDialog(
        icon: Icons.videocam_off_outlined,
        danger: true,
        title: const Text('Remove the video?'),
        content: const Text("It will no longer show on this organisation's page."),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const ShortcutLabel('Keep it', WindowKeys.close)),
          SubmitButton('Remove', onPressed: () => Navigator.of(context).pop(true)),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    setState(() => _busy = true);
    final ok = await runAction(context, () => ref.read(venueRepositoryProvider).removePromoVideo(widget.venue.id),
        success: 'Video removed');
    if (mounted) {
      setState(() {
        _busy = false;
        if (ok) _path = null;
      });
    }
    ref.invalidate(venueProvider(widget.venue.id));
  }

  @override
  Widget build(BuildContext context) {
    final url = ref.watch(venueRepositoryProvider).promoVideoUrl(_path);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Promotional video', style: context.text.titleMedium),
        const SizedBox(height: 4),
        const FormHint('One short video that shows off the place, on its page for everyone. '
            'MP4, MOV or WebM, up to 20 MB (about a minute). A new one replaces it.'),
        const SizedBox(height: 10),
        if (url != null) ...[
          PromoVideoPlayer(key: ValueKey(url), url: url),
          const SizedBox(height: 10),
        ],
        if (_busy)
          const Row(
            children: [
              HealthProLoader(size: 32, semanticsLabel: 'Uploading'),
              SizedBox(width: 10),
              Text('Working on the video...'),
            ],
          )
        else
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: _upload,
                icon: const Icon(Icons.video_call_outlined),
                label: Text(url == null ? 'Upload video' : 'Replace video'),
              ),
              if (url != null)
                TextButton.icon(
                  onPressed: _remove,
                  icon: const Icon(Icons.delete_outline_rounded),
                  label: const Text('Remove'),
                ),
            ],
          ),
      ],
    );
  }
}

/// The venues the signed-in user runs.
class MyVenuesScreen extends ConsumerWidget {
  const MyVenuesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AppPage(
      title: 'Your organisations',
      floatingActionButton: ButtonShortcut(
        'N',
        label: 'Register an organisation',
        child: FloatingActionButton.extended(
          onPressed: () => context.push(CoreRoutes.registerVenue),
          icon: const Icon(Icons.add_business_outlined),
          label: ShortcutLabel('Register an organisation', 'N'),
        ),
      ),
      body: AsyncValueView<List<MyVenue>>(
        value: ref.watch(myVenuesProvider),
        onRetry: () => ref.invalidate(myVenuesProvider),
        data: (venues) => venues.isEmpty
            ? EmptyState(
                icon: Icons.storefront_rounded,
                title: "You don't run an organisation yet",
                message: 'Register your service and the Health Pro team will verify it.',
                actionLabel: 'Register your organisation',
                onAction: () => context.push(CoreRoutes.registerVenue),
              )
            : RefreshIndicator(
                onRefresh: () => ref.refresh(myVenuesProvider.future),
                child: ListView(
                  padding: pagePadding(context, bottom: 96),
                  children: [_MyVenuesTable(venues: venues)],
                ),
              ),
      ),
    );
  }
}

/// The venues they run, as a table: the venue, where, their role there, and
/// whether Health Pro has verified it; a row opens the venue.
class _MyVenuesTable extends ConsumerWidget {
  final List<MyVenue> venues;

  const _MyVenuesTable({required this.venues});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final brand = context.brand;
    return DataGrid<MyVenue>(
      rows: venues,
      noun: 'organisations',
      rowLabel: (v) => 'Open ${v.venue.name}',
      onRowTap: (v) => context.push(venueHomeRoute(ref.read(enabledModulesProvider).valueOrNull ?? const [], v.venue)),
      columns: [
        GridColumn(
          key: 'venue',
          label: 'Organisation',
          flex: 4,
          sortBy: (v) => v.venue.name.toLowerCase(),
          cell: (context, v) {
            final tint = context.colors.tertiary;
            final photo = v.venue.coverPhoto;
            final icon = ColoredBox(color: tint.withValues(alpha: 0.12), child: Icon(Icons.storefront_rounded, color: tint, size: 22));
            return Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: SizedBox(
                    width: 44,
                    height: 44,
                    child: photo == null
                        ? icon
                        : Image.network(photo, fit: BoxFit.cover, errorBuilder: (_, __, ___) => icon),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(v.venue.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontWeight: FontWeight.w700, color: brand.ink)),
                      Text(
                        [
                          if (!DataGrid.shows(context, 'place')) v.venue.place,
                          if (!DataGrid.shows(context, 'role')) 'You: ${v.roleName}',
                        ].join(' · ').ifEmpty(v.venue.type),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: brand.muted, fontSize: 13),
                      ),
                      if (!DataGrid.shows(context, 'status'))
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: VerificationChip(status: v.venue.verificationStatus),
                        ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
        GridColumn(
          key: 'place',
          label: 'Where',
          flex: 3,
          showFrom: 700,
          sortBy: (v) => v.venue.place.toLowerCase(),
          cell: (context, v) => Text(v.venue.place, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: brand.body)),
        ),
        GridColumn(
          key: 'role',
          label: 'Your role',
          flex: 2,
          showFrom: 860,
          sortBy: (v) => v.roleName.toLowerCase(),
          cell: (context, v) => Text(v.roleName, style: TextStyle(color: brand.body, fontWeight: FontWeight.w600)),
        ),
        GridColumn(
          key: 'status',
          label: 'Status',
          width: 136,
          showFrom: 520,
          sortBy: (v) => v.venue.verificationStatus,
          cell: (context, v) => VerificationChip(status: v.venue.verificationStatus),
        ),
        GridColumn.actions(cell: (context, v) => GridOpenButton(onPressed: () => context.push(venueHomeRoute(ref.read(enabledModulesProvider).valueOrNull ?? const [], v.venue)))),
      ],
    );
  }
}

extension on String {
  /// This, or [other] when it's empty.
  String ifEmpty(String other) => isEmpty ? other : this;
}

/// Running one venue: its status, the module's pages for it (members,
/// check-in...), and the core's (details, photos, staff).
class VenueManageScreen extends ConsumerWidget {
  final String venueId;

  const VenueManageScreen({super.key, required this.venueId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final access = ref.watch(venueAccessProvider(venueId));
    return AppPage(
      title: access.valueOrNull?.venue.name ?? 'Manage',
      body: AsyncValueView<VenueAccess?>(
        value: access,
        onRetry: () => ref.invalidate(myVenuesProvider),
        data: (a) {
          if (a == null) {
            return const EmptyState(icon: Icons.lock_outline_rounded, title: "You don't run this organisation");
          }
          final venue = a.venue;
          final module = ref.watch(moduleForVenueTypeProvider(venue.type));
          // A module with its own console (a gym's dashboard) runs the venue
          // there: this page would only repeat it.
          if (module?.managerHomeRoute(venue) case final home?) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (context.mounted) context.go(home);
            });
            return const Center(child: HealthProLoader());
          }
          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(myVenuesProvider);
              ref.invalidate(venueProvider(venueId));
            },
            child: ListView(
              padding: pagePadding(context),
              children: [
                SectionCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(child: Text(venue.name, style: context.text.titleLarge)),
                          VerificationChip(status: venue.verificationStatus),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text('${venue.place} · You: ${a.roleName}', style: TextStyle(color: context.brand.muted)),
                      if (venue.verificationStatus == VerificationStatus.pending) ...[
                        const SizedBox(height: 10),
                        const Text(
                          'The Health Pro team will check your details and let you know. Meanwhile, add photos '
                          'and set up your plans so you are ready to go live.',
                        ),
                      ],
                      if (venue.verificationStatus == VerificationStatus.rejected) ...[
                        const SizedBox(height: 10),
                        Text(
                          'Sent back by the Health Pro team${venue.verificationNote == null ? '.' : ': ${venue.verificationNote}'}',
                          style: TextStyle(color: context.brand.danger),
                        ),
                        const SizedBox(height: 4),
                        const Text('Edit the details and save to send it again.'),
                      ],
                    ],
                  ),
                ),
                if (module == null)
                  const Padding(
                    padding: EdgeInsets.only(top: 16),
                    child: Text('This part of Health Pro is turned off for now.'),
                  )
                else ...[
                  if (module.buildManagerSection(context, venue, a) case final section?) ...[
                    const SizedBox(height: 12),
                    section,
                  ],
                  SectionTitle(module.name),
                  for (final item in module.managerMenuItems(venue, a))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: MenuTile(icon: item.icon, title: item.title, subtitle: item.subtitle, onTap: () => item.open(context)),
                    ),
                ],
                const SectionTitle('Organisation'),
                if (a.can(VenuePermission.edit))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: MenuTile(
                      icon: Icons.edit_note_rounded,
                      title: 'Details and photos',
                      subtitle: 'Name, contact, how to pay, policy',
                      onTap: () => context.push(CoreRoutes.editVenueFor(venue.id)),
                    ),
                  ),
                MenuTile(
                  icon: Icons.badge_outlined,
                  title: 'App access',
                  subtitle: a.can(VenuePermission.staff) ? 'Add staff, make their accounts, choose their roles' : 'Who runs this organisation',
                  onTap: () => context.push(CoreRoutes.venueStaffFor(venue.id)),
                ),
                if (a.can(VenuePermission.roles))
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: MenuTile(
                      icon: Icons.verified_user_outlined,
                      title: 'Roles & permissions',
                      subtitle: 'Your organisation\'s roles, and what each can do',
                      onTap: () => context.push(CoreRoutes.venueRolesFor(venue.id)),
                    ),
                  ),
                if (a.role == 'owner')
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: MenuTile(
                      icon: Icons.workspace_premium_outlined,
                      title: 'Plan & billing',
                      subtitle: 'Your Health Pro plan, its invoices and how to pay',
                      onTap: () => context.push(CoreRoutes.venuePlanFor(venue.id)),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

