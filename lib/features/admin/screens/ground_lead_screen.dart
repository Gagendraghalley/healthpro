import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/router/route_names.dart';
import '../../../core/sharing/share_links.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/error_messages.dart';
import '../../../core/utils/launcher_utils.dart';
import '../../../core/utils/price_utils.dart';
import '../../../core/utils/text_utils.dart';
import '../../../shared/models/ground_lead.dart';
import '../../../shared/widgets/async_view.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/info_note.dart';
import '../../../shared/widgets/section_header.dart';
import '../../grounds/widgets/fact_row.dart';
import '../data/admin_repository.dart';
import '../providers/admin_providers.dart';
import 'ground_leads_screen.dart';

/// Admin: one ground to invite. Call it, or WhatsApp it with the invitation
/// typed in; set where the team is with it in one tap; keep notes from the
/// calls; and read all the research found, with the pages it's on. The
/// pencil puts its details right (GroundLeadFormScreen). Once it has joined,
/// the way to the ground it became.
class GroundLeadScreen extends ConsumerStatefulWidget {
  final String leadId;

  const GroundLeadScreen({super.key, required this.leadId});

  @override
  ConsumerState<GroundLeadScreen> createState() => _GroundLeadScreenState();
}

class _GroundLeadScreenState extends ConsumerState<GroundLeadScreen> {
  final _note = TextEditingController();
  bool _noteLoaded = false;
  bool _saving = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  /// Saves [changed], refreshes the list and this page, and says [done].
  Future<void> _save(GroundLead changed, String done) async {
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(adminRepositoryProvider).saveGroundLead(changed);
      ref.invalidate(groundLeadsProvider);
      ref.invalidate(groundLeadProvider(widget.leadId));
      messenger.showSnackBar(SnackBar(content: Text(done)));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(ErrorMessages.from(e))));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _open(Future<bool> Function() launch, String failMessage) async {
    final messenger = ScaffoldMessenger.of(context);
    if (!await launch()) messenger.showSnackBar(SnackBar(content: Text(failMessage)));
  }

  @override
  Widget build(BuildContext context) {
    final lead = ref.watch(groundLeadProvider(widget.leadId));
    return Scaffold(
      appBar: AppBar(
        title: const Text(AppStrings.groundLeads),
        actions: [
          if (lead.valueOrNull != null)
            IconButton(
              tooltip: AppStrings.correctDetails,
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => context.push(Routes.editGroundLeadFor(widget.leadId)),
            ),
        ],
      ),
      body: SafeArea(
        child: AsyncView(
          value: lead,
          onRetry: () => ref.invalidate(groundLeadProvider(widget.leadId)),
          data: (lead) {
            if (lead == null) {
              return const EmptyState(icon: Icons.travel_explore_outlined, message: AppStrings.groundLeadNotFound);
            }
            if (!_noteLoaded) {
              _note.text = lead.adminNote ?? '';
              _noteLoaded = true;
            }
            return _details(lead);
          },
        ),
      ),
    );
  }

  Widget _details(GroundLead lead) {
    final p = context.palette;
    final text = Theme.of(context).textTheme;
    final phone = lead.phone;
    final venueId = lead.venueId;
    final price = lead.pricePerHourNu;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: Text(lead.name, style: text.headlineSmall?.copyWith(fontWeight: FontWeight.w800))),
              const SizedBox(width: 12),
              Padding(padding: const EdgeInsets.only(top: 6), child: GroundLeadStatusPill(status: lead.status)),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            [AppStrings.groundLeadKindLabel(lead.kind), lead.location].where((s) => s.isNotEmpty).join(' · '),
            style: TextStyle(color: p.muted),
          ),
          if (venueId != null) ...[
            const SizedBox(height: 16),
            OutlinedButton.icon(
              icon: const Icon(Icons.stadium_outlined),
              label: const Text(AppStrings.manageVenue),
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              onPressed: () => context.push(Routes.venueManageFor(venueId)),
            ),
          ] else if (lead.isOpen) ...[
            // It wants to join: Register a ground, with what the research found.
            const SizedBox(height: 16),
            OutlinedButton.icon(
              icon: const Icon(Icons.add_business_outlined),
              label: const Text(AppStrings.registerThisGround),
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              onPressed: () => context.push(Routes.addVenueFromLead(lead.id)),
            ),
          ],
          const SizedBox(height: 20),
          if (phone == null)
            const InfoNote(icon: Icons.phone_disabled_outlined, text: AppStrings.noLeadPhone)
          else
            Row(
              children: [
                if (LauncherUtils.canCall) ...[
                  Expanded(
                    child: FilledButton.icon(
                      icon: const Icon(Icons.call_rounded),
                      label: const Text(AppStrings.call),
                      onPressed: () => _open(() => LauncherUtils.call(phone), AppStrings.cannotOpenPhone),
                    ),
                  ),
                  const SizedBox(width: Space.sm),
                ],
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: p.whatsapp, foregroundColor: Colors.white),
                    icon: const Icon(Icons.chat_rounded),
                    label: const Text(AppStrings.whatsapp),
                    onPressed: () => _open(
                      () => LauncherUtils.whatsapp(
                        phone,
                        greeting: AppStrings.inviteMessage(
                          ground: lead.name,
                          site: ShareLinks.site,
                          guide: ShareLinks.featuresGuide,
                        ),
                      ),
                      AppStrings.cannotOpenWhatsapp,
                    ),
                  ),
                ),
              ],
            ),
          const SizedBox(height: 24),
          const SectionHeader(AppStrings.whereYouAre),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final s in GroundLeadStatus.all)
                ChoiceChip(
                  label: Text(AppStrings.groundLeadStatusLabel(s)),
                  selected: lead.status == s,
                  onSelected: _saving || lead.status == s
                      ? null
                      : (_) => _save(lead.copyWith(status: s), AppStrings.groundLeadMarked(s)),
                ),
            ],
          ),
          const SizedBox(height: 24),
          const SectionHeader(AppStrings.callNotes),
          const SizedBox(height: 10),
          TextField(
            controller: _note,
            minLines: 2,
            maxLines: 6,
            maxLength: 1000,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(hintText: AppStrings.callNotesHint),
          ),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: ValueListenableBuilder(
              valueListenable: _note,
              builder: (context, value, _) {
                final note = value.text.orNull;
                return OutlinedButton.icon(
                  icon: const Icon(Icons.save_outlined),
                  label: const Text(AppStrings.saveNote),
                  onPressed: _saving || note == lead.adminNote?.orNull
                      ? null
                      : () => _save(lead.copyWith(adminNote: note, clearNote: note == null), AppStrings.noteSaved),
                );
              },
            ),
          ),
          const SizedBox(height: 24),
          const SectionHeader(AppStrings.whatResearchFound),
          const SizedBox(height: 12),
          if (phone != null) FactRow(icon: Icons.call_outlined, label: AppStrings.phone, value: phone),
          FactRow(
            icon: Icons.sports_soccer_outlined,
            label: AppStrings.sportsLabel,
            value: lead.sports.isEmpty ? AppStrings.notKnown : lead.sports.map(AppStrings.sportLabel).join(', '),
          ),
          if (lead.address?.orNull case final address?)
            FactRow(icon: Icons.signpost_outlined, label: AppStrings.addressLabel, value: address),
          FactRow(
            icon: Icons.roofing_outlined,
            label: AppStrings.indoorOrOutdoor,
            value: switch (lead.isIndoor) {
              true => AppStrings.indoor,
              false => AppStrings.outdoor,
              null => AppStrings.notKnown,
            },
          ),
          FactRow(
            icon: Icons.payments_outlined,
            label: AppStrings.pricePerHour,
            value: price == null ? AppStrings.notKnown : PriceUtils.nu(price),
          ),
          if (lead.notes?.orNull case final notes?)
            FactRow(icon: Icons.notes_rounded, label: AppStrings.researchNotes, value: notes),
          FactRow(
            icon: Icons.fact_check_outlined,
            label: AppStrings.howSure,
            value: AppStrings.groundLeadConfidence(lead.confidence),
          ),
          if (lead.links.isNotEmpty) ...[
            const SizedBox(height: 12),
            const SectionHeader(AppStrings.itsPages),
            for (final url in lead.links) _LinkTile(url: url, onTap: () => _openLink(url)),
          ],
          if (lead.sources.isNotEmpty) ...[
            const SizedBox(height: 12),
            const SectionHeader(AppStrings.foundOn),
            for (final url in lead.sources) _LinkTile(url: url, onTap: () => _openLink(url)),
          ],
        ],
      ),
    );
  }

  void _openLink(String url) => _open(() => LauncherUtils.openLink(url), AppStrings.cannotOpenLink);
}

/// A web page about the ground, shown as its address without https://, to open.
class _LinkTile extends StatelessWidget {
  final String url;
  final VoidCallback onTap;

  const _LinkTile({required this.url, required this.onTap});

  @override
  Widget build(BuildContext context) => ListTile(
        contentPadding: EdgeInsets.zero,
        dense: true,
        leading: Icon(Icons.link_rounded, color: context.palette.brand),
        title: Text(
          url.replaceFirst(RegExp(r'^https?://(www\.)?'), ''),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: context.palette.brand, fontWeight: FontWeight.w600),
        ),
        trailing: Icon(Icons.open_in_new_rounded, size: 18, color: context.palette.muted),
        onTap: onTap,
      );
}
