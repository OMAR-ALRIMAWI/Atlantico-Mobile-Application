import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:atlantiko/core/preferences.dart';

import 'package:atlantiko/app/app.dart';
import 'package:atlantiko/core/bootstrap.dart';
import 'package:atlantiko/core/localization.dart';
import 'package:atlantiko/core/translations.dart';
import 'package:atlantiko/features/categories/category_catalog.dart';

void main() {
  test('appearance persists in the scoped store used by the live app', () async {
    SharedPreferences.setMockInitialValues({});
    final disk = await SharedPreferences.getInstance();
    final parent = ProviderContainer();
    addTearDown(parent.dispose);
    // Production has an outer live-backend scope and an inner preferences scope.
    for (final mode in ThemeMode.values) {
      final scope = ProviderContainer(
        parent: parent,
        overrides: [
          preferencesStoreProvider.overrideWithValue(PreferencesStore(disk)),
        ],
      );
      await scope.read(preferencesProvider.notifier).theme(mode);
      scope.dispose();
      final reopened = ProviderContainer(
        parent: parent,
        overrides: [
          preferencesStoreProvider.overrideWithValue(PreferencesStore(disk)),
        ],
      );
      expect(reopened.read(preferencesProvider).themeMode, mode);
      reopened.dispose();
    }
  });
  test(
    'the marketplace taxonomy has translations in all three additional languages',
    () {
      for (final category in CategoryCatalog.categories) {
        expect(appTranslations, contains(category.name));
        for (final subcategory in category.subcategories) {
          expect(appTranslations, contains(subcategory.name));
        }
      }
    },
  );

  testWidgets('settings apply and persist each supported locale', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const PreferencesBootstrap());
    appRouter.go('/settings');
    await tester.pumpAndSettle();

    final selector = find.byType(DropdownButtonFormField<AppLanguage>);
    final expectations = [
      (AppLanguage.french, 'Paramètres'),
      (AppLanguage.lingala, 'Bibongiseli'),
      (AppLanguage.swahili, 'Mipangilio'),
      (AppLanguage.english, 'Settings'),
      (AppLanguage.french, 'Paramètres'),
    ];
    final preferences = await SharedPreferences.getInstance();
    for (final (language, settingsTitle) in expectations) {
      await tester.ensureVisible(selector);
      await tester.tap(selector);
      await tester.pumpAndSettle();
      await tester.tap(find.text(language.nativeName).last);
      await tester.pumpAndSettle();
      expect(find.text(settingsTitle), findsOneWidget);
      expect(preferences.getString('language'), language.code);
      expect(tester.takeException(), isNull);
    }

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(const PreferencesBootstrap());
    appRouter.go('/settings');
    await tester.pumpAndSettle();
    expect(find.text('Paramètres'), findsOneWidget);

    appRouter.go('/listing/1');
    await tester.pumpAndSettle();
    expect(find.text('A reliable fix, right at home'), findsWidgets);
    final details = find.text('À propos de cette annonce');
    await tester.scrollUntilVisible(
      details,
      200,
      scrollable: find.byType(Scrollable).hitTestable().first,
    );
    expect(details, findsOneWidget);

    appRouter.go('/login');
    await tester.pumpAndSettle();
    final submit = find.byKey(const ValueKey('auth-submit'));
    await tester.scrollUntilVisible(
      submit,
      150,
      scrollable: find.byType(Scrollable).hitTestable().first,
    );
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.text('Saisissez une adresse e-mail valide'), findsOneWidget);
  });
}
