import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/retain_market_read.dart';
import '../auth/auth_providers.dart';
import '../auth/session_view_model.dart';
import '../marketplace/marketplace_repository.dart';
import '../marketplace/models.dart';
import '../marketplace/view_model.dart';
import 'category_catalog.dart';
import 'listing_filters.dart';

final categoryFiltersProvider =
    NotifierProvider.family<CategoryResultsViewModel, ListingFilters, String>(
      CategoryResultsViewModel.new,
    );

// Category browsing owns its reads; global search must never replace this data.
// Keep an unfiltered category sample for the existing filter-sheet price range.
final categorySourceProvider = FutureProvider.family<List<Listing>, String>((
  ref,
  id,
) async {
  CategoryCatalog.require(id);
  ref.watch(sessionProvider.select((session) => session.userId));
  final repository = ref.watch(publicListingRepositoryProvider);
  final area = await ref.watch(selectedNeighborhoodProvider.future);
  if (!ref.mounted) return const [];
  final result = await repository.search(
    ListingSearchRequest(categoryId: id, areaId: area?.id),
  );
  return result;
}, retry: retryMarketRead);

final categoryQueryProvider = FutureProvider.autoDispose
    .family<List<Listing>, String>((ref, id) async {
      final filters = ref.watch(categoryFiltersProvider(id));
      final areaFuture = ref.watch(selectedNeighborhoodProvider.future);
      ref.watch(sessionProvider.select((session) => session.userId));
      final priceFiltered =
          filters.minimumPrice > 0 || filters.maximumPrice.isFinite;
      if (filters.query.trim().isEmpty &&
          filters.subcategoryId == CategoryCatalog.all &&
          !priceFiltered &&
          !filters.verifiedOnly &&
          filters.condition == CategoryCatalog.all) {
        return ref.watch(categorySourceProvider(id).future);
      }
      final repository = ref.watch(publicListingRepositoryProvider);
      final area = await areaFuture;
      if (filters.query.trim().isNotEmpty) {
        // Debounce typing; a superseded provider cannot issue a stale request.
        await Future<void>.delayed(const Duration(milliseconds: 300));
        if (!ref.mounted) return const [];
      }
      if (!ref.mounted) return const [];
      final result = await repository.search(
        ListingSearchRequest(
          categoryId: id,
          areaId: area?.id,
          subcategoryId: filters.subcategoryId == CategoryCatalog.all
              ? null
              : filters.subcategoryId,
          query: filters.query,
          currencyCode: priceFiltered ? 'USD' : null,
          minimumPrice: priceFiltered ? filters.minimumPrice : null,
          maximumPrice: filters.maximumPrice.isFinite
              ? filters.maximumPrice
              : null,
          conditionCode: filters.condition == CategoryCatalog.all
              ? null
              : filters.condition.toLowerCase().replaceAll(' ', '_'),
          verifiedOnly: filters.verifiedOnly ? true : null,
        ),
      );
      if (ref.mounted) retainMarketRead(ref);
      return result;
    }, retry: retryMarketRead);

final categoryResultsProvider = Provider.autoDispose
    .family<List<Listing>, String>((ref, id) {
      if (ref.watch(liveBackendProvider)) {
        final result = ref.watch(categoryQueryProvider(id));
        return result.isReloading ? const [] : result.value ?? const [];
      }
      return ref
          .watch(categoryFiltersProvider(id))
          .apply(
            ref.watch(marketProvider.select((state) => state.visibleListings)),
          );
    });

class CategoryResultsViewModel extends Notifier<ListingFilters> {
  CategoryResultsViewModel(this.categoryId);
  final String categoryId;
  @override
  ListingFilters build() {
    CategoryCatalog.require(categoryId);
    return ListingFilters(categoryId: categoryId);
  }

  void search(String value) => state = state.copyWith(query: value);
  void subcategory(String value) {
    final category = CategoryCatalog.require(categoryId);
    if (value != CategoryCatalog.all &&
        category.findSubcategory(value) == null) {
      throw ArgumentError.value(value, 'subcategoryId');
    }
    state = state.copyWith(
      subcategoryId: value,
      condition: category.conditionApplies(value)
          ? state.condition
          : CategoryCatalog.all,
    );
  }

  void apply(ListingFilters filters) {
    if (filters.categoryId != categoryId ||
        filters.minimumPrice < 0 ||
        !filters.minimumPrice.isFinite ||
        filters.maximumPrice < filters.minimumPrice ||
        filters.maximumPrice.isNaN) {
      throw ArgumentError('Invalid category or price range');
    }
    if (filters.subcategoryId != CategoryCatalog.all &&
        !CategoryCatalog.contains(categoryId, filters.subcategoryId)) {
      throw ArgumentError('Invalid subcategory');
    }
    if (filters.condition != CategoryCatalog.all &&
        !CategoryCatalog.itemConditions.contains(filters.condition)) {
      throw ArgumentError('Invalid condition');
    }
    state = filters.copyWith(
      condition:
          CategoryCatalog.require(
            categoryId,
          ).conditionApplies(filters.subcategoryId)
          ? filters.condition
          : CategoryCatalog.all,
    );
  }

  void reset() => state = ListingFilters(categoryId: categoryId);
}
