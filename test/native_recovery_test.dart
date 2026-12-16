import 'dart:async';
import 'dart:convert';
import 'package:atlantiko/features/auth/auth_callback.dart';
import 'package:atlantiko/features/auth/recovery_coordinator.dart';
import 'package:atlantiko/features/auth/recovery_providers.dart';
import 'package:atlantiko/features/auth/recovery_link_screen.dart';
import 'package:atlantiko/features/auth/supabase_auth_repository.dart';
import 'package:atlantiko/core/app_failure.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sdk;
import 'supabase_profile_repository_test.dart' as fixture;
import 'session_integration_test.dart' as session_fixture;
import 'package:atlantiko/app/app.dart';
import 'package:atlantiko/features/auth/auth_session.dart';
import 'package:atlantiko/features/auth/auth_providers.dart';
import 'package:atlantiko/features/auth/auth_view_model.dart';
import 'package:atlantiko/features/account/profile_view_model.dart';
import 'support/authentication_checks.dart' show AuditAuth;

class MemoryPkceStore extends sdk.GotrueAsyncStorage {
  final values = <String, String>{};
  @override
  Future<String?> getItem({required String key}) async => values[key];
  @override
  Future<void> setItem({required String key, required String value}) async {
    values[key] = value;
  }

  @override
  Future<void> removeItem({required String key}) async {
    values.remove(key);
  }
}

// Synthetic SDK fixtures: MockClient intercepts every request; never hosted JWTs.
Uri recoveryFixture() {
  String encode(Object value) =>
      base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
  final token =
      '${encode({'alg': 'HS256'})}.${encode({'sub': fixture.userId, 'exp': DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600})}.fixture-signature';
  return Uri.parse(nativeAuthCallback).replace(
    fragment: Uri(
      queryParameters: {
        'access_token': token,
        'refresh_token': 'fixture-refresh',
        'token_type': 'bearer',
        'expires_in': '3600',
        'type': 'recovery',
      },
    ).query,
  );
}

