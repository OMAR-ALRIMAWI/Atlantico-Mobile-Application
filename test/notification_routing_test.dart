import 'package:atlantiko/core/translations.dart';
import 'package:atlantiko/features/notifications/push_notifications.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const listing = '20000000-0000-4000-8000-000000000001';
  const conversation = '20000000-0000-4000-8000-000000000002';

  NotificationEntry entry(String kind, {String? listingId, String? threadId}) =>
      NotificationEntry({
        'id': '20000000-0000-4000-8000-000000000003',
        'created_at': '2026-12-04T10:00:00Z',
        'kind': kind,
        'listing_id': listingId,
        'conversation_id': threadId,
      });

  test('notification destinations use allowlisted local routes and UUIDs', () {
    expect(
      entry('message', listingId: listing, threadId: conversation).destination,
      '/chat/$listing?conversation=$conversation',
    );
    expect(
      entry(
        'message',
        listingId: '../../settings',
        threadId: conversation,
      ).destination,
      isNull,
    );
    expect(
      entry(
        'message',
        listingId: listing,
        threadId: 'x&next=/profile',
      ).destination,
      isNull,
    );
    expect(entry('favorite_changed').destination, '/favorites');
    expect(entry('listing_changed').destination, '/my-ads');
    expect(entry('account_changed').destination, '/profile');
    expect(entry('announcement').destination, isNull);
  });

  test('each event has a French, Lingala and Swahili label', () {
    for (final kind in [
      'message',
      'listing_changed',
      'favorite_changed',
      'account_changed',
      'announcement',
    ]) {
      final key = entry(kind).titleKey;
      final translations = appTranslations[key];
      expect(translations, isNotNull, reason: key);
      expect([
        translations!.$1,
        translations.$2,
        translations.$3,
      ], everyElement(isNotEmpty));
    }
  });
}
