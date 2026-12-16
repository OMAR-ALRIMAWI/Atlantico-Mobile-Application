import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:atlantiko/core/preferences.dart';
import 'package:atlantiko/features/listings/listing_draft.dart';
import 'package:atlantiko/features/marketplace/view_model.dart';
import 'package:atlantiko/features/marketplace/models.dart';

void main() {
  test(
    'settings changed before preferences load are saved during hydration',
    () async {
      SharedPreferences.setMockInitialValues({'theme': 'light'});
      final store = PreferencesStore();
      final container = ProviderContainer(
        overrides: [preferencesStoreProvider.overrideWithValue(store)],
      );
      addTearDown(container.dispose);
      await container.read(preferencesProvider.notifier).theme(ThemeMode.dark);
      await container
          .read(preferencesProvider.notifier)
          .remember(true, 'early@example.com');
      final prefs = await SharedPreferences.getInstance();
      await store.attach(prefs);
      container.invalidate(preferencesProvider);
      expect(container.read(preferencesProvider).themeMode, ThemeMode.dark);
      expect(
        container.read(preferencesProvider).rememberEmail,
        'early@example.com',
      );
      expect(prefs.getString('theme'), 'dark');
      expect(prefs.getString('email'), 'early@example.com');
    },
  );
  test('theme and remembered email survive a new provider container', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final first = ProviderContainer(
      overrides: [
        preferencesStoreProvider.overrideWithValue(PreferencesStore(prefs)),
      ],
    );
    await first.read(preferencesProvider.notifier).theme(ThemeMode.dark);
    await first
        .read(preferencesProvider.notifier)
        .remember(true, 'demo@example.com');
    first.dispose();
    final second = ProviderContainer(
      overrides: [
        preferencesStoreProvider.overrideWithValue(PreferencesStore(prefs)),
      ],
    );
    addTearDown(second.dispose);
    expect(second.read(preferencesProvider).themeMode, ThemeMode.dark);
    expect(second.read(preferencesProvider).rememberEmail, 'demo@example.com');
    await second.read(preferencesProvider.notifier).theme(ThemeMode.system);
    expect(prefs.getString('theme'), 'system');
  });
  test(
    'wizard validates each stage and publishes or edits without duplicates',
    () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final vm = container.read(listingDraftProvider.notifier);
      expect(vm.next(), isFalse);
      vm.sample();
      expect(vm.next(), isTrue);
      expect(vm.next(), isTrue);
      vm.update(title: 'Camera', description: 'Too short');
      expect(vm.next(), isFalse);
      vm.update(
        description: 'Excellent condition camera, available for collection.',
      );
      expect(vm.next(), isTrue);
      vm.update(price: 'NaN');
      expect(vm.next(), isFalse);
      vm.update(price: '450');
      expect(vm.next(), isTrue);
      vm.publish();
      var ads = container
          .read(marketProvider)
          .listings
          .where((l) => l.id.startsWith('local-'));
      expect(ads.length, 1);
      expect(ads.single.photos.length, 1);
      expect(
        container
            .read(marketProvider)
            .results
            .any((l) => l.id == ads.single.id),
        isTrue,
      );
      vm.start(ads.single);
      vm.update(title: 'Updated camera');
      vm.publish();
      ads = container
          .read(marketProvider)
          .listings
          .where((l) => l.id.startsWith('local-'));
      expect(ads.length, 1);
      expect(ads.single.title, 'Updated camera');
      container
          .read(marketProvider.notifier)
          .setStatus(ads.single.id, ListingStatus.sold);
      expect(
        container.read(marketProvider).listings.first.status,
        ListingStatus.sold,
      );
    },
  );
}
