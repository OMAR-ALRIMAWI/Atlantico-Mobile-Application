import 'package:atlantiko/features/auth/session_view_model.dart';
import 'package:atlantiko/features/marketplace/view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'frontend_checks.dart';
import 'package:atlantiko/core/widgets.dart';
import 'package:atlantiko/core/navigation_bar.dart';
import 'package:atlantiko/core/theme.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:atlantiko/features/account/profile_repository.dart';
import 'package:atlantiko/features/account/profile_view_model.dart';
import 'package:atlantiko/features/categories/category_view_model.dart';
import 'package:atlantiko/features/marketplace/marketplace_repository.dart';
import 'package:atlantiko/features/marketplace/models.dart';

class AreaProfiles extends DemoProfileRepository {
  AreaProfiles() : super('qa');
  bool fail = false;
  @override
  Future<List<ProfileArea>> areas() async {
    if (fail) throw StateError('Test area lookup unavailable');
    return const [
      ProfileArea('server-gombe', 'Gombe'),
      ProfileArea('server-lingwala', 'Lingwala'),
    ];
  }
}

class NeighborhoodListings extends AuditListings {
  NeighborhoodListings() {
    catalog = [
      auditCar,
      const Listing(
        id: 'other-area-car',
        title: 'Car outside the selected neighborhood',
        categoryId: 'cars',
        subcategoryId: 'cars-sedan',
        area: 'Lingwala',
        seller: 'QA Seller',
        symbol: '',
        description: 'A controlled listing in a different neighborhood.',
        price: 300,
      ),
    ];
  }
  @override
  Future<List<Listing>> search(ListingSearchRequest request) async {
    final rows = await super.search(request);
    final name = switch (request.areaId) {
      'server-gombe' => 'Gombe',
      'server-lingwala' => 'Lingwala',
      _ => null,
    };
    return name == null ? rows : rows.where((row) => row.area == name).toList();
  }
}

