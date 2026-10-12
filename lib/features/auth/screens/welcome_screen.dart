import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/constants/app_images.dart';
import '../../../core/router/route_names.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../shared/widgets/section_header.dart';
import '../providers/auth_providers.dart';
import '../widgets/dzong_hero.dart';

/// A2 Welcome
/// Purpose: What people come to do comes first, explained before they
/// choose: book a ground (browsing needs no account), or home services,
/// which then splits into finding a worker (signs up a customer) and
/// offering services (signs up a worker). Logging in, for everyone with an
/// account, closes the page.
/// Layout: the brand's roof (as on log in, so the two read as one app) with
/// the logo, what the app is and why to trust it; then the two services as
/// plain cards, each with one sentence on what it is, Book a sports ground
/// (the service Kuzu Help leads with) first; Log in at the foot. Home
/// services opens a sheet with its two halves, each saying who it's for.
/// Backend: None; remembers the chosen role for sign-up.
/// Done when: Each choice opens sign-up with its role, or the grounds; Log in
/// opens login.
class WelcomeScreen extends ConsumerWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void continueAs(String? role) {
      ref.read(chosenRoleProvider.notifier).state = role;
      context.push(Routes.login);
    }

    final p = context.palette;
    final text = Theme.of(context).textTheme;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      // White status bar icons on the roof.
      value: SystemUiOverlayStyle.light.copyWith(statusBarColor: Colors.transparent),
      child: Scaffold(
        // Fills the screen, with Log in at the foot, but scrolls on small
        // phones or with large text.
        body: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            physics: const ClampingScrollPhysics(),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: IntrinsicHeight(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Kept short, so all three choices show without scrolling
                    // on a mid-range phone, even with large text.
                    DzongHero(
                      lift: 34,
                      child: SafeArea(
                        bottom: false,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(Space.xl, Space.xs, Space.xl, 0),
                          child: Column(
                            children: [
                              const _LogoPill(),
                              const SizedBox(height: Space.md),
                              Semantics(
                                header: true,
                                child: Text(
                                  AppStrings.welcomeTitle,
                                  textAlign: TextAlign.center,
                                  style: text.headlineSmall?.copyWith(color: Colors.white, fontSize: 25),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                AppStrings.tagline,
                                textAlign: TextAlign.center,
                                style: text.bodyLarge?.copyWith(
                                  color: Colors.white.withValues(alpha: 0.94),
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              const SizedBox(height: 14),
                              // Why it can be trusted: workers are approved by
                              // admins, and only customers who got in touch review.
                              const Wrap(
                                alignment: WrapAlignment.center,
                                spacing: 18,
                                runSpacing: Space.xs,
                                children: [
                                  _TrustPoint(icon: Icons.verified_rounded, label: AppStrings.trustVerified),
                                  _TrustPoint(icon: Icons.star_rounded, label: AppStrings.trustReviews),
                                  _TrustPoint(icon: Icons.place_rounded, label: AppStrings.trustNearby),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: SafeArea(
                        top: false,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.lg),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const SectionHeader(AppStrings.whatToDo),
                              const SizedBox(height: Space.sm),
                              // The two services, each saying in one sentence what it
                              // is; grounds first, the one with the filled icon.
                              _ChoiceCard(
                                icon: Icons.stadium_rounded,
                                title: AppStrings.browseGrounds,
                                info: AppStrings.browseGroundsInfo,
                                filled: true,
                                // Open to everyone; booking asks them to log in.
                                onTap: () => context.push(Routes.grounds),
                              ),
                              const SizedBox(height: Space.sm),
                              _ChoiceCard(
                                icon: Icons.handyman_rounded,
                                title: AppStrings.homeServices,
                                info: AppStrings.homeServicesInfo,
                                // Then: finding a worker, or being one.
                                onTap: () async {
                                  final role = await _chooseHomeService(context);
                                  if (role != null) continueAs(role); // signs up
                                },
                              ),
                              const Spacer(),
                              const SizedBox(height: Space.section),
                              // Everyone with an account logs in, whatever they use the app for.
                              Text(
                                AppStrings.alreadyHaveAccount,
                                textAlign: TextAlign.center,
                                style: text.bodyMedium?.copyWith(color: p.muted),
                              ),
                              const SizedBox(height: 10),
                              OutlinedButton(
                                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(54)),
                                onPressed: () => continueAs(null),
                                child: const Text(AppStrings.logIn),
                              ),
                              // Tournaments are open to everyone too; registering a team asks
                              // them to log in. Last, so the choices above keep their places.
                              const SizedBox(height: Space.xs),
                              TextButton.icon(
                                icon: const Icon(Icons.emoji_events_outlined),
                                label: const Text(AppStrings.seeTournaments),
                                onPressed: () => context.push(Routes.tournaments),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The logo, mark and name, on a white pill: its dark brown 'Kuzu' needs a
/// light ground, in dark mode too.
class _LogoPill extends StatelessWidget {
  const _LogoPill();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: AppStrings.appName,
      header: true,
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(Space.xs, 6, Space.md, 6),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(Radii.pill),
          boxShadow: [
            BoxShadow(color: Colors.black.withValues(alpha: 0.18), blurRadius: 20, offset: const Offset(0, 8)),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.asset(AppImages.mark, height: 34),
            const SizedBox(width: 6),
            Image.asset(AppImages.wordmark, height: 19),
          ],
        ),
      ),
    );
  }
}

/// A white icon and [label], on the roof.
class _TrustPoint extends StatelessWidget {
  final IconData icon;
  final String label;

  const _TrustPoint({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: context.palette.gold),
        const SizedBox(width: 6),
        Text(
          label,
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
        ),
      ],
    );
  }
}

/// One choice, the same everywhere on Welcome and in Home services: an icon,
/// an optional [tag] saying who it's for, the [title], one sentence of
/// [info], and a chevron. [filled]: the brand-filled icon of the choice
/// Kuzu Help leads with.
class _ChoiceCard extends StatelessWidget {
  final IconData icon;
  final String? tag;
  final String title;
  final String info;
  final bool filled;
  final Color? color;
  final VoidCallback onTap;

  const _ChoiceCard({
    required this.icon,
    required this.title,
    required this.info,
    required this.onTap,
    this.tag,
    this.filled = false,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final text = Theme.of(context).textTheme;
    final tag = this.tag;
    return Card(
      color: color,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Space.md, 18, Space.sm, 18),
          child: Row(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: filled ? p.brand : p.brandTint,
                  borderRadius: BorderRadius.circular(Radii.lg),
                ),
                child: Icon(icon, size: 30, color: filled ? p.onBrand : p.brand),
              ),
              const SizedBox(width: Space.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (tag != null) ...[
                      Text(tag, style: text.labelMedium?.copyWith(color: p.onBrandTint, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 2),
                    ],
                    Text(title, style: text.titleMedium?.copyWith(fontSize: 18, fontWeight: FontWeight.w800)),
                    const SizedBox(height: Space.xxs),
                    Text(info, style: TextStyle(fontSize: 14.5, height: 1.4, color: p.inkSoft)),
                  ],
                ),
              ),
              const SizedBox(width: Space.xs),
              Icon(Icons.chevron_right_rounded, color: p.muted),
            ],
          ),
        ),
      ),
    );
  }
}

/// Home services, split in two: finding a worker (signs up a customer) or
/// being one (signs up a worker). Returns the role chosen, or null if closed.
Future<String?> _chooseHomeService(BuildContext context) => showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (context) {
        final p = context.palette;
        final text = Theme.of(context).textTheme;
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.xl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text(AppStrings.homeServices, style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
              ),
              const SizedBox(height: Space.xxs),
              Text(AppStrings.homeServicesQuestion, style: text.bodyLarge?.copyWith(color: p.muted)),
              const SizedBox(height: Space.md),
              _ChoiceCard(
                icon: Icons.search_rounded,
                tag: AppStrings.needServiceWho,
                title: AppStrings.needService,
                info: AppStrings.needServiceInfo,
                color: p.canvas,
                onTap: () => Navigator.pop(context, UserRole.customer),
              ),
              const SizedBox(height: Space.sm),
              _ChoiceCard(
                icon: Icons.handyman_outlined,
                tag: AppStrings.offerServiceWho,
                title: AppStrings.offerService,
                info: AppStrings.offerServiceInfo,
                color: p.canvas,
                onTap: () => Navigator.pop(context, UserRole.worker),
              ),
            ],
          ),
        );
      },
    );
