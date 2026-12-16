import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:atlantiko/app/app.dart';

// Opt-in render export: flutter test test/demo_preview_test.dart --dart-define=CAPTURE_PREVIEWS=true
void main() {
  testWidgets('export real Flutter stakeholder previews', (tester) async {
    final root = Platform.environment['FLUTTER_ROOT']!;
    await tester.runAsync(() async {
      final fonts = FontLoader('Roboto');
      final bytes = await File(
        '$root/bin/cache/artifacts/material_fonts/roboto-regular.ttf',
      ).readAsBytes();
      fonts.addFont(Future.value(ByteData.sublistView(bytes)));
      await fonts.load();
      final icons = FontLoader('MaterialIcons');
      final iconBytes = await File(
        '$root/bin/cache/artifacts/material_fonts/materialicons-regular.otf',
      ).readAsBytes();
      icons.addFont(Future.value(ByteData.sublistView(iconBytes)));
      await icons.load();
    });
    final key = GlobalKey();
    await tester.binding.setSurfaceSize(const Size(430, 1000));
    appRouter.go('/home');
    await tester.pumpWidget(
      ProviderScope(
        child: RepaintBoundary(key: key, child: const AtlantikoApp()),
      ),
    );
    await tester.runAsync(() async {
      for (final asset in [
        'assets/branding/atlantiko.png',
        ...[
          'headphones',
          'chair',
          'camera',
          'barber',
          'mechanic',
          'home',
        ].map((name) => 'assets/photos/$name.jpg'),
      ]) {
        await precacheImage(
          AssetImage(asset),
          tester.element(find.byType(AtlantikoApp)),
        );
      }
    });
    for (final entry in {
      'home': '/home',
      'category-furniture': '/categories/furniture',
      'category-cars': '/categories/cars',
      'listing': '/listing/1',
      'request': '/request',
    }.entries) {
      appRouter.go(entry.value);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      if (entry.key == 'home') {
        expect(find.byKey(const ValueKey('home-search')), findsOneWidget);
      }
      await tester.runAsync(() async {
        final boundary =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await boundary.toImage(pixelRatio: 2);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        final file = File('docs/previews/flutter-${entry.key}.png');
        await file.parent.create(recursive: true);
        await file.writeAsBytes(bytes!.buffer.asUint8List());
        image.dispose();
      });
    }
    await tester.binding.setSurfaceSize(null);
  }, skip: !const bool.fromEnvironment('CAPTURE_PREVIEWS'));
}
