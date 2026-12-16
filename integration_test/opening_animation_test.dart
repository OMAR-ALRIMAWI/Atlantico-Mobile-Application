import 'dart:convert';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:atlantiko/core/bootstrap.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('opening visibly forms the logo before authentication', (
    tester,
  ) async {
    final boundaryKey = GlobalKey();
    final captures = <Map<String, String>>[];
    binding.reportData = {'captures': captures};
    await tester.pumpWidget(
      RepaintBoundary(key: boundaryKey, child: const PreferencesBootstrap()),
    );
    final intro = find.byKey(const ValueKey('opening-logo'));
    for (var i = 0; i < 400 && intro.evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(intro, findsOneWidget);
    for (
      var i = 0;
      i < 400 &&
          tester.widget<FadeTransition>(intro).opacity.status ==
              AnimationStatus.dismissed;
      i++
    ) {
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(
      tester.widget<FadeTransition>(intro).opacity.status,
      AnimationStatus.forward,
    );
    Future<void> capture(String name) async {
      final boundary =
          boundaryKey.currentContext!.findRenderObject()!
              as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 1.5);
      if (name == 'android-opening-reveal') {
        final rgba = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
        var orange = 0, turquoise = 0;
        for (var i = 0; i < rgba!.lengthInBytes; i += 64) {
          final r = rgba.getUint8(i),
              g = rgba.getUint8(i + 1),
              b = rgba.getUint8(i + 2);
          if (r > g + 35 && r > b + 35) orange++;
          if (g > r + 25 && b > r + 25) turquoise++;
        }
        expect(
          orange,
          greaterThan(40),
          reason:
              'The logo must actually be painted, not just have an active timer.',
        );
        expect(turquoise, greaterThan(40));
      }
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      captures.add({
        'name': name,
        'png': base64Encode(bytes!.buffer.asUint8List()),
      });
      image.dispose();
    }

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byKey(const ValueKey('auth-email')), findsNothing);
    await capture('android-opening-particles');
    final opacity = tester.widget<FadeTransition>(intro).opacity.value;
    expect(opacity, greaterThan(0));
    expect(opacity, lessThan(1));
    await capture('android-opening-reveal');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('auth-email')), findsOneWidget);
    await capture('android-opening-login');
    expect(tester.takeException(), isNull);
  });
}
