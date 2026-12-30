import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:health_pro_core/health_pro_core.dart';

import '../data/gym_models.dart';
import '../data/registered_member.dart';
import 'member_photo.dart';

/// The top of a member's page: their photo in a ring of their standing's
/// colour, their name, [chips] and [actions], a ring of the days their
/// package has left, and three figures from their record (visits in the last
/// 30 days, the last visit, paid until), on a soft wash of that colour. A
/// figure with its callback ([onVisits], [onLastVisit], [onPaidUntil]) opens
/// what's behind it.
class MemberHero extends StatelessWidget {
  final GymMember member;
  final MemberStanding standing;

  /// Days left through [until], today included; null with nothing paid ahead.
  final int? daysLeft;

  /// Days from the running package's start to [until], for the ring's share.
  final int? spanDays;
  final DateTime? until;
  final List<GymCheckIn> visits;
  final DateTime today;
  final List<Widget> chips;
  final Widget actions;
  final VoidCallback? onVisits;
  final VoidCallback? onLastVisit;
  final VoidCallback? onPaidUntil;

  const MemberHero({
    super.key,
    required this.member,
    required this.standing,
    required this.daysLeft,
    required this.spanDays,
    required this.until,
    required this.visits,
    required this.today,
    required this.chips,
    required this.actions,
    this.onVisits,
    this.onLastVisit,
    this.onPaidUntil,
  });

  /// The standing's colour, as its chip has it.
  Color _tone(BuildContext context) {
    final brand = context.brand;
    return switch (standing) {
      MemberStanding.active => (daysLeft ?? 99) <= 7 ? brand.warning : brand.success,
      MemberStanding.paused => brand.warning,
      MemberStanding.upcoming => context.colors.tertiary,
      MemberStanding.ended => brand.danger,
      MemberStanding.none => brand.muted,
    };
  }

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    final tone = _tone(context);
    final recent = visits.where((v) => BhutanTime.daysBetween(BhutanTime.dateOnly(BhutanTime.toBhutan(v.checkedInAt)), today) < 30).length;
    final last = visits.firstOrNull;
    final lastDay = last == null ? null : BhutanTime.dateOnly(BhutanTime.toBhutan(last.checkedInAt));
    final lastText = last == null
        ? 'None yet'
        : '${lastDay == today ? 'Today' : formatShortDate(lastDay!)} · ${formatTime(last.checkedInAt)}';

    return StepIn(
      child: DecoratedBox(
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), boxShadow: brand.cardShadow),
        child: Card(
          clipBehavior: Clip.antiAlias,
          child: Stack(
            children: [
              // The standing's colour, faint, across the top.
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: 150,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [tone.withValues(alpha: brand.isLight ? 0.1 : 0.14), tone.withValues(alpha: 0)],
                    ),
                  ),
                ),
              ),
              LayoutBuilder(
                builder: (context, c) {
                  final narrow = c.maxWidth < 520;
                  return Padding(
                    padding: EdgeInsets.all(narrow ? 16 : 20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            _PhotoRing(member: member, tone: tone, size: narrow ? 72 : 92),
                            SizedBox(width: narrow ? 14 : 18),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    member.fullName,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: narrow ? 20 : 24,
                                      height: 1.15,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: narrow ? -0.2 : -0.4,
                                      color: ink.heading,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Wrap(spacing: 8, runSpacing: 6, children: chips),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            _DaysRing(standing: standing, daysLeft: daysLeft, spanDays: spanDays, tone: tone, size: narrow ? 72 : 92),
                          ],
                        ),
                        const SizedBox(height: 16),
                        actions,
                        const SizedBox(height: 18),
                        Divider(height: 1, color: brand.glassBorder),
                        const SizedBox(height: 14),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: _Fact(icon: Icons.login_rounded, label: 'Visits, 30 days', value: '$recent', onTap: onVisits)),
                            Expanded(child: _Fact(icon: Icons.schedule_rounded, label: 'Last visit', value: lastText, onTap: onLastVisit)),
                            Expanded(
                              child: _Fact(
                                icon: Icons.event_available_rounded,
                                label: 'Paid until',
                                value: until == null ? '—' : formatDate(until!),
                                onTap: onPaidUntil,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Their photo inside a ring running from their standing's colour into the
/// theme's, a hairline of the card between.
class _PhotoRing extends StatelessWidget {
  final GymMember member;
  final Color tone;
  final double size;

  const _PhotoRing({required this.member, required this.tone, required this.size});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: SweepGradient(colors: [tone, Color.lerp(tone, context.brand.accent, 0.6)!, tone]),
        boxShadow: [BoxShadow(color: tone.withValues(alpha: 0.25), blurRadius: 16, spreadRadius: -4, offset: const Offset(0, 6))],
      ),
      child: Container(
        padding: const EdgeInsets.all(2.5),
        decoration: BoxDecoration(shape: BoxShape.circle, color: Theme.of(context).cardTheme.color ?? context.colors.surface),
        child: MemberPhoto(path: member.photoPath, photoUrl: member.avatarUrl, name: member.fullName, size: size),
      ),
    );
  }
}

