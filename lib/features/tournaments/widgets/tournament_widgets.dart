import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/bhutan_time.dart';
import '../../../shared/models/tournament.dart';
import '../../../shared/models/tournament_match.dart';
import '../../../shared/models/tournament_team.dart';
import '../../../shared/widgets/brand_pattern.dart';
import '../../../shared/widgets/icon_tile.dart';
import '../../grounds/widgets/status_pill.dart';
import '../logic/standings.dart';
import '../providers/tournament_page.dart';

/// Tournaments' icon, wherever they show.
const tournamentIcon = Icons.emoji_events_outlined;

/// Second and third places, beside AppPalette.gold for the first: a podium,
/// the top scorers. Deep enough for white numbers on them, in both modes.
const medalSilver = Color(0xFF8E98A6);
const medalBronze = Color(0xFFB0703A);

/// A podium place's colour: gold, silver or bronze.
Color medalColor(BuildContext context, int place) => switch (place) {
      1 => context.palette.gold,
      2 => medalSilver,
      _ => medalBronze,
    };

/// An award's icon, wherever it shows.
IconData awardIcon(String kind) => switch (kind) {
      AwardKind.champion || AwardKind.runnerUp || AwardKind.thirdPlace => Icons.emoji_events_rounded,
      AwardKind.topScorer => Icons.sports_soccer_rounded,
      AwardKind.bestGoalkeeper => Icons.sports_handball_rounded,
      AwardKind.fairPlay => Icons.handshake_outlined,
      _ => Icons.star_rounded,
    };

/// A podium place as a medal: its number on a lit gold, silver or bronze disc.
class MedalBadge extends StatelessWidget {
  final int place;
  final double size;

  const MedalBadge({super.key, required this.place, this.size = 30});

  @override
  Widget build(BuildContext context) {
    final color = medalColor(context, place);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color.lerp(color, Colors.white, 0.35)!, color, Color.lerp(color, Colors.black, 0.18)!],
        ),
        boxShadow: [BoxShadow(color: color.withValues(alpha: 0.35), blurRadius: 8, offset: const Offset(0, 3))],
      ),
      child: Text(
        '$place',
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w900,
          fontSize: size * 0.46,
          shadows: const [Shadow(color: Color(0x55000000), blurRadius: 2, offset: Offset(0, 1))],
        ),
      ),
    );
  }
}

/// The champions, runners-up and third on a podium (2nd, 1st, 3rd from the
/// left). The steps rise in when it first shows, and a place's team fades
/// over when it changes. [teamIds]: each place's team, by award kind; a place
/// without one shows as not declared when [showEmpty], and is left out if not.
class WinnersPodium extends StatelessWidget {
  final TournamentPage page;
  final Map<String, String?> teamIds;
  final bool showEmpty;

  const WinnersPodium({super.key, required this.page, required this.teamIds, this.showEmpty = false});

  @override
  Widget build(BuildContext context) {
    final steps = [
      for (final (kind, place, height) in const [
        (AwardKind.runnerUp, 2, 52.0),
        (AwardKind.champion, 1, 76.0),
        (AwardKind.thirdPlace, 3, 38.0),
      ])
        if (showEmpty || teamIds[kind] != null) (kind: kind, place: place, height: height, teamId: teamIds[kind]),
    ];
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 800),
      curve: Curves.easeOutCubic,
      builder: (context, rise, _) => Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final s in steps)
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 300),
                    switchInCurve: Curves.easeOutBack,
                    transitionBuilder: (child, animation) => FadeTransition(
                      opacity: animation,
                      child: ScaleTransition(scale: Tween(begin: 0.8, end: 1.0).animate(animation), child: child),
                    ),
                    child: _PodiumTeam(key: ValueKey(s.teamId), page: page, kind: s.kind, place: s.place, teamId: s.teamId),
                  ),
                  const SizedBox(height: 10),
                  // The step's room is kept from the start, so nothing below moves as it rises.
                  SizedBox(
                    height: s.height,
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: FractionallySizedBox(
                        heightFactor: rise,
                        child: _PodiumStep(place: s.place, numberOpacity: rise),
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _PodiumTeam extends StatelessWidget {
  final TournamentPage page;
  final String kind;
  final int place;
  final String? teamId;

  const _PodiumTeam({super.key, required this.page, required this.kind, required this.place, required this.teamId});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final first = place == 1;
    final team = teamId;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (first) Icon(Icons.workspace_premium_rounded, color: p.gold, size: 22),
        Container(
          padding: const EdgeInsets.all(2.5),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: team == null ? p.line : medalColor(context, place), width: 2.5),
          ),
          child: TeamLogo(team: page.team(team), size: first ? 56 : 44),
        ),
        const SizedBox(height: 8),
        Text(
          team == null ? AppStrings.notDeclared : page.teamName(team),
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontWeight: first ? FontWeight.w800 : FontWeight.w700,
            fontSize: first ? 15 : 13.5,
            height: 1.2,
            color: team == null ? p.muted : p.ink,
          ),
        ),
        const SizedBox(height: 2),
        Text(AppStrings.awardLabel(kind), style: TextStyle(color: p.muted, fontSize: 12)),
      ],
    );
  }
}

