import 'dart:async';
import 'package:atlantiko/app/app.dart';
import 'package:atlantiko/core/app_config.dart';
import 'package:atlantiko/features/account/profile_repository.dart';
import 'package:atlantiko/features/account/profile_view_model.dart';
import 'package:atlantiko/features/auth/auth_providers.dart';
import 'package:atlantiko/features/auth/auth_session.dart';
import 'package:atlantiko/features/auth/auth_view_model.dart';
import 'package:atlantiko/features/auth/mock_auth_repository.dart';
import 'package:atlantiko/features/auth/session_view_model.dart';
import 'package:atlantiko/features/listings/listing_draft.dart';
import 'package:atlantiko/features/marketplace/view_model.dart';
import 'package:atlantiko/features/marketplace/mock_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class ControlledAuth extends MockAuthRepository {
  AuthSession snapshot = const AuthSession();
  final events = StreamController<AuthSession>.broadcast();
  bool confirmationRequired = false;
  @override
  AuthSession get currentSession => snapshot;
  @override
  Stream<AuthSession> get sessions => events.stream;
  void emit(AuthSession next) {
    snapshot = next;
    events.add(next);
  }

  @override
  Future<void> signIn(String email, String password) async =>
      emit(AuthSession(userId: email, email: email, displayName: 'Member'));
  @override
  Future<RegistrationResult> register(
    String email,
    String password,
    String name,
  ) async {
    if (confirmationRequired) return RegistrationResult.confirmationRequired;
    emit(AuthSession(userId: email, email: email, displayName: name));
    return RegistrationResult.signedIn;
  }

  @override
  Future<void> signOut() async => emit(const AuthSession());
  @override
  Future<void> updatePassword(String password) async => signOut();
  @override
  Future<void> dispose() async {
    await events.close();
    await super.dispose();
  }
}

class ControlledProfiles implements ProfileRepository {
  UserProfile? value;
  Completer<UserProfile>? delayedSave;
  bool failLoad = false;
  @override
  Future<UserProfile?> getOwn() async {
    if (failLoad) throw StateError('Profile unavailable');
    return value;
  }

  @override
  Future<UserProfile> saveOwn({
    required String displayName,
    String? areaId,
  }) async =>
      delayedSave?.future ??
      (value = UserProfile(
        id: 'member',
        displayName: displayName,
        areaId: areaId,
      ));
  @override
  Future<List<ProfileArea>> areas() async => const [
    ProfileArea('gombe', 'Gombe'),
  ];
}

