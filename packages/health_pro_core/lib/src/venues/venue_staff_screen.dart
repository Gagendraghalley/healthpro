import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../access/access.dart';
import '../access/access_repository.dart';
import '../access/user_screens.dart' show VenueRoleField;
import '../auth/auth_repository.dart';
import '../theme/brand.dart';
import '../utils/validators.dart';
import '../widgets/app_dialog.dart';
import '../widgets/app_page.dart';
import '../widgets/common.dart';
import '../widgets/data_grid.dart';
import '../widgets/feedback.dart';
import '../widgets/form_fields.dart';
import '../widgets/open_from_link.dart';
import '../widgets/person_avatar.dart';
import '../widgets/shortcuts.dart';

import 'venue.dart';
import 'venue_repository.dart';

/// The venue roles [venue] lets someone give, from [roles] as the venue's
/// organisation has them: Health Pro's user managers any (Owner too); at the
/// venue, roles whose every permission they have themselves, never Owner.
/// The database checks the same.
List<AppRole> givableVenueRoles(List<AppRole> roles, VenueAccess? venue, PlatformAccess platform) {
  if (platform.can(PlatformPermission.users)) return roles;
  if (venue == null || !venue.can(VenuePermission.staff)) return const [];
  return [
    for (final r in roles)
      if (!r.isLocked && r.permissions.every(venue.can)) r,
  ];
}

/// Who runs a venue. Whoever may manage its staff adds people (by their
/// Health Pro account, or making one), changes their roles and removes them.
class VenueStaffScreen extends ConsumerWidget {
  final String venueId;

  /// The person to open, by user id (a link's `?open=`): Change role /
  /// Remove, where they may change them.
  final String? openId;

  const VenueStaffScreen({super.key, required this.venueId, this.openId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final access = ref.watch(venueAccessProvider(venueId)).valueOrNull;
    final platform = ref.watch(myAccessProvider).valueOrNull ?? PlatformAccess.none;
    final choices = ref.watch(venueRoleChoicesProvider(access?.venue.organisationId)).valueOrNull;
    final roles = givableVenueRoles(choices ?? const [], access, platform);
    final canEdit = roles.isNotEmpty;
    final me = ref.watch(currentUserIdProvider);
    return OpenFromLink<VenueStaffMember>(
      id: openId,
      // Once the roles they may give are known.
      items: access == null || choices == null ? null : ref.watch(venueStaffProvider(venueId)).valueOrNull,
      idOf: (s) => s.userId,
      open: (s) {
        if (_canChange(s, roles, me)) _change(context, ref, s, roles);
      },
      child: AppPage(
      title: 'App access',
      floatingActionButton: canEdit
          ? ButtonShortcut(
            'N',
            label: 'Add staff',
            child: FloatingActionButton.extended(
                onPressed: () => _add(context, ref, roles),
                icon: const Icon(Icons.person_add_alt_1_rounded),
                label: ShortcutLabel('Add staff', 'N'),
              ),
          )
          : null,
      body: AsyncValueView<List<VenueStaffMember>>(
        value: ref.watch(venueStaffProvider(venueId)),
        onRetry: () => ref.invalidate(venueStaffProvider(venueId)),
        data: (staff) => RefreshIndicator(
          onRefresh: () async => ref.invalidate(venueStaffProvider(venueId)),
          child: ListView(
            padding: pagePadding(context, bottom: 96),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
                child: FormHint(canEdit
                    ? 'Each role decides what its people can do here. Add someone who already has a Health Pro '
                        'account by their email, or make their account: they sign in with the code 123456, then choose their own.'
                    : 'Who runs this organisation.'),
              ),
              _StaffTable(
                staff: staff,
                me: me,
                canChange: (s) => _canChange(s, roles, me),
                onChange: (s) => _change(context, ref, s, roles),
              ),
            ],
          ),
        ),
      ),
      ),
    );
  }

  /// Not the owner (unless they may give Owner), not themselves, and only
  /// people whose role they could give.
  bool _canChange(VenueStaffMember s, List<AppRole> roles, String? me) {
    if (s.userId == me) return false;
    return roles.any((r) => r.key == s.role);
  }

  Future<void> _add(BuildContext context, WidgetRef ref, List<AppRole> roles) async {
    final result = await showAppDialog<_NewStaff>(context: context, builder: (_) => _AddStaffDialog(roles: roles));
    if (result == null || !context.mounted) return;
    final ok = await runAction(
      context,
      () async {
        if (result.newAccount) {
          await ref.read(accessRepositoryProvider).createUser(
                email: result.email,
                fullName: result.name!,
                phone: result.phone,
                venueId: venueId,
                venueRole: result.role,
              );
        } else {
          await ref.read(venueRepositoryProvider).addStaff(venueId, result.email, result.role);
        }
      },
      success: result.newAccount ? 'Account made and added' : 'Added',
    );
    if (ok) ref.invalidate(venueStaffProvider(venueId));
  }

  Future<void> _change(BuildContext context, WidgetRef ref, VenueStaffMember s, List<AppRole> roles) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(title: Text(s.name, style: context.text.titleMedium), subtitle: Text(s.roleName)),
            ListTile(
              leading: const Icon(Icons.swap_horiz_rounded),
              title: const Text('Change role'),
              onTap: () => Navigator.pop(context, 'role'),
            ),
            ListTile(
              leading: Icon(Icons.person_remove_outlined, color: context.brand.danger),
              title: Text('Remove from staff', style: TextStyle(color: context.brand.danger)),
              onTap: () => Navigator.pop(context, 'remove'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (!context.mounted || action == null) return;
    if (action == 'remove') {
      final sure = await confirmAction(context, title: 'Remove ${s.name}?', confirmLabel: 'Remove', destructive: true);
      if (!sure || !context.mounted) return;
      final ok = await runAction(context, () => ref.read(venueRepositoryProvider).removeStaff(venueId, s.userId));
      if (ok) ref.invalidate(venueStaffProvider(venueId));
      return;
    }
    final role = await showAppDialog<String>(
        context: context, builder: (_) => _RoleDialog(name: s.name, roles: roles, current: s.role));
    if (role == null || role == s.role || !context.mounted) return;
    final ok = await runAction(
      context,
      () => ref.read(venueRepositoryProvider).setStaffRole(venueId, s.userId, role),
      success: 'Role changed',
    );
    if (ok) ref.invalidate(venueStaffProvider(venueId));
  }
}

