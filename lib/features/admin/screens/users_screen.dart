import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FunctionException;

import '../../../core/constants/app_constants.dart';
import '../../../core/router/route_names.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/error_messages.dart';
import '../../../shared/models/profile.dart';
import '../../../shared/widgets/app_sheet.dart';
import '../../../shared/widgets/async_view.dart';
import '../../../shared/widgets/avatar_image.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/info_note.dart';
import '../../../shared/widgets/verified_badge.dart';
import '../../../web/web_card_grid.dart';
import '../../customer/providers/search_providers.dart';
import '../../customer/providers/worker_details_providers.dart';
import '../../grounds/providers/venue_providers.dart';
import '../data/admin_repository.dart';
import '../providers/admin_providers.dart';
import '../widgets/note_dialog.dart';
import '../widgets/roles_dialog.dart';

/// Admin: every user, searchable by name or email and shown by role. Tap one to change their
/// roles, deactivate (blacklist) or reactivate them, delete their account,
/// or open a worker's page. Admins' accounts can't be changed.
class UsersScreen extends ConsumerStatefulWidget {
  const UsersScreen({super.key});

  @override
  ConsumerState<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends ConsumerState<UsersScreen> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final users = ref.watch(usersProvider);
    final role = ref.watch(userRoleFilterProvider);
    void showRole(String? r) => ref.read(userRoleFilterProvider.notifier).state = r;

    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.users)),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: TextField(
                controller: _search,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: AppStrings.searchUsers,
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.clear),
                    tooltip: AppStrings.cancel,
                    onPressed: () {
                      _search.clear();
                      ref.read(userSearchProvider.notifier).state = '';
                    },
                  ),
                ),
                onSubmitted: (text) => ref.read(userSearchProvider.notifier).state = text,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ChoiceChip(
                      label: const Text(AppStrings.allUsers),
                      selected: role == null,
                      onSelected: (_) => showRole(null),
                    ),
                    for (final r in UserRole.all)
                      ChoiceChip(
                        label: Text(AppStrings.roleLabel(r)),
                        selected: role == r,
                        onSelected: (_) => showRole(role == r ? null : r),
                      ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: AsyncView(
                value: users,
                onRetry: () => ref.invalidate(usersProvider),
                data: (users) => users.isEmpty
                    ? const EmptyState(icon: Icons.person_search_outlined, message: AppStrings.noUsersFound)
                    : RefreshIndicator(
                        onRefresh: () => ref.refresh(usersProvider.future),
                        child: WebCardListView(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                          itemCount: users.length,
                          itemBuilder: (context, i) => _UserTile(user: users[i]),
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _UserTile extends StatelessWidget {
  final Profile user;

  const _UserTile({required this.user});

  @override
  Widget build(BuildContext context) {
    final email = user.email;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: AvatarImage(url: user.avatarUrl, name: user.fullName, size: 48),
        title: Text(user.fullName, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (email != null) Text(email),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final role in user.allRoles) _RoleTag(role: role), // one per service they use
                if (!user.isActive) const DeactivatedBadge(),
              ],
            ),
          ],
        ),
        trailing: const Icon(Icons.more_vert),
        onTap: () => showAppSheet<void>(
          context: context,
          showDragHandle: true,
          isScrollControlled: true,
          useSafeArea: true,
          builder: (_) => _UserActions(user: user),
        ),
      ),
    );
  }
}

class _RoleTag extends StatelessWidget {
  final String role;

  const _RoleTag({required this.role});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: context.palette.brandTint, borderRadius: BorderRadius.circular(20)),
      child: Text(
        AppStrings.roleLabel(role),
        style: TextStyle(color: context.palette.brand, fontWeight: FontWeight.w700, fontSize: 13.5),
      ),
    );
  }
}

/// What an admin can do with one user.
class _UserActions extends ConsumerStatefulWidget {
  final Profile user;

  const _UserActions({required this.user});

  @override
  ConsumerState<_UserActions> createState() => _UserActionsState();
}

class _UserActionsState extends ConsumerState<_UserActions> {
  bool _saving = false;

  Future<void> _setActive(bool active) async {
    final user = widget.user;
    String? reason;
    if (!active) {
      reason = await showNoteDialog(
        context,
        title: AppStrings.deactivateTitle,
        hint: AppStrings.deactivateHint,
        confirmLabel: AppStrings.deactivate,
      );
      if (reason == null) return;
    }
    await _save(
      () => ref.read(adminRepositoryProvider).setUserActive(user.id, active: active, reason: reason),
      done: active ? AppStrings.userReactivated(user.fullName) : AppStrings.userDeactivated(user.fullName),
    );
  }