/// A podium step in its medal's colour, lit from the top, with its place on it.
class _PodiumStep extends StatelessWidget {
  final int place;
  final double numberOpacity;

  const _PodiumStep({required this.place, required this.numberOpacity});

  @override
  Widget build(BuildContext context) {
    final color = medalColor(context, place);
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 5),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color.lerp(color, Colors.white, 0.18)!, color, Color.lerp(color, Colors.black, 0.2)!],
          stops: const [0, 0.35, 1],
        ),
        boxShadow: [BoxShadow(color: color.withValues(alpha: 0.3), blurRadius: 10, offset: const Offset(0, 4))],
      ),
      child: Opacity(
        opacity: numberOpacity,
        child: Text(
          '$place',
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w900,
            fontSize: 22,
            shadows: [Shadow(color: Color(0x55000000), blurRadius: 3, offset: Offset(0, 1))],
          ),
        ),
      ),
    );
  }
}

/// A tournament's state for everyone: registration open, coming up, on now,
/// finished, cancelled (and a draft, for its organizer). A player's draft:
/// where its request for the ground stands ([forGround]: as its ground's
/// manager sees it).
class TournamentStatusPill extends StatelessWidget {
  final Tournament tournament;
  final bool forGround;

  const TournamentStatusPill({super.key, required this.tournament, this.forGround = false});

  @override
  Widget build(BuildContext context) {
    final t = tournament;
    final p = context.palette;
    if (t.isDraft && t.isPlayerRun) {
      return StatusPill(
        label: forGround && t.groundPending ? AppStrings.asksForYourGround : AppStrings.groundRequestLabel(t),
        color: t.groundApproved
            ? p.success
            : t.groundDeclined
                ? p.danger
                : p.brand,
      );
    }
    final color = t.isDraft
        ? p.disabled
        : t.isCancelled
            ? p.danger
            : t.registrationOpen()
                ? p.success
                : t.isOn()
                    ? p.brand
                    : t.isPast()
                        ? p.disabled
                        : p.heading;
    return StatusPill(label: AppStrings.tournamentStatusLabel(t), color: color);
  }
}

/// A team's entry: waiting, approved (and confirmed, or waiting to pay),
/// waitlisted, rejected, withdrawn.
class TeamStatusPill extends StatelessWidget {
  final TournamentTeam team;
  final Tournament tournament;

  const TeamStatusPill({super.key, required this.team, required this.tournament});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final awaitsPayment = team.awaitsPayment(tournament);
    return StatusPill(
      label: AppStrings.teamStatusLabel(team.status, awaitsPayment: awaitsPayment),
      color: switch (team.status) {
        TeamStatus.approved when awaitsPayment => p.brand,
        TeamStatus.approved => p.success,
        TeamStatus.pending || TeamStatus.waitlisted => p.brand,
        _ => p.disabled,
      },
    );
  }
}

/// A tournament's banner, or the brand's orange-to-maroon with its diamond
/// lattice and a trophy until it has one. [scrim] darkens the foot of a
/// photo, for white text over it.
class TournamentCover extends StatelessWidget {
  final String? url;
  final bool scrim;
  final bool showTrophy;

