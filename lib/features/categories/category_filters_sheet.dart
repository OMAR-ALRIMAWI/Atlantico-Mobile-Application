import 'package:flutter/material.dart';
import '../../core/theme.dart';
import '../marketplace/models.dart';
import 'category_catalog.dart';
import 'listing_filters.dart';
import '../../core/localization.dart';

Future<ListingFilters?> showCategoryFilters(
  BuildContext context,
  MarketCategory category,
  ListingFilters current,
  List<Listing> listings,
) => showModalBottomSheet<ListingFilters>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => CategoryFiltersSheet(
    category: category,
    initial: current,
    listings: listings,
  ),
);

class CategoryFiltersSheet extends StatefulWidget {
  const CategoryFiltersSheet({
    super.key,
    required this.category,
    required this.initial,
    required this.listings,
  });
  final MarketCategory category;
  final ListingFilters initial;
  final List<Listing> listings;
  @override
  State<CategoryFiltersSheet> createState() => _CategoryFiltersSheetState();
}

class _CategoryFiltersSheetState extends State<CategoryFiltersSheet> {
  late ListingFilters filters = widget.initial;
  @override
  Widget build(BuildContext context) {
    final ceiling = listingPriceCeiling(widget.listings, widget.category.id);
    final minimum = filters.minimumPrice.clamp(0, ceiling).toDouble();
    final maximum = filters.maximumPrice.clamp(minimum, ceiling).toDouble();
    final count = filters.apply(widget.listings).length;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: .72,
      minChildSize: .4,
      maxChildSize: .94,
      builder: (context, controller) => Column(
        children: [
          const SizedBox(height: 12),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: Theme.of(context).dividerColor,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            child: Row(
              children: [
                Expanded(
                  child: UiText(
                    'Refine results',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                TextButton(
                  key: const ValueKey('category-filter-clear'),
                  onPressed: () => setState(
                    () => filters = ListingFilters(
                      categoryId: widget.category.id,
                    ),
                  ),
                  child: const UiText('Clear all'),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              controller: controller,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              children: [
                UiText(
                  widget.category.name,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                ExpansionTile(
                  initiallyExpanded: true,
                  tilePadding: EdgeInsets.zero,
                  title: const UiText('Price range · USD'),
                  children: [
                    Text(
                      '\$${minimum.round()} – ${filters.maximumPrice.isFinite ? '\$${maximum.round()}' : context.tr('Any price')}',
                    ),
                    RangeSlider(
                      key: const ValueKey('category-price-range'),
                      values: RangeValues(minimum, maximum),
                      min: 0,
                      max: ceiling,
                      divisions: 100,
                      labels: RangeLabels(
                        '\$${minimum.round()}',
                        '\$${maximum.round()}',
                      ),
                      onChanged: (value) => setState(
                        () => filters = filters.copyWith(
                          minimumPrice: value.start,
                          maximumPrice: value.end >= ceiling
                              ? double.infinity
                              : value.end,
                        ),
                      ),
                    ),
                  ],
                ),
                if (widget.category.conditionApplies(filters.subcategoryId))
                  ExpansionTile(
                    initiallyExpanded: true,
                    tilePadding: EdgeInsets.zero,
                    title: const UiText('Condition'),
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children:
                            [
                                  CategoryCatalog.all,
                                  ...CategoryCatalog.itemConditions,
                                ]
                                .map(
                                  (value) => ChoiceChip(
                                    label: UiText(
                                      value == CategoryCatalog.all
                                          ? 'Any condition'
                                          : value,
                                    ),
                                    selected: filters.condition == value,
                                    onSelected: (_) => setState(
                                      () => filters = filters.copyWith(
                                        condition: value,
                                      ),
                                    ),
                                  ),
                                )
                                .toList(),
                      ),
                    ],
                  ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const UiText('Verified sellers only'),
                  subtitle: const UiText(
                    'Uses the seller verification state in this demo.',
                  ),
                  value: filters.verifiedOnly,
                  onChanged: (value) => setState(
                    () => filters = filters.copyWith(verifiedOnly: value),
                  ),
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(Tokens.gap),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  key: const ValueKey('category-filter-apply'),
                  onPressed: () => Navigator.pop(context, filters),
                  child: Text(
                    context.tr(
                      'Show {count} results',
                      values: {'count': count},
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
