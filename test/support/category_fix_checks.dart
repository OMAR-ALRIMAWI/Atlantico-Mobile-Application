import 'dart:async';
import 'package:atlantiko/features/categories/category_view_model.dart';
import 'package:atlantiko/features/categories/listing_filters.dart';
import 'package:atlantiko/features/marketplace/marketplace_repository.dart';
import 'package:atlantiko/features/marketplace/models.dart';
import 'package:atlantiko/features/marketplace/screens.dart';
import 'package:atlantiko/features/marketplace/view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'authentication_checks.dart' show tapVisible;
import 'frontend_checks.dart';

class DelayedCategoryListings extends AuditListings {
  final older = Completer<List<Listing>>();
  final newer = Completer<List<Listing>>();
  @override
  Future<List<Listing>> search(ListingSearchRequest request) {
    if (request.categoryId == 'cars' && request.query == 'older') {
      return older.future;
    }
    if (request.categoryId == 'cars' && request.query == 'newer') {
      return newer.future;
    }
    return super.search(request);
  }
}

void categoryFixChecks() {
  testWidgets('Home scroll offset survives a tab round trip', (tester) async {
    final app = await mountFrontend(tester);
    final scroll = find.byType(CustomScrollView).first;
    await tester.drag(scroll, const Offset(0, -500));
    await tester.pumpAndSettle();
    final offset = tester
        .state<ScrollableState>(
          find.descendant(of: scroll, matching: find.byType(Scrollable)).first,
        )
        .position
        .pixels;
    expect(offset, greaterThan(0));
    app.router.go('/profile');
    await tester.pumpAndSettle();
    app.router.go('/home');
    await tester.pumpAndSettle();
    final restored = tester
        .state<ScrollableState>(
          find
              .descendant(
                of: find.byType(CustomScrollView).first,
                matching: find.byType(Scrollable),
              )
              .first,
        )
        .position
        .pixels;
    expect(restored, closeTo(offset, 1));
  });
  testWidgets('revisited category reuses source and refresh fetches new data', (
    tester,
  ) async {
    final listings = AuditListings();
    final app = await mountFrontend(
      tester,
      path: '/categories/cars',
      listings: listings,
    );
    final before = listings.requests
        .where((request) => request.categoryId == 'cars')
        .length;
    app.router.go('/home');
    await tester.pumpAndSettle();
    app.router.go('/categories/cars');
    await tester.pumpAndSettle();
    expect(
      listings.requests.where((request) => request.categoryId == 'cars').length,
      before,
    );
    await tester.tap(find.byTooltip('Refresh listings'));
    await tester.pumpAndSettle();
    expect(
      listings.requests.where((request) => request.categoryId == 'cars').length,
      before + 1,
    );
  });
  testWidgets('category loading is distinct from successful empty results', (
    tester,
  ) async {
    final pending = Completer<List<Listing>>();
    final app = await mountFrontend(
      tester,
      path: '/categories/cars',
      listings: AuditListings()..pending = pending,
      settle: false,
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const ValueKey('category-loading')), findsOneWidget);
    expect(find.text('No matching listings'), findsNothing);
    expect(find.text('0 results'), findsNothing);
    pending.complete([]);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('category-loading')), findsNothing);
    expect(find.text('No matching listings'), findsOneWidget);
    expect(app.container.read(categoryResultsProvider('cars')), isEmpty);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'category retry recovers without depending on global feed recovery',
    (tester) async {
      final listings = AuditListings()..fail = true;
      final app = await mountFrontend(
        tester,
        path: '/categories/cars',
        listings: listings,
      );
      expect(find.byKey(const ValueKey('category-load-error')), findsOneWidget);
      expect(find.text('No matching listings'), findsNothing);
      app.container.read(marketProvider);
      await tester.pumpAndSettle();
      expect(app.container.read(marketProvider).loadError, isNotNull);
      listings.fail = false;
      await tapVisible(tester, find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('category-load-error')), findsNothing);
      expect(
        app.container.read(categoryResultsProvider('cars')).single.id,
        auditCar.id,
      );
      expect(app.container.read(marketProvider).loadError, isNotNull);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'category filters use existing search parameters and isolate global state',
    (tester) async {
      final listings = AuditListings();
      final app = await mountFrontend(
        tester,
        path: '/search',
        listings: listings,
      );
      app.container.read(marketProvider.notifier).search('reading chair');
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      app.router.go('/categories/cars');
      await tester.pumpAndSettle();
      expect(
        app.container.read(categoryResultsProvider('cars')).single.id,
        auditCar.id,
      );
      app.container
          .read(categoryFiltersProvider('cars').notifier)
          .apply(
            const ListingFilters(
              categoryId: 'cars',
              subcategoryId: 'cars-sedan',
              query: 'family',
              minimumPrice: 25,
              maximumPrice: 500,
              verifiedOnly: true,
              condition: 'Like new',
            ),
          );
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      final request = listings.requests.last;
      expect(request.categoryId, 'cars');
      expect(request.subcategoryId, 'cars-sedan');
      expect(request.query, 'family');
      expect(request.currencyCode, 'USD');
      expect(request.minimumPrice, 25);
      expect(request.maximumPrice, 500);
      expect(request.conditionCode, 'like_new');
      expect(request.verifiedOnly, isTrue);
      expect(app.container.read(marketProvider).query, 'reading chair');
      expect(
        app.container.read(marketProvider).listings.single.id,
        auditChair.id,
      );
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'late category response cannot replace the latest query results',
    (tester) async {
      final listings = DelayedCategoryListings();
      final app = await mountFrontend(
        tester,
        path: '/categories/cars',
        listings: listings,
      );
      await tester.enterText(
        find.byKey(const ValueKey('category-search')),
        'older',
      );
      await tester.pump(const Duration(milliseconds: 350));
      await tester.enterText(
        find.byKey(const ValueKey('category-search')),
        'newer',
      );
      await tester.pump(const Duration(milliseconds: 350));
      listings.newer.complete([
        auditCar.copyWith(title: 'Latest query result'),
      ]);
      await tester.pumpAndSettle();
      listings.older.complete([
        auditCar.copyWith(title: 'Obsolete query result'),
      ]);
      await tester.pumpAndSettle();
      expect(
        app.container.read(categoryResultsProvider('cars')).single.title,
        'Latest query result',
      );
      expect(find.text('Obsolete query result'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  for (final origin in [
    '/home',
    '/search',
    '/favorites',
    '/chat/${auditCar.id}',
  ]) {
    testWidgets(
      'detail category/subcategory Back preserves $origin and screen chrome',
      (tester) async {
        final app = await mountFrontend(tester, path: origin);
        for (final label in ['Cars', 'Sedan']) {
          unawaited(app.router.push('/listing/${auditCar.id}'));
          await tester.pumpAndSettle();
          expect(find.byKey(const ValueKey('nav-0')), findsNothing);
          final chip = find.widgetWithText(ActionChip, label);
          await tester.scrollUntilVisible(
            chip,
            180,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.tap(chip);
          await tester.pumpAndSettle();
          expect(
            find.byKey(const ValueKey('category-title-cars')),
            findsOneWidget,
          );
          expect(find.byKey(const ValueKey('nav-0')), findsOneWidget);
          expect(
            app.container.read(categoryFiltersProvider('cars')).subcategoryId,
            label == 'Sedan' ? 'cars-sedan' : 'all',
          );
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          expect(find.byType(DetailScreen), findsOneWidget);
          expect(find.byKey(const ValueKey('nav-0')), findsNothing);
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          expect(app.router.routeInformationProvider.value.uri.path, origin);
          expect(tester.takeException(), isNull);
        }
      },
    );
  }
}
