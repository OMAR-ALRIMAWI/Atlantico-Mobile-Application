import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:atlantiko/features/home/home_screen.dart';
import 'package:atlantiko/features/chat/chat_screens.dart';
import 'package:atlantiko/core/theme.dart';
import 'package:atlantiko/features/marketplace/view_model.dart';

class EmptyMarketViewModel extends MarketViewModel {
  @override
  MarketState build() => const MarketState(listings: []);
}

void main() {
  for (final dark in [false, true]) {
    testWidgets(
      'empty home shows category fallback in ${dark ? 'dark' : 'light'} mode',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [marketProvider.overrideWith(EmptyMarketViewModel.new)],
            child: MaterialApp(
              theme: appTheme(dark),
              home: const Scaffold(body: HomeScreen()),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Browse categories'),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(find.byIcon(Icons.directions_car_rounded), findsWidgets);
        final fallbacks = tester
            .widgetList<Icon>(find.byIcon(Icons.directions_car_rounded))
            .where((icon) => icon.size == 60);
        expect(fallbacks, hasLength(1));
        expect(find.text('Featured finds'), findsNothing);
        await tester.scrollUntilVisible(
          find.text('No public listings yet'),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets('home renders without overflow at small and large phone widths', (
    tester,
  ) async {
    final originalError = FlutterError.onError;
    FlutterError.onError = (details) {
      debugPrint(details.toString());
      originalError?.call(details);
    };
    for (final width in [320.0, 430.0]) {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.binding.setSurfaceSize(Size(width, 844));
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: appTheme(false),
            home: const Scaffold(body: HomeScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final shortcutRow = find.byKey(const ValueKey('home-category-row'));
      expect(shortcutRow, findsOneWidget);
      expect(
        tester.widget<ListView>(shortcutRow).scrollDirection,
        Axis.horizontal,
      );
      await tester.scrollUntilVisible(
        find.text('Browse categories'),
        350,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Browse categories'), findsOneWidget);
      final error = tester.takeException();
      expect(error, isNull, reason: error.toString());
    }
    await tester.binding.setSurfaceSize(null);
    FlutterError.onError = originalError;
  });
  testWidgets('chat sends a local message', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: ChatScreen(id: '1')),
      ),
    );
    await tester.enterText(find.byType(TextField), 'Can you repair my tap?');
    await tester.tap(find.byTooltip('Send message'));
    await tester.pumpAndSettle();
    expect(find.text('Can you repair my tap?'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
