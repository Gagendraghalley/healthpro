import 'package:sports_services/core/constants/app_constants.dart';
import 'package:sports_services/shared/models/app_notification.dart';
import 'package:sports_services/shared/models/profile.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('AppNotification.fromJson reads a notifications row', () {
    final unread = AppNotification.fromJson({
      'id': 'n1',
      'user_id': 'm1',
      'type': 'venue_review_new',
      'data': {'venue_id': 'v1', 'rating': 5},
      'actor_id': 'p1',
      'read_at': null,
      'created_at': '2026-09-01T10:00:00+00:00',
    });
    expect(unread.isRead, isFalse);
    expect(unread.venueId, 'v1');
    expect(unread.data['rating'], 5);
    expect(unread.createdAt, DateTime.utc(2026, 9, 1, 10));

    final read = AppNotification.fromJson({
      'id': 'n2',
      'type': 'welcome',
      'data': null,
      'read_at': '2026-09-02T08:00:00+00:00',
      'created_at': '2026-09-01T10:00:00+00:00',
    });
    expect(read.isRead, isTrue);
    expect(read.data, isEmpty);
  });

  test('Profile.fromJson reads a profiles row', () {
    final profile = Profile.fromJson({
      'id': 'user-1',
      'full_name': 'Pema Dorji',
      'role': 'player',
      'roles': ['player'],
      'email': 'pema@example.com',
      'phone': null,
      'avatar_url': null,
      'dzongkhag': 'Thimphu',
      'town': null,
    });
    expect(profile.fullName, 'Pema Dorji');
    expect(profile.role, UserRole.player);
    expect(profile.dzongkhag, 'Thimphu');
    expect(profile.phone, isNull);
  });
}
