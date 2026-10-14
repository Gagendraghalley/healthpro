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
import '../../../shared/widgets/icon_tile.dart';
import '../../../shared/widgets/section_header.dart';
import '../../../web/web_layout.dart';
import '../../auth/providers/auth_providers.dart';
import '../data/profile_repository.dart';
import '../providers/profile_providers.dart';

/// D1 Settings
/// Purpose: Account management for everyone; admins also reach their tools here.
/// No role switching here, so nobody gets confused: an account's roles come
/// from signing up (another service with the same email adds it), and
/// admins change them in Users.
/// Backend: Updates profiles. Customers and workers can delete their account
/// (the delete-account Edge Function); admins can't.
/// Done when: Logout, and deleting the account, return to Welcome.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _busy = false;

  /// Runs [action] once, showing any error. The router moves on by itself
  /// after logging out.
  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ErrorMessages.from(e))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _logOut() async {
    final ok = await confirm(context, title: AppStrings.logoutConfirm, confirmLabel: AppStrings.logout);
    if (ok) await _run(() => ref.read(authActionsProvider).signOut());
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
    await _run(() async {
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
          data: (profile) => ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
            children: [
              if (profile != null) ...[
                _ProfileHeader(profile: profile),
                const SizedBox(height: 24),
              ],
              if (profile?.role == UserRole.admin) ...[
                Card(
                  child: Column(
                    children: [
                      // Workers and their reports are home services, which the website leaves out.
                      if (!WebLayout.sportsOnly) ...[
                        _Item(
                          icon: Icons.how_to_reg_outlined,
                          label: AppStrings.workersAwaitingApproval,
                          onTap: () => context.push(Routes.pendingWorkers),
                        ),
                        const _Divider(),
                      ],
                      _Item(
                        icon: Icons.manage_accounts_outlined,
                        label: AppStrings.users,
                        onTap: () => context.push(Routes.users),
                      ),
                      const _Divider(),
                      if (!WebLayout.sportsOnly) ...[
                        _Item(
                          icon: Icons.flag_outlined,
                          label: AppStrings.reports,
                          onTap: () => context.push(Routes.reports),
                        ),
                        const _Divider(),
                      ],
                      _Item(
                        icon: Icons.stadium_outlined,
                        label: AppStrings.sportsVenues,
                        onTap: () => context.push(Routes.adminVenues),
                      ),
                      const _Divider(),
                      _Item(
                        icon: Icons.receipt_long_outlined,
                        label: AppStrings.billing,
                        onTap: () => context.push(Routes.adminBilling),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 28),
              ],
              const SectionHeader(AppStrings.account),
              const SizedBox(height: 10),
              Card(
                child: Column(
                  children: [
                    _Item(
                      icon: Icons.person_outline,
                      label: AppStrings.editProfile,
                      // Workers edit everything customers see on B1 (in the phone apps).
                      onTap: () => context.push(
                        profile?.role == UserRole.worker && !WebLayout.sportsOnly
                            ? Routes.workerSetup
                            : Routes.editProfile,
                      ),
                    ),
                    const _Divider(),
                    _Item(
                      icon: Icons.lock_outline,
                      label: AppStrings.changePassword,
                      onTap: () => context.push(Routes.setPassword),
                    ),
                    if (profile?.role == UserRole.worker && !WebLayout.sportsOnly) ...[
                      const _Divider(),
                      _Item(
                        icon: Icons.handyman_outlined,
                        label: AppStrings.myServices,
                        onTap: () => context.push(Routes.workerServices),
                      ),
                      const _Divider(),
                      _Item(
                        icon: Icons.photo_library_outlined,
                        label: AppStrings.yourWorkPhotos,
                        onTap: () => context.push(Routes.workPhotos),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 28),
              const SectionHeader(AppStrings.display),
              const SizedBox(height: 10),
              const Card(child: _DarkModeSwitch()),
              const SizedBox(height: 16),
              Card(
                child: _Item(
                  icon: Icons.logout,
                  label: AppStrings.logout,
                  onTap: _busy ? null : _logOut,
                  showChevron: false,
                ),
              ),
              // Admins can't delete their account, as they can't be deactivated.
              if (profile != null && profile.role != UserRole.admin) ...[
                const SizedBox(height: 16),
                Card(
                  child: _Item(
                    icon: Icons.delete_forever_outlined,
                    label: AppStrings.deleteAccount,
                    hint: AppStrings.deleteAccountHint,
                    color: context.palette.danger,
                    onTap: _busy ? null : _deleteAccount,
                    showChevron: false,
                  ),
                ),
              ],
              if (_busy) ...[
                const SizedBox(height: 24),
                const Center(child: CircularProgressIndicator()),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ProfileHeader extends StatelessWidget {
  final Profile profile;

  const _ProfileHeader({required this.profile});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final email = profile.email;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          children: [
            AvatarImage(url: profile.avatarUrl, name: profile.fullName, size: 68),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(profile.fullName, style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                  if (email != null)
                    Text(email, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 14.5)),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(color: context.palette.brandTint, borderRadius: BorderRadius.circular(20)),
                    child: Text(
                      AppStrings.roleLabel(profile.role),
                      style: TextStyle(color: context.palette.brand, fontWeight: FontWeight.w700, fontSize: 14),
                    ),
                  ),
                ],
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
      secondary: IconTile(icon: dark ? Icons.dark_mode_rounded : Icons.dark_mode_outlined),
      title: const Text(AppStrings.darkMode, style: TextStyle(fontWeight: FontWeight.w600)),
      subtitle: const Text(AppStrings.darkModeHint),
      value: dark,
      onChanged: (on) => ref.read(themeModeProvider.notifier).setDark(on),
    );
  }
}

/// A divider that starts after the icon tile, as in grouped settings lists.
class _Divider extends StatelessWidget {
  const _Divider();

  @override
  Widget build(BuildContext context) => const Divider(indent: 70, endIndent: 16);
}

class _Item extends StatelessWidget {
  final IconData icon;
  final String label;
  final String? hint;
  final Color? color; // icon and label; the theme's primary colour when null
  final VoidCallback? onTap;
  final bool showChevron;

  const _Item({
    required this.icon,
    required this.label,
    required this.onTap,
    this.hint,
    this.color,
    this.showChevron = true,
  });

  @override
  Widget build(BuildContext context) {
    final hint = this.hint;
    return ListTile(
      leading: IconTile(icon: icon, color: color ?? context.palette.brand),
      title: Text(label, style: TextStyle(fontWeight: FontWeight.w600, color: color)),
      subtitle: hint == null ? null : Text(hint),
      trailing: showChevron ? Icon(Icons.chevron_right_rounded, color: context.palette.muted) : null,
      onTap: onTap,
    );
  }
}
