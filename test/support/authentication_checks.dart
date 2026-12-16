import 'dart:async';
import 'package:atlantiko/app/app.dart';
import 'package:atlantiko/core/app_failure.dart';
import 'package:atlantiko/core/preferences.dart';
import 'package:atlantiko/features/account/profile_view_model.dart';
import 'package:atlantiko/features/auth/auth_providers.dart';
import 'package:atlantiko/features/auth/auth_session.dart';
import 'package:atlantiko/features/auth/auth_view_model.dart';
import 'package:atlantiko/features/auth/mock_auth_repository.dart';
import 'package:atlantiko/features/auth/session_view_model.dart';
import 'package:atlantiko/features/marketplace/mock_repository.dart';
import 'package:atlantiko/features/marketplace/view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class AuditAuth extends MockAuthRepository {
  int loginCalls = 0;
  int resetCalls = 0;
  Completer<void>? pending;
  AppFailure? failure;
  @override
  Future<void> signIn(String email, String password) async {
    loginCalls++;
    if (pending != null) await pending!.future;
    if (failure != null) throw failure!;
    await super.signIn(email, password);
  }

  @override
  Future<RegistrationResult> register(
    String email,
    String password,
    String name,
  ) async => RegistrationResult.confirmationRequired;

  @override
  Future<void> reset(String email) async {
    resetCalls++;
    if (pending != null) await pending!.future;
    if (failure != null) throw failure!;
  }
}

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      finder,
      200,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  expect(finder.hitTestable(), findsOneWidget);
  await tester.tap(finder);
}

