import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:url_launcher/url_launcher.dart';

import '../strings/app_strings.dart';
import 'geo_utils.dart';

class LauncherUtils {
  /// Call buttons are for the phone apps; the website offers WhatsApp only.
  static const canCall = !kIsWeb;

  /// Google Maps (the app, when there is one), with directions to [place].
  static Future<bool> directions(GeoPoint place) =>
      launchUrl(place.directionsUrl, mode: LaunchMode.externalApplication);

  /// Google Maps with a pin on [place].
  static Future<bool> showOnMap(GeoPoint place) => launchUrl(place.mapUrl, mode: LaunchMode.externalApplication);

  /// A web page or file (a tournament's rules), in the phone's browser or viewer.
  static Future<bool> openLink(String url) {
    final uri = Uri.tryParse(url);
    return uri == null ? Future.value(false) : launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  static Future<bool> call(String phone) =>
      launchUrl(Uri(scheme: 'tel', path: phone));

  /// WhatsApp with [text] typed in, to send to any chat or group the person picks.
  static Future<bool> whatsappMessage(String text) => launchUrl(
        Uri.parse('https://wa.me/?text=${Uri.encodeComponent(text)}'),
        mode: LaunchMode.externalApplication,
      );

  /// A WhatsApp chat with [phone], [greeting] typed in to send.
  static Future<bool> whatsapp(String phone, {String greeting = AppStrings.whatsappGreeting}) {
    final number = phone.replaceAll('+', '');
    final text = Uri.encodeComponent(greeting);
    return launchUrl(
      Uri.parse('https://wa.me/$number?text=$text'),
      mode: LaunchMode.externalApplication,
    );
  }
}
