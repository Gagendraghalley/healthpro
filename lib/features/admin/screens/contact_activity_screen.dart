import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/error_messages.dart';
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
/// WhatsApp on a ground's page, and each ground booked in the app, newest
/// first, with who (their name and phone), where they were, roughly, and
/// whether on the website or in an app; on top, the website's visits
/// (section 29), and how many of each and from how many people. The buttons
/// above pick how far back.
class ContactActivityScreen extends ConsumerWidget {
  const ContactActivityScreen({super.key});

  static const _dayChoices = [7, 30, 90];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final days = ref.watch(contactActivityDaysProvider);
    void showDays(int? d) => ref.read(contactActivityDaysProvider.notifier).state = d;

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
            Expanded(
              child: AsyncView(
                value: ref.watch(contactActivityProvider),
                onRetry: () => ref.invalidate(contactActivityProvider),
                data: (shown) {
                  // The website's visits first, scrolling with the rest.
                  final top = <Widget>[
                    const _WebsiteVisits(),
                    if (shown.isEmpty) ...const [
                      SizedBox(height: 48),
                      EmptyState(icon: Icons.campaign_outlined, message: AppStrings.noContactActivity),
                    ] else
                      _Totals(shown: shown),
                  ];
                  return RefreshIndicator(
                    onRefresh: () => Future.wait([
                      ref.refresh(contactActivityProvider.future),
                      ref.refresh(siteVisitsProvider.future),
                    ]),
                    // A wide browser window: the cards side by side.
                    child: WebLayout.isWide(context)
                        ? ListView(
                            padding: const EdgeInsets.only(bottom: 24),
                            children: [
                              ...top,
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 16),
                                child: WebCardGrid(
                                  minItemWidth: 340,
                                  equalHeights: false,
                                  children: [for (final a in shown) _ActivityCard(activity: a)],
                                ),
                              ),
                            ],
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.only(bottom: 24),
                            itemCount: top.length + shown.length,
                            itemBuilder: (context, i) => i < top.length
                                ? top[i]
                                : Padding(
                                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                                    child: _ActivityCard(activity: shown[i - top.length]),
                                  ),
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

/// How many visited the website in that time, from how many browsers and
/// which websites, and how many of them messaged a ground from it.
class _WebsiteVisits extends ConsumerWidget {
  const _WebsiteVisits();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final text = Theme.of(context).textTheme;
    final whatsapps = ref
        .watch(contactActivityProvider)
        .valueOrNull
        ?.where((a) => a.source == ContactSource.web && a.method == ContactMethod.whatsapp)
        .length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const IconTile(icon: Icons.language_rounded),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppStrings.websiteVisits,
                      style: text.labelLarge?.copyWith(color: p.muted, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    ref.watch(siteVisitsProvider).when(
                          loading: () => const Padding(
                            padding: EdgeInsets.symmetric(vertical: 10),
                            child: LinearProgressIndicator(),
                          ),
                          error: (e, _) => Text(ErrorMessages.from(e)),
                          data: (site) => Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                site.visits == 0
                                    ? AppStrings.noVisits
                                    : AppStrings.visitTotals(visits: site.visits, people: site.visitors),
                                style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                              ),
                              if (whatsapps != null) Text(AppStrings.whatsappsFromWebsite(whatsapps)),
                              if (site.visits > 0)
                                Text(site.referrers.isEmpty
                                    ? AppStrings.cameStraight
                                    : AppStrings.cameFrom(site.referrers)),
                            ],
                          ),
                        ),
                    const SizedBox(height: 4),
                    Text(AppStrings.websiteVisitsNote, style: text.bodySmall?.copyWith(color: p.muted)),
                  ],
                ),
              ),
            ],
          ),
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
      if (a.source case final source?) AppStrings.contactSourceLabel(source),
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
