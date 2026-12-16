import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:atlantiko/app/app.dart';
import 'package:atlantiko/core/preferences.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final edit in [false, true]) {
    testWidgets('late remembered email respects user edits: $edit', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({
        'email': 'remembered@example.com',
        'remember': 'true',
      });
      final store = PreferencesStore();
      final container = ProviderContainer(
        overrides: [preferencesStoreProvider.overrideWithValue(store)],
      );
      addTearDown(container.dispose);
      appRouter.go('/login');
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const AtlantikoApp(),
        ),
      );
      await tester.pumpAndSettle();
      final field = find.byKey(const ValueKey('auth-email'));
      if (edit) await tester.enterText(field, 'typing@example.com');
      await store.attach(await SharedPreferences.getInstance());
      container.invalidate(preferencesProvider);
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextFormField>(field).controller!.text,
        edit ? 'typing@example.com' : 'remembered@example.com',
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }
  testWidgets('registration validates confirmation and terms then opens home', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(430, 1000));
    appRouter.go('/register');
    await tester.pumpWidget(const ProviderScope(child: AtlantikoApp()));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('auth-name')),
      'Alex Demo',
    );
    await tester.enterText(
      find.byKey(const ValueKey('auth-email')),
      'alex@example.com',
    );
    await tester.enterText(
      find.byKey(const ValueKey('auth-password')),
      'DemoPass123',
    );
    await tester.enterText(find.byKey(const ValueKey('auth-confirm')), 'wrong');
    await tester.ensureVisible(find.byKey(const ValueKey('auth-submit')));
    await tester.tap(find.byKey(const ValueKey('auth-submit')));
    await tester.pumpAndSettle();
    expect(find.text('Passwords do not match'), findsOneWidget);
    expect(find.text('Please accept the terms to continue'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('auth-confirm')),
      'DemoPass123',
    );
    await tester.ensureVisible(find.byType(Checkbox));
    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('auth-submit')));
    await tester.tap(find.byKey(const ValueKey('auth-submit')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('nav-0')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.binding.setSurfaceSize(null);
  });
}
