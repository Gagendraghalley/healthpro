import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/launcher_utils.dart';
import '../../../shared/models/contact_activity.dart';
import '../../../shared/widgets/async_view.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/icon_tile.dart';
import '../../../web/web_card_grid.dart';
import '../../../web/web_layout.dart';
import '../providers/admin_providers.dart';

/// Admin (Settings -> Contacts and bookings): everyone who got in touch
/// through Kuzu Help (supabase/updates.sql, section 24). Each tap on Call or
/// WhatsApp on a ground's or a worker's page, and each ground booked in the
/// app, newest first, with who (their name and phone) and where they were,
/// roughly; on top, how many of each and from how many people. The buttons
/// above pick how far back, and grounds or workers (the website, the sports
/// side alone, has grounds only).
class ContactActivityScreen extends ConsumerWidget {
  const ContactActivityScreen({super.key});

  static const _dayChoices = [7, 30, 90];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final days = ref.watch(contactActivityDaysProvider);
    final grounds = WebLayout.sportsOnly ? true : ref.watch(contactActivityGroundsProvider);
    void showDays(int? d) => ref.read(contactActivityDaysProvider.notifier).state = d;
    void showGrounds(bool? g) => ref.read(contactActivityGroundsProvider.notifier).state = g;

    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.contactActivity)),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: SegmentedButton<int?>(
                showSelectedIcon: false,
                segments: [
                  for (final d in _dayChoices) ButtonSegment(value: d, label: Text(AppStrings.daysBack(d))),
                  const ButtonSegment(value: null, label: Text(AppStrings.allTime)),
                ],
                selected: {days},
                onSelectionChanged: (s) => showDays(s.first),
              ),
            ),
            // Workers are home services, which the website leaves out.
            if (!WebLayout.sportsOnly)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: SegmentedButton<bool?>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: null, label: Text(AppStrings.filterAll)),
                    ButtonSegment(value: true, label: Text(AppStrings.groundsLabel)),
                    ButtonSegment(value: false, label: Text(AppStrings.workersLabel)),
                  ],
                  selected: {grounds},
                  onSelectionChanged: (s) => showGrounds(s.first),
                ),
              ),
            Expanded(
              child: AsyncView(
                value: ref.watch(contactActivityProvider),
                onRetry: () => ref.invalidate(contactActivityProvider),
                data: (all) {
                  final shown = all.where((a) => grounds == null || a.isGround == grounds).toList();
                  return RefreshIndicator(
                    onRefresh: () => ref.refresh(contactActivityProvider.future),
                    child: shown.isEmpty
                        ? ListView(
                            // Scrollable, so pull-to-refresh still works.
                            children: const [
                              SizedBox(height: 120),
                              EmptyState(icon: Icons.campaign_outlined, message: AppStrings.noContactActivity),
                            ],
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _Totals(shown: shown),
                              Expanded(
                                child: WebCardListView(
                                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                                  itemCount: shown.length,
                                  itemBuilder: (context, i) => _ActivityCard(activity: shown[i]),
                                ),
                              ),
                            ],
                          ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// How many calls, messages and bookings, and from how many people.
class _Totals extends StatelessWidget {
  final List<ContactActivity> shown;

  const _Totals({required this.shown});

  @override
  Widget build(BuildContext context) {
    int count(String method) => shown.where((a) => a.method == method).length;
    final people = shown.map((a) => a.person).whereType<String>().toSet().length;
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            AppStrings.contactTotals(
              calls: count(ContactMethod.call),
              whatsapps: count(ContactMethod.whatsapp),
              bookings: count(ContactMethod.booking),
            ),
            style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          Text(AppStrings.peopleCount(people)),
          const SizedBox(height: 4),
          Text(AppStrings.contactActivityNote, style: text.bodySmall?.copyWith(color: context.palette.muted)),
        ],
      ),
    );
  }
}

class _ActivityCard extends StatelessWidget {
  final ContactActivity activity;

  const _ActivityCard({required this.activity});

  @override
  Widget build(BuildContext context) {
    final a = activity;
    final p = context.palette;
    final muted = TextStyle(color: p.muted);
    final name = [a.userName, a.userEmail].whereType<String>().where((s) => s.trim().isNotEmpty).firstOrNull;
    final who = a.userId != null
        ? name ?? AppStrings.player
        : a.isVisitor
            ? AppStrings.visitorNotLoggedIn
            : AppStrings.deletedAccount;
    final phone = a.userPhone;
    final what = [
      AppStrings.contactMethodLabel(a.method),
      a.placeName,
      if (a.bookingStatus case final status?) AppStrings.bookingStatusLabel(status),
    ].where((s) => s.isNotEmpty).join(' · ');
    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: IconTile(
          icon: switch (a.method) {
            ContactMethod.whatsapp => Icons.chat_outlined,
            ContactMethod.booking => Icons.event_available_outlined,
            _ => Icons.call_outlined,
          },
        ),
        title: Text(who, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(what),
            Text(a.area.isEmpty ? AppStrings.areaNotKnown : a.area, style: a.area.isEmpty ? muted : null),
            if (a.userId != null) Text(phone ?? AppStrings.noPhoneOnAccount, style: phone == null ? muted : null),
            Text(AppStrings.timeAgo(a.createdAt), style: muted),
          ],
        ),
        trailing: phone != null && LauncherUtils.canCall
            ? IconButton(
                icon: const Icon(Icons.call_rounded),
                tooltip: AppStrings.call,
                onPressed: () => LauncherUtils.call(phone),
              )
            : null,
      ),
    );
  }
}
