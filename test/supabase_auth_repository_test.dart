import 'dart:async';
import 'dart:convert';
import 'package:atlantiko/core/app_failure.dart';
import 'package:atlantiko/features/auth/auth_session.dart';
import 'package:atlantiko/features/auth/recovery_http_client.dart';
import 'package:atlantiko/features/auth/supabase_auth_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sdk;

class _StreamingTransport extends http.BaseClient {
  _StreamingTransport(this.handler);

  final Future<http.StreamedResponse> Function(http.BaseRequest) handler;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) =>
      handler(request);
}

void main() {
  test(
    'a stalled marketplace search aborts and a fresh request can succeed',
    () async {
      final url = Uri.parse('https://example.supabase.co');
      final body = StreamController<List<int>>();
      var calls = 0;
      final client = RecoveryHttpClient(
        _StreamingTransport((request) async {
          if (++calls == 1) {
            final bounded = request as http.AbortableRequest;
            unawaited(bounded.abortTrigger!.then((_) => body.close()));
            return http.StreamedResponse(body.stream, 200);
          }
          return http.StreamedResponse(Stream.value([91, 93]), 200);
        }),
        projectUrl: url,
        readDeadline: const Duration(milliseconds: 30),
      );
      addTearDown(client.close);
      final search = url.resolve('/rest/v1/rpc/search_listings');
      await expectLater(client.post(search), throwsA(isA<TimeoutException>()));
      expect(calls, 1);
      expect((await client.post(search)).body, '[]');
    },
  );
  test('recovery deadline aborts a stalled response without retries', () async {
    final url = Uri.parse('https://example.supabase.co');
    final body = StreamController<List<int>>();
    final aborted = Completer<void>();
    final requests = <http.BaseRequest>[];
    final transport = RecoveryHttpClient(
      _StreamingTransport((request) async {
        requests.add(request);
        final abortable = request as http.AbortableRequest;
        unawaited(
          abortable.abortTrigger!.then((_) {
            aborted.complete();
            unawaited(body.close());
          }),
        );
        return http.StreamedResponse(body.stream, 200);
      }),
      projectUrl: url,
      deadline: const Duration(milliseconds: 30),
    );
    final client = sdk.SupabaseClient(
      url.toString(),
      'sb_publishable_test',
      httpClient: transport,
      authOptions: const sdk.AuthClientOptions(
        autoRefreshToken: false,
        authFlowType: sdk.AuthFlowType.implicit,
      ),
    );
    addTearDown(transport.close);
    addTearDown(client.dispose);
    final repository = SupabaseAuthRepository(
      client,
      redirectUrl: 'app://auth/',
    );
    await expectLater(
      repository.reset('qa@example.invalid'),
      throwsA(
        isA<AppFailure>().having(
          (error) => error.message,
          'message',
          contains('could not confirm the reset request'),
        ),
      ),
    );
    expect(requests, hasLength(1));
    expect(requests.single.url.path, '/auth/v1/recover');
    expect(requests.single, isA<http.AbortableRequest>());
    await aborted.future.timeout(const Duration(seconds: 1));
  });

  sdk.SupabaseClient clientWith(
    Future<http.Response> Function(http.Request) handler,
  ) => sdk.SupabaseClient(
    'https://example.supabase.co',
    'sb_publishable_test',
    httpClient: MockClient(handler),
    authOptions: const sdk.AuthClientOptions(
      autoRefreshToken: false,
      authFlowType: sdk.AuthFlowType.implicit,
    ),
  );
  for (final entry in {
    'email_not_confirmed': 'Confirm your email before signing in.',
    'over_email_send_rate_limit':
        'Too many attempts. Please wait and try again.',
    'over_request_rate_limit': 'Too many attempts. Please wait and try again.',
    'weak_password': 'Choose a stronger password.',
    'same_password': 'Choose a different password.',
    'unknown_internal_error':
        'Could not complete authentication. Please try again.',
  }.entries) {
    test(
      'SDK ${entry.key} has a safe message and no signed-in session',
      () async {
        final client = clientWith(
          (_) async => http.Response(
            jsonEncode({
              'error_code': entry.key,
              'msg': 'Private internal server detail',
            }),
            400,
            headers: {'content-type': 'application/json'},
          ),
        );
        addTearDown(client.dispose);
        final repository = SupabaseAuthRepository(
          client,
          redirectUrl: 'com.atlantiko.atlantiko://auth-callback/',
        );
        await expectLater(
          repository.signIn('qa@example.invalid', 'QaFakePassword123!'),
          throwsA(
            isA<AppFailure>().having(
              (error) => error.message,
              'safe message',
              entry.value,
            ),
          ),
        );
        expect(repository.currentSession.signedIn, isFalse);
      },
    );
  }
  test('transport failure has a safe retryable message', () async {
    final client = clientWith(
      (_) async => throw http.ClientException('Private socket details'),
    );
    addTearDown(client.dispose);
    final repository = SupabaseAuthRepository(
      client,
      redirectUrl: 'com.atlantiko.atlantiko://auth-callback/',
    );
    await expectLater(
      repository.signIn('qa@example.invalid', 'QaFakePassword123!'),
      throwsA(
        isA<AppFailure>()
            .having((error) => error.kind, 'kind', FailureKind.network)
            .having(
              (error) => error.message,
              'message',
              'Could not connect. Check your connection and try again.',
            ),
      ),
    );
    expect(repository.currentSession.signedIn, isFalse);
  });
  test(
    'Auth service outage is retryable and does not expose server details',
    () async {
      final client = clientWith(
        (_) async => http.Response('Private server details', 503),
      );
      addTearDown(client.dispose);
      final repository = SupabaseAuthRepository(
        client,
        redirectUrl: 'com.atlantiko.atlantiko://auth-callback/',
      );
      await expectLater(
        repository.signIn('qa@example.invalid', 'QaFakePassword123!'),
        throwsA(
          isA<AppFailure>()
              .having((error) => error.kind, 'kind', FailureKind.unavailable)
              .having(
                (error) => error.message,
                'safe message',
                'Authentication service is temporarily unavailable. Please try again.',
              ),
        ),
      );
      expect(repository.currentSession.signedIn, isFalse);
    },
  );
  test('reset transport failure never reports success', () async {
    final client = clientWith(
      (_) async => throw http.ClientException('Private network details'),
    );
    addTearDown(client.dispose);
    final repository = SupabaseAuthRepository(
      client,
      redirectUrl: 'com.atlantiko.atlantiko://auth-callback/',
    );
    await expectLater(
      repository.reset('qa@example.invalid'),
      throwsA(
        isA<AppFailure>().having(
          (error) => error.kind,
          'kind',
          FailureKind.network,
        ),
      ),
    );
  });
  for (final (status, code, message) in [
    (
      429,
      'over_email_send_rate_limit',
      'Too many reset requests. Wait before requesting another email.',
    ),
    (
      403,
      'email_address_not_authorized',
      'Email delivery is restricted. Contact support for help resetting your password.',
    ),
    (
      503,
      'unexpected_failure',
      'Password reset is temporarily unavailable. Try again later.',
    ),
  ]) {
    test('reset HTTP $status gives a safe service message', () async {
      final client = clientWith(
        (_) async => http.Response(
          jsonEncode({'error_code': code, 'msg': 'Private provider detail'}),
          status,
          headers: {'content-type': 'application/json'},
        ),
      );
      addTearDown(client.dispose);
      await expectLater(
        SupabaseAuthRepository(
          client,
          redirectUrl: 'com.atlantiko.atlantiko://auth-callback/',
        ).reset('qa@example.invalid'),
        throwsA(
          isA<AppFailure>()
              .having(
                (failure) => failure.kind,
                'kind',
                FailureKind.unavailable,
              )
              .having((failure) => failure.message, 'message', message),
        ),
      );
    });
  }
  test(
    'signup without session returns confirmationRequired and sends name/redirect',
    () async {
      final client = clientWith((request) async {
        expect(request.url.path, '/auth/v1/signup');
        expect(
          request.url.queryParameters['redirect_to'],
          'com.atlantiko.atlantiko://auth-callback/',
        );
        expect(jsonDecode(request.body)['data']['display_name'], 'New Member');
        return http.Response(
          jsonEncode({
            'id': 'member-id',
            'aud': 'authenticated',
            'created_at': DateTime.now().toUtc().toIso8601String(),
            'email': 'member@example.com',
            'app_metadata': {},
            'user_metadata': {},
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      addTearDown(client.dispose);
      final repository = SupabaseAuthRepository(
        client,
        redirectUrl: 'com.atlantiko.atlantiko://auth-callback/',
      );
      expect(
        await repository.register(
          'member@example.com',
          'Password123',
          'New Member',
        ),
        RegistrationResult.confirmationRequired,
      );
      expect(repository.currentSession.signedIn, isFalse);
    },
  );
  test('invalid credentials become a safe application failure', () async {
    final client = clientWith(
      (_) async => http.Response(
        jsonEncode({
          'error_code': 'invalid_credentials',
          'msg': 'Invalid login credentials',
        }),
        400,
        headers: {'content-type': 'application/json'},
      ),
    );
    addTearDown(client.dispose);
    final repository = SupabaseAuthRepository(
      client,
      redirectUrl: 'com.atlantiko.atlantiko://auth-callback/',
    );
    await expectLater(
      repository.signIn('member@example.com', 'Password123'),
      throwsA(
        isA<AppFailure>().having(
          (e) => e.message,
          'message',
          'Email or password is incorrect.',
        ),
      ),
    );
    expect(repository.currentSession.signedIn, isFalse);
  });
}