void main() {
  test('live configuration fails closed; demo is explicit', () {
    expect(() => const AppConfig().validate(), throwsFormatException);
    expect(
      () => const AppConfig(
        url: 'https://example.supabase.co',
        publishableKey: 'sb_secret_bad',
      ).validate(),
      throwsFormatException,
    );
    expect(() => const AppConfig(demo: true).validate(), returnsNormally);
    expect(
      () => const AppConfig(
        url: 'https://example.supabase.co',
        publishableKey: 'sb_publishable_test',
        environment: 'staging',
      ).validate(),
      returnsNormally,
    );
  });
  test(
    'confirmation-required signup does not create a signed-in session',
    () async {
      final auth = ControlledAuth()..confirmationRequired = true;
      final container = ProviderContainer(
        overrides: [authRepositoryProvider.overrideWithValue(auth)],
      );
      addTearDown(() async {
        container.dispose();
        await auth.dispose();
      });
      final success = await container
          .read(authProvider.notifier)
          .submit(
            email: 'member@example.com',
            password: 'Password123',
            name: 'New Member',
            register: true,
          );
      expect(success, isFalse);
      expect(container.read(authProvider).confirmationRequired, isTrue);
      expect(container.read(sessionProvider).signedIn, isFalse);
    },
  );
  test(
    'restored SDK identity loads profile and logout clears account data',
    () async {
      final auth = ControlledAuth()
        ..snapshot = const AuthSession(userId: 'member', displayName: 'Member');
      final profiles = ControlledProfiles()
        ..value = const UserProfile(id: 'member', displayName: 'Saved Name');
      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(auth),
          profileRepositoryProvider.overrideWithValue(profiles),
        ],
      );
      addTearDown(() async {
        container.dispose();
        await auth.dispose();
      });
      expect(container.read(sessionProvider).userId, 'member');
      expect(
        (await container.read(profileProvider.future))?.displayName,
        'Saved Name',
      );
      container.read(marketProvider.notifier).favorite('1');
      container.read(marketProvider.notifier).send('1', 'Account private text');
      container
          .read(listingDraftProvider.notifier)
          .update(title: 'Private draft');
      expect(await container.read(authProvider.notifier).signOut(), isTrue);
      await Future<void>.delayed(Duration.zero);
      expect(container.read(sessionProvider).signedIn, isFalse);
      expect(container.read(marketProvider).favorites, isEmpty);
      expect(
        container
            .read(marketProvider)
            .messages['1']!
            .any((m) => m.text == 'Account private text'),
        isFalse,
      );
      expect(container.read(listingDraftProvider).title, isEmpty);
      expect(await container.read(profileProvider.future), isNull);
    },
  );
  test('profile failure does not undo successful authentication', () async {
    final auth = ControlledAuth();
    final profiles = ControlledProfiles()..failLoad = true;
    final container = ProviderContainer(
      overrides: [
        authRepositoryProvider.overrideWithValue(auth),
        profileRepositoryProvider.overrideWithValue(profiles),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await auth.dispose();
    });
    expect(
      await container
          .read(authProvider.notifier)
          .submit(email: 'member@example.com', password: 'Password123'),
      isTrue,
    );
    await expectLater(container.read(profileProvider.future), throwsStateError);
    expect(container.read(sessionProvider).signedIn, isTrue);
    profiles.failLoad = false;
    container.invalidate(profileProvider);
    expect(
      (await container.read(profileProvider.future))?.displayName,
      'Member',
    );
  });
  test('late profile save cannot repopulate state after logout', () async {
    final auth = ControlledAuth()
      ..snapshot = const AuthSession(userId: 'member');
    final profiles = ControlledProfiles()
      ..value = const UserProfile(id: 'member', displayName: 'Original');
    final container = ProviderContainer(
      overrides: [
        authRepositoryProvider.overrideWithValue(auth),
        profileRepositoryProvider.overrideWithValue(profiles),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await auth.dispose();
    });
    await container.read(profileProvider.future);
    profiles.delayedSave = Completer<UserProfile>();
    final pending = container
        .read(profileProvider.notifier)
        .save('Late update', null);
    await container.read(authProvider.notifier).signOut();
    await container.read(profileProvider.future);
    profiles.delayedSave!.complete(
      const UserProfile(id: 'member', displayName: 'Late update'),
    );
    expect(await pending, isFalse);
    expect(await container.read(profileProvider.future), isNull);
  });
  testWidgets(
    'live router gates account routes and responds to session changes',
    (tester) async {
      final auth = ControlledAuth();
      final container = ProviderContainer(
        overrides: [
          liveBackendProvider.overrideWithValue(true),
          authRepositoryProvider.overrideWithValue(auth),
          profileRepositoryProvider.overrideWithValue(ControlledProfiles()),
          publicListingRepositoryProvider.overrideWithValue(
            MockMarketplaceRepository(),
          ),
        ],
      );
      addTearDown(() async {
        container.dispose();
        await auth.dispose();
      });
      final router = container.read(routerProvider);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const AtlantikoApp(),
        ),
      );
      String path() => router.routeInformationProvider.value.uri.path;
      for (final protectedPath in [
        '/favorites',
        '/create',
        '/chat/synthetic-thread',
        '/edit/synthetic-listing',
        '/update-password',
      ]) {
        router.go(protectedPath);
        await tester.pumpAndSettle();
        expect(path(), '/login', reason: 'Signed-out access to $protectedPath');
      }
      router.go('/home');
      await tester.pumpAndSettle();
      expect(path(), '/home');
      auth.emit(const AuthSession(userId: 'member'));
      await tester.pumpAndSettle();
      for (final authPath in ['/login', '/register', '/update-password']) {
        router.go(authPath);
        await tester.pumpAndSettle();
        expect(path(), '/home', reason: 'Signed-in access to $authPath');
      }
      auth.emit(const AuthSession(userId: 'member', recovering: true));
      await tester.pumpAndSettle();
      expect(path(), '/update-password');
      expect(find.byKey(const ValueKey('recovery-password')), findsOneWidget);
      router.go('/listing/synthetic-listing');
      await tester.pumpAndSettle();
      expect(path(), '/update-password');
      auth.emit(const AuthSession());
      await tester.pumpAndSettle();
      expect(path(), '/login');
      await tester.pumpWidget(const SizedBox());
    },
  );
}
