import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:health_pro_core/src/org_plans/organisation_plans.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// A small stand-in for the database: it keeps the order it is given and
/// sorts as the request asks, so an order read backwards shows.
void main() {
  test('the order saved is the order read back, by the team and on the Welcome page', () async {
    final places = {'starter': 10, 'growth': 20, 'multi': 30};
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      final body = await utf8.decoder.bind(request).join();
      request.response.headers.contentType = ContentType.json;
      if (request.uri.path.endsWith('set_organisation_plan_order')) {
        final ids = (jsonDecode(body) as Map<String, dynamic>)['plan_ids'] as List;
        for (final (i, id) in ids.indexed) {
          places['$id'] = (i + 1) * 10;
        }
        request.response.statusCode = 204;
      } else {
        final up = request.uri.queryParameters['order']!.startsWith('sort_order.asc');
        final ids = places.keys.toList()..sort((a, b) => (up ? 1 : -1) * places[a]!.compareTo(places[b]!));
        request.response.write(jsonEncode([for (final id in ids) {'id': id, 'name': id, 'sort_order': places[id]}]));
      }
      await request.response.close();
    });
    final client = SupabaseClient('http://localhost:${server.port}', 'key', authOptions: const AuthClientOptions(autoRefreshToken: false));
    addTearDown(() async {
      await client.dispose();
      await server.close(force: true);
    });
    final plans = OrganisationPlanRepository(client);

    expect([for (final p in await plans.all()) p.id], ['starter', 'growth', 'multi']);
    // Third to second: the second goes to third, the first stays.
    await plans.reorder(['starter', 'multi', 'growth']);
    expect([for (final p in await plans.all()) p.id], ['starter', 'multi', 'growth']);
    expect([for (final p in await plans.shown()) p.id], ['starter', 'multi', 'growth']);
  });
}