void main() {
  testWidgets(
    'an in-flight exchange stays pending and rejects repeated callbacks',
    (tester) async {
      final flow = RecoveryCoordinator();
      addTearDown(flow.dispose);
      final callback = Uri.parse('$nativeAuthCallback?code=fixture');
      expect(flow.acceptCallback(callback), isTrue);
      await tester.pump(const Duration(seconds: 31));
      expect(flow.snapshot.status, RecoveryStatus.verifying);
      expect(flow.snapshot.message, contains('taking longer'));
      expect(flow.acceptCallback(callback), isFalse);
      await flow.cancel();
      expect(flow.snapshot.status, RecoveryStatus.idle);
    },
  );
  for (final accepted in [true, false]) {
    testWidgets(
      'slow reset serializes submissions and uses the eventual result ($accepted)',
      (tester) async {
        final pending = Completer<void>();
        final auth = AuditAuth()..pending = pending;
        final container = ProviderContainer(
          overrides: [authRepositoryProvider.overrideWithValue(auth)],
        );
        addTearDown(auth.dispose);
        addTearDown(container.dispose);
        final model = container.read(authProvider.notifier);
        await model.reset('invalid');
        expect(auth.resetCalls, 0);
        final request = model.reset('qa@example.invalid');
        await tester.pump(const Duration(seconds: 31));
        expect(container.read(authProvider).busy, isTrue);
        expect(container.read(authProvider).resetDelayed, isTrue);
        expect(container.read(authProvider).resetComplete, isFalse);
        await model.reset('other@example.invalid');
        expect(auth.resetCalls, 1);
        if (!accepted) {
          auth.failure = const AppFailure(
            FailureKind.unavailable,
            'Try again later.',
          );
        }
        pending.complete();
        await request;
        expect(container.read(authProvider).resetComplete, accepted);
        expect(container.read(authProvider).busy, isFalse);
        expect(container.read(authProvider).resetDelayed, isFalse);
        expect(
          container.read(authProvider).error,
          accepted ? isNull : 'Try again later.',
        );
      },
    );
  }

  testWidgets(
    'recovery password form returns to sign-in and does not create a profile',
    (tester) async {
      final auth = session_fixture.ControlledAuth()
        ..snapshot = const AuthSession(
          userId: 'member',
          displayName: 'Member',
          recovering: true,
        );
      final profiles = session_fixture.ControlledProfiles();
      final container = ProviderContainer(
        overrides: [
          liveBackendProvider.overrideWithValue(true),
          authRepositoryProvider.overrideWithValue(auth),
          profileRepositoryProvider.overrideWithValue(profiles),
        ],
      );
      final router = container.read(routerProvider);
      router.go('/update-password');
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const AtlantikoApp(),
        ),
      );
      await tester.pumpAndSettle();
      expect(profiles.value, isNull);
      await tester.enterText(
        find.byKey(const ValueKey('recovery-password')),
        'SyntheticPassword123!',
      );
      await tester.enterText(
        find.byKey(const ValueKey('recovery-confirm')),
        'SyntheticPassword123!',
      );
      await tester.ensureVisible(find.text('Update password'));
      await tester.tap(find.text('Update password'));
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, '/login');
      expect(
        find.text('Password updated. Sign in with your new password.'),
        findsOneWidget,
      );
      expect(profiles.value, isNull);
      await tester.pumpWidget(const SizedBox());
      container.dispose();
      await auth.dispose();
    },
  );
  testWidgets('expired callback routes to safe resend flow without a session', (
    tester,
  ) async {
    final auth = session_fixture.ControlledAuth();
    final flow = RecoveryCoordinator();
    flow.acceptCallback(
      Uri.parse('$nativeAuthCallback?error_code=otp_expired'),
    );
    final container = ProviderContainer(
      overrides: [
        liveBackendProvider.overrideWithValue(true),
        authRepositoryProvider.overrideWithValue(auth),
        recoveryCoordinatorProvider.overrideWithValue(flow),
      ],
    );
    final router = container.read(routerProvider);
    router.go('/login');
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const AtlantikoApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/recovery');
    await tester.tap(find.text('Request a new link'));
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/forgot-password');
    expect(find.byKey(const ValueKey('reset-email')), findsOneWidget);
    expect(auth.currentSession.signedIn, isFalse);
    await tester.pumpWidget(const SizedBox());
    container.dispose();
    await auth.dispose();
    await flow.dispose();
  });

  testWidgets('pending recovery takes precedence over requested routes', (
    tester,
  ) async {
    final auth = session_fixture.ControlledAuth();
    final flow = RecoveryCoordinator();
    final container = ProviderContainer(
      overrides: [
        liveBackendProvider.overrideWithValue(true),
        authRepositoryProvider.overrideWithValue(auth),
        recoveryCoordinatorProvider.overrideWithValue(flow),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await auth.dispose();
      await flow.dispose();
    });
    final router = container.read(routerProvider);
    router.go('/login');
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const AtlantikoApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/login');

    expect(
      flow.acceptCallback(Uri.parse('$nativeAuthCallback?code=synthetic')),
      isTrue,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(router.routeInformationProvider.value.uri.path, '/recovery');

    router.go('/update-password');
    await tester.pump();
    expect(router.routeInformationProvider.value.uri.path, '/recovery');

    expect(await flow.cancel(), isTrue);
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/forgot-password');
    await tester.pumpWidget(const SizedBox());
  });
  test(
    'PKCE recovery request and SDK code exchange preserve recovery event',
    () async {
      final storage = MemoryPkceStore();
      var exchanges = 0;
      final client = sdk.SupabaseClient(
        'https://example.supabase.co',
        'sb_publishable_test',
        authOptions: sdk.AuthClientOptions(
          autoRefreshToken: false,
          authFlowType: sdk.AuthFlowType.pkce,
          pkceAsyncStorage: storage,
        ),
        httpClient: MockClient((r) async {
          if (r.url.path.endsWith('/recover')) {
            final payload = jsonDecode(r.body) as Map;
            expect(r.url.queryParameters['redirect_to'], nativeAuthCallback);
            expect(payload['code_challenge_method'], 's256');
            expect(payload['code_challenge'], isNotEmpty);
            return http.Response(
              '{}',
              200,
              request: r,
              headers: {'content-type': 'application/json'},
            );
          }
          expect(r.url.queryParameters['grant_type'], 'pkce');
          exchanges++;
          return http.Response(
            jsonEncode(fixture.sessionJson()),
            200,
            request: r,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      final flow = RecoveryCoordinator()..bind(client);
      addTearDown(flow.dispose);
      addTearDown(client.dispose);
      await SupabaseAuthRepository(
        client,
        redirectUrl: nativeAuthCallback,
        recovery: flow,
      ).reset('qa@example.invalid');
      final callback = Uri.parse('$nativeAuthCallback?code=synthetic-code');
      flow.acceptCallback(callback);
      final ready = flow.changes.firstWhere(
        (s) => s.status == RecoveryStatus.ready,
      );
      await client.auth.getSessionFromUrl(callback);
      await ready;
      expect(exchanges, 1);
      expect(flow.isVerifiedFor(client.auth.currentSession), isTrue);
      expect(storage.values, isEmpty);
    },
  );
  test(
    'desktop email code creates a recovery session without PKCE storage',
    () async {
      var verificationAttempts = 0;
      final client = fixture.clientWith((request) async {
        if (request.url.path.endsWith('/verify')) {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          expect(body['email'], 'qa@example.invalid');
          expect(body['type'], 'recovery');
          expect(body['redirect_to'], isNull);
          if (verificationAttempts++ == 0) {
            return fixture.jsonResponse({
              'code': 'otp_expired',
              'msg': 'Fixture expiry',
            }, 403);
          }
          return fixture.jsonResponse(fixture.sessionJson());
        }
        if (request.url.path.endsWith('/logout')) return http.Response('', 204);
        return fixture.jsonResponse(fixture.userJson());
      });
      final flow = RecoveryCoordinator()..bind(client);
      addTearDown(client.dispose);
      addTearDown(flow.dispose);
      expect(
        await flow.verifyEmailCode('qa@example.invalid', '123456'),
        contains('invalid, expired, or already used'),
      );
      expect(client.auth.currentSession, isNull);
      final ready = flow.changes.firstWhere(
        (state) => state.status == RecoveryStatus.ready,
      );
      expect(
        await flow.verifyEmailCode('qa@example.invalid', '654321'),
        isNull,
      );
      await ready;
      final repository = SupabaseAuthRepository(
        client,
        redirectUrl: 'https://example.invalid/',
        recovery: flow,
      );
      expect(repository.currentSession.recovering, isTrue);
      await repository.updatePassword('SyntheticPassword123!');
      expect(repository.currentSession.signedIn, isFalse);
    },
  );

  test('request uses existing native redirect and no localhost', () async {
    final client = fixture.clientWith((request) async {
      expect(request.url.path, endsWith('/recover'));
      expect(request.url.queryParameters['redirect_to'], nativeAuthCallback);
      expect(request.url.toString(), isNot(contains('localhost')));
      return fixture.jsonResponse({});
    });
    addTearDown(client.dispose);
    await SupabaseAuthRepository(
      client,
      redirectUrl: nativeAuthCallback,
    ).reset('qa@example.invalid');
  });
  test(
    'valid SDK recovery survives repository creation after callback; update signs out',
    () async {
      var writes = 0;
      final client = fixture.clientWith((request) async {
        if (request.url.path.endsWith('/logout')) return http.Response('', 204);
        if (request.method == 'PUT') writes++;
        return fixture.jsonResponse(fixture.userJson());
      });
      final flow = RecoveryCoordinator()..bind(client);
      addTearDown(flow.dispose);
      addTearDown(client.dispose);
      final callback = recoveryFixture();
      expect(flow.acceptCallback(callback), isTrue);
      expect(flow.snapshot.status, RecoveryStatus.verifying);
      final ready = flow.changes.firstWhere(
        (s) => s.status == RecoveryStatus.ready,
      );
      await client.auth.getSessionFromUrl(callback);
      await ready;
      final repository = SupabaseAuthRepository(
        client,
        redirectUrl: nativeAuthCallback,
        recovery: flow,
      );
      expect(repository.currentSession.recovering, isTrue);
      expect(repository.currentSession.userId, fixture.userId);
      await repository.updatePassword('SyntheticPassword123!');
      expect(writes, 1);
      expect(repository.currentSession.signedIn, isFalse);
    },
  );
  test(
    'expired and reused callback has safe message and cannot create a recovery session',
    () async {
      final flow = RecoveryCoordinator();
      addTearDown(flow.dispose);
      for (final where in ['query', 'fragment']) {
        final uri = Uri.parse(nativeAuthCallback).replace(
          query: where == 'query'
              ? 'error=access_denied&error_code=otp_expired'
              : null,
          fragment: where == 'fragment'
              ? 'error=access_denied&error_code=otp_expired'
              : null,
        );
        expect(flow.acceptCallback(uri), isTrue);
        expect(flow.snapshot.status, RecoveryStatus.failed);
        expect(
          flow.snapshot.message,
          contains('expired or has already been used'),
        );
        expect(flow.isVerifiedFor(null), isFalse);
      }
    },
  );
  test(
    'unrelated callback origin/path is rejected; malformed callback is safe',
    () async {
      final flow = RecoveryCoordinator();
      addTearDown(flow.dispose);
      expect(
        flow.acceptCallback(Uri.parse('other://auth-callback/?code=fixture')),
        isFalse,
      );
      expect(
        flow.acceptCallback(
          Uri.parse(
            'com.atlantiko.atlantiko://auth-callback/other?code=fixture',
          ),
        ),
        isFalse,
      );
      expect(flow.snapshot.status, RecoveryStatus.idle);
      expect(flow.acceptCallback(Uri.parse(nativeAuthCallback)), isFalse);
      expect(flow.snapshot.status, RecoveryStatus.failed);
    },
  );
  test(
    'ordinary authenticated session cannot use recovery password update command',
    () async {
      var calls = 0;
      final client = fixture.clientWith((_) async {
        calls++;
        return fixture.jsonResponse({});
      });
      addTearDown(client.dispose);
      await client.auth.setInitialSession(jsonEncode(fixture.sessionJson()));
      final repository = SupabaseAuthRepository(
        client,
        redirectUrl: nativeAuthCallback,
      );
      await expectLater(
        repository.updatePassword('SyntheticPassword123!'),
        throwsA(isA<AppFailure>()),
      );
      expect(calls, 0);
    },
  );
  test(
    'cancelling a verified recovery signs out only that local recovery session',
    () async {
      final client = fixture.clientWith(
        (r) async => r.url.path.endsWith('/logout')
            ? http.Response('', 204)
            : fixture.jsonResponse(fixture.userJson()),
      );
      final flow = RecoveryCoordinator()..bind(client);
      addTearDown(flow.dispose);
      addTearDown(client.dispose);
      final callback = recoveryFixture();
      flow.acceptCallback(callback);
      final ready = flow.changes.firstWhere(
        (s) => s.status == RecoveryStatus.ready,
      );
      await client.auth.getSessionFromUrl(callback);
      await ready;
      expect(await flow.cancel(), isTrue);
      expect(client.auth.currentSession, isNull);
      expect(flow.snapshot.status, RecoveryStatus.idle);
    },
  );
  test(
    'cancelled callback is recoverable without logging server error descriptions',
    () async {
      final flow = RecoveryCoordinator();
      addTearDown(flow.dispose);
      flow.acceptCallback(
        Uri.parse(
          '$nativeAuthCallback?error=access_denied&error_description=untrusted-content',
        ),
      );
      expect(flow.snapshot.message, contains('cancelled'));
      expect(flow.snapshot.message, isNot(contains('untrusted-content')));
      expect(await flow.cancel(), isTrue);
      expect(flow.snapshot.status, RecoveryStatus.idle);
    },
  );
  testWidgets('expired link UI has clear resend and sign-in actions', (
    tester,
  ) async {
    final flow = RecoveryCoordinator();
    addTearDown(flow.dispose);
    flow.acceptCallback(
      Uri.parse('$nativeAuthCallback?error_code=otp_expired'),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [recoveryCoordinatorProvider.overrideWithValue(flow)],
        child: const MaterialApp(home: RecoveryLinkScreen()),
      ),
    );
    await tester.pump();
    expect(
      find.textContaining('expired or has already been used'),
      findsOneWidget,
    );
    expect(find.text('Request a new link'), findsOneWidget);
    expect(find.text('Back to sign in'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
