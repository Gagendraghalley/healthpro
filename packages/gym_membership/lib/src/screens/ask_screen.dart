import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:health_pro_core/health_pro_core.dart';

import '../data/ask_data.dart';
import '../data/dashboard_data.dart';
import '../data/gym_models.dart';
import '../data/gym_repository.dart';
import '../data/reports_data.dart';
import '../gym_permissions.dart';
import '../gym_routes.dart';
import '../widgets/gym_widgets.dart';

/// Ask AI: a gym's staff ask in their own words ("busiest hours this
/// month?", "who hasn't come in two weeks?", "when did Pema last come?",
/// "how do I renew a member?"). The AI (Cloudflare Workers AI, through the
/// ask-ai Edge Function) only chooses which of the app's reports answers it,
/// or writes a short how-to from Health Pro's guide. The chart or list is
/// worked out here from the gym's records, as the person's role allows, so
/// the numbers are the app's own and members' details never leave
/// Health Pro. Suggestions skip the AI and don't count.
///
/// It opens from the floating Ask AI button on the gym's pages
/// ([GymAssistantPanel]); this is the same conversation full size.
class AskScreen extends ConsumerWidget {
  final String venueId;

  const AskScreen({super.key, required this.venueId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chat = ref.watch(askChatProvider(venueId));
    return GymStaffPage(
      venueId: venueId,
      title: 'Ask AI',
      builder: (context, access) => AppPage(
        title: 'Ask AI',
        body: AskChat(
          access: access,
          // Under the bar, once there's a conversation to clear.
          header: chat.turns.isEmpty
              ? null
              : PageActions(
                  text: '${access.venue.name} · your service\'s records',
                  bottom: 12,
                  children: [
                    ButtonShortcut(
                      'N',
                      label: 'Start again',
                      child: OutlinedButton.icon(
                        onPressed: chat.busy ? null : ref.read(askChatProvider(venueId).notifier).startAgain,
                        style: OutlinedButton.styleFrom(minimumSize: PageActions.buttonSize),
                        icon: const Icon(Icons.restart_alt_rounded, size: 20),
                        label: ShortcutLabel('Start again', 'N'),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

/// A gym's Ask AI in the floating panel, for its staff; anyone else there
/// gets Health Pro's assistant.
class GymAssistantPanel extends ConsumerWidget {
  final String venueId;

  const GymAssistantPanel({super.key, required this.venueId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final access = ref.watch(venueAccessProvider(venueId));
    final a = access.valueOrNull;
    if (access.hasValue && (a == null || !gymModuleRuns(a.venue))) return const HealthProAssistantPanel();
    final chat = ref.watch(askChatProvider(venueId));
    return AssistantPanel(
      title: 'Ask AI',
      subtitle: a == null ? null : '${a.venue.name} · your service\'s records',
      actions: [
        if (chat.turns.isNotEmpty)
          IconButton(
            tooltip: 'Start again',
            icon: const Icon(Icons.restart_alt_rounded),
            onPressed: chat.busy ? null : ref.read(askChatProvider(venueId).notifier).startAgain,
          ),
        IconButton(
          tooltip: 'Open full size',
          icon: const Icon(Icons.open_in_full_rounded),
          onPressed: () => assistantGo(context, GymRoutes.askFor(venueId)),
        ),
      ],
      child: a == null ? const LoadingSkeleton.rows() : AskChat(access: a, compact: true),
    );
  }
}

/// The conversation: questions about the gym, answered from its records.
class AskChat extends ConsumerWidget {
  final VenueAccess access;
  final bool compact;

  /// On the full-size page: its buttons, under the top bar.
  final Widget? header;

  const AskChat({super.key, required this.access, this.compact = false, this.header});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = access.venue.id;
    final chat = ref.watch(askChatProvider(id));
    final notifier = ref.read(askChatProvider(id).notifier);
    final seesReports = access.can(GymPermission.members);
    final suggestions = [
      for (final s in askSuggestions)
        if (s.reply.report!.allowedFor(access)) AssistantSuggestion(s.label, () => notifier.suggest(s.label, s.reply)),
    ];
    return AssistantConversationView<AskReply>(
      compact: compact,
      header: header,
      chat: chat,
      hint: 'Ask about your service…',
      suggestions: suggestions,
      onAsk: notifier.ask,
      onRetry: notifier.retryLast,
      welcome: AssistantWelcome(
        title: 'Ask about ${access.venue.name}',
        intro: seesReports
            ? 'Ask in your own words about members, visits, packages and money, '
                'or how to do something in Health Pro. English works best.'
            : 'Ask in your own words how to do something in Health Pro. English works best.',
        points: [
          if (seesReports)
            (Icons.insights_rounded, "Charts and lists come from your service's own records, as your role allows."),
          (Icons.lock_outline_rounded, "Only your question is sent to the AI (Cloudflare). Members' details stay in Health Pro."),
          if (suggestions.isNotEmpty)
            (Icons.bolt_rounded, "Suggestions answer straight away and don't count against today's questions."),
        ],
        suggestions: suggestions,
        examples: seesReports
            ? 'Or ask, for example: "Who hasn\'t come since last week?" · "When did Pema last come?" · '
                '"How do I renew a member?"'
            : 'Or ask, for example: "How do I check someone in without their card?" · "How do I register a member?"',
      ),
      answer: (context, reply) => switch (reply.kind) {
        AskKind.report => _ReportAnswer(access: access, reply: reply),
        AskKind.help => _HelpAnswer(access: access, reply: reply),
        AskKind.other => PosSection(
            title: 'Ask AI',
            child: Text(reply.answer ?? askWhatICanDo, style: const TextStyle(height: 1.45)),
          ),
      },
    );
  }
}

/// A how-to, from Health Pro's guide, with the page that does it.
class _HelpAnswer extends StatelessWidget {
  final VenueAccess access;
  final AskReply reply;

  const _HelpAnswer({required this.access, required this.reply});

  @override
  Widget build(BuildContext context) {
    final page = reply.page;
    final muted = context.brand.muted;
    return PosSection(
      title: page == null ? 'How to' : 'How to · ${page.label}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(reply.answer ?? 'The ${page!.label} page does that.', style: const TextStyle(height: 1.45)),
          if (page != null) ...[
            const SizedBox(height: 12),
            if (access.can(page.permission))
              FilledButton.tonalIcon(
                onPressed: () => assistantGo(context, page.route(access.venue.id)),
                icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                label: Text('Open ${page.label}'),
              )
            else
              Text("Your role here doesn't include ${page.label}. Ask the service's owner if you need it.",
                  style: TextStyle(color: muted)),
          ],
          const SizedBox(height: 10),
          Text("Written by AI from Health Pro's guide.", style: TextStyle(color: muted, fontSize: 12)),
        ],
      ),
    );
  }
}

/// '1 visit', '3 visits'.
String _count(int n, String one, [String? many]) => '$n ${n == 1 ? one : many ?? '${one}s'}';

/// Where the largest of [points] is, or null when they're all 0.
int? _best(List<({String label, num value})> points) {
  int? best;
  for (var i = 0; i < points.length; i++) {
    if (points[i].value > 0 && (best == null || points[i].value > points[best].value)) best = i;
  }
  return best;
}

/// A report, worked out from the gym's records: a sentence that answers the
/// question, then the chart or list.
class _ReportAnswer extends ConsumerWidget {
  final VenueAccess access;
  final AskReply reply;

  const _ReportAnswer({required this.access, required this.reply});

  AskReport get report => reply.report!;
  String get id => access.venue.id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final title = report.overPeriod ? '${report.title} · ${reply.period.label}' : report.title;
    if (!report.allowedFor(access)) {
      return PosSection(
        title: report.title,
        child: Text("Your role here doesn't include this. Ask the service's owner if you need it.",
            style: TextStyle(color: context.brand.muted)),
      );
    }
    final today = BhutanTime.today();
    final Widget body = switch (report) {
      AskReport.visitsOverTime || AskReport.busiestDays || AskReport.busiestHours || AskReport.topMembers =>
        _visits(context, ref, today),
      AskReport.revenue || AskReport.revenueByMethod => _money(context, ref, today),
      AskReport.newMembers => _newMembers(context, ref, today),
      AskReport.inactiveMembers => _notComing(context, ref, today),
      AskReport.findMember => _find(context, ref, today),
      AskReport.packageMix || AskReport.memberCounts || AskReport.endingSoon || AskReport.renewalRate =>
        _memberships(context, ref, today),
    };
    final (link, route) = switch (report) {
      AskReport.revenue || AskReport.revenueByMethod => ('Income', GymRoutes.incomeFor(id)),
      AskReport.endingSoon || AskReport.inactiveMembers || AskReport.findMember || AskReport.topMembers =>
        ('Members', GymRoutes.membersFor(id)),
      _ => ('Reports', GymRoutes.reportsFor(id)),
    };
    return PosSection(
      title: title,
      flush: true,
      trailing: ConsoleLink(label: link, onPressed: () => assistantGo(context, route)),
      child: body,
    );
  }

  /// [build] once all of [values] have loaded: a skeleton until then, or
  /// what went wrong.
  Widget _when(BuildContext context, List<AsyncValue<Object?>> values, VoidCallback retry, Widget Function() build) {
    for (final v in values) {
      if (v.hasError && !v.hasValue) {
        return Padding(
          padding: _Answer.inset,
          child: Row(
            children: [
              Expanded(child: Text(friendlyError(v.error!), style: TextStyle(color: context.brand.muted))),
              TextButton(onPressed: retry, child: const Text('Try again')),
            ],
          ),
        );
      }
    }
    if (values.any((v) => !v.hasValue)) {
      return const Padding(padding: _Answer.inset, child: LoadingSkeleton.rows());
    }
    return build();
  }

  Widget _visits(BuildContext context, WidgetRef ref, DateTime today) {
    final since = reply.period.from(today);
    final key = (venueId: id, since: since);
    final value = ref.watch(gymCheckInsSinceProvider(key));
    return _when(context, [value], () => ref.invalidate(gymCheckInsSinceProvider(key)), () {
      final visits = value.value!;
      final period = reply.period.description;
      final capped = visits.length >= 5000 ? 'Counting the latest 5,000 check-ins.' : null;
      String none() => 'No check-ins in $period.';
      switch (report) {
        case AskReport.busiestDays:
          final points = checkInsByWeekday(visits);
          final best = _best(points);
          return _Answer(
            summary: best == null
                ? none()
                : '${weekdayNames[best]}s are the busiest: ${_count(points[best].value.toInt(), 'check-in')} in $period.',
            note: capped,
            child: best == null
                ? null
                : ConsoleBarChart(
                    name: 'Check-ins by day of the week', points: points, format: (v) => '${v.round()}', color: BrandColors.orange),
          );
        case AskReport.busiestHours:
          final points = checkInsByHour(visits);
          final best = _best(points);
          return _Answer(
            summary: best == null
                ? none()
                : '${hourSpan(points[best].label)} is the busiest hour: '
                    '${_count(points[best].value.toInt(), 'check-in')} in $period.',
            note: capped,
            child: best == null
                ? null
                : ConsoleBarChart(
                    name: 'Check-ins by hour', points: points, format: (v) => '${v.round()}', color: BrandColors.blue),
          );
        case AskReport.topMembers:
          final top = regulars(visits, top: 8);
          return _Answer(
            summary: top.isEmpty ? none() : '${top.first.name} came most: ${_count(top.first.visits, 'visit')} in $period.',
            note: capped,
            child: top.isEmpty
                ? null
                : _MemberRows(venueId: id, rows: [
                    for (final (i, r) in top.indexed)
                      (
                        name: r.name,
                        code: null,
                        subtitle: null,
                        place: i + 1,
                        trailing: Text(_count(r.visits, 'visit'), style: _MemberRows.strong(context)),
                        gymMemberId: r.gymMemberId,
                      ),
                  ]),
          );
        default:
          final days = BhutanTime.daysBetween(since, today) + 1;
          return _Answer(
            summary: visits.isEmpty
                ? none()
                : '${_count(visits.length, 'check-in')} in $period: ${(visits.length / days).toStringAsFixed(1)} a day.',
            note: capped,
            child: visits.isEmpty
                ? null
                : ConsoleBarChart(
                    name: 'Check-ins',
                    points: [for (final p in visitSeries(visits, today, reply.period.range)) (label: p.label, value: p.amount)],
                    format: (v) => '${v.round()}',
                    color: BrandColors.orange,
                  ),
          );
      }
    });
  }

  Widget _money(BuildContext context, WidgetRef ref, DateTime today) {
    final key = (
      venueId: id,
      moduleKey: gymModuleKey,
      from: bhutanMidnightUtc(reply.period.from(today)),
      to: bhutanMidnightUtc(DateTime(today.year, today.month, today.day + 1)),
    );
    final value = ref.watch(venuePaymentsProvider(key));
    return _when(context, [value], () => ref.invalidate(venuePaymentsProvider(key)), () {
      final payments = value.value!.where((p) => p.isCompleted).toList();
      final total = payments.fold(0, (s, p) => s + p.amount);
      final period = reply.period.description;
      if (report == AskReport.revenueByMethod) {
        final methods = revenueByMethod(payments);
        return _Answer(
          summary: methods.isEmpty
              ? 'No payments in $period.'
              : 'Most came by ${methods.first.label}: ${formatNu(methods.first.amount)} of ${formatNu(total)} '
                  '(${(100 * methods.first.amount / total).round()}%) in $period.',
          child: methods.isEmpty
              ? null
              : Column(children: [
                  for (final (i, m) in methods.indexed)
                    ConsoleShareRow(
                        color: chartColor(context, i), label: m.label, value: formatNu(m.amount), share: m.amount / total),
                ]),
        );
      }
      return _Answer(
        summary: total == 0 ? 'No payments in $period.' : '${formatNu(total)} received in $period.',
        child: total == 0
            ? null
            : SizedBox(
                height: 220,
                child: ConsoleLineChart(
                  name: 'Revenue',
                  noneText: 'no payments yet',
                  points: [for (final p in revenueSeries(payments, today, reply.period.range)) (label: p.label, value: p.amount)],
                  format: (v) => formatNu(v),
                ),
              ),
      );
    });
  }

  Widget _newMembers(BuildContext context, WidgetRef ref, DateTime today) {
    final value = ref.watch(gymMembersProvider(id));
    return _when(context, [value], () => ref.invalidate(gymMembersProvider(id)), () {
      final members = value.value!;
      final from = reply.period.from(today);
      final joined = members.where((m) => !m.joinedOn.isBefore(from) && !m.joinedOn.isAfter(today)).length;
      return _Answer(
        summary: joined == 0
            ? 'Nobody joined in ${reply.period.description}.'
            : '${_count(joined, 'new member')} in ${reply.period.description}.',
        child: joined == 0
            ? null
            : ConsoleBarChart(
                name: 'New members',
                points: [for (final p in joinedSeries(members, today, reply.period.range)) (label: p.label, value: p.amount)],
                format: (v) => '${v.round()}',
              ),
      );
    });
  }

  Widget _memberships(BuildContext context, WidgetRef ref, DateTime today) {
    final value = ref.watch(gymSubscriptionsProvider(id));
    return _when(context, [value], () => ref.invalidate(gymSubscriptionsProvider(id)), () {
      final subs = value.value!;
      switch (report) {
        case AskReport.packageMix:
          final mix = packageMix(subs, today);
          final total = mix.fold(0, (s, p) => s + p.members);
          return _Answer(
            summary: mix.isEmpty
                ? 'Nobody is on a package today.'
                : '${_count(total, 'member')} on a package today; ${mix.first.name} has the most (${mix.first.members}).',
            child: mix.isEmpty
                ? null
                : Column(children: [
                    for (final (i, p) in mix.indexed)
                      ConsoleShareRow(
                          color: chartColor(context, i), label: p.name, value: '${p.members}', share: p.members / total),
                  ]),
          );
        case AskReport.memberCounts:
          final s = memberStanding(subs, today);
          final all = s.active + s.expired + s.waiting;
          double share(int n) => all == 0 ? 0 : n / all;
          return _Answer(
            summary: '${s.active} active, ${s.expired} whose package ended'
                '${s.waiting > 0 ? ', ${s.waiting} waiting for payment' : ''}.',
            child: Column(children: [
              ConsoleShareRow(color: BrandColors.green, label: 'Active', value: '${s.active}', share: share(s.active)),
              ConsoleShareRow(color: BrandColors.red, label: 'Ended', value: '${s.expired}', share: share(s.expired)),
              if (s.waiting > 0)
                ConsoleShareRow(color: BrandColors.amber, label: 'Waiting', value: '${s.waiting}', share: share(s.waiting)),
            ]),
          );
        case AskReport.renewalRate:
          final period = reply.period.description;
          final r = renewals(subs, reply.period.from(today), today);
          if (r.ended == 0) return _Answer(summary: "No package ended in $period, so there's nothing to count yet.");
          return _Answer(
            summary: '${(100 * r.renewed / r.ended).round()}% renewed: ${r.renewed} of the '
                '${_count(r.ended, 'member')} whose package ended in $period.',
            child: Column(children: [
              ConsoleShareRow(color: BrandColors.green, label: 'Renewed', value: '${r.renewed}', share: r.renewed / r.ended),
              ConsoleShareRow(
                  color: BrandColors.red,
                  label: 'Not renewed',
                  value: '${r.ended - r.renewed}',
                  share: (r.ended - r.renewed) / r.ended),
            ]),
          );
        default:
          final days = reply.days ?? 7;
          final when = days == 1 ? 'today' : 'in the next $days days';
          final ending = endingWithin(subs, today, days);
          return _Answer(
            summary: ending.isEmpty
                ? 'No package ends $when.'
                : '${_count(ending.length, 'package')} ${ending.length == 1 ? 'ends' : 'end'} $when.',
            note: ending.isEmpty ? null : 'Renew them from their page.',
            child: ending.isEmpty
                ? null
                : _MemberRows(venueId: id, rows: [
                    for (final s in ending)
                      (
                        name: s.memberDisplayName,
                        code: null,
                        subtitle: '${s.planName} · ends ${formatShortDate(s.endDate!)}',
                        place: null,
                        trailing: SubscriptionStatusChip(subscription: s),
                        gymMemberId: s.gymMemberId,
                      ),
                  ]),
          );
      }
    });
  }

  Widget _notComing(BuildContext context, WidgetRef ref, DateTime today) {
    final days = reply.days ?? 14;
    final key = (venueId: id, since: DateTime(today.year, today.month, today.day - (days - 1)));
    final subs = ref.watch(gymSubscriptionsProvider(id));
    final visits = ref.watch(gymCheckInsSinceProvider(key));
    return _when(context, [subs, visits], () {
      ref.invalidate(gymSubscriptionsProvider(id));
      ref.invalidate(gymCheckInsSinceProvider(key));
    }, () {
      final away = notComingMembers(subs.value!, visits.value!, today, days);
      return _Answer(
        summary: away.isEmpty
            ? 'Everyone with a package has come in the last $days days.'
            : '${_count(away.length, 'member')} with a package ${away.length == 1 ? "hasn't" : "haven't"} '
                'come in the last $days days.',
        note: away.isEmpty ? null : 'A call or a WhatsApp from their page can bring them back.',
        child: away.isEmpty
            ? null
            : _MemberRows(venueId: id, rows: [
                for (final s in away)
                  (
                    name: s.memberDisplayName,
                    code: null,
                    subtitle: s.memberPhone == null ? s.planName : '${s.planName} · ${s.memberPhone}',
                    place: null,
                    trailing: SubscriptionStatusChip(subscription: s),
                    gymMemberId: s.gymMemberId,
                  ),
              ]),
      );
    });
  }

  Widget _find(BuildContext context, WidgetRef ref, DateTime today) {
    final key = (venueId: id, since: DateTime(today.year, today.month, today.day - 89));
    final members = ref.watch(gymMembersProvider(id));
    final subs = ref.watch(gymSubscriptionsProvider(id));
    final visits = ref.watch(gymCheckInsSinceProvider(key));
    return _when(context, [members, subs, visits], () {
      ref.invalidate(gymMembersProvider(id));
      ref.invalidate(gymSubscriptionsProvider(id));
      ref.invalidate(gymCheckInsSinceProvider(key));
    }, () {
      final name = reply.name ?? '';
      final found = findMembers(members.value!, name);
      final last = lastVisits(visits.value!);
      GymSubscription? latest(String memberId) {
        final mine = subs.value!.where((s) => s.memberId == memberId && s.status != SubscriptionStatus.cancelled).toList();
        if (mine.isEmpty) return null;
        return mine.firstWhere((s) => s.isCurrentOn(today), orElse: () {
          mine.sort((a, b) => (b.endDate ?? b.requestedAt).compareTo(a.endDate ?? a.requestedAt));
          return mine.first;
        });
      }

      String lastCame(String memberId) {
        final at = last[memberId];
        if (at == null) return 'No visit in 90 days';
        final day = BhutanTime.dateOnly(BhutanTime.toBhutan(at));
        return day == today ? 'Came today' : 'Last came ${formatShortDate(day)}';
      }

      return _Answer(
        summary: found.isEmpty
            ? 'No member matches "$name".'
            : found.length == 1
                ? '1 member matches "$name".'
                : '${found.length} members match "$name".',
        note: found.isEmpty ? 'Try their phone number or member code.' : null,
        child: found.isEmpty
            ? null
            : _MemberRows(venueId: id, rows: [
                for (final m in found)
                  () {
                    final s = latest(m.id);
                    return (
                      name: m.fullName,
                      code: m.code,
                      subtitle: '${s?.planName ?? 'No package'} · ${lastCame(m.id)}',
                      place: null,
                      trailing: s == null
                          ? StatusChip(label: 'No package', color: context.brand.muted)
                          : SubscriptionStatusChip(subscription: s) as Widget,
                      gymMemberId: m.id,
                    );
                  }(),
              ]),
      );
    });
  }
}

/// A report's answer: the sentence that answers the question, then what
/// shows it. Members' rows run to the card's edges; the rest is held in.
class _Answer extends StatelessWidget {
  final String summary;
  final Widget? child;
  final String? note;

  const _Answer({required this.summary, this.child, this.note});

  static const inset = EdgeInsets.fromLTRB(18, 14, 18, 16);

  @override
  Widget build(BuildContext context) {
    final rows = child is _MemberRows;
    final note = this.note == null
        ? null
        : Text(this.note!, style: TextStyle(color: context.brand.muted, fontSize: 12.5));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: rows ? inset.copyWith(bottom: 14) : inset,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(summary,
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, height: 1.4, color: ConsoleInk.of(context).heading)),
              // Over the rows, so it isn't lost under a long list.
              if (rows && note != null) ...[const SizedBox(height: 4), note],
              if (!rows && child != null) ...[const SizedBox(height: 16), child!],
              if (!rows && note != null) ...[const SizedBox(height: 10), note],
            ],
          ),
        ),
        if (rows) child!,
      ],
    );
  }
}

typedef _MemberRow = ({String name, String? code, String? subtitle, int? place, Widget? trailing, String? gymMemberId});

/// Members in an answer, each opening their page; the first [limit], then
/// the way to the rest.
class _MemberRows extends StatelessWidget {
  final String venueId;
  final List<_MemberRow> rows;

