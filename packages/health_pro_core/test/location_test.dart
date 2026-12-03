import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:health_pro_core/health_pro_core.dart';

/// The browser (or phone), with location [on] or off, its answer so far
/// [permission] (and [afterAsking], once asked), what looking for them gives
/// ([error], else Thimphu), or no way to tell ([fails]).
class _FakeLocation extends GeolocatorPlatform {
  final bool on;
  final LocationPermission permission;
  final LocationPermission afterAsking;
  final Exception? error;
  final bool fails;

  _FakeLocation({
    this.on = true,
    this.permission = LocationPermission.denied,
    this.afterAsking = LocationPermission.whileInUse,
    this.error,
    this.fails = false,
  });

  @override
  Future<bool> isLocationServiceEnabled() async {
    if (fails) throw StateError('no location here');
    return on;
  }

  @override
  Future<LocationPermission> checkPermission() async => permission;

  @override
  Future<LocationPermission> requestPermission() async => afterAsking;

  @override
  Future<Position> getCurrentPosition({LocationSettings? locationSettings}) async {
    if (error != null) throw error!;
    return Position(
      latitude: thimphu.latitude,
      longitude: thimphu.longitude,
      timestamp: DateTime(2026, 12, 3),
      accuracy: 20,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 0,
      headingAccuracy: 0,
      speed: 0,
      speedAccuracy: 0,
    );
  }
}

void main() {
  final original = GeolocatorPlatform.instance;
  tearDown(() => GeolocatorPlatform.instance = original);

  test('as a page opens: asked once, never after a no, nothing said when it can\'t', () async {
    GeolocatorPlatform.instance = _FakeLocation();
    expect(await locationIfAllowed(), thimphu);
    GeolocatorPlatform.instance = _FakeLocation(permission: LocationPermission.deniedForever);
    expect(await locationIfAllowed(), isNull);
    GeolocatorPlatform.instance = _FakeLocation(fails: true);
    expect(await locationIfAllowed(), isNull);
  });

  group('where they are, and what to do when it can\'t be found', () {
    Future<String> problem(_FakeLocation fake) async {
      GeolocatorPlatform.instance = fake;
      try {
        await currentLocation();
      } on StateError catch (e) {
        return e.message;
      }
      fail('expected a problem');
    }

    test('asked, and allowed: where they are', () async {
      GeolocatorPlatform.instance = _FakeLocation();
      expect(await currentLocation(), thimphu);
    });

    test('a no, then or before: allow it in settings', () async {
      expect(await problem(_FakeLocation(afterAsking: LocationPermission.denied)), contains('settings'));
      expect(await problem(_FakeLocation(permission: LocationPermission.deniedForever)), contains('settings'));
      expect(await problem(_FakeLocation(error: const PermissionDeniedException('no'))), contains('settings'));
    });

    test('allowed but not found, or too slow: said as it is, not as a no', () async {
      final notFound = await problem(_FakeLocation(error: const PositionUpdateException('unknown')));
      expect(notFound, contains("couldn't tell where you are"));
      expect(notFound, isNot(contains('Allow')));
      expect(await problem(_FakeLocation(error: TimeoutException('slow'))), contains('took too long'));
    });

    test('location off: turn it on', () async {
      expect(await problem(_FakeLocation(on: false)), contains('Turn on location'));
    });
  });
}
