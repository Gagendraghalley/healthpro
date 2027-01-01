import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:health_pro_core/health_pro_core.dart';

import '../data/gym_repository.dart';
import '../data/joining.dart';
import '../gym_permissions.dart';
import '../gym_routes.dart';
import '../widgets/gym_widgets.dart';
import '../widgets/qr_poster.dart';

/// Requests to join, from the gym's QR code: people with Health Pro asked
/// to become members. The desk adds them (the registration form, filled in
/// from what they gave before, with the package they asked for) or declines,
/// and they're told either way.
class JoinRequestsScreen extends ConsumerWidget {
  final String venueId;

  /// The request to open (a link's `?open=`).
  final String? openId;

  const JoinRequestsScreen({super.key, required this.venueId, this.openId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return GymStaffPage(
      venueId: venueId,
      title: 'Join requests',
      permission: GymPermission.register,
      builder: (context, access) {
        final requests = ref.watch(gymJoinRequestsProvider(venueId));
        return OpenFromLink<JoinRequest>(
          id: openId,
          items: requests.valueOrNull,
          idOf: (r) => r.id,
          open: (r) => _openRequest(context, r, venueId),
          child: AppPage(
          title: 'Join requests',
          body: AsyncValueView<List<JoinRequest>>(
            value: requests,
            onRetry: () => ref.invalidate(gymJoinRequestsProvider(venueId)),
            data: (list) {
              final waiting = list.where((r) => r.isPending).toList();
              final answered = list.where((r) => !r.isPending).toList();
              return RefreshIndicator(
                onRefresh: () => ref.refresh(gymJoinRequestsProvider(venueId).future),
                child: ListView(
                  padding: pagePadding(context),
                  children: [
                    PageActions(
                      text: 'People who scanned the service\'s QR code and asked to join.',
                      children: [
                        ButtonShortcut(
                          'Q',
                          label: 'Service QR code',
                          child: OutlinedButton.icon(
                            onPressed: () => context.go(GymRoutes.gymQrFor(venueId)),
                            style: OutlinedButton.styleFrom(minimumSize: PageActions.buttonSize),
                            icon: const Icon(Icons.qr_code_2_rounded, size: 20),
                            label: ShortcutLabel('Service QR code', 'Q'),
                          ),
                        ),
                      ],
                    ),
                    if (waiting.isEmpty)
                      EmptyState(
                        icon: Icons.mark_email_read_outlined,
                        title: 'No one is waiting',
                        message: 'People with Health Pro scan your service\'s QR code to ask to join. '
                            'Put it up at the desk or the entrance.',
                        actionLabel: 'Show the service QR code',
                        onAction: () => context.go(GymRoutes.gymQrFor(venueId)),
                      )
                    else ...[
                      SectionTitle('Waiting (${waiting.length})'),
                      _RequestsTable(requests: waiting, venueId: venueId),
                    ],
                    if (answered.isNotEmpty) ...[
                      const SectionTitle('Answered'),
                      _RequestsTable(requests: answered, venueId: venueId),
                    ],
                  ],
                ),
              );
            },
          ),
          ),
        );
      },
    );
  }
}

/// Opens a waiting request's details (to add them or decline), or the
/// member an added one became.
void _openRequest(BuildContext context, JoinRequest r, String venueId) {
  if (r.isPending) {
    showRowDetails(context, title: 'Join request', builder: (_) => _RequestDetails(request: r, venueId: venueId));
  } else if (r.gymMemberId != null) {
    context.go(GymRoutes.memberFor(venueId, r.gymMemberId!));
  }
}

/// Join requests as a table. Open shows a waiting one's details (to add them
/// or decline), or the member an added one became.
class _RequestsTable extends StatelessWidget {
  final List<JoinRequest> requests;
  final String venueId;

  const _RequestsTable({required this.requests, required this.venueId});

  void _open(BuildContext context, JoinRequest r) => _openRequest(context, r, venueId);