void authenticationChecks({bool includeLayoutMatrix = true}) {
  for (final register in [true, false]) {
    testWidgets(
      register
          ? 'confirmation-required signup stays signed out'
          : 'reset loading, failure and retry display truthful results',
      (tester) async {
        final auth = AuditAuth();
        final router = createAppRouter();
        final container = ProviderContainer(
          overrides: [
            liveBackendProvider.overrideWithValue(true),
            routerProvider.overrideWithValue(router),
            authRepositoryProvider.overrideWithValue(auth),
            profileRepositoryProvider.overrideWithValue(
              DemoProfileRepository('qa'),
            ),
            publicListingRepositoryProvider.overrideWithValue(
              MockMarketplaceRepository(),
            ),
          ],
        );
        addTearDown(() async {
          container.dispose();
          router.dispose();
          await auth.dispose();
        });
        router.go(register ? '/register' : '/forgot-password');
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const AtlantikoApp(),
          ),
        );
        await tester.pumpAndSettle();
        if (register) {
          await tester.enterText(
            find.byKey(const ValueKey('auth-name')),
            'QA Member',
          );
          await tester.enterText(
            find.byKey(const ValueKey('auth-email')),
            'qa@example.invalid',
          );
          await tester.enterText(
            find.byKey(const ValueKey('auth-password')),
            'QaFakePassword123!',
          );
          await tapVisible(tester, find.byKey(const ValueKey('auth-confirm')));
          await tester.enterText(
            find.byKey(const ValueKey('auth-confirm')),
            'QaFakePassword123!',
          );
          FocusManager.instance.primaryFocus?.unfocus();
          await SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
          await tester.pump(const Duration(milliseconds: 400));
          await tester.pumpAndSettle();
          await tapVisible(tester, find.byType(Checkbox));
          await tester.pumpAndSettle();
          await tapVisible(tester, find.byKey(const ValueKey('auth-submit')));
          await tester.pumpAndSettle();
          expect(
            find.text(
              'Check your email to confirm your account, then return to sign in.',
            ),
            findsOneWidget,
          );
          expect(container.read(sessionProvider).signedIn, isFalse);
          expect(router.routeInformationProvider.value.uri.path, '/register');
        } else {
          await tester.enterText(
            find.byKey(const ValueKey('reset-email')),
            'qa@example.invalid',
          );
          auth.pending = Completer<void>();
          auth.failure = const AppFailure(
            FailureKind.network,
            'Could not connect. Check your connection and try again.',
          );
          await tapVisible(tester, find.text('Send reset instructions'));
          await tester.pump(const Duration(milliseconds: 200));
          expect(find.text('Preparing…'), findsOneWidget);
          expect(
            tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
            isNull,
          );
          auth.pending!.complete();
          await tester.pumpAndSettle();
          expect(find.text(auth.failure!.message), findsOneWidget);
          expect(container.read(authProvider).resetComplete, isFalse);
          auth.pending = null;
          auth.failure = null;
          await tapVisible(tester, find.text('Send reset instructions'));
          await tester.pumpAndSettle();
          expect(
            find.text(
              'If this address has an account, check your email for reset instructions.',
            ),
            findsOneWidget,
          );
          expect(auth.resetCalls, 2);
        }
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
  if (includeLayoutMatrix) {
    for (final dark in [false, true]) {
      for (final width in [320.0, 430.0]) {
        for (final scale in [1.0, 1.8]) {
          for (final route in [
            '/login',
            '/register',
            '/forgot-password',
            '/update-password',
          ]) {
            testWidgets(
              'auth layout $route: dark=$dark width=$width scale=$scale',
              (tester) async {
                await tester.binding.setSurfaceSize(Size(width, 844));
                addTearDown(() => tester.binding.setSurfaceSize(null));
                final auth = AuditAuth();
                final router = createAppRouter();
                final container = ProviderContainer(
                  overrides: [
                    liveBackendProvider.overrideWithValue(true),
                    routerProvider.overrideWithValue(router),
                    authRepositoryProvider.overrideWithValue(auth),
                    profileRepositoryProvider.overrideWithValue(
                      DemoProfileRepository('qa'),
                    ),
                    publicListingRepositoryProvider.overrideWithValue(
                      MockMarketplaceRepository(),
                    ),
                  ],
                );
                addTearDown(() async {
                  container.dispose();
                  router.dispose();
                  await auth.dispose();
                });
                await container
                    .read(preferencesProvider.notifier)
                    .theme(dark ? ThemeMode.dark : ThemeMode.light);
                await tester.pumpWidget(
                  UncontrolledProviderScope(
                    container: container,
                    child: const AtlantikoApp(),
                  ),
                );
                // MaterialApp supplies its own MediaQuery, so apply the scale through
                // the platform dispatcher as a real accessibility setting.
                tester.platformDispatcher.textScaleFactorTestValue = scale;
                addTearDown(
                  tester.platformDispatcher.clearTextScaleFactorTestValue,
                );
                container.read(authProvider.notifier).clear();
                router.go(route);
                await tester.pumpAndSettle();
                final submit = find.byType(FilledButton);
                await tapVisible(tester, submit);
                await tester.pumpAndSettle();
                // Trigger validation and scroll the entire page, including long
                // messages and actions, at the requested viewport and text scale.
                final scrollable = find.byType(Scrollable).first;
                await tester.drag(scrollable, const Offset(0, -700));
                await tester.pumpAndSettle();
                expect(tester.takeException(), isNull, reason: route);
                expect(auth.loginCalls, 0);
                expect(auth.resetCalls, 0);
                await tester.pumpWidget(const SizedBox());
              },
            );
          }
        }
      }
    }
  }

  testWidgets(
    'auth loading prevents duplicate login and recovers from network failure',
    (tester) async {
      final auth = AuditAuth()
        ..pending = Completer<void>()
        ..failure = const AppFailure(
          FailureKind.network,
          'Could not connect. Check your connection and try again.',
        );
      final router = createAppRouter();
      final container = ProviderContainer(
        overrides: [
          liveBackendProvider.overrideWithValue(true),
          routerProvider.overrideWithValue(router),
          authRepositoryProvider.overrideWithValue(auth),
          profileRepositoryProvider.overrideWithValue(
            DemoProfileRepository('qa'),
          ),
          publicListingRepositoryProvider.overrideWithValue(
            MockMarketplaceRepository(),
          ),
        ],
      );
      addTearDown(() async {
        container.dispose();
        router.dispose();
        await auth.dispose();
      });
      router.go('/login');
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const AtlantikoApp(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('auth-email')),
        'qa@example.invalid',
      );
      await tester.enterText(
        find.byKey(const ValueKey('auth-password')),
        'QaFakePassword123!',
      );
      await tapVisible(tester, find.byTooltip('Show password'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<EditableText>(
              find.descendant(
                of: find.byKey(const ValueKey('auth-password')),
                matching: find.byType(EditableText),
              ),
            )
            .obscureText,
        isFalse,
      );
      await tapVisible(tester, find.byKey(const ValueKey('auth-submit')));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(find.byKey(const ValueKey('auth-submit')))
            .onPressed,
        isNull,
      );
      await container
          .read(authProvider.notifier)
          .submit(email: 'qa@example.invalid', password: 'QaFakePassword123!');
      expect(auth.loginCalls, 1);
      auth.pending!.complete();
      await tester.pumpAndSettle();
      expect(find.text(auth.failure!.message), findsOneWidget);
      expect(container.read(sessionProvider).signedIn, isFalse);
      expect(
        tester
            .widget<FilledButton>(find.byKey(const ValueKey('auth-submit')))
            .onPressed,
        isNotNull,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
