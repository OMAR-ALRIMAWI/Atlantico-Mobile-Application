import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import '../test/support/frontend_checks.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('profile navigation latency with controlled repositories', (
    tester,
  ) async {
    expect(kProfileMode, isTrue);
    final repository = AuditListings();
    final app = await mountFrontend(tester, listings: repository);
    for (final path in [
      '/categories/cars',
      '/home',
      '/categories/cars',
      '/home',
      '/messages',
      '/my-ads',
      '/profile',
      '/home',
      '/messages',
      '/my-ads',
      '/profile',
      '/home',
    ]) {
      final before = repository.requests.length;
      final watch = Stopwatch()..start();
      app.router.go(path);
      await tester.pumpAndSettle();
      watch.stop();
      debugPrint(
        'NAV_MEASURE ${jsonEncode({'path': path, 'milliseconds': watch.elapsedMicroseconds / 1000, 'repository_requests': repository.requests.length - before, 'profile_mode': kProfileMode, 'source': 'controlled repository, excludes hosted network'})}',
      );
    }
  });
}
