import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:atlantiko/core/bootstrap.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('startup and main navigation remain responsive', (tester) async {
    final timings = <FrameTiming>[];
    void collect(List<FrameTiming> frames) => timings.addAll(frames);
    SchedulerBinding.instance.addTimingsCallback(collect);
    addTearDown(() => SchedulerBinding.instance.removeTimingsCallback(collect));
    final clock = Stopwatch()..start();
    await tester.pumpWidget(const PreferencesBootstrap());
    final splash = find.byKey(const ValueKey('opening-screen'));
    expect(
      tester.widget<Scaffold>(splash).backgroundColor,
      const Color(0xFF242424),
    );
    expect(
      tester
          .widget<FadeTransition>(find.byKey(const ValueKey('opening-logo')))
          .opacity
          .value,
      0,
    );
    for (
      var i = 0;
      i < 400 && find.byKey(const ValueKey('auth-email')).evaluate().isEmpty;
      i++
    ) {
      await tester.pump(const Duration(milliseconds: 25));
    }
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('auth-email')), findsOneWidget);
    final loginReadyMs = clock.elapsedMilliseconds;
    await tester.ensureVisible(find.text('Explore as a guest'));
    await tester.tap(find.text('Explore as a guest'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('nav-0')), findsOneWidget);
    await tester.drag(
      find.byType(CustomScrollView).first,
      const Offset(0, -650),
    );
    await tester.pumpAndSettle();
    for (final index in [1, 3, 4, 0]) {
      await tester.tap(find.byKey(ValueKey('nav-$index')));
      await tester.pumpAndSettle();
    }
    expect(tester.takeException(), isNull);
    binding.reportData = {
      'flutter_bootstrap_to_login_ms': loginReadyMs,
      'note':
          'Profile mode. Starts at pumpWidget; excludes OS/process/engine startup. Frame samples cover launch and guest navigation.',
      'frame_count': timings.length,
      'build_ms': timings
          .map((frame) => frame.buildDuration.inMicroseconds / 1000)
          .toList(),
      'raster_ms': timings
          .map((frame) => frame.rasterDuration.inMicroseconds / 1000)
          .toList(),
    };
  });
}
