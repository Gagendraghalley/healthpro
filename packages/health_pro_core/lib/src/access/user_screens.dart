import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../auth/auth_repository.dart';
import '../router/core_routes.dart';
import '../theme/brand.dart';
import '../utils/formatters.dart';
import '../utils/validators.dart';
import '../venues/venue.dart';
import '../venues/venue_repository.dart';
import '../widgets/app_dialog.dart';
import '../widgets/app_page.dart';
import '../widgets/common.dart';
import '../widgets/data_grid.dart';
import '../widgets/feedback.dart';
import '../widgets/form_fields.dart';
import '../widgets/pos_list.dart';
import '../widgets/shortcuts.dart';
import '../widgets/person_avatar.dart';
import '../widgets/responsive.dart';
import '../widgets/searchable_dropdown.dart';

import 'access.dart';
import 'access_repository.dart';
import 'permission_gate.dart';

/// Which accounts Admin -> Users shows.
enum UserFilter {
  all('All'),
  team('Health Pro team'),
  venueStaff('Organisation staff'),
  off('Turned off');

  const UserFilter(this.label);
  final String label;

  bool matches(ManagedUser u) => switch (this) {
        all => true,
        team => u.isTeam,
        venueStaff => u.venueRoles.isNotEmpty,
        off => !u.isActive,
      };
}

/// Roles [access] could give: super admins any; others only roles whose
/// every permission they have (the database checks the same).
bool canGiveRole(PlatformAccess access, AppRole role) =>
    access.isSuperAdmin || (!role.isLocked && role.permissions.every(access.can));

/// Admin -> Users: every account, to find someone and change their roles;
/// or only the people who work at one organisation's venues.
class AdminUsersScreen extends ConsumerStatefulWidget {
  /// The organisation to start with (from its page).
  final String? organisationId;

  const AdminUsersScreen({super.key, this.organisationId});

  @override
  ConsumerState<AdminUsersScreen> createState() => _AdminUsersScreenState();
}

class _AdminUsersScreenState extends ConsumerState<AdminUsersScreen> {
  final _searchField = TextEditingController();
  String _search = '';
  UserFilter _filter = UserFilter.all;
  late String? _organisationId = widget.organisationId;
  Timer? _debounce;

  UserQuery get _query => (search: _search, organisationId: _organisationId);

