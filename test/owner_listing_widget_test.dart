import 'package:atlantiko/core/app_failure.dart';
import 'package:atlantiko/features/auth/auth_providers.dart';
import 'package:atlantiko/features/auth/mock_auth_repository.dart';
import 'package:atlantiko/features/listings/listing_draft.dart';
import 'package:atlantiko/features/listings/listing_wizard.dart';
import 'package:atlantiko/features/listings/my_listings_screen.dart';
import 'package:atlantiko/features/listings/owner_listing_providers.dart';
import 'package:atlantiko/features/listings/owner_listing_repository.dart';
import 'package:atlantiko/features/listings/wizard_steps.dart';
import 'package:atlantiko/features/marketplace/models.dart';
import 'package:atlantiko/features/marketplace/marketplace_repository.dart';
import 'package:atlantiko/features/marketplace/view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

const ownerListing = Listing(
  id: '20000000-0000-4000-8000-000000000001',
  clientRequestId: '21000000-0000-4000-8000-000000000001',
  title: 'My hosted listing',
  categoryId: 'shopping',
  subcategoryId: 'shopping-electronics',
  area: 'Gombe',
  seller: 'You',
  symbol: '',
  description: 'A sufficiently detailed hosted listing description.',
  pricingMode: ListingPricingMode.contact,
  currencyCode: null,
  status: ListingStatus.active,
);

class FakeOwnerListings implements OwnerListingRepository {
  FakeOwnerListings({this.failOnce = false, this.failPublishOnce = false});
  bool failOnce;
  bool failPublishOnce;
  var listing = ownerListing;

  @override
  Future<void> archive(String id) async {
    listing = listing.copyWith(status: ListingStatus.archived);
  }

  @override
  Future<Listing?> getOwn(String id) async => listing;

  @override
  Future<List<Listing>> listOwn() async {
    if (failOnce) {
      throw const AppFailure(FailureKind.network, 'Offline');
    }
    return [listing];
  }

  @override
  Future<Listing> publish(
    ListingWriteRequest request, {
    void Function(ListingUploadProgress progress)? onProgress,
  }) async {
    if (failPublishOnce) {
      failPublishOnce = false;
      throw const AppFailure(FailureKind.network, 'Upload interrupted. Retry.');
    }
    onProgress?.call(const ListingUploadProgress(completed: 1, total: 1));
    return listing;
  }

  @override
  Future<void> setStatus(String id, ListingStatus status) async {
    listing = listing.copyWith(status: status);
  }
}

class FakePublicListings implements PublicListingRepository {
  @override
  Future<Listing?> getById(String id) async => null;

  @override
  Future<List<Listing>> search(ListingSearchRequest request) async => [];
}

Widget ownerApp(FakeOwnerListings repository, MockAuthRepository auth) =>
    ProviderScope(
      overrides: [
        liveBackendProvider.overrideWithValue(true),
        ownerListingRepositoryProvider.overrideWithValue(repository),
        authRepositoryProvider.overrideWithValue(auth),
        publicListingRepositoryProvider.overrideWithValue(FakePublicListings()),
      ],
      child: const MaterialApp(home: Scaffold(body: MyListingsScreen())),
    );

