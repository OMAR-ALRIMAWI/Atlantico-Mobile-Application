import 'dart:convert';
import 'package:atlantiko/app/app.dart';
import 'package:atlantiko/core/app_config.dart';
import 'package:atlantiko/features/auth/auth_providers.dart';
import 'package:atlantiko/features/auth/auth_view_model.dart';
import 'package:atlantiko/features/auth/session_view_model.dart';
import 'package:atlantiko/features/marketplace/mock_repository.dart';
import 'package:atlantiko/features/marketplace/view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart' as sdk;
import '../../test/support/authentication_checks.dart';

// This audit cannot register, recover, update or delete an account/profile.
// Even password login is restricted to the reserved, undeliverable test address.
class SafeAuthProbeClient extends http.BaseClient {
  SafeAuthProbeClient(this.host);
  final String host;
  final http.Client _inner = http.Client();
  int loginRequests = 0;
  int? loginStatus;
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final settings =
        request.method == 'GET' && request.url.path == '/auth/v1/settings';
    final negativeLogin =
        request.method == 'POST' &&
        request.url.path == '/auth/v1/token' &&
        request.url.queryParameters['grant_type'] == 'password' &&
        request is http.Request &&
        jsonDecode(request.body)['email'] ==
            'atlantiko-auth-audit@example.invalid';
    if (request.url.scheme != 'https' ||
        request.url.host != host ||
        (!settings && !negativeLogin)) {
      throw StateError('Auth audit blocked an unapproved request.');
    }
    if (negativeLogin && ++loginRequests > 1) {
      throw StateError('Auth audit allows one negative login attempt only.');
    }
    final response = await _inner
        .send(request)
        .timeout(const Duration(seconds: 20));
    if (negativeLogin) loginStatus = response.statusCode;
    return response;
  }

  @override
  void close() => _inner.close();
}

void liveAuthenticationCheck() {
  testWidgets(
    'LIVE Supabase: Android Auth settings and invalid login, no data writes',
    (tester) async {
      final config = AppConfig.fromEnvironment();
      config.validate();
      expect(config.demo, isFalse);
      final transport = SafeAuthProbeClient(Uri.parse(config.url).host);
      final client = sdk.SupabaseClient(
        config.url,
        config.publishableKey,
        httpClient: transport,
        authOptions: const sdk.AuthClientOptions(autoRefreshToken: false),
      );
      final container = ProviderContainer(
        overrides: [
          liveBackendProvider.overrideWithValue(true),
          supabaseClientProvider.overrideWithValue(client),
          // This test isolates authentication; browsing is tested separately.
          publicListingRepositoryProvider.overrideWithValue(
            MockMarketplaceRepository(),
          ),
        ],
      );
      addTearDown(() async {
        container.dispose();
        await client.dispose();
        transport.close();
      });
      final response = await transport.get(
        Uri.parse('${config.url}/auth/v1/settings'),
        headers: {'apikey': config.publishableKey},
      );
      expect(response.statusCode, 200);
      final settings = jsonDecode(response.body) as Map<String, dynamic>;
      expect((settings['external'] as Map)['email'], isTrue);
      // Only safe configuration flags are emitted; credentials/tokens are omitted.
      debugPrint(
        'LIVE_AUTH settings=200 email_enabled=true email_autoconfirm=${settings['mailer_autoconfirm']}',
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
      await tester.enterText(
        find.byKey(const ValueKey('auth-email')),
        'atlantiko-auth-audit@example.invalid',
      );
      await tester.enterText(
        find.byKey(const ValueKey('auth-password')),
        'UnusableAuditPassword123!',
      );
      await tapVisible(tester, find.byKey(const ValueKey('auth-submit')));
      for (var attempt = 0; attempt < 200; attempt++) {
        await tester.pump(const Duration(milliseconds: 100));
        if (!container.read(authProvider).busy) break;
      }
      expect(container.read(authProvider).busy, isFalse);
      // The real HTTP future can settle between frames on a physical device.
      // Render the resulting error state before inspecting the widget tree.
      await tester.pumpAndSettle();
      expect(transport.loginRequests, 1);
      expect(transport.loginStatus, 400);
      expect(find.text('Email or password is incorrect.'), findsOneWidget);
      expect(container.read(sessionProvider).signedIn, isFalse);
      expect(router.routeInformationProvider.value.uri.path, '/login');
      debugPrint(
        'LIVE_AUTH negative_login=400 signed_in=false safe_error_visible=true',
      );
      // Check actual route guards while backed by a real signed-out SDK client.
      for (final path in ['/create', '/my-ads', '/messages', '/favorites']) {
        router.go(path);
        await tester.pumpAndSettle();
        expect(router.routeInformationProvider.value.uri.path, '/login');
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