  const TournamentCover({super.key, required this.url, this.scrim = false, this.showTrophy = true});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final placeholder = DecoratedBox(
      decoration: BoxDecoration(gradient: p.hero),
      child: Stack(
        fit: StackFit.expand,
        children: [
          const DiamondLattice(opacity: 0.08),
          Positioned(
            right: -30,
            top: -40,
            child: Container(
              width: 160,
              height: 160,
              decoration: BoxDecoration(shape: BoxShape.circle, color: p.gold.withValues(alpha: 0.16)),
            ),
          ),
          if (showTrophy)
            Align(
              alignment: const Alignment(0.82, -0.1),
              child: Icon(Icons.emoji_events_rounded, size: 72, color: Colors.white.withValues(alpha: 0.18)),
            ),
        ],
      ),
    );
    final url = this.url;
    if (url == null) return placeholder;
    return Stack(
      fit: StackFit.expand,
      children: [
        CachedNetworkImage(imageUrl: url, fit: BoxFit.cover, errorWidget: (_, __, ___) => placeholder),
        if (scrim)
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x33000000), Color(0x00000000), Color(0xB3000000)],
                stops: [0, 0.35, 1],
              ),
            ),
          ),
      ],
    );
  }
}

/// A small translucent tag on a cover or hero: white text on a glassy pill.
class GlassTag extends StatelessWidget {
  final IconData? icon;
  final String label;

  const GlassTag({super.key, this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    final icon = this.icon;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(Radii.pill),
        border: Border.all(color: Colors.white.withValues(alpha: 0.28)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: Colors.white),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12.5),
            ),
          ),
        ],
      ),
    );
  }
}

/// The top of a tournament's page: its banner (or the brand colours), its
/// logo, name, sport and season, when and where, and how it stands. The
/// text sits on the foot of the banner, so a shorter space (the banner
/// folding away) clips it from the top rather than squeezing it.
class TournamentHero extends StatelessWidget {
  final Tournament tournament;
  final EdgeInsets padding; // its left, right and bottom are used

  const TournamentHero({super.key, required this.tournament, this.padding = const EdgeInsets.fromLTRB(20, 20, 20, 22)});

  @override
  Widget build(BuildContext context) {
    final t = tournament;
    final white70 = Colors.white.withValues(alpha: 0.86);
    return Stack(
      fit: StackFit.expand,
      clipBehavior: Clip.hardEdge,
      children: [
        TournamentCover(url: t.bannerUrl, scrim: true, showTrophy: false),
        Positioned(
          left: padding.left,
          right: padding.right,
          bottom: padding.bottom,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: Colors.white, width: 2.5),
                      boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 16, offset: Offset(0, 6))],
                    ),
                    child: TournamentLogo(url: t.logoUrl, size: 64, onDark: true),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        GlassTag(icon: Icons.sports_soccer_rounded, label: AppStrings.sportLabel(t.sport)),
                        if (t.season case final season?) GlassTag(label: AppStrings.seasonLabel(season)),
                        TournamentStatusPill(tournament: t),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                t.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.4,
                      height: 1.15,
                    ),
              ),
              const SizedBox(height: 8),
              _HeroLine(icon: Icons.event_rounded, text: AppStrings.tournamentDates(t.startsOn, t.endsOn), color: white70),
              const SizedBox(height: 4),
              _HeroLine(
                icon: Icons.place_rounded,
                text: [t.venueName, t.location].where((s) => s.isNotEmpty).join(' · '),
                color: white70,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _HeroLine extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color color;

  const _HeroLine({required this.icon, required this.text, required this.color});

  @override
  Widget build(BuildContext context) => Row(
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
          Expanded(
            child: Text(text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: color, fontWeight: FontWeight.w600)),
          ),
        ],
      );
}

/// A tournament in a list: its cover with how it stands, its logo, name,
/// when and where, and its teams ([forGround]: in its ground's manager's
/// list, where a player's request says it asks for the ground).
class TournamentCard extends StatelessWidget {
  final Tournament tournament;
  final VoidCallback onTap;
  final bool forGround;

