import 'package:atlantiko/features/auth/auth_providers.dart';
import 'package:atlantiko/features/marketplace/marketplace_repository.dart';
import 'package:atlantiko/features/marketplace/models.dart';
import 'package:atlantiko/features/marketplace/screens.dart';
import 'package:atlantiko/features/marketplace/view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class FakePublicListings implements PublicListingRepository {
  final contact = const Listing(
    id: 'contact-listing',
    title: 'Contact-priced listing',
    categoryId: 'shopping',
    subcategoryId: 'shopping-electronics',
    area: 'Gombe',
    seller: 'Seller',
    symbol: '',
    description: 'A public listing loaded from a fake repository.',
    pricingMode: ListingPricingMode.contact,
    currencyCode: null,
    rating: null,
  );
  final salary = const Listing(
    id: 'salary-listing',
    title: 'Monthly salary role',
    categoryId: 'tutors-jobs',
    subcategoryId: 'jobs-postings',
    area: 'Gombe',
    seller: 'Employer',
    symbol: '',
    description: 'A public salary listing loaded for the detail screen.',
    price: 350,
    pricingMode: ListingPricingMode.salary,
    salaryPeriod: SalaryPeriod.month,
    rating: null,
  );

  @override
  Future<List<Listing>> search(ListingSearchRequest request) async => [contact];

  @override
  Future<Listing?> getById(String id) async => id == salary.id ? salary : null;
}

Widget testApp(Widget child, FakePublicListings repository) => ProviderScope(
  overrides: [
    liveBackendProvider.overrideWithValue(true),
    publicListingRepositoryProvider.overrideWithValue(repository),
  ],
  child: MaterialApp(home: Scaffold(body: child)),
);

void main() {
  testWidgets('live search renders repository results and contact pricing', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1000, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      testApp(const SearchScreen(), FakePublicListings()),
    );
    await tester.pumpAndSettle();

    expect(find.text('Contact-priced listing'), findsOneWidget);
    expect(find.text('Contact seller'), findsOneWidget);
  });

  testWidgets('live detail loads independently and renders salary semantics', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1000, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      testApp(const DetailScreen(id: 'salary-listing'), FakePublicListings()),
    );
    await tester.pumpAndSettle();

    expect(find.text('Monthly salary role'), findsOneWidget);
    expect(find.text(r'$350 / month'), findsOneWidget);
    expect(find.text('Salary shown per month.'), findsOneWidget);
  });
}
