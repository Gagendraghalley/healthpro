import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/route_names.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../shared/widgets/icon_tile.dart';
import '../../../shared/widgets/primary_button.dart';
import 'venue_form_screen.dart';

/// Register your ground
/// Purpose: Anyone who runs a sports ground sends it to the Kuzu Help team,
/// with no account: the team checks every ground before players can book it.
/// Layout: the form, with the details an admin registers a ground with
/// (VenueApplicationForm); once sent, what happens next.
/// Backend: submit_venue_application (supabase/updates.sql, section 22).
/// Done when: Admins are told; once one approves it, the person who sent it
/// gets their login by email, and runs the ground in the app.
class RegisterGroundScreen extends StatefulWidget {
  const RegisterGroundScreen({super.key});

  @override
  State<RegisterGroundScreen> createState() => _RegisterGroundScreenState();
}

class _RegisterGroundScreenState extends State<RegisterGroundScreen> {
  ({String venue, String email})? _sent;

  @override
  Widget build(BuildContext context) {
    final sent = _sent;
    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.registerGround)),
      body: SafeArea(
        child: sent == null
            ? VenueApplicationForm(onSent: (venue, email) => setState(() => _sent = (venue: venue, email: email)))
            : ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  _SentCard(venue: sent.venue, email: sent.email),
                  const SizedBox(height: 24),
                  PrimaryButton(
                    label: AppStrings.done,
                    onPressed: () => context.canPop() ? context.pop() : context.go(Routes.welcome),
                  ),
                ],
              ),
      ),
    );
  }
}

/// What happens next: the team checks it, and emails the login once it's approved.
class _SentCard extends StatelessWidget {
  final String venue;
  final String email;

  const _SentCard({required this.venue, required this.email});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Space.md),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            IconTile(icon: Icons.mark_email_read_outlined, color: p.success, size: 44),
            const SizedBox(width: Space.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      AppStrings.groundSentTitle(venue),
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                    ),
                  ),
                  const SizedBox(height: Space.xxs),
                  Text(AppStrings.groundSentInfo(email), style: TextStyle(color: p.inkSoft, height: 1.4)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
