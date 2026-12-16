import 'dart:async';

import 'package:atlantiko/app/app.dart';
import 'package:atlantiko/features/account/profile_view_model.dart';
import 'package:atlantiko/features/auth/auth_providers.dart';
import 'package:atlantiko/features/auth/mock_auth_repository.dart';
import 'package:atlantiko/features/chat/chat_repository.dart';
import 'package:atlantiko/features/marketplace/favorites.dart';
import 'package:atlantiko/features/marketplace/models.dart';
import 'package:atlantiko/features/marketplace/public_seller_screen.dart';
import 'package:atlantiko/features/marketplace/view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'persistent_chat_test.dart' show FakeChat;
import 'support/frontend_checks.dart'
    show AuditListings, auditChair, mountFrontend;

const _listing = Listing(
  id: 'listing',
  sellerId: 'seller',
  seller: 'Seller',
  title: 'Bicycle',
  categoryId: 'cars',
  subcategoryId: 'cars-sedan',
  area: 'Gombe',
  symbol: '',
  description: 'Seller listing.',
  price: 50,
);

void main() {
  testWidgets('listing and chat open a public seller and their other listing', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final auth = MockAuthRepository();
    final chat = FakeChat()..receipt = {'listing_available': true};
    final repository = AuditListings()..catalog = [_listing, auditChair];
    final router = createAppRouter();
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      router.dispose();
      await chat.events.close();
      await auth.dispose();
    });
    router.go('/listing/listing');
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          routerProvider.overrideWithValue(router),
          authRepositoryProvider.overrideWithValue(auth),
          liveBackendProvider.overrideWithValue(true),
          profileRepositoryProvider.overrideWithValue(
            DemoProfileRepository('qa'),
          ),
          persistentFavoritesEnabledProvider.overrideWithValue(false),
          publicListingRepositoryProvider.overrideWithValue(repository),
          chatRepositoryProvider.overrideWithValue(chat),
          publicSellerProvider('seller').overrideWith(
            (_) async => {
              'display_name': 'Seller',
              'location': 'Gombe',
              'joined_at': '2026-01-01T00:00:00Z',
              'active_count': 1,
            },
          ),
          sellerListingsProvider((
            id: 'seller',
            before: null,
          )).overrideWith((_) async => [auditChair]),
        ],
        child: const AtlantikoApp(),
      ),
    );
    await tester.pumpAndSettle();
    final identity = find.widgetWithText(ListTile, 'Seller');
    await tester.scrollUntilVisible(
      identity,
      300,
      scrollable: find.byType(Scrollable).hitTestable().first,
    );
    await tester.tap(identity);
    await tester.pumpAndSettle();
    expect(find.byType(PublicSellerScreen), findsOneWidget);
    expect(find.text('Active listings (1)'), findsOneWidget);
    expect(find.text('Gombe'), findsWidgets);
    final otherListing = find.text(auditChair.title);
    await tester.ensureVisible(otherListing);
    await tester.tap(otherListing);
    await tester.pumpAndSettle();
    expect(router.state.pathParameters['id'], auditChair.id);

    router.go('/chat/listing?conversation=conversation');
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: find.byType(AppBar), matching: find.text('Seller')),
    );
    await tester.pumpAndSettle();
    expect(find.byType(PublicSellerScreen), findsOneWidget);
    expect(router.canPop(), isTrue);
  });

  testWidgets('iOS edge back preserves roots and ignores central swipes', (
    tester,
  ) async {
    final app = await mountFrontend(tester);
    unawaited(
      app.router.push(
        '/listing/${app.container.read(marketProvider).listings.first.id}',
      ),
    );
    await tester.pumpAndSettle();
    await tester.dragFrom(const Offset(320, 140), const Offset(230, 0));
    await tester.pumpAndSettle();
    expect(app.router.canPop(), isTrue);
    await tester.dragFrom(const Offset(1, 250), const Offset(20, 240));
    await tester.pumpAndSettle();
    expect(app.router.canPop(), isTrue);
    await tester.dragFrom(const Offset(1, 250), const Offset(500, 0));
    await tester.pumpAndSettle();
    expect(app.router.state.uri.path, '/home');
    expect(app.router.canPop(), isFalse);
    await tester.dragFrom(const Offset(1, 250), const Offset(300, 0));
    await tester.pumpAndSettle();
    expect(app.router.state.uri.path, '/home');
  }, variant: const TargetPlatformVariant({TargetPlatform.iOS}));
}
