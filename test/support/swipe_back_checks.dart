import 'dart:async';

import 'package:atlantiko/features/listings/listing_draft.dart';
import 'package:atlantiko/features/marketplace/models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'authentication_checks.dart' show tapVisible;
import 'frontend_checks.dart';

void swipeBackChecks() {
  testWidgets(
    'both edges track the finger, cancel short swipes and pop on release',
    (tester) async {
      final app = await mountFrontend(tester, live: false);
      final width = MediaQuery.sizeOf(
        tester.element(find.byKey(const ValueKey('nav-0'))),
      ).width;
      final animation = find.byKey(const ValueKey('app-swipe-transition'));
      for (final direction in [1, -1]) {
        unawaited(app.router.push('/settings'));
        await tester.pumpAndSettle();
        final edge = Offset(direction == 1 ? 4 : width - 4, 120);
        final partial = await tester.startGesture(edge);
        await partial.moveBy(Offset(direction * 55, 0));
        await tester.pump();
        expect(animation, findsOneWidget);
        final displacement = tester
            .widget<SlideTransition>(animation)
            .position
            .value
            .dx;
        expect(displacement * direction, greaterThan(.03));
        expect(displacement * direction, lessThan(.35));
        await partial.up();
        await tester.pumpAndSettle();
        expect(app.router.state.uri.path, '/settings');
        expect(animation, findsNothing);

        final cancelled = await tester.startGesture(edge);
        await cancelled.moveBy(Offset(direction * width * .45, 0));
        await tester.pump();
        await cancelled.cancel();
        await tester.pumpAndSettle();
        expect(app.router.state.uri.path, '/settings');

        final complete = await tester.startGesture(edge);
        await complete.moveBy(Offset(direction * width * .55, 0));
        await tester.pump();
        expect(app.router.state.uri.path, '/settings');
        await complete.up();
        await tester.pumpAndSettle();
        expect(app.router.state.uri.path, '/home');
        expect(app.router.canPop(), isFalse);
      }
    },
  );

  testWidgets(
    'gallery, vertical scrolling, back button and direct-link root retain their behavior',
    (tester) async {
      final fixture = AuditListings()
        ..catalog = [
          auditCar.copyWith(
            photos: const [
              ListingPhoto(name: 'First', asset: 'assets/photos/home.jpg'),
              ListingPhoto(name: 'Second', asset: 'assets/photos/mechanic.jpg'),
            ],
          ),
        ];
      final app = await mountFrontend(tester, listings: fixture);
      unawaited(app.router.push('/listing/${auditCar.id}'));
      await tester.pumpAndSettle();
      final gallery = find.byType(PageView);
      final galleryRect = tester.getRect(gallery);
      final scroll = find.descendant(
        of: gallery,
        matching: find.byType(Scrollable),
      );
      final position = tester.state<ScrollableState>(scroll).position;
      await tester.dragFrom(
        Offset(galleryRect.right - 4, galleryRect.center.dy),
        Offset(-galleryRect.width * .75, 0),
      );
      await tester.pumpAndSettle();
      expect(app.router.state.uri.path, '/listing/${auditCar.id}');
      expect(position.pixels, greaterThan(0));
      await tester.dragFrom(const Offset(4, 400), const Offset(22, -245));
      await tester.pumpAndSettle();
      expect(app.router.state.uri.path, '/listing/${auditCar.id}');
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(app.router.state.uri.path, '/home');
      app.router.go('/listing/${auditCar.id}');
      await tester.pumpAndSettle();
      await tester.dragFrom(
        const Offset(4, 110),
        Offset(galleryRect.width * .7, 0),
      );
      await tester.pumpAndSettle();
      expect(app.router.state.uri.path, '/listing/${auditCar.id}');
      expect(app.router.canPop(), isFalse);
    },
  );

  testWidgets(
    'listing forms retain unsaved photos and their native back guard',
    (tester) async {
      final app = await mountFrontend(tester, live: false);
      unawaited(app.router.push('/create'));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.byKey(const ValueKey('sample-photo')));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.byKey(const ValueKey('wizard-next')));
      await tester.pumpAndSettle();
      final draft = app.container.read(listingDraftProvider);
      expect(draft.step, 1);
      expect(draft.photos, isNotEmpty);
      final width = MediaQuery.sizeOf(
        tester.element(find.byKey(const ValueKey('wizard-next'))),
      ).width;
      await tester.dragFrom(Offset(width - 4, 120), Offset(-width * .65, 0));
      await tester.pumpAndSettle();
      expect(app.router.state.uri.path, '/create');
      expect(app.container.read(listingDraftProvider).step, 1);
      expect(app.container.read(listingDraftProvider).photos, draft.photos);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(app.router.state.uri.path, '/create');
      expect(app.container.read(listingDraftProvider).step, 0);
    },
  );
}
