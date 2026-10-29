import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FunctionException;

import '../../../core/router/route_names.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/error_messages.dart';
import '../../../core/utils/launcher_utils.dart';
import '../../../core/utils/price_utils.dart';
import '../../../shared/models/venue_application.dart';
import '../../../shared/widgets/async_view.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/info_note.dart';
import '../../../shared/widgets/primary_button.dart';
import '../../../shared/widgets/section_header.dart';
import '../../grounds/data/venue_application_repository.dart';
import '../../grounds/providers/venue_application_providers.dart';
import '../../grounds/providers/venue_providers.dart';
import '../../grounds/widgets/fact_row.dart';
import '../widgets/note_dialog.dart';
import 'venue_applications_screen.dart';

/// Admin: one ground sent for approval: its photos and all that was sent,
/// as it will be listed, and who will run it. Waiting: 'Approve and list it'
/// (the review-venue-application Edge Function makes their account,
/// registers the ground with them as its manager, and emails them their
/// login; the admin sees it too, to pass on if the email didn't go; then the
/// ground opens, to run like any other), or 'Send back' with a note saying
/// what to change, which is emailed to them. Answered: how, with the note,
/// or the way to the ground.
class VenueApplicationScreen extends ConsumerStatefulWidget {
  final String applicationId;

  const VenueApplicationScreen({super.key, required this.applicationId});

  @override
  ConsumerState<VenueApplicationScreen> createState() => _VenueApplicationScreenState();
}

class _VenueApplicationScreenState extends ConsumerState<VenueApplicationScreen> {
  bool _saving = false;

  void _refresh() {
    ref.invalidate(venueApplicationProvider(widget.applicationId));
    ref.invalidate(venueApplicationsProvider);
  }

  /// What went wrong, as the Edge Function says it for admins (answered
  /// already, an email whose account can't run a ground), or that it can't
  /// be reached: not deployed, or (on the website, status 0) refusing the
  /// browser because 'Enforce JWT verification' is on.
  static String _problem(Object e) => switch (e) {
        FunctionException(details: {'message': final String message}) => message,
        FunctionException(status: 0 || 404) => AppStrings.reviewSetupMissing,
        _ => ErrorMessages.from(e),
      };

  Future<void> _approve(VenueApplication application) async {
    setState(() => _saving = true);
    try {
      final approval = await ref.read(venueApplicationRepositoryProvider).approve(application.id);
      _refresh();
      ref.invalidate(allVenuesProvider);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (_) => _ApprovedDialog(application: application, approval: approval),
      );
      if (mounted) context.pushReplacement(Routes.venueManageFor(approval.venueId));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_problem(e))));
      _refresh();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _sendBack(VenueApplication application) async {
    final note = await showNoteDialog(
      context,
      title: AppStrings.sendBackTitle,
      hint: AppStrings.sendBackHint,
      confirmLabel: AppStrings.sendBack,
      requiredMessage: AppStrings.sendBackNoteNeeded,
    );
    if (note == null || !mounted) return;
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final emailError = await ref.read(venueApplicationRepositoryProvider).reject(application.id, note);
      _refresh();
      messenger.showSnackBar(SnackBar(
        duration: Duration(seconds: emailError == null ? 4 : 10),
        content: Text(emailError == null
            ? AppStrings.groundSentBack(application.managerName)
            : AppStrings.groundSentBackNotEmailed(application.managerName, emailError)),
      ));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(_problem(e))));
      _refresh();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final id = widget.applicationId;
    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.groundApplications)),
      body: SafeArea(
        child: AsyncView(
          value: ref.watch(venueApplicationProvider(id)),
          onRetry: () => ref.invalidate(venueApplicationProvider(id)),
          data: (application) => application == null
              ? const EmptyState(icon: Icons.add_business_outlined, message: AppStrings.applicationNotFound)
              : _details(application),
        ),
      ),
    );
  }

  Widget _details(VenueApplication application) {
    final text = Theme.of(context).textTheme;
    final venue = application.venue;
    final ground = application.ground;
    final place = venue.coordinates;
    final evening = ground.eveningPriceNu;
    final note = application.adminNote;
    final venueId = application.venueId;
    String? optional(String? value) => value == null || value.trim().isEmpty ? null : value.trim();

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        _Photos(urls: application.photoUrls),
        const SizedBox(height: 20),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(venue.name, style: text.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
            ),
            const SizedBox(width: 12),
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: ApplicationStatusPill(status: application.status),
            ),
          ],
        ),
        if (application.isRejected && note != null) ...[
          const SizedBox(height: 16),
          MessageBox(title: AppStrings.yourNoteToThem, message: note),
        ],
        const SizedBox(height: 24),
        const SectionHeader(AppStrings.theGround),
        const SizedBox(height: 12),
        FactRow(icon: Icons.place_outlined, label: AppStrings.placeLabel, value: venue.location),
        if (optional(venue.address) case final address?)
          FactRow(icon: Icons.signpost_outlined, label: AppStrings.addressLabel, value: address),
        if (place != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              icon: const Icon(Icons.map_outlined),
              label: const Text(AppStrings.checkOnMap),
              onPressed: () => LauncherUtils.showOnMap(place),
            ),
          ),
        FactRow(icon: Icons.call_outlined, label: AppStrings.venuePhone, value: venue.phone),
        if (optional(venue.whatsappNumber) case final whatsapp?)
          FactRow(icon: Icons.chat_outlined, label: AppStrings.whatsapp, value: whatsapp),
        if (optional(venue.description) case final about?)
          FactRow(icon: Icons.notes_rounded, label: AppStrings.about, value: about),
        const SizedBox(height: 16),
        const SectionHeader(AppStrings.typeAndPrice),
        const SizedBox(height: 12),
        FactRow(
          icon: Icons.sports_soccer_outlined,
          label: AppStrings.groundLabel,
          value: [
            AppStrings.sportLabel(ground.sport),
            if (optional(ground.format) case final format?) format,
            if (optional(ground.surface) case final surface?) surface,
            ground.isIndoor ? AppStrings.indoor : AppStrings.outdoor,
            if (ground.hasFloodlights) AppStrings.floodlights,
          ].join(' · '),
        ),
        if (ground.pricePerHourNu case final price?)
          FactRow(
            icon: Icons.payments_outlined,
            label: AppStrings.pricePerHour,
            value: PriceUtils.nu(price),
          ),
        if (evening != null)
          FactRow(
            icon: Icons.nightlight_outlined,
            label: AppStrings.nightPriceFrom(ground.eveningFromHour),
            value: PriceUtils.nu(evening),
          ),
        const SizedBox(height: 16),
        const SectionHeader(AppStrings.bookings),
        const SizedBox(height: 12),
        FactRow(
          icon: Icons.event_available_outlined,
          label: AppStrings.bookings,
          value: venue.autoConfirm ? AppStrings.confirmsAtOnce : AppStrings.confirmsByHand,
        ),
        FactRow(
          icon: Icons.event_busy_outlined,
          label: AppStrings.freeCancellation,
          value: AppStrings.freeCancelOption(venue.freeCancelHours),
        ),
        if (optional(venue.cancellationPolicy) case final rules?)
          FactRow(icon: Icons.rule_rounded, label: AppStrings.rulesLabel, value: rules),
        if (optional(venue.paymentInfo) case final payment?)
          FactRow(icon: Icons.account_balance_outlined, label: AppStrings.advancePayment, value: payment),
        const SizedBox(height: 16),
        const SectionHeader(AppStrings.whoRunsIt),
        const SizedBox(height: 12),
        FactRow(icon: Icons.person_outline_rounded, label: AppStrings.name, value: application.managerName),
        FactRow(icon: Icons.mail_outline_rounded, label: AppStrings.email, value: application.managerEmail),
        FactRow(icon: Icons.phone_iphone_rounded, label: AppStrings.phone, value: application.managerPhone),
        const SizedBox(height: 24),
        if (application.isPending) ...[
          const InfoNote(icon: Icons.key_outlined, text: AppStrings.approveHint),
          const SizedBox(height: 16),
          PrimaryButton(
            label: AppStrings.approveGround,
            isLoading: _saving,
            onPressed: () => _approve(application),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            icon: const Icon(Icons.undo_rounded),
            label: const Text(AppStrings.sendBack),
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(54)),
            onPressed: _saving ? null : () => _sendBack(application),
          ),
        ] else if (venueId != null)
          OutlinedButton.icon(
            icon: const Icon(Icons.stadium_outlined),
            label: const Text(AppStrings.manageVenue),
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(54)),
            onPressed: () => context.push(Routes.venueManageFor(venueId)),
          ),
      ],
    );
  }
}

