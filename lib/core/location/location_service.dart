import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;

import '../utils/geo_utils.dart';

/// Why the phone's location isn't available.
enum LocationProblem {
  serviceOff, // Location is off for the whole phone
  denied, // the person said no this time
  deniedForever, // only Settings can allow it now
  unavailable, // allowed, but no fix came (indoors, timed out)
  outsideBhutan, // found, but too far away for distances to grounds to mean anything
}

class LocationUnavailable implements Exception {
  final LocationProblem problem;
  const LocationUnavailable(this.problem);

  @override
  String toString() => 'LocationUnavailable($problem)';
}

/// The phone's location (geolocator), the coordinates behind a pasted
/// Google Maps link, and places OpenStreetMap knows. Only asks for
/// permission in [current], when the person has just tapped something that
/// needs it.
class LocationService {
  /// Where the phone is, if the app may already use its location; null
  /// otherwise. Never asks.
  Future<GeoPoint?> currentIfAllowed() async {
    try {
      final permission = await Geolocator.checkPermission();
      if (permission != LocationPermission.always && permission != LocationPermission.whileInUse) return null;
      if (!await Geolocator.isLocationServiceEnabled()) return null;
      Position? position;
      try {
        position = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 10)),
        );
      } catch (_) {
        position = await Geolocator.getLastKnownPosition(); // no fix in time: where it last was
      }
      return position == null ? null : GeoPoint(position.latitude, position.longitude);
    } catch (_) {
      return null;
    }
  }

  /// Where the phone is, asking for permission first if needed: to about
  /// 10 m, or as closely as the phone can when [precise] (marking a
  /// ground's place). Throws [LocationUnavailable].
  Future<GeoPoint> current({bool precise = false}) async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw const LocationUnavailable(LocationProblem.serviceOff);
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
    if (permission == LocationPermission.deniedForever) {
      throw const LocationUnavailable(LocationProblem.deniedForever);
    }
    if (permission != LocationPermission.always && permission != LocationPermission.whileInUse) {
      throw const LocationUnavailable(LocationProblem.denied);
    }
    try {
      final position = await Geolocator.getCurrentPosition(
        locationSettings: LocationSettings(
          accuracy: precise ? LocationAccuracy.best : LocationAccuracy.high,
          timeLimit: const Duration(seconds: 20),
        ),
      );
      return GeoPoint(position.latitude, position.longitude);
    } catch (_) {
      throw const LocationUnavailable(LocationProblem.unavailable);
    }
  }

  /// The phone's Location settings when it's off; otherwise this app's
  /// settings, where location can be allowed.
  Future<void> openSettings(LocationProblem problem) async {
    if (problem == LocationProblem.serviceOff) {
      await Geolocator.openLocationSettings();
    } else {
      await Geolocator.openAppSettings();
    }
  }

  /// The coordinates in a pasted Google Maps link or in typed coordinates;
  /// null when there are none. Short links (maps.app.goo.gl) are followed
  /// to where they lead, which needs the internet, and the phone app: a
  /// browser may not read where another site's link leads.
  Future<GeoPoint?> resolveMapsLink(String text) async {
    final direct = MapsLink.parse(text);
    if (direct != null || !MapsLink.isShortLink(text) || kIsWeb) return direct;

    final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      var url = Uri.parse(text.trim());
      for (var hop = 0; hop < 6; hop++) {
        final request = await client.getUrl(url)..followRedirects = false;
        final response = await request.close().timeout(const Duration(seconds: 15));
        final location = response.headers.value(HttpHeaders.locationHeader);
        if (response.isRedirect && location != null) {
          await response.drain<void>();
          url = url.resolve(location);
          final found = MapsLink.parse(url.toString());
          if (found != null) return found;
          continue;
        }
        // The last page: its preview image says where the place is.
        final page = await response
            .transform(const Utf8Decoder(allowMalformed: true))
            .take(64) // the start of the page is enough
            .join()
            .timeout(const Duration(seconds: 15));
        return MapsLink.parsePage(page);
      }
      return null;
    } finally {
      client.close(force: true);
    }
  }

  // OpenStreetMap, the map behind Mapcarta, for where a ground is from what's
  // already known about it (an admin registering one from Grounds to invite).
  // Both allow the website to ask (CORS); the phone app says who it is, as
  // their rules want. Only when an admin asks, never in the background.
  static const _osmHeaders = kIsWeb ? <String, String>{} : {'User-Agent': 'KuzuHelp/1.0 (https://kuzuhelp.com)'};

  /// Where the OpenStreetMap place in [link] is (MapsLink.osmElement): a
  /// point's own place, an outline's middle. Null when the link isn't one,
  /// or OpenStreetMap doesn't say.
  Future<GeoPoint?> osmPlace(String link) async {
    final element = MapsLink.osmElement(link);
    if (element == null) return null;
    final path = element.type == 'node' ? 'node/${element.id}.json' : 'way/${element.id}/full.json';
    final response = await http
        .get(Uri.https('api.openstreetmap.org', '/api/0.6/$path'), headers: _osmHeaders)
        .timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) return null;
    final points = [
      for (final e in ((jsonDecode(response.body) as Map<String, dynamic>)['elements'] as List? ?? const []))
        if (e case {'type': 'node', 'lat': final num lat, 'lon': final num lon}) GeoPoint(lat.toDouble(), lon.toDouble()),
    ];
    if (points.isEmpty) return null;
    return GeoPoint(
      points.map((p) => p.latitude).reduce((a, b) => a + b) / points.length,
      points.map((p) => p.longitude).reduce((a, b) => a + b) / points.length,
    );
  }

  /// When this app last searched: a second apart at least, as OpenStreetMap's
  /// search asks.
  static DateTime? _lastSearch;

  /// Places in Bhutan that OpenStreetMap knows by [query] (a ground's name,
  /// with its dzongkhag), best match first: at most 5.
  Future<List<FoundPlace>> searchPlaces(String query) async {
    if (_lastSearch case final last?) {
      final wait = const Duration(milliseconds: 1100) - DateTime.now().difference(last);
      if (wait > Duration.zero) await Future<void>.delayed(wait);
    }
    _lastSearch = DateTime.now();
    final response = await http.get(
      Uri.https('nominatim.openstreetmap.org', '/search',
          {'q': query, 'format': 'jsonv2', 'countrycodes': 'bt', 'limit': '5'}),
      headers: _osmHeaders,
    ).timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) return const [];
    return [
      for (final r in jsonDecode(response.body) as List)
        if (r case {'lat': final String lat, 'lon': final String lon, 'display_name': final String address}
            when double.tryParse(lat) != null && double.tryParse(lon) != null)
          (
            name: (r['name'] as String?)?.trim().isNotEmpty == true ? r['name'] as String : address.split(',').first,
            address: address,
            place: GeoPoint(double.parse(lat), double.parse(lon)),
          ),
    ];
  }
}

/// A place OpenStreetMap found: its name, its address as it writes it, and where it is.
typedef FoundPlace = ({String name, String address, GeoPoint place});

final locationServiceProvider = Provider<LocationService>((ref) => LocationService());
