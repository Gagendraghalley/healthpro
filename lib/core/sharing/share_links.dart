import 'package:flutter/foundation.dart' show kIsWeb;

import '../config/env.dart';
import '../router/route_names.dart';

/// Addresses people open from a message or a poster: the app's own pages on
/// the website (`/#/grounds/venue/<id>`), which work in any phone's browser.
/// [site] is the website's address: SITE_URL (config/dev.json, or the
/// website's build), else on the website the address it's open at; null on
/// the phones without SITE_URL, whose messages then point to the app
/// stores. A poster takes only SITE_URL ([permanentSite]): a printed code
/// can't change, so it waits for the domain that stays.
class ShareLinks {
  /// Tests: the website's address, as SITE_URL gives it.
  static String? debugSite;

  static String? get permanentSite => debugSite ?? Env.siteUrl;

  static String? get site => permanentSite ?? (kIsWeb ? Uri.base.origin : null);

  /// A ground's page, to see its free times and book. [permanent]: only at
  /// the address that stays (a poster).
  static String? venue(String venueId, {bool permanent = false}) =>
      _page(permanent ? permanentSite : site, Routes.venueDetailsFor(venueId));

  /// A ground's booking screen, to choose a time and book it.
  static String? booking(String venueId, String groundId) => _page(site, Routes.bookGroundFor(venueId, groundId));

  /// A tournament's page, to follow it or register a team.
  static String? tournament(String tournamentId) => _page(site, Routes.tournamentFor(tournamentId));

  /// The features guide, a PDF to download (web/kuzu-help-features.pdf;
  /// web/_headers makes it a download).
  static String? get featuresGuide => site == null ? null : '$site/kuzu-help-features.pdf';

  static String? _page(String? base, String route) => base == null ? null : '$base/#$route';
}
