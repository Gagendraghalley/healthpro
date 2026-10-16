import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/router/route_names.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../shared/models/venue_application.dart';
import '../../../shared/widgets/async_view.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../grounds/providers/venue_application_providers.dart';
import '../../grounds/widgets/status_pill.dart';

/// Admin: grounds sent for approval from Register your ground, those
/// waiting first (the longest waiting first), then those answered lately.
/// Tapping one opens it, to approve it or send it back.
class VenueApplicationsScreen extends ConsumerWidget {
  const VenueApplicationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.groundApplications)),
      body: SafeArea(
        child: AsyncView(
          value: ref.watch(venueApplicationsProvider),
          onRetry: () => ref.invalidate(venueApplicationsProvider),
          data: (applications) => RefreshIndicator(
            onRefresh: () => ref.refresh(venueApplicationsProvider.future),
            child: applications.isEmpty
                ? ListView(
                    // Scrollable, so pull-to-refresh still works.
                    children: const [
                      SizedBox(height: 120),
                      EmptyState(icon: Icons.add_business_outlined, message: AppStrings.noApplications),
                    ],
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    itemCount: applications.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (context, i) => _ApplicationCard(application: applications[i]),
                  ),
          ),
        ),
      ),
    );
  }
}

class _ApplicationCard extends StatelessWidget {
  final VenueApplication application;

  const _ApplicationCard({required this.application});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final cover = application.photoUrls.firstOrNull;
    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.all(12),
        leading: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: SizedBox.square(
            dimension: 56,
            child: cover == null
                ? ColoredBox(color: p.brandTint)
                : Image.network(cover, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox()),
          ),
        ),
        title: Text(application.venue.name, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 2),
            Text([application.managerName, application.venue.location].where((s) => s.isNotEmpty).join(' · ')),
            const SizedBox(height: 8),
            ApplicationStatusPill(status: application.status),
          ],
        ),
        trailing: Icon(Icons.chevron_right_rounded, color: p.muted),
        onTap: () => context.push(Routes.venueApplicationFor(application.id)),
      ),
    );
  }
}

/// Where a ground sent for approval stands: waiting, approved, or sent back.
class ApplicationStatusPill extends StatelessWidget {
  final String status; // a VerificationStatus value

  const ApplicationStatusPill({super.key, required this.status});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return StatusPill(
      label: AppStrings.applicationStatusLabel(status),
      color: switch (status) {
        VerificationStatus.approved => p.success,
        VerificationStatus.rejected => p.danger,
        _ => p.status(StatusTone.pending).foreground,
      },
    );
  }
}
