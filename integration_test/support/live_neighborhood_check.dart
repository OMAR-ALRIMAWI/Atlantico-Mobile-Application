import 'package:atlantiko/app/app.dart';
import 'package:atlantiko/core/app_config.dart';
import 'package:atlantiko/features/account/profile_view_model.dart';
import 'package:atlantiko/features/auth/auth_providers.dart';
import 'package:atlantiko/features/categories/category_view_model.dart';
import 'package:atlantiko/features/marketplace/view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sdk;
import 'live_marketplace_check.dart' show PublicReadOnlyClient;

void liveNeighborhoodCheck() {
  testWidgets('LIVE read-only neighborhood selection sends the server area ID', (
    tester,
  ) async {
    final config = AppConfig.fromEnvironment();
    config.validate();
    final transport = PublicReadOnlyClient(Uri.parse(config.url).host);
    final client = sdk.SupabaseClient(
      config.url,
      config.publishableKey,
      httpClient: transport,
      authOptions: const sdk.AuthClientOptions(autoRefreshToken: false),
    );
    final container = ProviderContainer(
      overrides: [
        liveBackendProvider.overrideWithValue(true),
        supabaseClientProvider.overrideWithValue(client),
      ],
    );
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      container.dispose();
      await client.dispose();
      transport.close();
    });
    final router = container.read(routerProvider)..go('/home');
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const AtlantikoApp(),
      ),
    );
    Future<void> waitForFeed() async {
      for (var i = 0; i < 200; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        if (!container.read(marketProvider).loading) break;
      }
      expect(container.read(marketProvider).loading, isFalse);
      expect(container.read(marketProvider).loadError, isNull);
    }

    await waitForFeed();
    final areas = await container.read(profileAreasProvider.future);
    expect(areas, isNotEmpty);
    final selected = areas.first;
    await tester.tap(find.byKey(const ValueKey('neighborhood-picker')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('neighborhood-${selected.id}')));
    await waitForFeed();
    expect(transport.searchAreas.last, selected.id);
    router.go('/categories/cars');
    await tester.pumpAndSettle();
    expect(container.read(categoryQueryProvider('cars')).hasError, isFalse);
    expect(transport.searchAreas.last, selected.id);
    router.go('/home');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('neighborhood-picker')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('neighborhood-all')));
    await waitForFeed();
    expect(transport.searchAreas.last, isNull);
    expect(client.auth.currentSession, isNull);
    expect(transport.blockedRequests, 0);
    expect(tester.takeException(), isNull);
    debugPrint(
      'LIVE_NEIGHBORHOOD server_id_forwarded=true category_scoped=true clear_area=true writes=0 authenticated=false',
    );
  });
}