  const _MemberRows({required this.venueId, required this.rows});

  static const limit = 8;

  static TextStyle strong(BuildContext context) => TextStyle(
      fontSize: 14.5, fontWeight: FontWeight.w700, color: ConsoleInk.of(context).heading, fontFeatures: const [FontFeature.tabularFigures()]);

  @override
  Widget build(BuildContext context) {
    final line = Divider(height: 1, thickness: 1, color: context.brand.glassBorder);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // A ranking has its places for numbers.
        for (final (i, r) in rows.take(limit).indexed) ...[line, if (r.place != null) _row(context, r) else SerialRow(serial: i + 1, child: _row(context, r))],
        if (rows.length > limit) ...[
          line,
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: ConsoleLink(
                label: '${rows.length - limit} more in Members',
                onPressed: () => assistantGo(context, GymRoutes.membersFor(venueId)),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _row(BuildContext context, _MemberRow r) {
    final brand = context.brand;
    final onTap = r.gymMemberId == null ? null : () => assistantGo(context, GymRoutes.memberFor(venueId, r.gymMemberId!));
    return InkWell(
      onTap: onTap,
      hoverColor: brand.accent.withValues(alpha: brand.isLight ? 0.04 : 0.08),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 10, 14, 10),
        child: Row(children: [
          if (r.place != null)
            SizedBox(
              width: 26,
              child: Text('${r.place}', style: strong(context).copyWith(fontSize: 13, color: brand.muted)),
            ),
          PersonAvatar(name: r.name, radius: 18),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(r.code == null ? r.name : '${r.name} · ${r.code}',
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: strong(context)),
              if (r.subtitle != null) ...[
                const SizedBox(height: 2),
                Text(r.subtitle!, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: brand.muted)),
              ],
            ]),
          ),
          if (r.trailing != null) ...[const SizedBox(width: 12), r.trailing!],
          // Its room is kept where there is no page to open.
          SizedBox(
            width: 24,
            child: onTap == null
                ? null
                : Align(alignment: Alignment.centerRight, child: Icon(Icons.chevron_right_rounded, size: 18, color: brand.muted)),
          ),
        ]),
      ),
    );
  }
}