/// The venue's staff as a table: who, their role, their email. A row they
/// may change opens Change role / Remove; the owner's and their own don't.
class _StaffTable extends StatelessWidget {
  final List<VenueStaffMember> staff;
  final String? me;
  final bool Function(VenueStaffMember) canChange;
  final ValueChanged<VenueStaffMember> onChange;

  const _StaffTable({required this.staff, required this.me, required this.canChange, required this.onChange});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    Widget roleChip(VenueStaffMember s) => s.role == VenueRole.owner
        ? StatusChip(label: s.roleName, color: brand.accent, icon: Icons.workspace_premium_rounded)
        : StatusChip(label: s.roleName, color: context.colors.tertiary);
    return DataGrid<VenueStaffMember>(
      rows: staff,
      noun: 'staff',
      // Only the rows they may change open; the rest just sit there.
      onRowTap: (s) {
        if (canChange(s)) onChange(s);
      },
      rowLabel: (s) => canChange(s) ? 'Change ${s.name}' : s.name,
      columns: [
        GridColumn(
          key: 'person',
          label: 'Person',
          flex: 4,
          sortBy: (s) => s.name.toLowerCase(),
          cell: (context, s) {
            final color = s.role == VenueRole.owner ? brand.accent : context.colors.primary;
            return Row(
              children: [
                PersonAvatar(name: s.name, photoUrl: s.avatarUrl, color: color),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(s.userId == me ? '${s.name} (you)' : s.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontWeight: FontWeight.w700, color: brand.ink)),
                      if (!DataGrid.shows(context, 'email') && s.email != null)
                        Text(s.email!,
                            maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: brand.muted, fontSize: 13)),
                      if (!DataGrid.shows(context, 'role'))
                        Padding(padding: const EdgeInsets.only(top: 4), child: roleChip(s)),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
        GridColumn(
          key: 'role',
          label: 'Role',
          flex: 3,
          showFrom: 520,
          sortBy: (s) => '${s.role == VenueRole.owner ? 0 : 1}${s.roleName.toLowerCase()}',
          cell: (context, s) => roleChip(s),
        ),
        GridColumn(
          key: 'email',
          label: 'Email',
          flex: 4,
          showFrom: 760,
          sortBy: (s) => (s.email ?? '').toLowerCase(),
          cell: (context, s) => Text(s.email ?? '—',
              maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: s.email == null ? brand.muted : brand.body)),
        ),
        GridColumn.actions(
          cell: (context, s) => canChange(s)
              ? Tooltip(message: 'Change role or remove', child: GridOpenButton(onPressed: () => onChange(s)))
              : const SizedBox.shrink(),
        ),
      ],
    );
  }
}

