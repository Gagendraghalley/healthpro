import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../access/my_roles.dart';
import '../auth/auth_repository.dart';
import '../profiles/profile_repository.dart';
import '../router/core_routes.dart';
import '../theme/brand.dart';

// The account menu (their account, sign out): at the top right of every
// signed-in page, and under the side menu. Light or dark is the switch at the
// page's side (ThemeSideSwitch).

/// The account menu's choices.
List<PopupMenuEntry<String>> accountMenuEntries() => const [
      PopupMenuItem(
        value: 'account',
        height: 56,
        padding: EdgeInsets.symmetric(horizontal: 16),
        child: _MenuRow(icon: Icons.person_outline_rounded, title: 'Account', subtitle: 'Profile, appearance and privacy'),
      ),
      PopupMenuDivider(height: 9),
      PopupMenuItem(
        value: 'out',
        height: 52,
        padding: EdgeInsets.symmetric(horizontal: 16),
        child: _MenuRow(icon: Icons.logout_rounded, title: 'Sign out', danger: true),
      ),
    ];

/// One choice in the account menu: its icon on a soft tile, a title and a
/// quiet line under it. Sign out ([danger]) in red, without the arrow.
class _MenuRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final bool danger;

  const _MenuRow({required this.icon, required this.title, this.subtitle, this.danger = false});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final tint = danger ? brand.danger : brand.accent;
    return Row(
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(color: tint.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(10)),
          child: Icon(icon, size: 18, color: danger ? brand.danger : brand.accentText),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: TextStyle(
                      color: danger ? brand.danger : context.colors.onSurface, fontWeight: FontWeight.w600, fontSize: 14)),
              if (subtitle != null)
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Text(subtitle!,
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: brand.muted, fontSize: 12)),
                ),
            ],
          ),
        ),
        if (!danger) Icon(Icons.chevron_right_rounded, size: 18, color: brand.muted),
      ],
    );
  }
}

/// How many places the account menu lists before 'and N more'.
const _placesShown = 3;

/// The top of the account menu: who is signed in on a soft band (photo, name,
/// email, their Health Pro role), then 'Your places': one row per place with
/// their role there (the first three, then how many more).
class _AccountHeader extends StatelessWidget {
  final String name;
  final String? email;
  final String? photoUrl;
  final List<RoleGroup> roles;

  const _AccountHeader({required this.name, required this.email, required this.photoUrl, required this.roles});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final platform = [
      for (final g in roles)
        if (g.venue == null)
          for (final r in g.roles) r.name == 'Member' ? 'Health Pro member' : r.name,
    ];
    final places = [for (final g in roles) if (g.venue != null) g];
    final more = places.length - _placesShown;
    final label = TextStyle(color: brand.muted, fontWeight: FontWeight.w700, fontSize: 10.5, letterSpacing: 0.9);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          color: brand.accent.withValues(alpha: 0.06),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
          child: Row(
            children: [
              AccountAvatar(name: name, photoUrl: photoUrl, radius: 22),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name.isEmpty ? 'You' : name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: context.colors.onSurface, fontWeight: FontWeight.w700, fontSize: 15)),
                    if (email case final email? when email.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 1),
                        child: Text(email,
                            maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: brand.muted, fontSize: 12.5)),
                      ),
                    if (platform.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Wrap(
                            spacing: 5, runSpacing: 4, children: [for (final r in platform) _RoleBadge(r, solid: true)]),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (places.isNotEmpty) ...[
          const Divider(height: 1, thickness: 1),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
            child: Row(
              children: [
                Expanded(child: Text('YOUR PLACES', style: label)),
                Text('${places.length}', style: label),
              ],
            ),
          ),
          for (final g in places.take(_placesShown)) _PlaceRow(venue: g.venue!, roles: [for (final r in g.roles) r.name]),
          if (more > 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(52, 2, 16, 0),
              child: Text('and $more more ${more == 1 ? 'place' : 'places'}',
                  style: TextStyle(color: brand.muted, fontWeight: FontWeight.w600, fontSize: 12)),
            ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

/// One place in the account menu's header: its initial on a soft tile, its
/// name, and their roles there on the right.
class _PlaceRow extends StatelessWidget {
  final String venue;
  final List<String> roles;

  const _PlaceRow({required this.venue, required this.roles});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final initial = venue.trim().isEmpty ? '?' : venue.trim().characters.first.toUpperCase();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Row(
        children: [
          Container(
            width: 26,
            height: 26,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: brand.accent.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(7)),
            child: Text(initial, style: TextStyle(color: brand.accentText, fontWeight: FontWeight.w800, fontSize: 12)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(venue,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: context.colors.onSurface, fontWeight: FontWeight.w500, fontSize: 13)),
          ),
          if (roles.isNotEmpty) ...[
            const SizedBox(width: 8),
            _RoleBadge(roles.join(' · ')),
          ],
        ],
      ),
    );
  }
}

