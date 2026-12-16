import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:atlantiko/app/app.dart';
import 'package:atlantiko/core/preferences.dart';
import 'package:atlantiko/core/widgets.dart';
import 'package:atlantiko/features/categories/category_catalog.dart';
import 'package:atlantiko/features/categories/category_grid.dart';
import 'package:atlantiko/features/categories/category_view_model.dart';
import 'package:atlantiko/features/categories/listing_filters.dart';
import 'package:atlantiko/features/listings/listing_draft.dart';
import 'package:atlantiko/features/marketplace/mock_repository.dart';
import 'package:atlantiko/features/marketplace/view_model.dart';
import 'package:atlantiko/features/marketplace/screens.dart';
import 'package:atlantiko/features/listings/wizard_steps.dart';

void main() {
  testWidgets('all categories round trip and system back keep one navigator', (
    tester,
  ) async {
    appRouter.go('/home');
    await tester.pumpWidget(const ProviderScope(child: AtlantikoApp()));
    await tester.pumpAndSettle();
    for (var round = 0; round < 2; round++) {
      await tester.scrollUntilVisible(
        find.text('All categories'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('All categories'));
      await tester.pumpAndSettle();
      expect(find.byType(CategoriesScreen), findsOneWidget);
      await tester.tap(find.text('Cars'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(round == 0 ? 'All Cars listings' : 'SUV'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('category-title-cars')), findsOneWidget);
      final suv = find.byKey(const ValueKey('subcategory-chip-cars-suv'));
      await tester.ensureVisible(suv);
      await tester.tap(suv);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      if (round == 0) {
        await tester.pageBack();
      } else {
        await tester.binding.handlePopRoute();
      }
      await tester.pumpAndSettle();
      expect(find.byType(CategoriesScreen), findsOneWidget);
      if (round == 0) {
        await tester.pageBack();
      } else {
        await tester.binding.handlePopRoute();
      }
      await tester.pumpAndSettle();
      expect(appRouter.routeInformationProvider.value.uri.path, '/home');
      expect(tester.takeException(), isNull);
    }
  });
  test(
    'the exact 11 category names have unique stable IDs, icons and subcategories',
    () {
      const categories = CategoryCatalog.categories;
      expect(categories.map((c) => c.name), [
        'Cars',
        'Real Estate',
        'Vehicles',
        'Spare Parts',
        'Accessories & Hardware',
        'Second-Hand & New Shopping',
        'Construction',
        'Machinery & Industry',
        'Masters & Services',
        'Private Tutors & Job Postings',
        'Furniture',
      ]);
      expect(categories.map((c) => c.id).toSet().length, 11);
      expect(categories.map((c) => c.icon.materialIcon).toSet().length, 11);
      final subIds = categories
          .expand((c) => c.subcategories)
          .map((s) => s.id)
          .toList();
      expect(subIds.toSet().length, subIds.length);
      final listings = MockMarketplaceRepository().listings;
      for (final category in categories) {
        expect(category.subcategories, isNotEmpty);
        expect(
          ListingFilters(categoryId: category.id).apply(listings).length,
          greaterThanOrEqualTo(2),
        );
      }
      for (final listing in listings) {
        expect(
          CategoryCatalog.contains(listing.categoryId, listing.subcategoryId),
          isTrue,
          reason: listing.title,
        );
      }
    },
  );

  test(
    'category filters combine, reject invalid ranges and remain isolated',
    () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final furniture = container.read(
        categoryFiltersProvider('furniture').notifier,
      );
      furniture.apply(
        const ListingFilters(
          categoryId: 'furniture',
          subcategoryId: 'furniture-chairs',
          minimumPrice: 50,
          maximumPrice: 100,
          condition: 'Good',
          verifiedOnly: true,
          query: 'cozy',
        ),
      );
      expect(
        container.read(categoryResultsProvider('furniture')).map((l) => l.id),
        ['6'],
      );
      expect(
        container
            .read(categoryResultsProvider('cars'))
            .every((l) => l.categoryId == 'cars'),
        isTrue,
      );
      expect(container.read(categoryFiltersProvider('cars')).query, isEmpty);
      expect(() => furniture.subcategory('cars-suv'), throwsArgumentError);
      for (final invalid in [
        const ListingFilters(categoryId: 'cars'),
        const ListingFilters(categoryId: 'furniture', minimumPrice: -1),
        const ListingFilters(categoryId: 'furniture', minimumPrice: double.nan),
        const ListingFilters(
          categoryId: 'furniture',
          minimumPrice: 100,
          maximumPrice: 50,
        ),
        const ListingFilters(categoryId: 'furniture', maximumPrice: double.nan),
      ]) {
        expect(() => furniture.apply(invalid), throwsArgumentError);
      }
      furniture.apply(
        container
            .read(categoryFiltersProvider('furniture'))
            .copyWith(maximumPrice: 80),
      );
      expect(container.read(categoryResultsProvider('furniture')), isEmpty);
      furniture.reset();
      expect(container.read(categoryResultsProvider('furniture')).length, 3);
      expect(
        container.read(categoryFiltersProvider('furniture')).categoryId,
        'furniture',
      );
      final construction = container.read(
        categoryFiltersProvider('construction').notifier,
      );
      construction.apply(
        const ListingFilters(categoryId: 'construction', condition: 'New'),
      );
      construction.subcategory('construction-services');
      expect(
        container.read(categoryFiltersProvider('construction')).condition,
        CategoryCatalog.all,
      );
    },
  );

  test(
    'create and edit keep valid IDs and reset incompatible subcategories',
    () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final vm = container.read(listingDraftProvider.notifier);
      for (final category in CategoryCatalog.categories) {
        for (final sub in category.subcategories) {
          vm.update(categoryId: category.id, subcategoryId: sub.id);
          expect(vm.preview().categoryId, category.id);
          expect(vm.preview().subcategoryId, sub.id);
          expect(vm.preview().category, category.name);
          expect(vm.preview().subcategory, sub.name);
        }
      }
      vm.update(categoryId: 'cars', subcategoryId: 'cars-suv');
      vm.update(categoryId: 'furniture');
      expect(
        container.read(listingDraftProvider).subcategoryId,
        'furniture-sofas',
      );
      expect(() => vm.update(subcategoryId: 'cars-suv'), throwsArgumentError);
      vm.sample();
      vm.update(
        title: 'A comfortable sofa',
        description: 'A clean fabric sofa available for local collection.',
        price: '200',
      );
      vm.publish();
      final item = container.read(marketProvider).listings.first;
      vm.start(item);
      expect(container.read(listingDraftProvider).categoryId, 'furniture');
      expect(
        container.read(listingDraftProvider).subcategoryId,
        'furniture-sofas',
      );
      vm.update(categoryId: 'cars', subcategoryId: 'cars-suv');
      vm.publish();
      expect(
        container
            .read(marketProvider)
            .listings
            .where((l) => l.id == item.id)
            .length,
        1,
      );
      expect(container.read(marketProvider).listings.first.categoryId, 'cars');
      expect(
        container
            .read(categoryResultsProvider('furniture'))
            .any((l) => l.id == item.id),
        isFalse,
      );
      expect(
        container
            .read(categoryResultsProvider('cars'))
            .any((l) => l.id == item.id),
        isTrue,
      );
    },
  );

  testWidgets(
    'all dashboard categories open only their own listings in both themes',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 1000));
      final container = ProviderContainer();
      addTearDown(container.dispose);
      appRouter.go('/home');
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const AtlantikoApp(),
        ),
      );
      for (final theme in [ThemeMode.light, ThemeMode.dark]) {
        await container.read(preferencesProvider.notifier).theme(theme);
        for (final category in CategoryCatalog.categories) {
          appRouter.go('/home');
          await tester.pumpAndSettle();
          final shortcuts = find.descendant(
            of: find.byKey(const ValueKey('home-category-row')),
            matching: find.byType(Scrollable),
          );
          tester.state<ScrollableState>(shortcuts).position.jumpTo(0);
          await tester.pumpAndSettle();
          final tile = find.byKey(ValueKey('category-card-${category.id}'));
          await tester.scrollUntilVisible(
            tile,
            90,
            scrollable: find.descendant(
              of: find.byKey(const ValueKey('home-category-row')),
              matching: find.byType(Scrollable),
            ),
          );
          await tester.ensureVisible(tile);
          await tester.pumpAndSettle();
          await tester.tap(tile);
          await tester.pumpAndSettle();
          expect(
            find.byKey(ValueKey('category-title-${category.id}')),
            findsOneWidget,
          );
          final grid = tester.widget<ListingGrid>(find.byType(ListingGrid));
          expect(grid.items, isNotEmpty);
          expect(
            grid.items.every((item) => item.categoryId == category.id),
            isTrue,
          );
          expect(find.byKey(const ValueKey('nav-0')), findsOneWidget);
          expect(
            tester.takeException(),
            isNull,
            reason: '${category.name}, $theme',
          );
          await tester.pageBack();
          await tester.pumpAndSettle();
          expect(appRouter.routeInformationProvider.value.uri.path, '/home');
        }
      }
      await tester.binding.setSurfaceSize(null);
    },
  );

  testWidgets(
    'responsive category labels fit at narrow widths and large text',
    (tester) async {
      for (final width in [320.0, 600.0, 900.0]) {
        await tester.binding.setSurfaceSize(Size(width, 1000));
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(
                size: Size(width, 1000),
                textScaler: const TextScaler.linear(1.8),
              ),
              child: const Scaffold(
                body: SingleChildScrollView(
                  padding: EdgeInsets.all(16),
                  child: CategoryGrid(),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        for (final category in CategoryCatalog.categories) {
          expect(
            find.byKey(ValueKey('category-card-${category.id}')),
            findsOneWidget,
          );
        }
        expect(tester.takeException(), isNull, reason: 'width $width');
      }
      await tester.binding.setSurfaceSize(null);
    },
  );

  testWidgets('category filters stay on route and survive details navigation', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(430, 1000));
    final container = ProviderContainer();
    addTearDown(container.dispose);
    appRouter.go('/categories/furniture');
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const AtlantikoApp(),
      ),
    );
    await tester.pumpAndSettle();
    final chairs = find.byKey(
      const ValueKey('subcategory-chip-furniture-chairs'),
    );
    await tester.ensureVisible(chairs);
    await tester.pumpAndSettle();
    await tester.tap(chairs);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('category-filter-button')));
    await tester.pumpAndSettle();
    expect(
      appRouter.routeInformationProvider.value.uri.path,
      '/categories/furniture',
    );
    await tester.tap(find.text('Good'));
    await tester.tap(find.byKey(const ValueKey('category-filter-apply')));
    await tester.pumpAndSettle();
    expect(
      container.read(categoryFiltersProvider('furniture')).condition,
      'Good',
    );
    final listing = find.text('A cozy corner for your home');
    await tester.ensureVisible(listing);
    await tester.pumpAndSettle();
    await tester.tap(listing);
    await tester.pumpAndSettle();
    expect(tester.widget<DetailScreen>(find.byType(DetailScreen)).id, '6');
    expect(find.text('Chairs'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(
      container.read(categoryFiltersProvider('furniture')).subcategoryId,
      'furniture-chairs',
    );
    expect(
      container.read(categoryFiltersProvider('furniture')).condition,
      'Good',
    );
    await tester.tap(find.byTooltip('Delete'));
    await tester.pumpAndSettle();
    expect(
      container.read(categoryFiltersProvider('furniture')).condition,
      CategoryCatalog.all,
    );
    appRouter.go('/categories/missing-category');
    await tester.pumpAndSettle();
    expect(find.text('Category not found'), findsOneWidget);
    expect(find.byType(ListingGrid), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.binding.setSurfaceSize(null);
  });

  testWidgets('listing form dropdowns share the catalog for every category', (
    tester,
  ) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: CategoryStep())),
        ),
      ),
    );
    for (final category in CategoryCatalog.categories) {
      container
          .read(listingDraftProvider.notifier)
          .update(categoryId: category.id);
      await tester.pumpAndSettle();
      final dropdowns = tester
          .widgetList<DropdownButton<String>>(
            find.byType(DropdownButton<String>),
          )
          .toList();
      expect(
        dropdowns.first.items!.map((item) => item.value),
        CategoryCatalog.categories.map((c) => c.id),
      );
      expect(
        dropdowns.last.items!.map((item) => item.value),
        category.subcategories.map((sub) => sub.id),
      );
      expect(tester.takeException(), isNull);
    }
  });
}
