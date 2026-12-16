import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:atlantiko/app/app.dart';
import 'package:atlantiko/features/categories/category_catalog.dart';
import 'package:atlantiko/features/home/home_screen.dart';
import 'package:atlantiko/core/navigation_bar.dart';

import 'support/frontend_checks.dart' show mountFrontend;

void main() {
  testWidgets(
    'Android injected unknown-kind swipes navigate sections and nested routes',
    (tester) async {
      final app = await mountFrontend(tester, live: false);
      app.router.go('/messages');
      await tester.pumpAndSettle();
      await tester.dragFrom(
        const Offset(200, 35),
        const Offset(160, 0),
        kind: PointerDeviceKind.unknown,
      );
      await tester.pumpAndSettle();
      expect(app.router.state.uri.path, '/home');
      app.router.push('/settings');
      await tester.pumpAndSettle();
      await tester.dragFrom(
        const Offset(4, 200),
        const Offset(500, 0),
        kind: PointerDeviceKind.unknown,
      );
      await tester.pumpAndSettle();
      expect(app.router.state.uri.path, '/home');
    },
  );
  testWidgets(
    'all adjacent sections synchronize navigation and the home carousel keeps its swipe',
    (tester) async {
      final app = await mountFrontend(tester, live: false);
      final carousel = find.byType(PageView).first;
      await tester.drag(carousel, const Offset(-250, 0));
      await tester.pumpAndSettle();
      expect(app.router.state.uri.path, '/home');
      for (var index = 0; index < mainSectionPaths.length - 1; index++) {
        app.router.go(mainSectionPaths[index]);
        await tester.pumpAndSettle();
        await tester.dragFrom(const Offset(400, 35), const Offset(-200, 0));
        await tester.pumpAndSettle();
        expect(app.router.state.uri.path, mainSectionPaths[index + 1]);
        final navigation = tester.widget<FloatingMarketNavigation>(
          find.byType(FloatingMarketNavigation),
        );
        expect(navigation.path, mainSectionPaths[index + 1]);
        await tester.dragFrom(const Offset(400, 35), const Offset(200, 0));
        await tester.pumpAndSettle();
        expect(app.router.state.uri.path, mainSectionPaths[index]);
      }
    },
  );
  testWidgets(
    'main swipes follow bottom tab order without wrapping and retain home',
    (tester) async {
      final app = await mountFrontend(tester, live: false);
      final homeElement = tester.element(find.byType(HomeScreen));
      app.router.go('/messages');
      await tester.pumpAndSettle();
      // Empty message area outside horizontal controls.
      await tester.dragFrom(const Offset(200, 35), const Offset(-160, 0));
      await tester.pumpAndSettle();
      expect(app.router.state.uri.path, '/create');
      await tester.dragFrom(const Offset(200, 35), const Offset(160, 0));
      await tester.pumpAndSettle();
      expect(app.router.state.uri.path, '/messages');
      await tester.dragFrom(const Offset(200, 35), const Offset(160, 0));
      await tester.pumpAndSettle();
      expect(app.router.state.uri.path, '/home');
      expect(tester.element(find.byType(HomeScreen)), same(homeElement));
      await tester.dragFrom(const Offset(200, 35), const Offset(160, 0));
      await tester.pumpAndSettle();
      expect(app.router.state.uri.path, '/home');
    },
  );
  testWidgets('tab switching retains the home element and scroll offset', (
    tester,
  ) async {
    await mountFrontend(tester, live: false);
    final home = find.byType(HomeScreen);
    final element = tester.element(home);
    final scrollable = find
        .descendant(of: home, matching: find.byType(Scrollable))
        .first;
    final position = tester.state<ScrollableState>(scrollable).position;
    await tester.drag(scrollable, const Offset(0, -400));
    await tester.pumpAndSettle();
    final offset = position.pixels;
    expect(offset, greaterThan(0));
    await tester.tap(find.byKey(const ValueKey('nav-4')));
    await tester.pumpAndSettle();
    expect(home, findsNothing);
    await tester.tap(find.byKey(const ValueKey('nav-0')));
    await tester.pumpAndSettle();
    expect(tester.element(home), same(element));
    expect(position.pixels, offset);
  });

  testWidgets('all prototype routes render at a narrow phone width', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 844));
    await tester.pumpWidget(const ProviderScope(child: AtlantikoApp()));
    for (final path in [
      '/',
      '/onboarding',
      '/login',
      '/register',
      '/forgot-password',
      '/home',
      '/search',
      '/categories',
      ...CategoryCatalog.categories.map(
        (category) => '/categories/${category.id}',
      ),
      '/categories/furniture?subcategory=furniture-chairs',
      '/categories/not-a-category',
      '/listing/1',
      '/listing/5',
      '/favorites',
      '/create',
      '/my-ads',
      '/messages',
      '/chat/1',
      '/profile',
      '/edit-profile',
      '/request',
      '/requests',
      '/notifications',
      '/settings',
      '/info/coupons',
      '/info/help',
      '/info/terms',
      '/info/benefits',
      '/info/allowance',
      '/campaigns',
      '/offers',
      '/activity',
    ]) {
      appRouter.go(path);
      await tester.pumpAndSettle();
      expect(
        tester.takeException(),
        isNull,
        reason: 'Route $path must render without overflow',
      );
    }
    await tester.binding.setSurfaceSize(null);
  });
}