/// The days their package has left, as a ring that sweeps to its share of
/// the paid stretch, the number in its middle; or what their standing is.
class _DaysRing extends StatelessWidget {
  final MemberStanding standing;
  final int? daysLeft;
  final int? spanDays;
  final Color tone;
  final double size;

  const _DaysRing({required this.standing, required this.daysLeft, required this.spanDays, required this.tone, required this.size});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    final days = daysLeft;
    final span = spanDays;
    final share = switch (standing) {
      MemberStanding.active when days != null && span != null && span > 0 => (days / span).clamp(0.04, 1.0),
      MemberStanding.active || MemberStanding.paused || MemberStanding.upcoming => 1.0,
      MemberStanding.ended || MemberStanding.none => 0.0,
    };
    final (IconData? icon, String caption) = switch (standing) {
      MemberStanding.active when days != null => (null, days == 1 ? 'last day' : 'days left'),
      MemberStanding.active => (Icons.check_rounded, 'active'),
      MemberStanding.paused => (Icons.pause_rounded, 'paused'),
      MemberStanding.upcoming => (Icons.event_rounded, 'starts soon'),
      MemberStanding.ended => (Icons.history_rounded, 'ended'),
      MemberStanding.none => (Icons.remove_rounded, 'no package'),
    };
    return Semantics(
      label: icon == null ? '$days $caption' : caption,
      child: ExcludeSemantics(
        child: SizedBox.square(
          dimension: size,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: share),
            duration: Motion.of(context, const Duration(milliseconds: 1100)),
            curve: Motion.arrive,
            builder: (context, t, child) => CustomPaint(
              painter: _RingPainter(share: t, tone: tone, track: brand.glassBorder),
              child: child,
            ),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon == null)
                    Text(
                      '$days',
                      style: TextStyle(
                        fontSize: size * 0.28,
                        height: 1,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.5,
                        color: ink.heading,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    )
                  else
                    Icon(icon, size: size * 0.26, color: brand.readable(tone)),
                  const SizedBox(height: 3),
                  Text(caption, style: TextStyle(fontSize: size < 80 ? 9.5 : 10.5, fontWeight: FontWeight.w700, color: brand.muted)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  final double share;
  final Color tone;
  final Color track;

  const _RingPainter({required this.share, required this.tone, required this.track});

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.shortestSide * 0.085;
    final rect = Offset.zero & size;
    final ring = rect.deflate(stroke / 2);
    canvas.drawArc(
      ring,
      0,
      math.pi * 2,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = track,
    );
    if (share <= 0) return;
    final sweep = math.pi * 2 * share;
    canvas.drawArc(
      ring,
      -math.pi / 2,
      sweep,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..shader = SweepGradient(
          startAngle: -math.pi / 2,
          endAngle: -math.pi / 2 + math.max(sweep, 0.01),
          colors: [Color.lerp(tone, Colors.white, 0.25)!, tone],
          transform: const GradientRotation(0),
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.share != share || old.tone != tone || old.track != track;
}

/// One figure under the header: a small icon and label over the value; with
/// [onTap], a chevron says it opens.
class _Fact extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final VoidCallback? onTap;

  const _Fact({required this.icon, required this.label, required this.value, this.onTap});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    final body = Padding(
      padding: EdgeInsets.fromLTRB(onTap == null ? 0 : 6, onTap == null ? 0 : 4, 8, onTap == null ? 0 : 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 14, color: brand.muted),
              const SizedBox(width: 5),
              Flexible(
                child: Text(label,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: brand.muted)),
              ),
              if (onTap != null) Icon(Icons.chevron_right_rounded, size: 15, color: brand.muted),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            value,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 15,
              height: 1.25,
              fontWeight: FontWeight.w800,
              color: ink.heading,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return body;
    // The ink reaches a little past the text, which keeps its place.
    return Transform.translate(
      offset: const Offset(-6, 0),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(onTap: onTap, borderRadius: BorderRadius.circular(10), child: body),
      ),
    );
  }
}
