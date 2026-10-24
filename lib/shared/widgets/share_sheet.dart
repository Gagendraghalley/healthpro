import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/sharing/file_sharer.dart';
import '../../core/sharing/share_links.dart';
import '../../core/strings/app_strings.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/launcher_utils.dart';
import '../../web/web_get_app.dart' show AppStores;
import '../models/venue.dart';
import 'app_sheet.dart';
import 'icon_tile.dart';
import 'sheet_title.dart';

/// The messages people share, each with its link: the website's page when
/// there's one to open (ShareLinks), else where to get the app.
class ShareMessages {
  static String _link(String? page) => page ?? AppStrings.getTheApp(AppStores.googlePlay, AppStores.appStore);

  static String venue(Venue venue) => AppStrings.shareVenueMessage(
        venue: venue.name,
        place: venue.location,
        fromPriceNu: venue.fromPriceNu,
        link: _link(ShareLinks.venue(venue.id)),
      );

  static String tournament(
          {required String id, required String name, required String venueName, required DateTime startsOn, required DateTime endsOn}) =>
      AppStrings.shareTournamentMessage(
        tournament: name,
        venue: venueName,
        dates: AppStrings.tournamentDates(startsOn, endsOn),
        link: _link(ShareLinks.tournament(id)),
      );

  /// A game that needs an opponent: the ground's page shows it, with We'll play.
  static String match(
          {required String team, required String venueId, required String venueName, required DateTime startsAt, required DateTime endsAt}) =>
      AppStrings.shareMatchMessage(
        team: team,
        venue: venueName,
        when: AppStrings.bookingTime(startsAt, endsAt),
        link: _link(ShareLinks.venue(venueId)),
      );

  /// A game just booked, for the team playing it: where and when, and the
  /// ground's page for them to book their own.
  static String booking(
          {required String venueId, required String venueName, required DateTime startsAt, required DateTime endsAt}) =>
      AppStrings.shareBookingMessage(
        venue: venueName,
        when: AppStrings.bookingTime(startsAt, endsAt),
        link: _link(ShareLinks.venue(venueId)),
      );
}

/// Shares [message]: on WhatsApp, to a chat or group the person picks; copied,
/// to paste anywhere; or, on the phones, to any app (their share sheet).
Future<void> shareMessage(BuildContext context, String message) => showAppSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true, // as tall as the message needs, scrolling on small phones
      useSafeArea: true,
      builder: (_) => _ShareSheet(message: message),
    );

class _ShareSheet extends ConsumerWidget {
  final String message;

  const _ShareSheet({required this.message});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    void done(String? note) {
      navigator.pop();
      if (note != null) messenger.showSnackBar(SnackBar(content: Text(note)));
    }

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SheetTitle(AppStrings.share),
            const SizedBox(height: 8),
            // What they'll send, as it will read.
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: p.brandTint, borderRadius: BorderRadius.circular(Radii.md)),
              child: Text(message, maxLines: 5, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.inkSoft)),
            ),
            const SizedBox(height: 8),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: IconTile(icon: Icons.chat_rounded, color: p.whatsapp),
              title: const Text(AppStrings.shareOnWhatsapp),
              subtitle: const Text(AppStrings.shareOnWhatsappHint),
              onTap: () async {
                final opened = await LauncherUtils.whatsappMessage(message);
                done(opened ? null : AppStrings.cannotOpenWhatsapp);
              },
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const IconTile(icon: Icons.copy_rounded),
              title: const Text(AppStrings.copyMessage),
              subtitle: const Text(AppStrings.copyMessageHint),
              onTap: () async {
                await Clipboard.setData(ClipboardData(text: message));
                done(AppStrings.messageCopied);
              },
            ),
            // Browsers differ in what they can share to, so the website has only the two above.
            if (!kIsWeb)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const IconTile(icon: Icons.ios_share_rounded),
                title: const Text(AppStrings.moreApps),
                onTap: () async {
                  await ref.read(fileSharerProvider).shareText(message);
                  done(null);
                },
              ),
          ],
        ),
      ),
    );
  }
}