/// The photos sent, side by side; the first is the cover players will see.
class _Photos extends StatelessWidget {
  final List<String> urls;

  const _Photos({required this.urls});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SizedBox(
      height: 180,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: urls.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (context, i) => Stack(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(Radii.lg),
              child: SizedBox(
                width: 240,
                height: 180,
                child: Image.network(
                  urls[i],
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => ColoredBox(color: p.brandTint),
                ),
              ),
            ),
            if (i == 0)
              Positioned(
                left: 8,
                bottom: 8,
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
          ],
        ),
      ),
    );
  }
}

/// Approved: what happened, and their login to pass on: its email went (or
/// why it didn't); a new account's temporary password, which they replace
/// when they first log in; or that they log in as before.
class _ApprovedDialog extends StatelessWidget {
  final VenueApplication application;
  final GroundApproval approval;

  const _ApprovedDialog({required this.application, required this.approval});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final password = approval.password;
    final emailError = approval.emailError;
    final login = '${AppStrings.email}: ${approval.email}\n${AppStrings.temporaryPassword}: $password';
    return AlertDialog(
      title: const Text(AppStrings.groundApprovedTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(AppStrings.groundListedFor(application.venue.name, application.managerName)),
            const SizedBox(height: 12),
            Text(
              emailError == null ? AppStrings.loginEmailed(approval.email) : AppStrings.loginNotEmailed(emailError),
              style: TextStyle(color: emailError == null ? p.inkSoft : p.danger, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            if (password == null)
              const Text(AppStrings.usesOwnAccount)
            else ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: p.brandTint, borderRadius: BorderRadius.circular(Radii.md)),
                child: SelectableText(login, style: const TextStyle(fontWeight: FontWeight.w600, height: 1.5)),
              ),
              const SizedBox(height: 8),
              Text(AppStrings.choosesOwnPassword, style: TextStyle(color: p.muted)),
            ],
          ],
        ),
      ),
      actions: [
        if (password != null)
          TextButton.icon(
            icon: const Icon(Icons.copy_rounded),
            label: const Text(AppStrings.copyLogin),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: login));
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text(AppStrings.copied)));
              }
            },
          ),
        FilledButton(onPressed: () => Navigator.pop(context), child: const Text(AppStrings.done)),
      ],
    );
  }
}