  const TournamentCard({super.key, required this.tournament, required this.onTap, this.forGround = false});

  @override
  Widget build(BuildContext context) {
    final t = tournament;
    final p = context.palette;
    final muted = TextStyle(color: p.muted, fontSize: 14);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 112,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  TournamentCover(url: t.bannerUrl, scrim: true),
                  Positioned(left: 12, top: 12, child: TournamentStatusPill(tournament: t, forGround: forGround)),
                  Positioned(
                    right: 12,
                    top: 12,
                    child: GlassTag(icon: Icons.sports_soccer_rounded, label: AppStrings.sportLabel(t.sport)),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TournamentLogo(url: t.logoUrl, size: 50),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(t.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17, letterSpacing: -0.2)),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Icon(Icons.event_rounded, size: 15, color: p.muted),
                            const SizedBox(width: 5),
                            Expanded(child: Text(AppStrings.tournamentDates(t.startsOn, t.endsOn), style: muted)),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            Icon(Icons.place_outlined, size: 15, color: p.muted),
                            const SizedBox(width: 5),
                            Expanded(
                              child: Text(
                                [t.venueName, t.location].where((s) => s.isNotEmpty).join(', '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: muted,
                              ),
                            ),
                          ],
                        ),
                        if (t.isPlayerRun) ...[
                          const SizedBox(height: 3),
                          Row(
                            children: [
                              Icon(Icons.person_outline_rounded, size: 15, color: p.muted),
                              const SizedBox(width: 5),
                              Expanded(
                                child: Text(AppStrings.organizedBy(t.organizerName),
                                    maxLines: 1, overflow: TextOverflow.ellipsis, style: muted),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
              decoration: BoxDecoration(border: Border(top: BorderSide(color: p.line))),
              child: Row(
                children: [
                  Icon(Icons.groups_rounded, size: 18, color: p.brand),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      AppStrings.placesTaken(t.teamCount, t.maxTeams),
                      style: TextStyle(color: p.inkSoft, fontWeight: FontWeight.w600),
                    ),
                  ),
                  if (t.registrationOpen())
                    Text(AppStrings.registerNow,
                        style: TextStyle(color: p.brand, fontWeight: FontWeight.w800)),
                  Icon(Icons.chevron_right_rounded, color: p.muted),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A tournament's logo, or the trophy until it has one. [onDark]: on a
/// photo or the hero, where the trophy sits on white.
class TournamentLogo extends StatelessWidget {
  final String? url;
  final double size;
  final bool onDark;

  const TournamentLogo({super.key, required this.url, this.size = 48, this.onDark = false});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final fallback = onDark
        ? Container(
            width: size,
            height: size,
            decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(size * 0.28)),
            child: Icon(Icons.emoji_events_rounded, color: p.brand, size: size * 0.55),
          )
        : IconTile(icon: tournamentIcon, size: size);
    final url = this.url;
    if (url == null) return fallback;
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.28),
      child: CachedNetworkImage(
        imageUrl: url,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorWidget: (_, __, ___) => fallback,
      ),
    );
  }
}

/// A team's logo, or its first letter on a crest-like disc.
class TeamLogo extends StatelessWidget {
  final TournamentTeam? team;
  final double size;

  const TeamLogo({super.key, required this.team, this.size = 36});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final name = team?.name.trim() ?? '';
    final letter = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: name.isEmpty
            ? null
            : LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [p.brandTint, Color.alphaBlend(p.accent.withValues(alpha: 0.22), p.brandTint)],
              ),
        color: name.isEmpty ? p.surfaceSunken : null,
        border: Border.all(color: p.line),
      ),
      alignment: Alignment.center,
      child: Text(
        name.isEmpty ? '?' : name.characters.first.toUpperCase(),
        style: TextStyle(
          color: name.isEmpty ? p.muted : p.onBrandTint,
          fontWeight: FontWeight.w800,
          fontSize: size * 0.42,
        ),
      ),
    );
    final url = team?.logoUrl;
    if (url == null) return letter;
    return ClipOval(
      child: CachedNetworkImage(
        imageUrl: url,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorWidget: (_, __, ___) => letter,
      ),
    );
  }
}