void neighborhoodChecks() {
  testWidgets(
    'neighborhood selection uses real IDs across home search and category, then clears',
    (tester) async {
      final listings = NeighborhoodListings();
      final app = await mountFrontend(
        tester,
        listings: listings,
        profiles: AreaProfiles(),
      );
      expect(app.container.read(marketProvider).location, allNeighborhoods);
      await tester.tap(find.byKey(const ValueKey('neighborhood-picker')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('neighborhood-server-gombe')));
      await tester.pumpAndSettle();
      expect(listings.requests.last.areaId, 'server-gombe');
      expect(
        app.container.read(marketProvider).visibleListings.single.id,
        auditCar.id,
      );
      app.container.read(marketProvider.notifier).search('sedan');
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(listings.requests.last.areaId, 'server-gombe');
      app.container.read(marketProvider.notifier).resetFilters();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(listings.requests.last.areaId, 'server-gombe');
      app.router.go('/categories/cars');
      await tester.pumpAndSettle();
      expect(
        app.container.read(categoryResultsProvider('cars')).single.id,
        auditCar.id,
      );
      expect(listings.requests.last.areaId, 'server-gombe');
      app.router.go('/home');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('neighborhood-picker')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('neighborhood-all')));
      await tester.pumpAndSettle();
      expect(listings.requests.last.areaId, isNull);
      expect(app.container.read(marketProvider).visibleListings, hasLength(2));
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('neighborhood picker reports area lookup failure and retries', (
    tester,
  ) async {
    final profiles = AreaProfiles()..fail = true;
    await mountFrontend(tester, profiles: profiles);
    await tester.tap(find.byKey(const ValueKey('neighborhood-picker')));
    await tester.pumpAndSettle();
    expect(find.text('Neighborhoods could not be loaded.'), findsOneWidget);
    profiles.fail = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('neighborhood-server-gombe')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}

void localStateChecks() {
  testWidgets(
    'local state updates retained metadata and honors local blocking',
    (tester) async {
      final app = await mountFrontend(tester);
      final vm = app.container.read(marketProvider.notifier);
      vm.favorite(auditCar.id, listing: auditCar);
      vm.send(auditCar.id, 'Local audit message', listing: auditCar);
      vm.setStatus(auditCar.id, ListingStatus.sold);
      expect(
        app.container.read(marketProvider).localListings[auditCar.id]?.status,
        ListingStatus.sold,
      );
      vm.blockSeller(auditCar.seller);
      expect(app.container.read(marketProvider).favorites, isEmpty);
      expect(app.container.read(marketProvider).messages, isEmpty);
      expect(app.container.read(marketProvider).localListings, isEmpty);
    },
  );
  testWidgets(
    'local state preserves detail-only conversation metadata and clears on logout',
    (tester) async {
      final app = await mountFrontend(
        tester,
        path: '/listing/${auditCar.id}',
        listings: AuditListings()..feedOverride = [auditChair],
      );
      await tester.tap(find.byTooltip('Save listing'));
      await tester.pumpAndSettle();
      app.router.go('/chat/${auditCar.id}');
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('chat-input')),
        'Session-only audit conversation',
      );
      await tester.tap(find.byTooltip('Send message'));
      await tester.pumpAndSettle();
      app.container.read(marketProvider.notifier).favorite(auditCar.id);
      app.container.read(marketProvider.notifier).search('reading chair');
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      app.router.go('/messages');
      await tester.pumpAndSettle();
      expect(find.text('Session-only audit conversation'), findsOneWidget);
      expect(find.text(auditCar.seller), findsOneWidget);
      expect(
        find.text('Local demo · messages are not delivered to other users.'),
        findsOneWidget,
      );
      expect(app.container.read(marketProvider).favorites, isEmpty);
      expect(
        app.container.read(marketProvider).localListings[auditCar.id]?.title,
        auditCar.title,
      );
      await app.auth.signOut();
      await tester.pumpAndSettle();
      expect(app.container.read(sessionProvider).signedIn, isFalse);
      expect(app.container.read(marketProvider).localListings, isEmpty);
      expect(app.container.read(marketProvider).messages, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'local state retains unknown-listing conversations with an honest fallback',
    (tester) async {
      final app = await mountFrontend(tester, path: '/chat/audit-unavailable');
      await tester.enterText(
        find.byKey(const ValueKey('chat-input')),
        'Local text without listing metadata',
      );
      await tester.tap(find.byTooltip('Send message'));
      await tester.pumpAndSettle();
      app.router.go('/messages');
      await tester.pumpAndSettle();
      expect(find.text('Local text without listing metadata'), findsOneWidget);
      expect(find.text('Atlantiko member'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}

void largeTextChecks() {
  for (final dark in [false, true]) {
    for (final width in [320.0, 430.0, 800.0]) {
      for (final scale in [1.0, 2.0]) {
        testWidgets(
          'responsive cards and nav width=$width scale=$scale dark=$dark',
          (tester) async {
            await tester.binding.setSurfaceSize(Size(width, 900));
            addTearDown(() => tester.binding.setSurfaceSize(null));
            tester.platformDispatcher.textScaleFactorTestValue = scale;
            addTearDown(
              tester.platformDispatcher.clearTextScaleFactorTestValue,
            );
            await tester.pumpWidget(
              ProviderScope(
                child: MaterialApp(
                  theme: appTheme(dark),
                  home: Scaffold(
                    bottomNavigationBar: const FloatingMarketNavigation(
                      path: '/home',
                    ),
                    body: PageBody(
                      children: [
                        ListingGrid([
                          auditCar.copyWith(
                            title:
                                'A long listing title that wraps across both available lines',
                            currencyCode: 'CDF',
                            price: 1000000000,
                          ),
                          auditChair,
                        ]),
                      ],
                    ),
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();
            expect(find.text('My Listings'), findsOneWidget);
            expect(tester.takeException(), isNull);
            await tester.pumpWidget(const SizedBox());
          },
        );
      }
    }
  }
}
