import 'dart:convert';
import 'dart:io';
import 'package:atlantiko/core/app_config.dart';
import 'package:atlantiko/core/app_failure.dart';
import 'package:atlantiko/features/auth/auth_callback.dart';
import 'package:atlantiko/features/auth/supabase_auth_repository.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:integration_test/integration_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sdk;

class Probe extends http.BaseClient {
  Probe(this.host);
  final String host;
  final inner = http.Client();
  int recoveries = 0;
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final path = request.url.path;
    if (request.url.scheme != 'https' ||
        request.url.host != host ||
        !((path == '/auth/v1/settings' && request.method == 'GET') ||
            (path == '/auth/v1/recover' &&
                request.method == 'POST' &&
                ++recoveries == 1))) {
      throw StateError('Unexpected probe request');
    }
    try {
      final response = await inner
          .send(request)
          .timeout(const Duration(seconds: 25));
      final bytes = await response.stream.toBytes();
      String? code;
      String? category;
      if (response.statusCode >= 400) {
        try {
          final body = jsonDecode(utf8.decode(bytes)) as Map;
          final candidate = body['error_code'] ?? body['code'];
          if (candidate is String &&
              RegExp(r'^[a-z_]{1,64}$').hasMatch(candidate)) {
            code = candidate;
          }
          final message = (body['msg'] ?? body['message'] ?? '')
              .toString()
              .toLowerCase();
          if (message.contains('authorized') && message.contains('email')) {
            category = 'recipient_restricted';
          } else if (message.contains('rate limit')) {
            category = 'rate_limit';
          } else if (message.contains('sending') || message.contains('smtp')) {
            category = 'email_delivery';
          }
        } catch (_) {}
      }
      debugPrint(
        'RESET_QA path=$path http=${response.statusCode} code=$code category=$category',
      );
      return http.StreamedResponse(
        Stream.value(bytes),
        response.statusCode,
        request: request,
        headers: response.headers,
      );
    } catch (error) {
      debugPrint('RESET_QA path=$path transport=${error.runtimeType}');
      rethrow;
    }
  }

  @override
  void close() => inner.close();
}

void main() {
  const testEmail = String.fromEnvironment('QA_RESET_EMAIL');
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'Samsung password recovery transport diagnosis',
    (tester) async {
      await tester.runAsync(() async {
        final config = AppConfig.fromEnvironment()..validate();
        final uri = Uri.parse(config.url);
        final addresses = await InternetAddress.lookup(
          uri.host,
        ).timeout(const Duration(seconds: 10));
        debugPrint('RESET_QA dns=${addresses.isNotEmpty}');
        for (final type in [
          InternetAddressType.IPv4,
          InternetAddressType.IPv6,
        ]) {
          final candidates = addresses.where((address) => address.type == type);
          if (candidates.isEmpty) continue;
          try {
            final socket = await Socket.connect(
              candidates.first,
              443,
              timeout: const Duration(seconds: 6),
            );
            debugPrint('RESET_QA tcp_${type.name}=ok');
            try {
              final secure = await SecureSocket.secure(
                socket,
                host: uri.host,
              ).timeout(const Duration(seconds: 6));
              debugPrint('RESET_QA tls_${type.name}=ok');
              secure.destroy();
            } finally {
              socket.destroy();
            }
          } catch (error) {
            debugPrint('RESET_QA route_${type.name}=${error.runtimeType}');
          }
        }
        final probe = Probe(uri.host);
        await sdk.Supabase.initialize(
          url: config.url,
          publishableKey: config.publishableKey,
          debug: false,
          httpClient: probe,
          authOptions: const sdk.FlutterAuthClientOptions(
            detectSessionInUri: false,
            persistSession: false,
          ),
        );
        try {
          try {
            final response = await probe.get(
              uri.resolve('/auth/v1/settings'),
              headers: {'apikey': config.publishableKey},
            );
            if (response.statusCode == 200) {
              final settings = jsonDecode(response.body) as Map;
              debugPrint(
                'RESET_QA email_enabled=${(settings['external'] as Map)['email'] == true}',
              );
            }
          } catch (_) {}
          try {
            await SupabaseAuthRepository(
              sdk.Supabase.instance.client,
              redirectUrl: nativeAuthCallback,
            ).reset(testEmail);
            debugPrint('RESET_QA result=request_accepted');
          } on AppFailure catch (failure) {
            debugPrint('RESET_QA app_category=${failure.kind.name}');
            fail('Reset was not accepted. See sanitized RESET_QA results.');
          }
        } finally {
          await sdk.Supabase.instance.dispose();
          probe.close();
        }
      });
    },
    skip: testEmail.isEmpty,
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
