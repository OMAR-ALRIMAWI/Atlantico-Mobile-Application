import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/widgets.dart';
import '../../core/swipe_back_page.dart';
import '../../core/app_failure.dart';
import '../auth/auth_providers.dart';
import '../marketplace/view_model.dart';
import '../marketplace/models.dart';
import 'category_catalog.dart';
import 'category_filters_sheet.dart';
import 'category_view_model.dart';
import '../../core/localization.dart';

class CategoryListingsScreen extends ConsumerStatefulWidget {
  const CategoryListingsScreen({
    super.key,
    required this.categoryId,
    this.initialSubcategoryId,
  });
  final String categoryId;
  final String? initialSubcategoryId;
  @override
  ConsumerState<CategoryListingsScreen> createState() =>
      _CategoryListingsScreenState();
}

class _CategoryListingsScreenState
    extends ConsumerState<CategoryListingsScreen> {
  late final TextEditingController query;
  bool applyingInitialSubcategory = false;
  @override
  void initState() {
    super.initState();
    final category = CategoryCatalog.find(widget.categoryId);
    query = TextEditingController(
      text: category == null
          ? ''
          : ref.read(categoryFiltersProvider(widget.categoryId)).query,
    );
    if (category != null &&
        widget.initialSubcategoryId != null &&
        ref.read(categoryFiltersProvider(widget.categoryId)).subcategoryId !=
            widget.initialSubcategoryId &&
        category.findSubcategory(widget.initialSubcategoryId!) != null) {
      applyingInitialSubcategory = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          ref
              .read(categoryFiltersProvider(widget.categoryId).notifier)
              .subcategory(widget.initialSubcategoryId!);
          setState(() => applyingInitialSubcategory = false);
        }
      });
    }
  }

  @override
  void dispose() {
    query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final category = CategoryCatalog.find(widget.categoryId);
    if (category == null) {
      return Scaffold(
        appBar: AppBar(title: const UiText('Category unavailable')),
        body: const EmptyState(
          Icons.category_outlined,
          'Category not found',
          'Choose a category from Home.',
        ),
      );
    }
    final filters = ref.watch(categoryFiltersProvider(category.id));
    final results = applyingInitialSubcategory
        ? const <Listing>[]
        : ref.watch(categoryResultsProvider(category.id));
    final live = ref.watch(liveBackendProvider);
    final load = live && applyingInitialSubcategory
        ? const AsyncLoading<List<Listing>>()
        : live
        ? ref.watch(categoryQueryProvider(category.id))
        : AsyncData(results);
    final vm = ref.read(categoryFiltersProvider(category.id).notifier);
    void reset() {
      query.clear();
      vm.reset();
    }

    return Scaffold(
      appBar: AppBar(
        actions: [
          if (live)
            IconButton(
              tooltip: context.tr('Refresh listings'),
              onPressed: () {
                ref.invalidate(categorySourceProvider(category.id));
                ref.invalidate(categoryQueryProvider(category.id));
              },
              icon: const Icon(Icons.refresh),
            ),
        ],
        leading: BackButton(
          onPressed: () =>
              context.canPop() ? context.pop() : context.go('/home'),
        ),
        title: Text(
          context.tr(
            '{category} Listings',
            values: {'category': context.tr(category.name)},
          ),
          key: ValueKey('category-title-${category.id}'),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.titleMedium,
        ),
      ),
      body: PageBody(
        key: PageStorageKey('category-${category.id}'),
        children: [
          SwipeBackExclusion(
            child: TextField(
              key: const ValueKey('category-search'),
              controller: query,
              onChanged: vm.search,
              decoration: InputDecoration(
                hintText: context.tr('Search this category'),
                prefixIcon: const Icon(Icons.search),
                suffixIcon: IconButton(
                  tooltip: context.tr('Clear search'),
                  onPressed: () {
                    query.clear();
                    vm.search('');
                  },
                  icon: const Icon(Icons.close),
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          SwipeBackExclusion(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: const UiText('All'),
                      selected: filters.subcategoryId == CategoryCatalog.all,
                      onSelected: (_) => vm.subcategory(CategoryCatalog.all),
                    ),
                  ),
                  ...category.subcategories.map(
                    (sub) => Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        key: ValueKey('subcategory-chip-${sub.id}'),
                        label: UiText(sub.name),
                        selected: filters.subcategoryId == sub.id,
                        onSelected: (_) => vm.subcategory(sub.id),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              OutlinedButton.icon(
                key: const ValueKey('category-filter-button'),
                onPressed: () async {
                  final categorySample = live
                      ? ref
                                .read(categorySourceProvider(category.id))
                                .asData
                                ?.value ??
                            results
                      : ref.read(marketProvider).visibleListings;
                  final selected = await showCategoryFilters(
                    context,
                    category,
                    filters,
                    categorySample,
                  );
                  if (selected != null && mounted) {
                    vm.apply(selected);
                    query.text = selected.query;
                  }
                },
                icon: const Icon(Icons.tune),
                label: const UiText('Filters'),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  load.isLoading && !load.hasError && results.isEmpty
                      ? context.tr('Loading content')
                      : load.hasError
                      ? context.tr('Results unavailable')
                      : context.tr(
                          '{count} results',
                          values: {'count': results.length},
                        ),
                  key: const ValueKey('category-result-count'),
                  textAlign: TextAlign.end,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ],
          ),
          if (filters.minimumPrice > 0 ||
              filters.maximumPrice.isFinite ||
              filters.verifiedOnly ||
              filters.condition != CategoryCatalog.all)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  if (filters.minimumPrice > 0 || filters.maximumPrice.isFinite)
                    InputChip(
                      label: Text(
                        '\$${filters.minimumPrice.round()} – ${filters.maximumPrice.isFinite ? '\$${filters.maximumPrice.round()}' : context.tr('Any')}',
                      ),
                      onDeleted: () => vm.apply(
                        filters.copyWith(
                          minimumPrice: 0,
                          maximumPrice: double.infinity,
                        ),
                      ),
                    ),
                  if (filters.verifiedOnly)
                    InputChip(
                      label: const UiText('Verified sellers'),
                      onDeleted: () =>
                          vm.apply(filters.copyWith(verifiedOnly: false)),
                    ),
                  if (filters.condition != CategoryCatalog.all)
                    InputChip(
                      label: UiText(filters.condition),
                      onDeleted: () => vm.apply(
                        filters.copyWith(condition: CategoryCatalog.all),
                      ),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 16),
          if (load.isLoading && !load.hasError && results.isEmpty)
            const ContentPlaceholder(key: ValueKey('category-loading'))
          else if (load.hasError && results.isEmpty)
            Card(
              key: const ValueKey('category-load-error'),
              child: ListTile(
                leading: const Icon(Icons.cloud_off_outlined),
                title: UiText(
                  load.error is AppFailure
                      ? (load.error as AppFailure).message
                      : 'Listings could not be loaded. Please retry.',
                ),
                trailing: TextButton(
                  onPressed: () {
                    ref.invalidate(categorySourceProvider(category.id));
                    ref.invalidate(categoryQueryProvider(category.id));
                  },
                  child: const UiText('Retry'),
                ),
              ),
            )
          else if (results.isEmpty) ...[
            EmptyState(
              Icons.search_off,
              'No matching listings',
              context.tr(
                'Try another {category} subcategory or clear your filters.',
                values: {'category': context.tr(category.name)},
              ),
            ),
            OutlinedButton(
              onPressed: reset,
              child: const UiText('Clear filters'),
            ),
          ] else
            ListingGrid(results),
        ],
      ),
    );
  }
}