void main() {
  test('new photo order reflects the actual available cover slot', () {
    final photos = [
      for (var position = 2; position <= 8; position++)
        ListingPhoto(
          id: 'image-$position',
          objectKey: 'owner/listing/$position.png',
          name: '$position.png',
          position: position,
        ),
      const ListingPhoto(name: 'new.png'),
    ];
    final assigned = assignListingPhotoPositions(photos);
    expect(assigned.map((entry) => entry.position), [1, 2, 3, 4, 5, 6, 7, 8]);
    expect(assigned.first.photo.name, 'new.png');
  });

  test('demo archive retains the local listing in My Ads', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container
        .read(marketProvider.notifier)
        .saveListing(
          const Listing(
            id: 'local-1',
            title: 'Local camera',
            categoryId: 'shopping',
            subcategoryId: 'shopping-electronics',
            area: 'Gombe',
            seller: 'Alex',
            symbol: '',
            description: 'A good local camera for collection.',
            price: 25,
          ),
        );
    await container.read(ownerListingActionsProvider).archive('local-1');
    expect(
      container
          .read(marketProvider)
          .listings
          .singleWhere((listing) => listing.id == 'local-1')
          .status,
      ListingStatus.archived,
    );
  });

  test(
    'draft maps fixed, free, contact and salary semantics without stale amounts',
    () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final draft = container.read(listingDraftProvider.notifier);
      draft.start();
      draft.update(price: '25', pricingMode: ListingPricingMode.fixed);
      expect(draft.preview().priceLabel, r'$25');
      draft.update(pricingMode: ListingPricingMode.free);
      expect(draft.preview().priceLabel, 'Free');
      expect(draft.preview().priceAmount, isNull);
      draft.update(pricingMode: ListingPricingMode.contact);
      expect(draft.preview().priceLabel, 'Contact seller');
      expect(draft.preview().priceAmount, isNull);
      draft.update(
        categoryId: 'tutors-jobs',
        subcategoryId: 'jobs-postings',
        pricingMode: ListingPricingMode.salary,
        salaryPeriod: SalaryPeriod.month,
        price: '350',
      );
      expect(draft.preview().priceLabel, r'$350 / month');
    },
  );

  testWidgets('My Ads shows failure, retries and archives through repository', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(700, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final repository = FakeOwnerListings(failOnce: true);
    final auth = MockAuthRepository();
    await auth.signIn('owner@example.invalid', 'FixturePassword123!');
    addTearDown(auth.dispose);
    await tester.pumpWidget(ownerApp(repository, auth));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('my-ads-load-error')), findsOneWidget);
    repository.failOnce = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('My hosted listing'), findsOneWidget);

    await tester.tap(find.byTooltip('Manage listing'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Archive'));
    await tester.pumpAndSettle();
    expect(repository.listing.status, ListingStatus.archived);
  });

  testWidgets(
    'pricing step exposes only valid fixed, free, contact and salary fields',
    (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(body: SingleChildScrollView(child: PricingStep())),
          ),
        ),
      );

      expect(find.byKey(const ValueKey('listing-price')), findsOneWidget);
      container
          .read(listingDraftProvider.notifier)
          .update(pricingMode: ListingPricingMode.free);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('listing-price')), findsNothing);

      container
          .read(listingDraftProvider.notifier)
          .update(
            categoryId: 'tutors-jobs',
            subcategoryId: 'jobs-postings',
            pricingMode: ListingPricingMode.salary,
          );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('listing-price')), findsOneWidget);
      expect(find.text('Salary period'), findsOneWidget);
    },
  );

  testWidgets('wizard stays on failed publish and allows retry', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(700, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final repository = FakeOwnerListings(failPublishOnce: true)
      ..listing = ownerListing.copyWith(
        photos: const [
          ListingPhoto(
            name: 'original.png',
            id: 'image-1',
            objectKey: 'owner/listing/original.png',
            position: 1,
          ),
        ],
      );
    final router = GoRouter(
      initialLocation: '/edit/${ownerListing.id}',
      routes: [
        GoRoute(
          path: '/edit/:id',
          builder: (_, route) => Scaffold(
            body: ListingWizardScreen(id: route.pathParameters['id']),
          ),
        ),
        GoRoute(
          path: '/my-ads',
          builder: (_, _) => const Scaffold(body: Text('Saved in My Ads')),
        ),
      ],
    );
    addTearDown(router.dispose);
    final container = ProviderContainer(
      overrides: [
        liveBackendProvider.overrideWithValue(true),
        ownerListingRepositoryProvider.overrideWithValue(repository),
        publicListingRepositoryProvider.overrideWithValue(FakePublicListings()),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    container.read(listingDraftProvider.notifier).goTo(4);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('wizard-next')));
    await tester.pumpAndSettle();
    expect(find.text('Upload interrupted. Retry.'), findsOneWidget);
    expect(find.byType(ListingWizardScreen), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('wizard-next')));
    await tester.pumpAndSettle();
    expect(find.text('Saved in My Ads'), findsOneWidget);
  });
}
