import 'dart:async';
import 'dart:convert';

import 'package:atlantiko/features/auth/auth_providers.dart';
import 'package:atlantiko/features/auth/auth_session.dart';
import 'package:atlantiko/features/marketplace/favorites.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'session_integration_test.dart' show ControlledAuth;
import 'supabase_profile_repository_test.dart' show clientWith, jsonResponse;

void main() {
  test('favorites reload across containers and isolate two accounts', () async {
    final rows = <String, Set<String>>{};
    final rejected = Completer<void>();
    final client = clientWith((request) async {
      expect(request.url.path, endsWith('/favorites'));
      if (request.method == 'POST') {
        final body = jsonDecode(request.body) as Map;
        final id = body['listing_id'] as String;
        if (id == 'forbidden') {
          await rejected.future;
          return jsonResponse({'code': '42501', 'message': 'Denied'}, 403);
        }
        final stored = rows.putIfAbsent(body['user_id'] as String, () => {});
        if (!stored.add(id)) {
          return jsonResponse({'code': '23505', 'message': 'Duplicate'}, 409);
        }
        return jsonResponse({}, 201);
      }
      final user = request.url.queryParameters['user_id']!.substring(3);
      final stored = rows[user] ?? {};
      if (request.method == 'DELETE') {
        stored.remove(request.url.queryParameters['listing_id']!.substring(3));
        return jsonResponse({});
      }
      return jsonResponse([
        for (final id in stored) {'listing_id': id},
      ]);
    });
    addTearDown(client.dispose);
    final auth = ControlledAuth()
      ..snapshot = const AuthSession(userId: 'buyer');
    addTearDown(auth.dispose);
    ProviderContainer open() => ProviderContainer(
      overrides: [
        authRepositoryProvider.overrideWithValue(auth),
        supabaseClientProvider.overrideWithValue(client),
      ],
    );
    final first = open();
    expect(await first.read(favoritesProvider.future), isEmpty);
    rows['buyer'] = {'listing'};
    expect(
      await first.read(favoritesProvider.notifier).toggle('listing'),
      isTrue,
    );
    final pending = first.read(favoritesProvider.notifier).toggle('forbidden');
    expect(first.read(favoritesProvider).requireValue, contains('forbidden'));
    rejected.complete();
    expect(await pending, isFalse);
    expect(first.read(favoritesProvider).requireValue, {'listing'});
    first.dispose();

    final restarted = open();
    addTearDown(restarted.dispose);
    expect(await restarted.read(favoritesProvider.future), {'listing'});
    rows['buyer']!.add('other-device');
    restarted.read(favoritesProvider.notifier).refresh();
    expect(await restarted.read(favoritesProvider.future), {
      'listing',
      'other-device',
    });
    auth.emit(const AuthSession(userId: 'seller'));
    await Future<void>.delayed(Duration.zero);
    expect(await restarted.read(favoritesProvider.future), isEmpty);
    expect(
      await restarted.read(favoritesProvider.notifier).toggle('seller-only'),
      isTrue,
    );
    auth.emit(const AuthSession(userId: 'buyer'));
    await Future<void>.delayed(Duration.zero);
    expect(await restarted.read(favoritesProvider.future), {
      'listing',
      'other-device',
    });
    expect(
      await restarted.read(favoritesProvider.notifier).toggle('listing'),
      isTrue,
    );
    expect(rows['buyer'], {'other-device'});
    expect(rows['seller'], {'seller-only'});
  });
}