/// One match as a scoreboard: its number and round on top; the two teams
/// either side of the kick-off, or the score once it's played; the ground
/// underneath. [onEdit]: its manager's button to change its day, time or
/// ground.
class MatchTile extends StatelessWidget {
  final TournamentPage page;
  final TournamentMatch match;
  final VoidCallback? onTap;
  final VoidCallback? onEdit;
  final bool showDay; // the day too, when the list isn't by day

  const MatchTile({
    super.key,
    required this.page,
    required this.match,
    this.onTap,
    this.onEdit,
    this.showDay = false,
  });

  @override
  Widget build(BuildContext context) {
    final m = match;
    final p = context.palette;
    final onEdit = this.onEdit;
    final pitch = page.tournament.pitch(m.groundId);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.fromLTRB(14, onEdit == null ? 12 : 4, onEdit == null ? 14 : 4, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(color: p.brandTint, borderRadius: BorderRadius.circular(Radii.sm)),
                    child: Text(
                      AppStrings.matchNumber(m.number),
                      style: TextStyle(color: p.onBrandTint, fontWeight: FontWeight.w800, fontSize: 12),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      page.stageLabel(m),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: p.muted, fontWeight: FontWeight.w700, fontSize: 13),
                    ),
                  ),
                  if (onEdit != null)
                    IconButton(
                      tooltip: AppStrings.changeTime,
                      visualDensity: VisualDensity.compact,
                      icon: Icon(Icons.edit_calendar_outlined, color: p.brand),
                      onPressed: onEdit,
                    ),
                ],
              ),
              SizedBox(height: onEdit == null ? 14 : 6),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: _Side(page: page, match: m, home: true)),
                  SizedBox(width: 104, child: _Centre(match: m, showDay: showDay)),
                  Expanded(child: _Side(page: page, match: m, home: false)),
                ],
              ),
              if (pitch != null) ...[
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.stadium_outlined, size: 14, color: p.muted),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(pitch.groundName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: p.muted, fontSize: 12.5, fontWeight: FontWeight.w600)),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// One side of a [MatchTile]. Once played, the winner is in green with a
/// ring round its logo, the loser faded with a red Lost, a draw neutral.
class _Side extends StatelessWidget {
  final TournamentPage page;
  final TournamentMatch match;
  final bool home;

  const _Side({required this.page, required this.match, required this.home});

  @override
  Widget build(BuildContext context) {
    final m = match;
    final p = context.palette;
    final teamId = home ? m.homeTeamId : m.awayTeamId;
    final result = m.resultFor(teamId);
    final won = p.status(StatusTone.approved).foreground;
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: result == SideResult.won ? won : Colors.transparent, width: 2),
          ),
          child: Opacity(
            opacity: result == SideResult.lost ? 0.55 : 1,
            child: TeamLogo(team: page.team(teamId), size: 40),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          page.sideLabel(m, home: home),
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontWeight: result == SideResult.won ? FontWeight.w800 : FontWeight.w600,
            fontSize: 14,
            height: 1.25,
            color: switch (result) {
              _ when teamId == null => p.muted,
              SideResult.won => won,
              SideResult.lost => p.muted,
              _ => p.ink,
            },
          ),
        ),
        if (result != null) ...[
          const SizedBox(height: 6),
          ResultTag(result),
        ],
      ],
    );
  }
}

/// How a played match ended for one side, as a small tag: Won in green, Lost
/// in red, Draw neutral. The word says it too, not the colour alone.
class ResultTag extends StatelessWidget {
  final SideResult result;

  const ResultTag(this.result, {super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.palette.status(switch (result) {
      SideResult.won => StatusTone.approved,
      SideResult.lost => StatusTone.rejected,
      SideResult.drawn => StatusTone.unavailable,
    });
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: c.background,
        borderRadius: BorderRadius.circular(Radii.pill),
        border: Border.all(color: c.border),
      ),
      child: Text(
        AppStrings.sideResult(result).toUpperCase(),
        style: TextStyle(color: c.foreground, fontWeight: FontWeight.w800, fontSize: 10.5, letterSpacing: 0.6),
      ),
    );
  }
}