  bool _opens(JoinRequest r) => r.isPending || r.gymMemberId != null;

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    String contact(JoinRequest r) => [if (r.phone != null) r.phone!, if (r.email != null) r.email!].join(' · ');
    String package(JoinRequest r) => r.planName ?? '—';
    DateTime when(JoinRequest r) => r.isPending ? r.createdAt : (r.decidedAt ?? r.createdAt);
    final pending = requests.any((r) => r.isPending);
    return DataGrid<JoinRequest>(
      rows: requests,
      noun: 'requests',
      rowLabel: (r) => 'Open ${r.name}',
      onRowTap: (r) => _open(context, r),
      columns: [
        GridColumn(
          key: 'name',
          label: 'Name',
          flex: 4,
          sortBy: (r) => r.name.toLowerCase(),
          cell: (context, r) {
            final carry = [
              if (!DataGrid.shows(context, 'contact') && contact(r).isNotEmpty) contact(r),
              if (!DataGrid.shows(context, 'package') && r.planName != null) r.planName!,
              if (!DataGrid.shows(context, 'when')) timeAgo(when(r)),
            ];
            return Row(
              children: [
                _Initial(name: r.name),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(r.name,
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w700, color: brand.ink)),
                      if (carry.isNotEmpty)
                        Text(carry.join(' · '),
                            maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: brand.muted, fontSize: 13)),
                      if (!DataGrid.shows(context, 'status'))
                        Padding(padding: const EdgeInsets.only(top: 4), child: _StatusChip(status: r.status)),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
        GridColumn(
          key: 'contact',
          label: 'Contact',
          flex: 3,
          showFrom: 900,
          sortBy: contact,
          cell: (context, r) => Text(contact(r).isEmpty ? '—' : contact(r),
              maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: contact(r).isEmpty ? brand.muted : brand.body)),
        ),
        if (pending)
          GridColumn(
            key: 'package',
            label: 'Package',
            flex: 3,
            showFrom: 700,
            sortBy: (r) => package(r).toLowerCase(),
            cell: (context, r) => Text(package(r),
                maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: r.planName == null ? brand.muted : brand.body)),
          )
        else
          GridColumn(
            key: 'note',
            label: 'Note',
            flex: 3,
            showFrom: 700,
            cell: (context, r) => Text(r.decisionNote ?? '—',
                maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: r.decisionNote == null ? brand.muted : brand.body)),
          ),
        GridColumn(
          key: 'when',
          label: pending ? 'Asked' : 'Answered',
          flex: 2,
          showFrom: 1040,
          sortBy: when,
          cell: (context, r) => Text(timeAgo(when(r)), style: TextStyle(color: brand.body)),
        ),
        GridColumn(
          key: 'status',
          label: 'Status',
          width: 140,
          showFrom: 560,
          sortBy: (r) => r.status.index,
          cell: (context, r) => _StatusChip(status: r.status),
        ),
        GridColumn.actions(
          cell: (context, r) => _opens(r) ? GridOpenButton(onPressed: () => _open(context, r)) : const SizedBox.shrink(),
        ),
      ],
    );
  }
}

/// A name's first letter in a tinted circle: people asking have no photo yet.
class _Initial extends StatelessWidget {
  final String name;

  const _Initial({required this.name});

  @override
  Widget build(BuildContext context) {
    return CircleAvatar(
      radius: 20,
      backgroundColor: themeTone(context, BrandColors.blue).withValues(alpha: 0.12),
      child: Text(
        name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase(),
        style: TextStyle(color: themeTone(context, BrandColors.blue), fontWeight: FontWeight.w800),
      ),
    );
  }
}

/// A waiting request's details, in the dialog Open shows: who, the package
/// they'd like, their message; adding them or declining.
class _RequestDetails extends ConsumerWidget {
  final JoinRequest request;
  final String venueId;

  const _RequestDetails({required this.request, required this.venueId});

