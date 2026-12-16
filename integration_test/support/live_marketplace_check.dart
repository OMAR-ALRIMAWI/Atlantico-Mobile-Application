import 'dart:convert';
import 'package:atlantiko/app/app.dart';
import 'package:atlantiko/core/app_config.dart';
import 'package:atlantiko/features/categories/category_view_model.dart';
import 'package:atlantiko/features/auth/auth_providers.dart';
import 'package:atlantiko/features/marketplace/marketplace_repository.dart';
import 'package:atlantiko/features/marketplace/supabase_marketplace_repository.dart';
import 'package:atlantiko/features/marketplace/view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart' as sdk;

class PublicReadOnlyClient extends http.BaseClient {
  PublicReadOnlyClient(this.host);
  final String host;
  final _inner = http.Client();
  int requests = 0;
  int blockedRequests = 0;
  final searchAreas = <String?>[];
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    final tableRead =
        request.method == 'GET' &&
        {
          '/rest/v1/listings',
          '/rest/v1/areas',
          '/rest/v1/listing_images',
        }.contains(request.url.path);
    final readRpc =
        request.method == 'POST' &&
        {
          '/rest/v1/rpc/search_listings',
          '/rest/v1/rpc/get_listing_seller',
        }.contains(request.url.path);
    final signImages =
        request.method == 'POST' &&
        request.url.path == '/storage/v1/object/sign/listing-images';
    if (request.url.scheme != 'https' ||
        request.url.host != host ||
        !(tableRead || readRpc || signImages)) {
      blockedRequests++;
      throw StateError('Public audit blocked a non-read request.');
    }
    // These existing RPCs read public listings/seller projections only.
    if (readRpc && request is http.Request) {
      final payload = jsonDecode(request.body);
      if (request.url.path == '/rest/v1/rpc/search_listings') {
        searchAreas.add(payload['p_area'] as String?);
      }
    }
    requests++;
    return _inner.send(request).timeout(const Duration(seconds: 20));
  }

  @override
  void close() => _inner.close();
}

void liveMarketplaceCheck() {
  testWidgets('LIVE read-only public listing/search/category and empty states', (
    tester,
  ) async {
    final config = AppConfig.fromEnvironment();
    config.validate();
    expect(config.demo, isFalse);
    final transport = PublicReadOnlyClient(Uri.parse(config.url).host);
    final client = sdk.SupabaseClient(
      config.url,
      config.publishableKey,
      httpClient: transport,
      authOptions: const sdk.AuthClientOptions(autoRefreshToken: false),
    );
    final repository = SupabaseMarketplaceRepository(client);
    final all = await repository.search(const ListingSearchRequest());
    final cars = await repository.search(
      const ListingSearchRequest(categoryId: 'cars', subcategoryId: 'cars-suv'),
    );
    expect(
      cars.every(
        (item) => item.categoryId == 'cars' && item.subcategoryId == 'cars-suv',
      ),
      isTrue,
    );
    final noMatch = await repository.search(
      const ListingSearchRequest(query: 'atlantikoauthauditnomatch16112026xyz'),
    );
    expect(noMatch, isEmpty);
    if (all.isNotEmpty) {
      expect((await repository.getById(all.first.id))?.id, all.first.id);
    }
    expect(
      await repository.getById('00000000-0000-4000-8000-000000000000'),
      isNull,
    );
    debugPrint(
      'LIVE_PUBLIC all_count=${all.length} suv_count=${cars.length} no_match=0 detail=${all.isEmpty ? 'not_available' : 'passed'}',
    );
    final container = ProviderContainer(
      overrides: [
        liveBackendProvider.overrideWithValue(true),
        supabaseClientProvider.overrideWithValue(client),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await client.dispose();
      transport.close();
    });
    final router = container.read(routerProvider);
    router.go('/home');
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
    router.go('/search');
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('search-query')),
      'atlantikoauthauditnomatch16112026xyz',
    );
    await tester.pump(const Duration(milliseconds: 350));
    await waitForFeed();
    expect(container.read(marketProvider).results, isEmpty);
    expect(find.text('No matches yet'), findsOneWidget);
    await tester.tap(find.byTooltip('Clear filters'));
    await tester.pump(const Duration(milliseconds: 350));
    await waitForFeed();
    router.go('/categories/cars?subcategory=cars-suv');
    await tester.pumpAndSettle();
    for (
      var i = 0;
      i < 200 && container.read(categoryQueryProvider('cars')).isLoading;
      i++
    ) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(container.read(categoryQueryProvider('cars')).isLoading, isFalse);
    expect(container.read(categoryQueryProvider('cars')).hasError, isFalse);
    expect(
      container
          .read(categoryResultsProvider('cars'))
          .every(
            (item) =>
                item.categoryId == 'cars' && item.subcategoryId == 'cars-suv',
          ),
      isTrue,
    );
    expect(find.byKey(const ValueKey('category-title-cars')), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(client.auth.currentSession, isNull);
    expect(transport.blockedRequests, 0);
    debugPrint(
      'LIVE_PUBLIC ui_search_clear_and_car_route=passed read_requests=${transport.requests} authenticated=false',
    );
    await tester.pumpWidget(const SizedBox());
  });
}
