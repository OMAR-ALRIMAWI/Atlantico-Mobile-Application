import '../notifications/notification_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../marketplace/neighborhood_picker.dart';
import '../marketplace/view_model.dart';
import 'promotions.dart';
import '../categories/category_catalog.dart';
import '../categories/category_grid.dart';
import '../../core/localization.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (area, feed, loading, loadError) = ref.watch(
      marketProvider.select(
        (state) => (
          state.location,
          state.homeFeed,
          state.loading && state.homeFeed.isEmpty,
          state.loadError,
        ),
      ),
    );
    final location = area == allNeighborhoods
        ? context.tr(allNeighborhoods)
        : area;
    final featured = feed.where((listing) => listing.featured).toList();
    const categories = CategoryCatalog.categories;
    return PageBody(
      key: const PageStorageKey('home-feed'),
      children: [
        Row(
          children: [
            const Brand(width: 112),
            const SizedBox(width: 10),
            Expanded(
              child: InkWell(
                key: const ValueKey('neighborhood-picker'),
                borderRadius: BorderRadius.circular(30),
                onTap: () => showNeighborhoodPicker(context),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: Theme.of(
                      context,
                    ).colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.location_on,
                        size: 16,
                        color: Tokens.primary,
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          location,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const Icon(Icons.keyboard_arrow_down, size: 15),
                    ],
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: context.tr('Notifications'),
              onPressed: () => context.push('/notifications'),
              icon: const NotificationBadge(
                child: Icon(Icons.notifications_outlined, size: 22),
              ),
            ),
          ],
        ),
        const SizedBox(height: 15),
        TextField(
          key: const ValueKey('home-search'),
          readOnly: true,
          onTap: () {
            ref.read(marketProvider.notifier).resetFilters();
            context.push('/search');
          },
          decoration: InputDecoration(
            hintText: context.tr('Search items, services, or sellers'),
            hintStyle: TextStyle(fontSize: 13),
            prefixIcon: Icon(Icons.search),
            contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          ),
        ),
        const SizedBox(height: 17),
        const CategoryShortcuts(),
        const SizedBox(height: 12),
        const PromotionalCarousel(),
        if (loading) const ContentPlaceholder(),
        if (loadError != null)
          Card(
            child: ListTile(
              leading: const Icon(Icons.cloud_off_outlined),
              title: UiText(loadError),
              trailing: TextButton(
                onPressed: ref.read(marketProvider.notifier).refresh,
                child: const UiText('Retry'),
              ),
            ),
          ),
        SectionTitle(
          'Browse categories',
          action: 'All categories',
          onTap: () => context.push('/categories'),
        ),
        SizedBox(
          height: 101 + MediaQuery.textScalerOf(context).scale(12) * 4,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: categories.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (_, i) {
              final listings = feed.where(
                (l) => l.categoryId == categories[i].id,
              );
              return SizedBox(
                width: 174,
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () {
                    context.push('/categories/${categories[i].id}');
                  },
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (listings.isNotEmpty)
                        ListingArt(listings.first, height: 91)
                      else
                        Container(
                          height: 91,
                          width: double.infinity,
                          decoration: BoxDecoration(
                            color: Theme.of(
                              context,
                            ).colorScheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Icon(
                            categoryIcon(categories[i].id),
                            size: 60,
                            color: Tokens.primary,
                          ),
                        ),
                      const SizedBox(height: 8),
                      UiText(
                        categories[i].name,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        if (featured.isNotEmpty) ...[
          SectionTitle(
            'Featured finds',
            action: 'View all',
            onTap: () => context.push('/search'),
          ),
          SizedBox(
            height: listingCardsHeight(context, featured, 176, minimum: 300),
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: featured.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (_, i) =>
                  SizedBox(width: 176, child: ListingCard(featured[i])),
            ),
          ),
        ],
        SectionTitle(
          'Discover near you',
          action: 'View all',
          onTap: () => context.push('/search'),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Text(
            context.tr(
              'Local services & pre-loved finds in {location}',
              values: {'location': location},
            ),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
        if (!loading && loadError == null && feed.isEmpty)
          const EmptyState(
            Icons.inventory_2_outlined,
            'No public listings yet',
            'Published listings will appear here.',
          )
        else
          ListingGrid(feed.where((l) => l.status.name == 'active').toList()),
      ],
    );
  }
}