  Future<void> _editRoles() async {
    final user = widget.user;
    final roles = await showRolesDialog(context, user);
    if (roles == null) return;
    await _save(
      () => ref.read(adminRepositoryProvider).setUserRoles(user.id, roles),
      done: AppStrings.rolesSaved(user.fullName),
    );
  }

  Future<void> _delete() async {
    final user = widget.user;
    final ok = await confirm(
      context,
      title: AppStrings.deleteUserTitle(user.fullName),
      message: AppStrings.deleteUserMessage(user.role),
      confirmLabel: AppStrings.deleteForGood,
      destructive: true,
    );
    if (!ok) return;
    await _save(() async {
      await ref.read(adminRepositoryProvider).deleteUser(user.id);
      // A manager's venues are left without one.
      if (user.role == UserRole.groundManager) {
        ref.invalidate(allVenuesProvider);
        ref.invalidate(venuesProvider);
      }
    }, done: AppStrings.userDeleted(user.fullName));
  }

  /// Runs [action], then refreshes what shows the user, closes the sheet
  /// and says [done]; or shows the error and stays.
  Future<void> _save(Future<void> Function() action, {required String done}) async {
    if (!mounted) return;
    final user = widget.user;
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      await action();
      ref.invalidate(usersProvider);
      ref.invalidate(workerDetailsProvider(user.id));
      ref.invalidate(workerSearchProvider);
      navigator.pop();
      messenger.showSnackBar(SnackBar(content: Text(done)));
    } catch (e) {
      // From deleting: the deployed delete-account only lets users delete themselves.
      final message = e is FunctionException && e.status == 403
          ? AppStrings.userDeletionNeedsUpdate
          : ErrorMessages.from(e);
      messenger.showSnackBar(SnackBar(content: Text(message)));
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.user;
    final reason = user.deactivatedReason?.trim() ?? '';
    final text = Theme.of(context).textTheme;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                AvatarImage(url: user.avatarUrl, name: user.fullName, size: 56),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(user.fullName, style: text.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
                      if (user.email case final email?) Text(email),
                    ],
                  ),
                ),
              ],
            ),
            if (!user.isActive && reason.isNotEmpty) ...[
              const SizedBox(height: 16),
              InfoNote(icon: Icons.block, iconColor: context.palette.danger, text: reason),
            ],
            const SizedBox(height: 16),
            if (user.role != UserRole.admin)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.manage_accounts_outlined, color: Theme.of(context).colorScheme.primary),
                title: const Text(AppStrings.editRoles),
                subtitle: Text(user.allRoles.map(AppStrings.roleLabel).join(', ')),
                trailing: const Icon(Icons.chevron_right),
                onTap: _saving ? null : _editRoles,
              ),
            if (user.role == UserRole.worker)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.handyman_outlined, color: Theme.of(context).colorScheme.primary),
                title: const Text(AppStrings.openWorkerPage),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  Navigator.pop(context);
                  context.push(Routes.workerDetailsFor(user.id));
                },
              ),
            const SizedBox(height: 8),
            if (_saving)
              const Center(child: CircularProgressIndicator())
            else if (user.role == UserRole.admin)
              const Text(AppStrings.adminsCantBeDeactivated, textAlign: TextAlign.center)
            else if (user.isActive)
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                  foregroundColor: context.palette.danger,
                  side: BorderSide(color: context.palette.danger),
                ),
                icon: const Icon(Icons.block),
                label: const Text(AppStrings.deactivateAccount),
                onPressed: () => _setActive(false),
              )
            else
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: context.palette.success),
                icon: const Icon(Icons.lock_open),
                label: const Text(AppStrings.reactivateAccount),
                onPressed: () => _setActive(true),
              ),
            // For good, so quieter than deactivating, which can be undone.
            if (!_saving && user.role != UserRole.admin) ...[
              const SizedBox(height: 8),
              TextButton.icon(
                style: TextButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                  foregroundColor: context.palette.danger,
                ),
                icon: const Icon(Icons.delete_outline_rounded),
                label: const Text(AppStrings.deleteAccount),
                onPressed: _delete,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
