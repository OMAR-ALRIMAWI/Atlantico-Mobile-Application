import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:atlantiko/features/marketplace/models.dart';
import 'package:atlantiko/features/marketplace/view_model.dart';

void main() {
  test('search, category and price filters combine and reset', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final vm = container.read(marketProvider.notifier);
    vm.search('plumbing');
    vm.filter(
      categoryId: 'services',
      subcategoryId: 'services-plumbing',
      price: 25,
    );
    expect(container.read(marketProvider).results.map((l) => l.id), ['1']);
    vm.filter(price: 10);
    expect(container.read(marketProvider).results, isEmpty);
    vm.resetFilters();
    expect(
      container.read(marketProvider).results.length,
      container.read(repositoryProvider).listings.length,
    );
  });
  test(
    'favorites toggle and local message/request mutations preserve listings',
    () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final vm = container.read(marketProvider.notifier);
      vm.favorite('1');
      expect(container.read(marketProvider).favorites, {'1'});
      vm.favorite('1');
      expect(container.read(marketProvider).favorites, isEmpty);
      vm.send('1', '  Hello  ');
      vm.send('1', ' ');
      expect(container.read(marketProvider).messages['1']!.last.text, 'Hello');
      vm.request(
        const ServiceRequest('Repair', 'Plumbing', 'Leaking tap', 'Gombe'),
      );
      expect(container.read(marketProvider).requests.single.area, 'Gombe');
      expect(
        container.read(marketProvider).listings.length,
        container.read(repositoryProvider).listings.length,
      );
    },
  );
}