  Future<void> _decline(BuildContext context, WidgetRef ref) async {
    final note = await askText(
      context,
      title: 'Decline ${request.name}?',
      hint: 'Why, for them (optional): e.g. we\'re full until March',
      confirmLabel: 'Decline',
    );
    if (note == null || !context.mounted) return;
    final ok = await runAction(
      context,
      () => ref.read(gymRepositoryProvider).declineJoinRequest(request.id, note: note),
      success: '${request.name} is told',
    );
    if (ok) {
      refreshGym(ref, venueId);
      if (context.mounted) Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final brand = context.brand;
    final contact = [if (request.phone != null) request.phone!, if (request.email != null) request.email!].join(' · ');
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _Initial(name: request.name),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(request.name,
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
                    Text('Asked ${timeAgo(request.createdAt)}', style: TextStyle(color: brand.muted, fontSize: 12.5)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (contact.isNotEmpty) InfoRow(icon: Icons.contact_phone_outlined, text: contact),
          InfoRow(
            icon: Icons.sell_outlined,
            text: request.planName == null
                ? 'No package chosen yet'
                : 'Would like ${request.planName}${request.planPrice == null ? '' : ' (${formatNu(request.planPrice!)})'}',
          ),
          if (request.message != null) InfoRow(icon: Icons.chat_bubble_outline_rounded, text: '"${request.message}"'),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () {
                    // Out of the dialog first, so the form isn't under it.
                    final router = GoRouter.of(context);
                    Navigator.of(context).pop();
                    router.go(GymRoutes.addPersonFor(venueId, requestId: request.id));
                  },
                  icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                  label: const Text('Add to service'),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(onPressed: () => _decline(context, ref), child: const Text('Decline')),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  final JoinRequestStatus status;

  const _StatusChip({required this.status});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final color = switch (status) {
      JoinRequestStatus.approved => brand.success,
      JoinRequestStatus.declined => brand.danger,
      JoinRequestStatus.pending => brand.warning,
      JoinRequestStatus.cancelled => brand.muted,
    };
    return StatusChip(label: status.label, color: color);
  }
}

/// The address a gym's QR code opens: its public page, asking to join.
/// The website's own address in a browser.
String gymJoinLink(String venueId) => websiteLink(GymRoutes.gymJoinFor(venueId));

/// The gym's QR code, to print and put up at the desk or entrance. Scanned
/// with any phone camera, it opens the gym's page on Health Pro, where
/// people with an account ask to join.
class GymQrScreen extends StatelessWidget {
  final String venueId;

  const GymQrScreen({super.key, required this.venueId});

  @override
  Widget build(BuildContext context) {
    return GymStaffPage(
      venueId: venueId,
      title: 'Service QR code',
      builder: (context, access) => AppPage(
        title: 'Service QR code',
        body: QrPosterView(
          gym: access.venue,
          link: gymJoinLink(access.venue.id),
          fileTag: 'QR',
          words: const QrPosterWords(
            tag: 'SCAN TO JOIN',
            lastStep: 'Ask to join\nthe service',
            lastStepIcon: Icons.how_to_reg_outlined,
            footerLead: 'Already a member?',
            footer: 'Show your own Health Pro QR code at the desk to check in.',
            codeLabel: 'QR code to join the service',
          ),
          shareText: 'Print it for the front desk or the entrance, or send the link to people who want to join.',
          unverifiedText: 'Requests start once the Health Pro team has checked ${access.venue.name}.',
          howItWorks: [
            const SettingRow(
              icon: Icons.print_outlined,
              title: 'Put it up',
              subtitle: 'Print it and place it at the front desk or the entrance. Any phone camera can scan it.',
            ),
            const SettingRow(
              icon: Icons.notifications_active_outlined,
              title: 'Your team is told',
              subtitle: 'When someone asks to join, the front desk, managers and owner are told, and the request '
                  'waits under Join requests until someone adds or declines them.',
            ),
            SettingRow(
              icon: Icons.qr_code_scanner_rounded,
              title: 'For joining, not check-in',
              subtitle: 'Members check in with their own QR code, which the desk scans.',
              color: context.brand.success,
            ),
          ],
        ),
      ),
    );
  }
}
