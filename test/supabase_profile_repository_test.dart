import 'dart:convert';
import 'package:atlantiko/core/app_failure.dart';
import 'package:atlantiko/features/account/supabase_profile_repository.dart';
import 'package:atlantiko/features/auth/supabase_auth_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sdk;

const userId = '90000000-0000-4000-8000-000000000001';
Map<String, dynamic> userJson() => {
  'id': userId,
  'aud': 'authenticated',
  'email': 'member@example.com',
  'app_metadata': {},
  'user_metadata': {'display_name': 'Member'},
  'created_at': '2026-01-01T00:00:00Z',
};
Map<String, dynamic> sessionJson() => {
  'access_token': 'test-token',
  'refresh_token': 'test-refresh',
  'token_type': 'bearer',
  'expires_in': 3600,
  'expires_at': DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600,
  'user': userJson(),
};
Map<String, dynamic> profileJson() => {
  'id': userId,
  'display_name': 'Saved Member',
  'area_id': 'gombe',
  'account_status': 'active',
};
http.Response jsonResponse(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);
sdk.SupabaseClient clientWith(
  Future<http.Response> Function(http.Request) handler,
) => sdk.SupabaseClient(
  'https://example.supabase.co',
  'sb_publishable_test',
  httpClient: MockClient((request) async {
    final response = await handler(request);
    return http.Response(
      response.body,
      response.statusCode,
      headers: response.headers,
      request: request,
    );
  }),
  authOptions: const sdk.AuthClientOptions(
    autoRefreshToken: false,
    authFlowType: sdk.AuthFlowType.implicit,
  ),
);

void main() {
  test(
    'profile access requires identity before sending a database request',
    () async {
      var calls = 0;
      final client = clientWith((_) async {
        calls++;
        return jsonResponse([]);
      });
      addTearDown(client.dispose);
      await expectLater(
        SupabaseProfileRepository(client).getOwn(),
        throwsA(isA<AppFailure>()),
      );
      expect(calls, 0);
    },
  );
  test(
    'profile insert uses current identity and only allowed fields',
    () async {
      final client = clientWith((request) async {
        expect(request.url.path, '/rest/v1/profiles');
        if (request.method == 'GET') {
          expect(request.url.queryParameters['id'], 'eq.$userId');
          return jsonResponse([]);
        }
        expect(request.method, 'POST');
        expect(jsonDecode(request.body), {
          'id': userId,
          'display_name': 'Saved Member',
          'area_id': 'gombe',
        });
        return jsonResponse(profileJson(), 201);
      });
      addTearDown(client.dispose);
      await client.auth.setInitialSession(jsonEncode(sessionJson()));
      final result = await SupabaseProfileRepository(
        client,
      ).saveOwn(displayName: ' Saved Member ', areaId: 'gombe');
      expect(result.id, userId);
      expect(result.displayName, 'Saved Member');
    },
  );
  test(
    'profile update never writes protected identity/status fields',
    () async {
      final client = clientWith((request) async {
        if (request.method == 'GET') {
          return jsonResponse([
            {'id': userId},
          ]);
        }
        expect(request.method, 'PATCH');
        expect(request.url.queryParameters['id'], 'eq.$userId');
        expect(jsonDecode(request.body), {
          'display_name': 'Saved Member',
          'area_id': 'gombe',
        });
        return jsonResponse(profileJson());
      });
      addTearDown(client.dispose);
      await client.auth.setInitialSession(jsonEncode(sessionJson()));
      expect(
        (await SupabaseProfileRepository(
          client,
        ).saveOwn(displayName: 'Saved Member', areaId: 'gombe')).areaId,
        'gombe',
      );
    },
  );
  test(
    'concurrent profile creation reads existing row rather than overwriting',
    () async {
      var reads = 0;
      final client = clientWith((request) async {
        if (request.method == 'POST') {
          return jsonResponse({
            'code': '23505',
            'message': 'duplicate key',
            'details': '',
            'hint': null,
          }, 409);
        }
        if (reads++ == 0) return jsonResponse([]);
        return jsonResponse(profileJson());
      });
      addTearDown(client.dispose);
      await client.auth.setInitialSession(jsonEncode(sessionJson()));
      expect(
        (await SupabaseProfileRepository(
          client,
        ).saveOwn(displayName: 'New name')).displayName,
        'Saved Member',
      );
    },
  );
  test('SDK-restored session is recognized and sign-out clears it', () async {
    final client = clientWith((request) async => http.Response('', 204));
    addTearDown(client.dispose);
    await client.auth.setInitialSession(jsonEncode(sessionJson()));
    final repository = SupabaseAuthRepository(
      client,
      redirectUrl: 'com.atlantiko.atlantiko://auth-callback/',
    );
    expect(repository.currentSession.userId, userId);
    await repository.signOut();
    expect(repository.currentSession.signedIn, isFalse);
  });
  test(
    'SDK recovery event selects password flow and update ends recovery session',
    () async {
      final client = clientWith(
        (request) async => request.url.path.endsWith('/logout')
            ? http.Response('', 204)
            : jsonResponse(userJson()),
      );
      addTearDown(client.dispose);
      final repository = SupabaseAuthRepository(
        client,
        redirectUrl: 'com.atlantiko.atlantiko://auth-callback/',
      );
      final recovery = repository.sessions.firstWhere(
        (session) => session.recovering,
      );
      String encoded(Object value) =>
          base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
      final token =
          '${encoded({'alg': 'HS256'})}.${encoded({'sub': userId, 'exp': DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600})}.test-signature';
      final callback = Uri.parse('com.atlantiko.atlantiko://auth-callback/')
          .replace(
            fragment: Uri(
              queryParameters: {
                'access_token': token,
                'refresh_token': 'test-refresh',
                'token_type': 'bearer',
                'expires_in': '3600',
                'type': 'recovery',
              },
            ).query,
          );
      await client.auth.getSessionFromUrl(callback);
      expect((await recovery).userId, userId);
      await repository.updatePassword('ChangedPassword123');
      expect(repository.currentSession.signedIn, isFalse);
    },
  );
}
