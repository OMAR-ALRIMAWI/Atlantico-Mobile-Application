import 'package:atlantiko/app/app.dart';
import 'package:atlantiko/features/categories/category_listings_screen.dart';
import 'package:atlantiko/features/home/home_screen.dart';
import 'package:atlantiko/features/marketplace/screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Android category menu, subcategories and back navigation', (
    tester,
  ) async {
    appRouter.go('/home');
    await tester.pumpWidget(const ProviderScope(child: AtlantikoApp()));
    await tester.pumpAndSettle();
    Future<void> back() async {
      // Deliver the platform route-pop event used by Android Back.
      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        'flutter/navigation',
        const JSONMethodCodec().encodeMethodCall(const MethodCall('popRoute')),
        (_) {},
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }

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
      expect(find.byType(CategoryListingsScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
      await back();
      expect(find.byType(CategoriesScreen), findsOneWidget);
      await back();
      expect(find.byType(HomeScreen), findsOneWidget);
    }
  });
}