class _NewStaff {
  final bool newAccount;
  final String email;
  final String? name;
  final String? phone;
  final String role;

  const _NewStaff({required this.newAccount, required this.email, required this.role, this.name, this.phone});
}

class _AddStaffDialog extends StatefulWidget {
  final List<AppRole> roles;

  const _AddStaffDialog({required this.roles});

  @override
  State<_AddStaffDialog> createState() => _AddStaffDialogState();
}

class _AddStaffDialogState extends State<_AddStaffDialog> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  bool _newAccount = false;
  late String? _role = widget.roles.where((r) => r.key == VenueRole.staff).firstOrNull?.key;

  @override
  void dispose() {
    _email.dispose();
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppDialog(
      icon: Icons.person_add_alt_1_outlined,
      title: const Text('Add staff'),
      content: SizedBox(
        width: 440,
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: false, label: Text('Has an account')),
                    ButtonSegment(value: true, label: Text('Make their account')),
                  ],
                  selected: {_newAccount},
                  showSelectedIcon: false,
                  onSelectionChanged: (s) => setState(() => _newAccount = s.first),
                ),
                const SizedBox(height: 16),
                if (_newAccount) ...[
                  TextFormField(
                    controller: _name,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(labelText: 'Full name *'),
                    validator: (v) => Validators.required(v, 'Name'),
                  ),
                  const SizedBox(height: 14),
                ],
                TextFormField(
                  controller: _email,
                  autofocus: true,
                  keyboardType: TextInputType.emailAddress,
                  decoration: InputDecoration(labelText: _newAccount ? 'Email *' : 'Their Health Pro email *'),
                  validator: Validators.email,
                ),
                if (_newAccount) ...[
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _phone,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(labelText: 'Phone', hintText: '17123456'),
                    validator: Validators.phone,
                  ),
                ],
                const SizedBox(height: 14),
                VenueRoleField(roles: widget.roles, value: _role, onChanged: (r) => setState(() => _role = r)),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const ShortcutLabel('Cancel', WindowKeys.close)),
        SubmitButton(
          _newAccount ? 'Make account' : 'Add',
          onPressed: () {
            if (!_form.currentState!.validate()) return;
            Navigator.pop(
              context,
              _NewStaff(
                newAccount: _newAccount,
                email: _email.text.trim(),
                name: _newAccount ? _name.text.trim() : null,
                phone: _newAccount ? Validators.normalizePhone(_phone.text) : null,
                role: _role!,
              ),
            );
          },
        ),
      ],
    );
  }
}

class _RoleDialog extends StatefulWidget {
  final String name;
  final List<AppRole> roles;
  final String current;

  const _RoleDialog({required this.name, required this.roles, required this.current});

  @override
  State<_RoleDialog> createState() => _RoleDialogState();
}

class _RoleDialogState extends State<_RoleDialog> {
  late String? _role = widget.current;

  @override
  Widget build(BuildContext context) {
    return AppDialog(
      icon: Icons.badge_outlined,
      title: Text("${widget.name}'s role"),
      content: SizedBox(
        width: 420,
        child: VenueRoleField(roles: widget.roles, value: _role, onChanged: (r) => setState(() => _role = r)),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const ShortcutLabel('Cancel', WindowKeys.close)),
        SubmitButton('Save', onPressed: _role == null ? null : () => Navigator.pop(context, _role)),
      ],
    );
  }
}
