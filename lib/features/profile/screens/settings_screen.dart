import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/router/route_names.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/theme/theme_mode.dart';
import '../../../core/utils/error_messages.dart';
import '../../../shared/models/profile.dart';
import '../../../shared/widgets/async_view.dart';
import '../../../shared/widgets/avatar_image.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../../../shared/widgets/settings_group.dart';
import '../../../web/web_layout.dart';
import '../../auth/providers/auth_providers.dart';
import '../data/profile_repository.dart';
import '../providers/profile_providers.dart';

/// D1 Settings
/// Purpose: Account management for everyone; admins also reach their tools here.
/// No role switching here, so nobody gets confused: an account's roles come
/// from signing up (another service with the same email adds it), and
/// admins change them in Users.
/// A grouped list, as phone settings are: the profile at the top (tap it to
/// edit), then Admin tools, Account and Display, and Log out and Delete
/// account at the foot.
/// Backend: Updates profiles. Customers and workers can delete their account
/// (the delete-account Edge Function); admins can't.
/// Done when: Logout, and deleting the account, return to Welcome.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

/// What's running, so its row shows a spinner.
enum _Action { logOut, deleteAccount }

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  _Action? _running;

  /// Runs [action] once, showing any error. The router moves on by itself
  /// after logging out.
  Future<void> _run(_Action which, Future<void> Function() action) async {
    if (_running != null) return;
    setState(() => _running = which);
    try {
      await action();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ErrorMessages.from(e))));
      }
    } finally {
      if (mounted) setState(() => _running = null);
    }
  }

  Future<void> _logOut() async {
    final ok = await confirm(context, title: AppStrings.logoutConfirm, confirmLabel: AppStrings.logout);
    if (ok) await _run(_Action.logOut, () => ref.read(authActionsProvider).signOut());
  }

  /// Deletes everything, then logs out; the router moves on to Welcome.
  Future<void> _deleteAccount() async {
    final ok = await confirm(
      context,
      title: AppStrings.deleteAccountTitle,
      message: AppStrings.deleteAccountMessage,
      confirmLabel: AppStrings.deleteForGood,
      destructive: true,
    );
    if (!ok || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    await _run(_Action.deleteAccount, () async {
      await ref.read(profileRepositoryProvider).deleteAccount();
      await ref.read(authActionsProvider).signOut();
      messenger.showSnackBar(const SnackBar(content: Text(AppStrings.accountDeleted)));
    });
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(myProfileProvider);

    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.settings)),
      body: SafeArea(
        child: AsyncView(
          value: profile,
          onRetry: () => ref.invalidate(myProfileProvider),
          data: (profile) {
            final role = profile?.role;
            // Workers edit everything customers see on B1 (in the phone apps).
            final isWorker = role == UserRole.worker && !WebLayout.sportsOnly;
            void editProfile() => context.push(isWorker ? Routes.workerSetup : Routes.editProfile);

            final adminTools = SettingsGroup(
              title: AppStrings.adminTools,
              children: [
                // Workers and their reports are home services, which the website leaves out.
                if (!WebLayout.sportsOnly)
                  SettingsTile(
                    icon: Icons.how_to_reg_outlined,
                    label: AppStrings.workersAwaitingApproval,
                    onTap: () => context.push(Routes.pendingWorkers),
                  ),
                SettingsTile(
                  icon: Icons.manage_accounts_outlined,
                  label: AppStrings.users,
                  onTap: () => context.push(Routes.users),
                ),
                if (!WebLayout.sportsOnly)
                  SettingsTile(
                    icon: Icons.flag_outlined,
                    label: AppStrings.reports,
                    onTap: () => context.push(Routes.reports),
                  ),
                SettingsTile(
                  icon: Icons.stadium_outlined,
                  label: AppStrings.sportsVenues,
                  onTap: () => context.push(Routes.adminVenues),
                ),
                SettingsTile(
                  icon: Icons.receipt_long_outlined,
                  label: AppStrings.billing,
                  onTap: () => context.push(Routes.adminBilling),
                ),
                SettingsTile(
                  icon: Icons.campaign_outlined,
                  label: AppStrings.contactActivity,
                  onTap: () => context.push(Routes.contactActivity),
                ),
              ],
            );
            // [withEdit]: Edit profile among them; wide, it's on the profile's own card.
            SettingsGroup account({required bool withEdit}) => SettingsGroup(
                  title: AppStrings.account,
                  children: [
                    if (withEdit)
                      SettingsTile(
                        icon: Icons.person_outline_rounded,
                        label: AppStrings.editProfile,
                        onTap: editProfile,
                      ),
                    SettingsTile(
                      icon: Icons.lock_outline_rounded,
                      label: AppStrings.changePassword,
                      onTap: () => context.push(Routes.setPassword),
                    ),
                    if (isWorker) ...[
                      SettingsTile(
                        icon: Icons.handyman_outlined,
                        label: AppStrings.myServices,
                        onTap: () => context.push(Routes.workerServices),
                      ),
                      SettingsTile(
                        icon: Icons.photo_library_outlined,
                        label: AppStrings.yourWorkPhotos,
                        onTap: () => context.push(Routes.workPhotos),
                      ),
                    ],
                  ],
                );
            const display = SettingsGroup(title: AppStrings.display, children: [_DarkModeSwitch()]);
            final leave = SettingsGroup(
              children: [
                SettingsTile(
                  icon: Icons.logout_rounded,
                  label: AppStrings.logout,
                  showChevron: false,
                  trailing: _running == _Action.logOut ? const _Spinner() : null,
                  onTap: _running == null ? _logOut : null,
                ),
                // Admins can't delete their account, as they can't be deactivated.
                if (profile != null && role != UserRole.admin)
                  SettingsTile(
                    icon: Icons.delete_outline_rounded,
                    label: AppStrings.deleteAccount,
                    subtitle: AppStrings.deleteAccountHint,
                    color: context.palette.danger,
                    showChevron: false,
                    trailing: _running == _Action.deleteAccount ? const _Spinner() : null,
                    onTap: _running == null ? _deleteAccount : null,
                  ),
              ],
            );

            return LayoutBuilder(
              builder: (context, constraints) {
                // Wide (a browser): who's logged in on a card of its own on
                // the left, the settings across the rest; narrow, one list.
                if (profile != null && constraints.maxWidth >= 900) {
                  return SingleChildScrollView(
                    padding: const EdgeInsets.all(Space.lg),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(width: 340, child: _ProfilePanel(profile: profile, onEdit: editProfile)),
                        const SizedBox(width: Space.xl),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (role == UserRole.admin) ...[adminTools, const SizedBox(height: Space.xl)],
                              account(withEdit: false),
                              const SizedBox(height: Space.xl),
                              display,
                              const SizedBox(height: Space.xl),
                              leave,
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                }
                return ListView(
                  padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.lg, Space.xxl),
                  children: [
                    if (profile != null) ...[
                      _ProfileHeader(profile: profile, onTap: editProfile),
                      const SizedBox(height: Space.xl),
                    ],
                    if (role == UserRole.admin) ...[adminTools, const SizedBox(height: Space.xl)],
                    account(withEdit: true),
                    const SizedBox(height: Space.xl),
                    display,
                    const SizedBox(height: Space.xl),
                    leave,
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }
}

/// The signed-in person at the top of the list, as a row that opens their
/// profile to edit: photo, name, email and role.
class _ProfileHeader extends StatelessWidget {
  final Profile profile;
  final VoidCallback onTap;

  const _ProfileHeader({required this.profile, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final text = Theme.of(context).textTheme;
    final email = profile.email;

    return Card(
      child: Semantics(
        button: true,
        hint: AppStrings.editProfile,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(Space.md, Space.md, Space.xs, Space.md),
            child: Row(
              children: [
                AvatarImage(url: profile.avatarUrl, name: profile.fullName, size: 60),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        profile.fullName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      if (email != null)
                        Text(
                          email,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.bodyMedium?.copyWith(color: p.muted, fontSize: 14.5),
                        ),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration:
                            BoxDecoration(color: p.brandTint, borderRadius: BorderRadius.circular(Radii.sm)),
                        child: Text(
                          AppStrings.roleLabel(profile.role),
                          style: text.labelMedium?.copyWith(color: p.onBrandTint, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: p.muted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Wide: the signed-in person on a card of their own, beside the settings:
/// photo, name, email, role and where, and the way to edit them.
class _ProfilePanel extends StatelessWidget {
  final Profile profile;
  final VoidCallback onEdit;

  const _ProfilePanel({required this.profile, required this.onEdit});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final text = Theme.of(context).textTheme;
    final email = profile.email;
    final where = [profile.town ?? '', profile.dzongkhag ?? ''].where((part) => part.isNotEmpty).join(', ');

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Space.xl),
        child: Column(
          children: [
            AvatarImage(url: profile.avatarUrl, name: profile.fullName, size: 96),
            const SizedBox(height: Space.md),
            Text(
              profile.fullName,
              textAlign: TextAlign.center,
              style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            ),
            if (email != null) ...[
              const SizedBox(height: 2),
              Text(email, textAlign: TextAlign.center, style: TextStyle(color: p.muted)),
            ],
            const SizedBox(height: Space.sm),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: Space.xs,
              runSpacing: Space.xs,
              children: [
                Chip(
                  avatar: Icon(Icons.badge_outlined, size: 16, color: p.brand),
                  label: Text(AppStrings.roleLabel(profile.role)),
                  visualDensity: VisualDensity.compact,
                ),
                if (where.isNotEmpty)
                  Chip(
                    avatar: Icon(Icons.location_on_outlined, size: 16, color: p.brand),
                    label: Text(where),
                    visualDensity: VisualDensity.compact,
                  ),
              ],
            ),
            const SizedBox(height: Space.lg),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: const Text(AppStrings.editProfile),
                onPressed: onEdit,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Dark mode on or off, for this phone; the whole app switches at once.
class _DarkModeSwitch extends ConsumerWidget {
  const _DarkModeSwitch();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dark = ref.watch(themeModeProvider) == ThemeMode.dark;
    return SwitchListTile(
      secondary: Icon(dark ? Icons.dark_mode_rounded : Icons.dark_mode_outlined, color: context.palette.inkSoft),
      title: const Text(AppStrings.darkMode, style: TextStyle(fontWeight: FontWeight.w500)),
      subtitle: const Text(AppStrings.darkModeHint),
      value: dark,
      onChanged: (on) => ref.read(themeModeProvider.notifier).setDark(on),
    );
  }
}

/// In place of a row's chevron while its action runs.
class _Spinner extends StatelessWidget {
  const _Spinner();

  @override
  Widget build(BuildContext context) =>
      const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2.5));
}