class _Centre extends StatelessWidget {
  final TournamentMatch match;
  final bool showDay;

  const _Centre({required this.match, required this.showDay});

  @override
  Widget build(BuildContext context) {
    final m = match;
    final p = context.palette;
    final start = m.startsAt;
    if (m.isCompleted) {
      final note = m.wentToPenalties
          ? AppStrings.penaltiesShort(m.homePenalties!, m.awayPenalties!)
          : m.extraTime
              ? AppStrings.afterExtraTimeShort
              : AppStrings.fullTime;
      return Column(
        children: [
          const SizedBox(height: 4),
          Text(
            '${m.homeScore} – ${m.awayScore}',
            style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: p.ink, letterSpacing: 0.5),
          ),
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(color: p.surfaceSunken, borderRadius: BorderRadius.circular(Radii.pill)),
            child: Text(note, style: TextStyle(color: p.inkSoft, fontWeight: FontWeight.w700, fontSize: 11.5)),
          ),
        ],
      );
    }
    if (start == null || m.isPostponed) {
      return Column(
        children: [
          const SizedBox(height: 8),
          StatusPill(label: m.isPostponed ? AppStrings.postponed : AppStrings.tbc, color: p.brand),
        ],
      );
    }
    return Column(
      children: [
        const SizedBox(height: 4),
        Text(
          AppStrings.clockTime(start),
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: p.brand, letterSpacing: -0.2),
        ),
        const SizedBox(height: 3),
        Text(
          showDay ? AppStrings.dayLabel(BhutanTime.dayOf(start)) : AppStrings.kickOff,
          textAlign: TextAlign.center,
          style: TextStyle(color: p.muted, fontSize: 12, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }
}

/// A group's or the league's table: played, won, drawn, lost, goal
/// difference and points. The top [qualify] places are marked as going
/// through; places nothing separates say so.
class StandingsTable extends StatelessWidget {
  final TournamentPage page;
  final String title;
  final List<StandingRow> rows;
  final int qualify;

  const StandingsTable({super.key, required this.page, required this.title, required this.rows, this.qualify = 0});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    const numberWidth = 30.0;
    final head = TextStyle(color: p.muted, fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: 0.3);
    Widget number(String text, {TextStyle? style, Color? background}) => Container(
          width: numberWidth,
          padding: const EdgeInsets.symmetric(vertical: 2),
          color: background,
          child: Text(text, textAlign: TextAlign.center, style: style),
        );
    final pointsTint = p.brandTint.withValues(alpha: p.isDark ? 0.5 : 0.7);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Row(
              children: [
                Icon(Icons.table_chart_rounded, size: 18, color: p.brand),
                const SizedBox(width: 8),
                Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
              ],
            ),
          ),
          Container(
            color: p.surfaceSunken,
            padding: const EdgeInsets.fromLTRB(16, 7, 10, 7),
            child: Row(
              children: [
                SizedBox(width: 30, child: Text('#', style: head)),
                Expanded(child: Text(AppStrings.teamLabel.toUpperCase(), style: head)),
                for (final h in AppStrings.tableHeadings) number(h, style: head),
              ],
            ),
          ),
          for (final (i, r) in rows.indexed)
            Container(
              padding: const EdgeInsets.fromLTRB(16, 9, 10, 9),
              decoration: BoxDecoration(
                color: i < qualify ? p.success.withValues(alpha: p.isDark ? 0.08 : 0.045) : null,
                border: Border(
                  top: BorderSide(
                    color: i == qualify && qualify > 0 ? p.success.withValues(alpha: 0.55) : p.line,
                    width: i == qualify && qualify > 0 ? 1.4 : 1,
                  ),
                ),
              ),
              child: Row(
                children: [
                  SizedBox(
                    width: 30,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        width: 22,
                        height: 22,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: i < qualify ? p.success : Colors.transparent,
                        ),
                        child: Text(
                          '${i + 1}',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 12.5,
                            color: i < qualify ? Colors.white : p.muted,
                          ),
                        ),
                      ),
                    ),
                  ),
                  TeamLogo(team: page.team(r.teamId), size: 24),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      r.tied ? '${page.teamName(r.teamId)} *' : page.teamName(r.teamId),
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  number('${r.played}'),
                  number('${r.won}'),
                  number('${r.drawn}'),
                  number('${r.lost}'),
                  number(r.goalDifference > 0 ? '+${r.goalDifference}' : '${r.goalDifference}'),
                  number('${r.points}',
                      style: const TextStyle(fontWeight: FontWeight.w800), background: pointsTint),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (qualify > 0)
                  Row(
                    children: [
                      Container(width: 10, height: 10, decoration: BoxDecoration(color: p.success, shape: BoxShape.circle)),
                      const SizedBox(width: 6),
                      Text(AppStrings.goesThrough(qualify), style: TextStyle(color: p.muted, fontSize: 12)),
                    ],
                  ),
                if (rows.any((r) => r.tied)) ...[
                  const SizedBox(height: 4),
                  Text(AppStrings.tiedNote, style: TextStyle(color: p.muted, fontSize: 12)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A figure with its label, in a row of them: on a card, or ([onHero]) in
/// white on the brand's colours.
class StatTile extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final bool onHero;

  const StatTile({super.key, required this.label, required this.value, required this.icon, this.onHero = false});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final ink = onHero ? Colors.white : p.ink;
    final soft = onHero ? Colors.white.withValues(alpha: 0.82) : p.muted;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      decoration: BoxDecoration(
        color: onHero ? Colors.white.withValues(alpha: 0.13) : p.surface,
        borderRadius: BorderRadius.circular(Radii.lg),
        border: Border.all(color: onHero ? Colors.white.withValues(alpha: 0.22) : p.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: onHero ? Colors.white : p.brand),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value, style: TextStyle(color: ink, fontSize: 20, fontWeight: FontWeight.w800)),
          ),
          const SizedBox(height: 2),
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: soft, fontSize: 12.5)),
        ],
      ),
    );
  }
}

