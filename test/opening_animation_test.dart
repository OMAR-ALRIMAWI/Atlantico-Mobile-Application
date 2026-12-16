import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:atlantiko/features/auth/splash_screen.dart';

class ControlledDisplayBinding extends AutomatedTestWidgetsFlutterBinding {
  late Completer<void> rasterized;
  @override
  Future<void> get waitUntilFirstFrameRasterized => rasterized.future;
}

void main() {
  final binding = ControlledDisplayBinding();
  const channel = MethodChannel('com.atlantiko/startup');
  late Completer<void> visible;
  setUp(() {
    binding.rasterized = Completer<void>();
    visible = Completer<void>();
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) {
      expect(call.method, 'waitUntilVisible');
      return visible.future;
    });
  });
  tearDown(
    () =>
        binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null),
  );

  Future<void> open(WidgetTester tester) async {
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => const WelcomeScreen()),
        GoRoute(
          path: '/login',
          builder: (_, _) => const Scaffold(body: Text('Login destination')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    expect(
      tester
          .widget<Scaffold>(find.byKey(const ValueKey('opening-screen')))
          .backgroundColor,
      Colors.white,
    );
  }

  Animation<double> logo(WidgetTester tester) => tester
      .widget<FadeTransition>(find.byKey(const ValueKey('opening-logo')))
      .opacity;

  Future<void> start(WidgetTester tester) async {
    // Allow real asset decoding without advancing the animation's fake clock.
    for (
      var i = 0;
      i < 100 && logo(tester).status == AnimationStatus.dismissed;
      i++
    ) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }
    expect(logo(tester).status, AnimationStatus.forward);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(logo(tester).value, greaterThan(0));
    expect(logo(tester).value, lessThan(1));
    expect(find.text('Login destination'), findsNothing);
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.text('Login destination'), findsOneWidget);
    expect(tester.takeException(), isNull);
  }

  testWidgets(
    'cold startup cannot consume the reveal behind the native splash',
    (tester) async {
      await open(tester);
      await tester.pump(const Duration(seconds: 6));
      expect(logo(tester).value, 0);
      expect(find.text('Login destination'), findsNothing);
      binding.rasterized.complete();
      await tester.pump(const Duration(seconds: 6));
      expect(logo(tester).value, 0);
      expect(find.text('Login destination'), findsNothing);
      visible.complete();
      await start(tester);
    },
  );

  testWidgets('ready surface shows the reveal then opens login within 700ms', (
    tester,
  ) async {
    binding.rasterized.complete();
    visible.complete();
    await open(tester);
    await start(tester);
  });
}