/// A role in the account menu's header, as a pill: soft for a place's,
/// [solid] for their Health Pro role.
class _RoleBadge extends StatelessWidget {
  final String label;
  final bool solid;

  const _RoleBadge(this.label, {this.solid = false});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    return Container(
      constraints: const BoxConstraints(maxWidth: 120),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
          color: solid ? brand.accent : brand.accent.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(999)),
      child: Text(label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
              color: solid ? context.colors.onPrimary : brand.accentText,
              fontWeight: FontWeight.w700,
              fontSize: 11,
              letterSpacing: 0.2)),
    );
  }
}

/// Does what [value], one of [accountMenuEntries], says.
Future<void> chooseFromAccountMenu(BuildContext context, WidgetRef ref, String value) async {
  switch (value) {
    case 'account':
      context.go(CoreRoutes.account);
    case 'out':
      // Taken first: the menu is gone once they're signed out.
      final router = GoRouter.of(context);
      await ref.read(authRepositoryProvider).signOut();
      router.go(CoreRoutes.welcome);
  }
}

/// Their profile photo in a circle; their initial in an orange one when they
/// have no photo, while it loads, or when it won't.
class AccountAvatar extends StatelessWidget {
  final String name;
  final String? photoUrl;
  final double radius;

  const AccountAvatar({super.key, required this.name, this.photoUrl, this.radius = 17});

  @override
  Widget build(BuildContext context) {
    final initial = name.trim().isEmpty ? '?' : name.trim().characters.first.toUpperCase();
    final letter = CircleAvatar(
      radius: radius,
      backgroundColor: context.brand.highlight,
      child: Text(initial, style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: radius * 0.85)),
    );
    final url = photoUrl;
    if (url == null || url.isEmpty) return letter;
    return ClipOval(
      child: SizedBox.square(
        dimension: radius * 2,
        child: Image.network(
          url,
          fit: BoxFit.cover,
          semanticLabel: name,
          cacheWidth: (radius * 2 * MediaQuery.devicePixelRatioOf(context)).round(),
          frameBuilder: (context, child, frame, sync) => frame == null && !sync ? letter : child,
          errorBuilder: (_, __, ___) => letter,
        ),
      ),
    );
  }
}

/// Top right of a signed-in page: their photo (or initial), opening the account menu
/// under who is signed in.
class AccountButton extends ConsumerWidget {
  const AccountButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(myProfileProvider).valueOrNull;
    final name = (profile?.fullName ?? '').trim();
    // Nothing until all of it has loaded, so no one flashes as 'Member'.
    final roles = ref.watch(myRoleGroupsProvider) ?? const <RoleGroup>[];
    return PopupMenuButton<String>(
      tooltip: 'Account and settings',
      position: PopupMenuPosition.under,
      offset: const Offset(0, 8),
      menuPadding: const EdgeInsets.only(bottom: 6),
      constraints: const BoxConstraints.tightFor(width: 300),
      clipBehavior: Clip.antiAlias,
      onSelected: (value) => chooseFromAccountMenu(context, ref, value),
      itemBuilder: (context) => [
        PopupMenuItem<String>(
          enabled: false,
          height: 0,
          padding: EdgeInsets.zero,
          // Read as it opens: who is signed in now.
          child: _AccountHeader(
              name: name, email: ref.read(currentEmailProvider), photoUrl: profile?.avatarUrl, roles: roles),
        ),
        const PopupMenuDivider(height: 9),
        ...accountMenuEntries(),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        // A thin orange ring around it in the light theme.
        child: Container(
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
                color: context.brand.pick(context.brand.accent.withValues(alpha: 0.35), Colors.transparent), width: 1.5),
          ),
          child: AccountAvatar(name: name, photoUrl: profile?.avatarUrl, radius: 15),
        ),
      ),
    );
  }
}