/// A list's day header: the day, how many matches, and a calendar badge.
class DayHeader extends StatelessWidget {
  final String label;
  final int count;
  final bool today;

  const DayHeader({super.key, required this.label, required this.count, this.today = false});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: today ? p.brand : p.brandTint,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(Icons.calendar_today_rounded, size: 16, color: today ? p.onBrand : p.onBrandTint),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Semantics(
            header: true,
            child: Text(label,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.2)),
          ),
        ),
        Text(AppStrings.matchesCount(count), style: TextStyle(color: p.muted, fontWeight: FontWeight.w600)),
      ],
    );
  }
}

/// A team's fee in a list: paid, part paid, or nothing yet.
class TeamMoneyLine extends StatelessWidget {
  final TournamentTeam team;

  const TeamMoneyLine({super.key, required this.team});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconTile(
          icon: Icons.payments_outlined,
          size: 22,
          color: team.paymentState == TeamPaymentState.paid ? p.success : p.brand,
        ),
        const SizedBox(width: 6),
        Text(AppStrings.paymentStateLabel(team.paymentState), style: TextStyle(color: p.inkSoft, fontSize: 13)),
      ],
    );
  }
}

/// A document's icon: a PDF, a photo or a link (DocumentType).
IconData documentIcon(String fileType) => switch (fileType) {
      DocumentType.image => Icons.image_outlined,
      DocumentType.link => Icons.link_rounded,
      _ => Icons.picture_as_pdf_outlined,
    };

/// A goal's or card's icon (MatchEventKind).
IconData eventIcon(String kind) => switch (kind) {
      MatchEventKind.yellow || MatchEventKind.secondYellow || MatchEventKind.red => Icons.style_rounded,
      MatchEventKind.ownGoal => Icons.u_turn_left_rounded,
      _ => Icons.sports_soccer_rounded,
    };

/// The icon for answering an entry with [status] (TeamStatus).
IconData teamStatusIcon(String status) => switch (status) {
      TeamStatus.approved => Icons.check_circle_outline_rounded,
      TeamStatus.waitlisted => Icons.hourglass_top_rounded,
      TeamStatus.rejected => Icons.cancel_outlined,
      TeamStatus.withdrawn => Icons.logout_rounded,
      _ => Icons.schedule_rounded,
    };
