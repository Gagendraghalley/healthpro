import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/primary_button.dart';
import '../../profile/providers/profile_providers.dart';
import '../providers/auth_providers.dart';

/// Shown instead of everything else when an admin has deactivated
/// (blacklisted) the account. The database also refuses their changes
/// (supabase/updates.sql). The only way out is to log out.
class DeactivatedScreen extends ConsumerWidget {
  const DeactivatedScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reason = ref.watch(myProfileProvider).valueOrNull?.deactivatedReason?.trim() ?? '';
    final text = Theme.of(context).textTheme;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(child: IconHalo(icon: Icons.block_rounded, color: context.palette.danger)),
                const SizedBox(height: 24),
                Semantics(
                  header: true,
                  child: Text(
                    AppStrings.deactivatedTitle,
                    textAlign: TextAlign.center,
                    style: text.headlineSmall,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  AppStrings.deactivatedMessage,
                  textAlign: TextAlign.center,
                  style: text.bodyLarge?.copyWith(color: context.palette.inkSoft),
                ),
                if (reason.isNotEmpty) ...[
                  const SizedBox(height: 24),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            AppStrings.adminNoteLabel,
                            style: text.labelLarge?.copyWith(fontWeight: FontWeight.w700, color: context.palette.muted),
                          ),
                          const SizedBox(height: 6),
                          Text(reason, style: text.bodyLarge),
                        ],
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 32),
                PrimaryButton(
                  label: AppStrings.logout,
                  onPressed: () => ref.read(authActionsProvider).signOut(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