  @override
  void didUpdateWidget(AdminUsersScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Opened again for another organisation (a new address).
    if (widget.organisationId != oldWidget.organisationId) _organisationId = widget.organisationId;
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchField.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PermissionGate(
      title: 'Users',
      permission: PlatformPermission.users,
      builder: (context, access) {
        final users = ref.watch(managedUsersProvider(_query));
        final organisations = ref.watch(organisationsProvider).valueOrNull ?? const <Organisation>[];
        final organisationName = organisations.where((o) => o.id == _organisationId).firstOrNull?.name;
        final roles = ref.watch(rolesProvider).valueOrNull ?? const <AppRole>[];
        final roleNames = {for (final r in roles) r.id: r.name};
        // A venue role is kept by its key ('staff'); shown by its name.
        final venueRoleNames = {for (final r in roles) if (r.scope == 'venue') r.key: r.name};
        return AppPage(
          title: 'Users',
          floatingActionButton: ButtonShortcut(
            'N',
            label: 'New user',
            child: FloatingActionButton.extended(
              onPressed: () => _create(access),
              icon: const Icon(Icons.person_add_alt_1_rounded),
              label: ShortcutLabel('New user', 'N'),
            ),
          ),
          body: RefreshIndicator(
            onRefresh: () async => ref.invalidate(managedUsersProvider(_query)),
            child: ListView(
              padding: pagePadding(context, bottom: 96),
              children: [
                ResponsiveColumns(
                  breakpoint: 980,
                  flex: (3, 2),
                  spacing: 16,
                  first: [
                    // The search and the organisation side by side; one
                    // under the other on a phone.
                    LayoutBuilder(builder: (context, box) {
                      final search = FindShortcut(
                        builder: (context, focus) => TextField(
                          focusNode: focus,
                          controller: _searchField,
                          textInputAction: TextInputAction.search,
                          onChanged: (text) {
                            _debounce?.cancel();
                            _debounce = Timer(const Duration(milliseconds: 350), () {
                              if (mounted) setState(() => _search = text.trim());
                            });
                          },
                          decoration: InputDecoration(
                            hintText: 'Search name, email, phone or member code',
                            prefixIcon: const Icon(Icons.search_rounded),
                            suffixIcon: _searchField.text.isEmpty ? FindShortcut.hint(context) : null,
                          ),
                        ),
                      );
                      final organisation = _OrganisationFilter(
                        organisations: organisations,
                        value: _organisationId,
                        onChanged: (id) => setState(() => _organisationId = id),
                      );
                      if (box.maxWidth < 620) {
                        return Column(children: [search, const SizedBox(height: 10), organisation]);
                      }
                      return Row(children: [
                        Expanded(child: search),
                        const SizedBox(width: 12),
                        SizedBox(width: 280, child: organisation),
                      ]);
                    }),
                  ],
                  second: [
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: TabKeys(
                        builder: (tabs) => Wrap(runSpacing: 8, children: tabs),
                        tabs: [
                          for (final f in UserFilter.values)
                            PosCategoryTab(label: f.label, selected: _filter == f, onTap: () => setState(() => _filter = f)),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                AsyncValueView<List<ManagedUser>>(
                  value: users,
                  onRetry: () => ref.invalidate(managedUsersProvider(_query)),
                  data: (all) {
                    final shown = all.where(_filter.matches).toList();
                    if (shown.isEmpty) {
                      return EmptyState(
                        icon: Icons.person_search_rounded,
                        title: 'Nobody here',
                        message: all.isEmpty && _search.isEmpty && organisationName != null
                            ? 'Nobody works at $organisationName yet.'
                            : null,
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (all.length >= 200)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                            child: FormHint(
                                'The 200 newest accounts${_search.isEmpty ? '' : ' that match'}. Search to find others.'),
                          ),
                        _UsersTable(
                          users: shown,
                          roleNames: roleNames,
                          venueRoleNames: venueRoleNames,
                          organisationId: _organisationId,
                        ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _create(PlatformAccess access) async {
    final made = await showAppDialog<CreatedUser>(context: context, builder: (_) => NewUserDialog(access: access));
    if (made == null || !mounted) return;
    ref.invalidate(managedUsersProvider);
    context.push(CoreRoutes.adminUserFor(made.userId));
  }
}

/// The value of [_OrganisationFilter] for everyone.
const _anyOrganisation = '';

/// Everyone, or only the people who work at one organisation's venues.
class _OrganisationFilter extends StatelessWidget {
  final List<Organisation> organisations;
  final String? value;
  final ValueChanged<String?> onChanged;

  const _OrganisationFilter({required this.organisations, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return SearchableDropdown<String>(
      value: value ?? _anyOrganisation,
      decoration: const InputDecoration(labelText: 'Organisation', prefixIcon: Icon(Icons.apartment_rounded)),
      searchHint: 'Find an organisation',
      options: [
        const DropdownOption(_anyOrganisation, 'All organisations', detail: 'Everyone, staff or not'),
        for (final o in organisations)
          DropdownOption(o.id, o.name, detail: o.venueCount == 1 ? '1 branch' : '${o.venueCount} branches'),
      ],
      onChanged: (id) => onChanged(id == null || id == _anyOrganisation ? null : id),
    );
  }
}

/// Every account as a table: who, phone, member code, the team's roles,
/// their venues, on or off, and when they joined; tap a row to open it.
/// On a narrow window the extra columns step aside and the person's cell
/// carries their roles.
class _UsersTable extends StatelessWidget {
  final List<ManagedUser> users;
  final Map<String, String> roleNames;
  final Map<String, String> venueRoleNames;

  /// The organisation being looked at: its venues come first in Venues.
  final String? organisationId;

  const _UsersTable({
    required this.users,
    required this.roleNames,
    required this.venueRoleNames,
    this.organisationId,
  });

  List<String> _roles(ManagedUser u) => [
        for (final id in u.platformRoleIds)
          if (roleNames[id] != null) roleNames[id]!,
      ];

  @override
  Widget build(BuildContext context) {
    String lower(String? s) => (s ?? '').toLowerCase();
    return DataGrid<ManagedUser>(
      rows: users,
      noun: 'accounts',
      rowLabel: (u) => 'Open ${u.displayName}',
      onRowTap: (u) => context.push(CoreRoutes.adminUserFor(u.id)),
      columns: [
        GridColumn(
          key: 'user',
          label: 'User',
          flex: 5,
          sortBy: (u) => lower(u.displayName),
          cell: (context, u) => _UserCell(user: u, roles: _roles(u)),
        ),
        GridColumn(
          key: 'phone',
          label: 'Phone',
          flex: 3,
          showFrom: 1150,
          sortBy: (u) => u.phone ?? '',
          cell: (context, u) => _Plain(u.phone),
        ),
        GridColumn(
          key: 'code',
          label: 'Member code',
          flex: 3,
          showFrom: 1000,
          sortBy: (u) => u.memberCode,
          cell: (context, u) => _Plain(u.memberCode, spaced: true),
        ),
        GridColumn(
          key: 'roles',
          label: 'Roles',
          flex: 4,
          showFrom: 640,
          // Super admins first, then the team, then everyone else.
          sortBy: (u) => '${u.isSuperAdmin ? 0 : (u.platformRoleIds.isEmpty ? 2 : 1)}${lower(_roles(u).join())}',
          cell: (context, u) => _RolesCell(user: u, roles: _roles(u)),
        ),
        GridColumn(
          key: 'venues',
          label: 'Organisations',
          flex: 4,
          showFrom: 860,
          sortBy: (u) => u.venueRoles.length,
          cell: (context, u) => _VenuesCell(user: u, venueRoleNames: venueRoleNames, organisationId: organisationId),
        ),
        GridColumn(
          key: 'status',
          label: 'Status',
          width: 112,
          showFrom: 480,
          sortBy: (u) => u.isActive ? 0 : 1,
          cell: (context, u) => u.isActive
              ? StatusChip(label: 'Active', color: context.brand.success)
              : StatusChip(label: 'Off', color: context.brand.danger),
        ),
        GridColumn(
          key: 'joined',
          label: 'Joined',
          flex: 2,
          showFrom: 1250,
          sortBy: (u) => u.createdAt ?? DateTime(0),
          cell: (context, u) => _Plain(u.createdAt == null ? null : formatDate(u.createdAt!.toLocal())),
        ),
        GridColumn.actions(cell: (context, u) => GridOpenButton(onPressed: () => context.push(CoreRoutes.adminUserFor(u.id)))),
      ],
    );
  }
}

/// Their initials, name and email; with the Roles column away (a narrow
/// window), their roles too, and with Status away (a phone), 'Off' when
/// they're turned off.
class _UserCell extends StatelessWidget {
  final ManagedUser user;
  final List<String> roles;

  const _UserCell({required this.user, required this.roles});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final carryRoles = !DataGrid.shows(context, 'roles');
    final carryOff = !user.isActive && !DataGrid.shows(context, 'status');
    final badges = [
      if (carryRoles && user.isSuperAdmin) StatusChip(label: 'Super admin', color: context.colors.tertiary),
      if (carryOff) StatusChip(label: 'Off', color: brand.danger),
    ];
    return Row(
      children: [
        _Initials(name: user.displayName, photoUrl: user.avatarUrl, dim: !user.isActive),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(user.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontWeight: FontWeight.w700, color: brand.ink)),
              if (user.email != null)
                Text(user.email!,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: brand.muted, fontSize: 13.5)),
              if (carryRoles && !user.isSuperAdmin && roles.isNotEmpty)
                Text(roles.join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.bodySmall),
              if (badges.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Wrap(spacing: 6, runSpacing: 4, children: badges),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Super admin, and the team's roles, as chips; 'Member' with none.
class _RolesCell extends StatelessWidget {
  final ManagedUser user;
  final List<String> roles;

  const _RolesCell({required this.user, required this.roles});

  @override
  Widget build(BuildContext context) {
    if (!user.isSuperAdmin && roles.isEmpty) return _Plain('Member', quiet: true);
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        if (user.isSuperAdmin) StatusChip(label: 'Super admin', color: context.colors.tertiary),
        for (final r in roles) StatusChip(label: r, color: context.colors.primary),
      ],
    );
  }
}

/// The first venue they work at (at [organisationId], when one is chosen)
/// and their role there; how many more.
class _VenuesCell extends StatelessWidget {
  final ManagedUser user;
  final Map<String, String> venueRoleNames;
  final String? organisationId;

  const _VenuesCell({required this.user, required this.venueRoleNames, this.organisationId});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    if (user.venueRoles.isEmpty) return const _Plain(null);
    final first =
        user.venueRoles.where((v) => v.organisationId == organisationId).firstOrNull ?? user.venueRoles.first;
    final more = user.venueRoles.length - 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(first.venueName,
            maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w600, color: brand.ink)),
        Text(
          [venueRoleNames[first.role] ?? first.role, if (more > 0) '+$more more'].join(' · '),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: brand.muted, fontSize: 13),
        ),
      ],
    );
  }
}

/// A cell's text, or a dash with nothing to say.
class _Plain extends StatelessWidget {
  final String? text;
  final bool spaced;
  final bool quiet;

  const _Plain(this.text, {this.spaced = false, this.quiet = false});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final empty = text == null || text!.trim().isEmpty;
    return Text(
      empty ? '—' : text!,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: empty || quiet ? brand.muted : brand.body,
        letterSpacing: spaced && !empty ? 1 : null,
        fontWeight: spaced && !empty ? FontWeight.w600 : null,
      ),
    );
  }
}

/// Their profile photo, or their initials; greyed when they're turned off.
class _Initials extends StatelessWidget {
  final String name;
  final String? photoUrl;
  final bool dim;

  const _Initials({required this.name, this.photoUrl, this.dim = false});

  @override
  Widget build(BuildContext context) {
    final avatar =
        PersonAvatar(name: name, photoUrl: photoUrl, color: dim ? context.brand.muted : context.colors.primary);
    return dim && photoUrl != null ? Opacity(opacity: 0.5, child: avatar) : avatar;
  }
}

/// One account: on or off, super admin, the team's roles, venue roles.
class AdminUserScreen extends ConsumerWidget {
  final String userId;

  const AdminUserScreen({super.key, required this.userId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PermissionGate(
      title: 'User',
      permission: PlatformPermission.users,
      builder: (context, access) {
        final user = ref.watch(managedUserProvider(userId));
        return AppPage(
          title: user.valueOrNull?.displayName ?? 'User',
          body: AsyncValueView<ManagedUser?>(
            value: user,
            onRetry: () => ref.invalidate(managedUserProvider(userId)),
            data: (u) => u == null
                ? const EmptyState(icon: Icons.person_off_outlined, title: 'This account no longer exists')
                : RefreshIndicator(
                    onRefresh: () async => _refresh(ref),
                    child: ListView(
                      padding: pagePadding(context),
                      children: [
                        ResponsiveColumns(
                          first: [
                            const SectionTitle('Profile'),
                            _UserHeader(user: u),
                            _AccountSection(user: u, access: access),
                          ],
                          second: [
                            _TeamRolesSection(key: ValueKey(u.platformRoleIds.join(',')), user: u, access: access),
                            _VenueRolesSection(user: u),
                          ],
                        ),
                      ],
                    ),
                  ),
          ),
        );
      },
    );
  }

  void _refresh(WidgetRef ref) {
    ref.invalidate(managedUserProvider(userId));
    ref.invalidate(managedUsersProvider);
  }
}

void _refreshUser(WidgetRef ref, String userId) {
  ref.invalidate(managedUserProvider(userId));
  ref.invalidate(managedUsersProvider);
  // Their own menus, if they changed themselves.
  ref.invalidate(myAccessProvider);
  ref.invalidate(myVenuesProvider);
}

class _UserHeader extends StatelessWidget {
  final ManagedUser user;

  const _UserHeader({required this.user});

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Initials(name: user.displayName, photoUrl: user.avatarUrl, dim: !user.isActive),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(user.displayName, style: context.text.titleMedium),
                const SizedBox(height: 4),
                if (user.email != null) InfoRow(icon: Icons.mail_outline_rounded, text: user.email!),
                if (user.phone != null) InfoRow(icon: Icons.call_outlined, text: user.phone!),
                InfoRow(icon: Icons.qr_code_2_rounded, text: 'Member code ${user.memberCode}'),
                if (user.createdAt != null)
                  InfoRow(icon: Icons.schedule_rounded, text: 'Joined ${formatMoment(user.createdAt!)}'),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AccountSection extends ConsumerWidget {
  final ManagedUser user;
  final PlatformAccess access;

  const _AccountSection({required this.user, required this.access});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(currentUserIdProvider);
    final isMe = user.id == me;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle('Account'),
        Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              SwitchListTile(
                secondary: Icon(user.isActive ? Icons.toggle_on_outlined : Icons.block_rounded),
                title: const Text('Account on', style: TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(isMe
                    ? "You can't turn your own account off"
                    : user.isActive
                        ? 'They can sign in and use their roles'
                        : "Off: they can't sign in, and none of their roles count"),
                value: user.isActive,
                onChanged: isMe || (user.isSuperAdmin && !access.isSuperAdmin)
                    ? null
                    : (on) async {
                        if (!on) {
                          final sure = await confirmAction(
                            context,
                            title: 'Turn ${user.displayName} off?',
                            message: "They are signed out, can't sign in again, and lose every role until you turn "
                                'them on. Their memberships and history stay.',
                            confirmLabel: 'Turn off',
                            destructive: true,
                          );
                          if (!sure || !context.mounted) return;
                        }
                        final ok = await runAction(
                          context,
                          () => ref.read(accessRepositoryProvider).setActive(user.id, on),
                          success: on ? '${user.displayName} is on again' : '${user.displayName} is turned off',
                        );
                        if (ok) _refreshUser(ref, user.id);
                      },
              ),
              if (access.isSuperAdmin) ...[
                const Divider(height: 1),
                SwitchListTile(
                  secondary: const Icon(Icons.shield_outlined),
                  title: const Text('Super admin', style: TextStyle(fontWeight: FontWeight.w700)),
                  subtitle:
                      Text(isMe ? 'Another super admin can change this for you' : 'Can do everything, everywhere'),
                  value: user.isSuperAdmin,
                  onChanged: isMe
                      ? null
                      : (make) async {
                          if (make) {
                            final sure = await confirmAction(
                              context,
                              title: 'Make ${user.displayName} a super admin?',
                              message:
                                  'They will be able to do everything on Health Pro, including making other super admins.',
                              confirmLabel: 'Make super admin',
                            );
                            if (!sure || !context.mounted) return;
                          }
                          final ok = await runAction(
                            context,
                            () => ref.read(accessRepositoryProvider).setSuperAdmin(user.id, make),
                            success: make
                                ? '${user.displayName} is a super admin'
                                : '${user.displayName} is no longer a super admin',
                          );
                          if (ok) _refreshUser(ref, user.id);
                        },
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// The Health Pro team's roles: ticked ones are theirs; Save gives them
/// exactly those.
class _TeamRolesSection extends ConsumerStatefulWidget {
  final ManagedUser user;
  final PlatformAccess access;

  const _TeamRolesSection({super.key, required this.user, required this.access});

  @override
  ConsumerState<_TeamRolesSection> createState() => _TeamRolesSectionState();
}

class _TeamRolesSectionState extends ConsumerState<_TeamRolesSection> {
  late final Set<String> _chosen = {...widget.user.platformRoleIds};
  bool _saving = false;

  @override
  Widget build(BuildContext context) {
    final roles = (ref.watch(rolesProvider).valueOrNull ?? const <AppRole>[])
        .where((r) => r.isPlatform && (r.isActive || widget.user.platformRoleIds.contains(r.id)))
        .toList();
    final changed = !_sameSet(_chosen, widget.user.platformRoleIds);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(
          'Health Pro team roles',
          trailing: changed ? SubmitButton('Save', onPressed: _saving ? null : _save) : null,
        ),
        if (widget.user.isSuperAdmin)
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 0, 4, 8),
            child: FormHint('As a super admin they can already do everything; these roles add nothing.'),
          ),
        if (roles.isEmpty)
          const FormHint('No team roles yet. Make one under Roles and permissions.')
        else
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (final (i, r) in roles.indexed) ...[
                  if (i > 0) const Divider(height: 1),
                  CheckboxListTile(
                    value: _chosen.contains(r.id),
                    title: Text(r.isActive ? r.name : '${r.name} (turned off)'),
                    subtitle: r.description == null ? null : Text(r.description!),
                    onChanged: canGiveRole(widget.access, r)
                        ? (on) => setState(() => on == true ? _chosen.add(r.id) : _chosen.remove(r.id))
                        : null,
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final ok = await runAction(
      context,
      () => ref.read(accessRepositoryProvider).setPlatformRoles(widget.user.id, _chosen),
      success: 'Roles saved',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) _refreshUser(ref, widget.user.id);
  }
}

bool _sameSet(Set<String> a, Set<String> b) => a.length == b.length && a.containsAll(b);

/// Their roles at venues: change one, take one away, or add one.
class _VenueRolesSection extends ConsumerWidget {
  final ManagedUser user;

  const _VenueRolesSection({required this.user});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final roles = ref.watch(rolesProvider).valueOrNull ?? const <AppRole>[];
    String roleName(String key) => roles.where((r) => r.key == key).firstOrNull?.name ?? VenueRole.label(key);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(
          'Organisations',
          trailing: TextButton.icon(
            onPressed: () => _give(context, ref, null),
            icon: const Icon(Icons.add_rounded),
            // Under the heading, so it fits a phone.
            label: const Text('Add'),
          ),
        ),
        if (user.venueRoles.isEmpty)
          const FormHint("They don't run any organisation.")
        else
          for (final v in user.venueRoles)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: MenuTile(
                icon: v.role == VenueRole.owner ? Icons.workspace_premium_outlined : Icons.badge_outlined,
                title: v.venueName,
                subtitle: roleName(v.role),
                trailing: PopupMenuButton<String>(
                  tooltip: 'Change',
                  onSelected: (action) => action == 'change' ? _give(context, ref, v) : _remove(context, ref, v),
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'change', child: Text('Change role')),
                    PopupMenuItem(value: 'remove', child: Text('Take off this organisation')),
                  ],
                ),
              ),
            ),
      ],
    );
  }

  Future<void> _give(BuildContext context, WidgetRef ref, UserVenueRole? current) async {
    final result = await showAppDialog<({String venueId, String role})>(
      context: context,
      builder: (_) => _VenueRoleDialog(current: current, exclude: {for (final v in user.venueRoles) v.venueId}),
    );
    if (result == null || !context.mounted) return;
    final ok = await runAction(
      context,
      () => ref.read(venueRepositoryProvider).setStaffRole(result.venueId, user.id, result.role),
      success: 'Saved',
    );
    if (ok) {
      _refreshUser(ref, user.id);
      ref.invalidate(venueStaffProvider(result.venueId));
    }
  }

  Future<void> _remove(BuildContext context, WidgetRef ref, UserVenueRole v) async {
    final sure = await confirmAction(
      context,
      title: 'Take ${user.displayName} off ${v.venueName}?',
      confirmLabel: 'Take off',
      destructive: true,
    );
    if (!sure || !context.mounted) return;
    final ok = await runAction(context, () => ref.read(venueRepositoryProvider).removeStaff(v.venueId, user.id));
    if (ok) {
      _refreshUser(ref, user.id);
      ref.invalidate(venueStaffProvider(v.venueId));
    }
  }
}

/// A venue and a role there. Changing [current] keeps its venue.
class _VenueRoleDialog extends ConsumerStatefulWidget {
  final UserVenueRole? current;

  /// Venues they already have a role at (changed from their own row).
  final Set<String> exclude;

  const _VenueRoleDialog({required this.current, required this.exclude});

  @override
  ConsumerState<_VenueRoleDialog> createState() => _VenueRoleDialogState();
}

class _VenueRoleDialogState extends ConsumerState<_VenueRoleDialog> {
  final _form = GlobalKey<FormState>();
  late String? _venueId = widget.current?.venueId;
  late String? _role = widget.current?.role;

  @override
  Widget build(BuildContext context) {
    final venues = ref.watch(allVenuesProvider).valueOrNull ?? const <Venue>[];
    // The chosen venue's roles, as its organisation has them.
    final organisationId = venues.where((v) => v.id == _venueId).firstOrNull?.organisationId;
    final roles = ref.watch(venueRoleChoicesProvider(organisationId)).valueOrNull ?? const <AppRole>[];
    final choosable = widget.current != null ? venues : venues.where((v) => !widget.exclude.contains(v.id)).toList();
    return AppDialog(
      icon: Icons.badge_outlined,
      title: Text(widget.current == null ? 'Add to an organisation' : 'Role at ${widget.current!.venueName}'),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.current == null) ...[
                SearchableDropdown<String>(
                  value: _venueId,
                  decoration: const InputDecoration(labelText: 'Organisation *'),
                  options: [for (final v in choosable) DropdownOption(v.id, '${v.name} · ${v.place}')],
                  onChanged: (id) => setState(() => _venueId = id),
                  validator: (id) => id == null ? 'Choose the organisation' : null,
                ),
                const SizedBox(height: 14),
              ],
              VenueRoleField(
                roles: roles,
                value: _role,
                onChanged: (r) => setState(() => _role = r),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const ShortcutLabel('Cancel', WindowKeys.close)),
        SubmitButton(
          'Save',
          onPressed: () {
            if (_form.currentState!.validate()) Navigator.pop(context, (venueId: _venueId!, role: _role!));
          },
        ),
      ],
    );
  }
}

/// Choose a venue role, each with what it lets them do.
class VenueRoleField extends StatelessWidget {
  final List<AppRole> roles;
  final String? value;
  final ValueChanged<String?> onChanged;

  const VenueRoleField({super.key, required this.roles, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return SearchableDropdown<String>(
      value: roles.any((r) => r.key == value) ? value : null,
      decoration: const InputDecoration(labelText: 'Role *'),
      options: [for (final r in roles) DropdownOption(r.key, r.name, detail: r.description)],
      onChanged: onChanged,
      validator: (r) => r == null ? 'Choose the role' : null,
    );
  }
}

/// Makes an account for someone (they sign in with the starting code 123456,
/// then choose their own) and
/// gives it team roles. Pops the [CreatedUser].
class NewUserDialog extends ConsumerStatefulWidget {
  final PlatformAccess access;

  const NewUserDialog({super.key, required this.access});

  @override
  ConsumerState<NewUserDialog> createState() => _NewUserDialogState();
}

class _NewUserDialogState extends ConsumerState<NewUserDialog> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _roles = <String>{};
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final teamRoles = (ref.watch(rolesProvider).valueOrNull ?? const <AppRole>[])
        .where((r) => r.isPlatform && r.isActive && canGiveRole(widget.access, r))
        .toList();
    return AppDialog(
      icon: Icons.person_add_alt_1_outlined,
      title: const Text('New user'),
      content: SizedBox(
        width: 440,
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const FormHint('They sign in with this email and the code ${AuthRepository.defaultCode}, then choose their own 6-digit code.'),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _name,
                  autofocus: true,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Full name *'),
                  validator: (v) => Validators.required(v, 'Name'),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'Email *'),
                  validator: Validators.email,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'Phone', hintText: '17123456'),
                  validator: Validators.phone,
                ),
                if (teamRoles.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  Text('Health Pro team roles', style: context.text.titleSmall),
                  const SizedBox(height: 4),
                  const FormHint(
                      'Leave all unticked for someone who only runs an organisation; add them to it from their page.'),
                  for (final r in teamRoles)
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _roles.contains(r.id),
                      title: Text(r.name),
                      subtitle: r.description == null ? null : Text(r.description!),
                      onChanged: (on) => setState(() => on == true ? _roles.add(r.id) : _roles.remove(r.id)),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.pop(context), child: const ShortcutLabel('Cancel', WindowKeys.close)),
        SubmitButton(
          'Make account',
          icon: _saving ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : null,
          onPressed: _saving ? null : _save,
        ),
      ],
    );
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    CreatedUser? made;
    final ok = await runAction(context, () async {
      made = await ref.read(accessRepositoryProvider).createUser(
            email: _email.text,
            fullName: _name.text,
            phone: Validators.normalizePhone(_phone.text),
            platformRoleIds: _roles,
          );
    });
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok && made != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(made!.existed
            ? 'That email already had an account; it got the roles.'
            : 'Account made. They can sign in with ${_email.text.trim().toLowerCase()} and the code ${AuthRepository.defaultCode}.'),
      ));
      Navigator.pop(context, made);
    }
  }
}
