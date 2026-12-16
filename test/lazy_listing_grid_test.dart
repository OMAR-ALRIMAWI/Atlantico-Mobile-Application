import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:atlantiko/core/widgets.dart';
import 'package:atlantiko/features/marketplace/mock_repository.dart';

void main() {
  testWidgets('long listing pages build viewport cards rather than all 500', (
    tester,
  ) async {
    final listing = MockMarketplaceRepository().listings.first;
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: PageBody(children: [ListingGrid(List.filled(500, listing))]),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final initial = find.byType(ListingCard).evaluate().length;
    expect(initial, greaterThan(0));
    expect(initial, lessThan(30));
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -1200));
    await tester.pumpAndSettle();
    expect(find.byType(ListingCard).evaluate().length, lessThan(30));
    expect(tester.takeException(), isNull);
  });
}
