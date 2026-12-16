import 'dart:async';
import 'package:atlantiko/features/chat/chat_repository.dart';
import 'package:atlantiko/features/marketplace/favorites.dart';
import 'package:atlantiko/app/app.dart';
import 'package:atlantiko/core/app_failure.dart';
import 'package:atlantiko/core/preferences.dart';
import 'package:atlantiko/features/account/profile_view_model.dart';
import 'package:atlantiko/features/account/profile_repository.dart';
import 'package:atlantiko/features/auth/auth_providers.dart';
import 'package:atlantiko/features/auth/mock_auth_repository.dart';
import 'package:atlantiko/features/categories/category_view_model.dart';
import 'package:atlantiko/features/listings/owner_listing_providers.dart';
import 'package:atlantiko/features/listings/listing_draft.dart';
import 'package:atlantiko/features/listings/owner_listing_repository.dart';
import 'package:atlantiko/features/marketplace/marketplace_repository.dart';
import 'package:atlantiko/features/marketplace/models.dart';
import 'package:atlantiko/features/marketplace/view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'authentication_checks.dart' show tapVisible;

const auditCar = Listing(
  id: 'audit-car',
  title: 'Audit family sedan',
  categoryId: 'cars',
  subcategoryId: 'cars-sedan',
  area: 'Gombe',
  seller: 'QA Seller',
  symbol: '',
  description: 'A car for controlled frontend testing only.',
  price: 300,
);
const auditChair = Listing(
  id: 'audit-chair',
  title: 'Audit reading chair',
  categoryId: 'furniture',
  subcategoryId: 'furniture-chairs',
  area: 'Gombe',
  seller: 'QA Seller',
  symbol: '',
  description: 'A chair for controlled frontend testing only.',
  price: 50,
);

class AuditListings implements PublicListingRepository {
  final requests = <ListingSearchRequest>[];
  bool fail = false;
  List<Listing> catalog = [auditCar, auditChair];
  List<Listing>? feedOverride;
  Completer<List<Listing>>? pending;
  @override
  Future<List<Listing>> search(ListingSearchRequest request) async {
    requests.add(request);
    if (pending != null) return pending!.future;
    if (fail) {
      throw const AppFailure(
        FailureKind.network,
        'Marketplace connection unavailable. Retry.',
      );
    }
    return feedOverride ??
        catalog
            .where(
              (item) =>
                  (request.categoryId == null ||
                      item.categoryId == request.categoryId) &&
                  (request.subcategoryId == null ||
                      item.subcategoryId == request.subcategoryId) &&
                  item.title.toLowerCase().contains(
                    request.query.toLowerCase(),
                  ),
            )
            .toList();
  }

  @override
  Future<Listing?> getById(String id) async {
    if (fail) {
      throw const AppFailure(
        FailureKind.network,
        'Marketplace connection unavailable. Retry.',
      );
    }
    return catalog.where((item) => item.id == id).firstOrNull;
  }
}

class AuditOwner implements OwnerListingRepository {
  @override
  Future<List<Listing>> listOwn() async => [];
  @override
  Future<Listing?> getOwn(String id) async => null;
  @override
  Future<Listing> publish(
    ListingWriteRequest request, {
    void Function(ListingUploadProgress progress)? onProgress,
  }) => throw StateError('Publication disabled in audit harness');
  @override
  Future<void> archive(String id) =>
      throw StateError('Archive disabled in audit harness');
  @override
  Future<void> setStatus(String id, ListingStatus status) =>
      throw StateError('Status updates disabled in audit harness');
}

class FrontendHarness {
  FrontendHarness(this.container, this.router, this.auth);
  final ProviderContainer container;
  final GoRouter router;
  final MockAuthRepository auth;
}

Future<FrontendHarness> mountFrontend(
  WidgetTester tester, {
  String path = '/home',
  AuditListings? listings,
  bool live = true,
  ThemeMode theme = ThemeMode.light,
  bool settle = true,
  ProfileRepository? profiles,
}) async {
  final auth = MockAuthRepository();
  await auth.signIn('qa@example.invalid', 'InMemoryOnly123!');
  final router = createAppRouter();
  final container = ProviderContainer(
    overrides: [
      routerProvider.overrideWithValue(router),
      liveBackendProvider.overrideWithValue(live),
      // These pre-existing audits exercise the explicit local demo chat.
      // Persistent chat has separate repository/widget and SQL authorization tests.
      persistentChatEnabledProvider.overrideWithValue(false),
      persistentFavoritesEnabledProvider.overrideWithValue(false),
      authRepositoryProvider.overrideWithValue(auth),
      profileRepositoryProvider.overrideWithValue(
        profiles ?? DemoProfileRepository('qa'),
      ),
      ownerListingRepositoryProvider.overrideWithValue(AuditOwner()),
      publicListingRepositoryProvider.overrideWithValue(
        listings ?? AuditListings(),
      ),
    ],
  );
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    container.dispose();
    router.dispose();
    await auth.dispose();
  });
  await container.read(preferencesProvider.notifier).theme(theme);
  router.go(path);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const AtlantikoApp(),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
  return FrontendHarness(container, router, auth);
}

void frontendBehaviorChecks() {
  testWidgets(
    'demo listing wizard validates, handles system back and publishes locally',
    (tester) async {
      final app = await mountFrontend(tester, live: false);
      unawaited(app.router.push('/create'));
      await tester.pumpAndSettle();
      final next = find.byKey(const ValueKey('wizard-next'));
      await tapVisible(tester, next);
      await tester.pumpAndSettle();
      expect(app.container.read(listingDraftProvider).step, 0);
      expect(
        find.text('Add between 1 and 8 photos to continue.'),
        findsOneWidget,
      );
      await tapVisible(tester, find.byKey(const ValueKey('sample-photo')));
      await tester.pumpAndSettle();
      await tapVisible(tester, next);
      await tester.pumpAndSettle();
      await tapVisible(tester, next);
      await tester.pumpAndSettle();
      expect(app.container.read(listingDraftProvider).step, 2);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(app.container.read(listingDraftProvider).step, 1);
      await tapVisible(tester, next);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('listing-title')),
        'Audit local headphones',
      );
      await tester.enterText(
        find.byKey(const ValueKey('listing-description')),
        'A listing created only in the isolated in-memory frontend test.',
      );
      FocusManager.instance.primaryFocus?.unfocus();
      await SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
      await tester.pump(const Duration(milliseconds: 400));
      await tapVisible(tester, next);
      await tester.pumpAndSettle();
      expect(app.container.read(listingDraftProvider).step, 3);
      await tester.enterText(find.byKey(const ValueKey('listing-price')), '45');
      FocusManager.instance.primaryFocus?.unfocus();
      await SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
      await tester.pump(const Duration(milliseconds: 400));
      await tapVisible(tester, next);
      await tester.pumpAndSettle();
      expect(app.container.read(listingDraftProvider).step, 4);
      await tapVisible(tester, next);
      await tester.pumpAndSettle();
      final published = app.container
          .read(marketProvider)
          .listings
          .where((item) => item.title == 'Audit local headphones');
      expect(published, hasLength(1));
      expect(published.single.id, startsWith('local-'));
      expect(app.router.routeInformationProvider.value.uri.path, '/my-ads');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets('search displays errors, retries and clears filters', (
    tester,
  ) async {
    final listings = AuditListings()..fail = true;
    final app = await mountFrontend(
      tester,
      path: '/search',
      listings: listings,
    );
    expect(
      find.text('Marketplace connection unavailable. Retry.'),
      findsOneWidget,
    );
    listings.fail = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(app.container.read(marketProvider).loadError, isNull);
    await tester.enterText(find.byKey(const ValueKey('search-query')), 'sedan');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(listings.requests.last.query, 'sedan');
    expect(app.container.read(marketProvider).results.map((item) => item.id), [
      auditCar.id,
    ]);
    final callsBeforeClearing = listings.requests.length;
    await tester.tap(find.byTooltip('Clear filters'));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(listings.requests, hasLength(callsBeforeClearing));
    expect(app.container.read(marketProvider).results, hasLength(2));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('listing detail shows missing state and retries failed reads', (
    tester,
  ) async {
    final listings = AuditListings()..fail = true;
    final app = await mountFrontend(
      tester,
      path: '/listing/${auditCar.id}',
      listings: listings,
    );
    expect(find.text('Listing could not be loaded'), findsOneWidget);
    listings.fail = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text(auditCar.title), findsOneWidget);
    app.router.go('/listing/audit-missing');
    await tester.pumpAndSettle();
    expect(find.text('Listing unavailable'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('local chat ignores blank input and sends one trimmed message', (
    tester,
  ) async {
    final app = await mountFrontend(tester, path: '/chat/${auditCar.id}');
    final initial =
        app.container.read(marketProvider).messages[auditCar.id]?.length ?? 0;
    await tester.enterText(find.byKey(const ValueKey('chat-input')), '   ');
    await tester.tap(find.byTooltip('Send message'));
    await tester.pumpAndSettle();
    expect(
      app.container.read(marketProvider).messages[auditCar.id]?.length ?? 0,
      initial,
    );
    await tester.enterText(
      find.byKey(const ValueKey('chat-input')),
      '  Audit message  ',
    );
    await tester.tap(find.byTooltip('Send message'));
    await tester.pumpAndSettle();
    expect(
      app.container.read(marketProvider).messages[auditCar.id]!.last.text,
      'Audit message',
    );
    expect(find.text('Local demo conversation'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}

void frontendFindingsChecks() {
  testWidgets('category browsing is independent of a previous global search', (
    tester,
  ) async {
    final listings = AuditListings();
    final app = await mountFrontend(
      tester,
      path: '/search',
      listings: listings,
    );
    await tester.enterText(
      find.byKey(const ValueKey('search-query')),
      'reading chair',
    );
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    app.router.go('/categories/cars');
    await tester.pumpAndSettle();
    expect(
      app.container
          .read(categoryResultsProvider('cars'))
          .map((item) => item.id),
      contains(auditCar.id),
    );
  });
  testWidgets(
    'category screen exposes feed failures instead of a false empty state',
    (tester) async {
      await mountFrontend(
        tester,
        path: '/categories/cars',
        listings: AuditListings()..fail = true,
      );
      expect(
        find.text('Marketplace connection unavailable. Retry.'),
        findsOneWidget,
      );
      expect(find.text('Retry'), findsOneWidget);
      expect(find.text('No matching listings'), findsNothing);
    },
  );
  testWidgets(
    'saved detail remains visible when absent from the current search feed',
    (tester) async {
      final app = await mountFrontend(
        tester,
        path: '/listing/${auditChair.id}',
        listings: AuditListings()..feedOverride = [auditCar],
      );
      await tester.tap(find.byTooltip('Save listing'));
      await tester.pumpAndSettle();
      expect(
        app.container.read(marketProvider).favorites,
        contains(auditChair.id),
      );
      app.router.go('/favorites');
      await tester.pumpAndSettle();
      expect(find.text(auditChair.title), findsOneWidget);
    },
  );
  testWidgets('local conversation list survives an unrelated search', (
    tester,
  ) async {
    final app = await mountFrontend(tester, path: '/chat/${auditCar.id}');
    await tester.enterText(
      find.byKey(const ValueKey('chat-input')),
      'Audit conversation',
    );
    await tester.tap(find.byTooltip('Send message'));
    await tester.pumpAndSettle();
    app.container.read(marketProvider.notifier).search('reading chair');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    app.router.go('/messages');
    await tester.pumpAndSettle();
    expect(find.text('Audit conversation'), findsOneWidget);
  });
  testWidgets('detail category link can reopen the existing navigation shell', (
    tester,
  ) async {
    final app = await mountFrontend(tester);
    unawaited(app.router.push('/listing/${auditCar.id}'));
    await tester.pumpAndSettle();
    final categoryLink = find.widgetWithText(ActionChip, 'Cars');
    await tester.scrollUntilVisible(
      categoryLink,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(categoryLink);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('category-title-cars')), findsOneWidget);
  });
  testWidgets('home neighborhood reaches the public search request', (
    tester,
  ) async {
    final listings = AuditListings();
    final app = await mountFrontend(tester, listings: listings);
    app.container.read(marketProvider.notifier).location('Gombe');
    await app.container.read(selectedNeighborhoodProvider.future);
    await app.container.read(marketProvider.notifier).refresh();
    expect(app.container.read(marketProvider).loadError, isNull);
    expect(listings.requests.last.areaId, 'gombe');
  });
}

void frontendLayoutChecks() {
  for (final dark in [false, true]) {
    for (final scale in [1.0, 1.8]) {
      for (final path in [
        '/search',
        '/listing/${auditCar.id}',
        '/favorites',
        '/messages',
        '/chat/${auditCar.id}',
        '/create',
        '/my-ads',
      ]) {
        testWidgets('frontend layout $path dark=$dark scale=$scale', (
          tester,
        ) async {
          await tester.binding.setSurfaceSize(const Size(320, 844));
          addTearDown(() => tester.binding.setSurfaceSize(null));
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          final app = await mountFrontend(
            tester,
            path: path,
            theme: dark ? ThemeMode.dark : ThemeMode.light,
          );
          if (path == '/favorites') {
            app.container.read(marketProvider.notifier).favorite(auditCar.id);
            await tester.pumpAndSettle();
          }
          final scrollables = find.byType(Scrollable);
          if (scrollables.evaluate().isNotEmpty) {
            await tester.drag(scrollables.first, const Offset(0, -550));
            await tester.pumpAndSettle();
          }
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
        });
      }
    }
  }
}
