import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../features/marketplace/models.dart';
import '../features/marketplace/view_model.dart';
import '../features/marketplace/favorites.dart';
import '../features/auth/session_view_model.dart';
import '../features/categories/category_catalog.dart';
import '../features/categories/category_grid.dart';
import 'theme.dart';
import 'localization.dart';

IconData categoryIcon(String categoryId) =>
    CategoryCatalog.find(categoryId)?.icon.materialIcon ??
    Icons.category_outlined;

class ContentPlaceholder extends StatelessWidget {
  const ContentPlaceholder({super.key});

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.surfaceContainerHighest;
    return Semantics(
      label: context.tr('Loading content'),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final fraction in [0.7, 0.45])
              FractionallySizedBox(
                widthFactor: fraction,
                child: Container(
                  height: 10,
                  margin: const EdgeInsets.only(bottom: 6),
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(5),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

void feedback(BuildContext context, String message) => ScaffoldMessenger.of(
  context,
).showSnackBar(SnackBar(content: Text(context.tr(message))));

class Brand extends StatelessWidget {
  const Brand({super.key, this.width = 140});
  final double width;
  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    widthFactor: 1,
    heightFactor: 1,
    child: Image.asset(
      'assets/branding/atlantiko.png',
      width: width,
      cacheWidth: (width * MediaQuery.devicePixelRatioOf(context)).ceil(),
      semanticLabel: 'Atlantiko',
    ),
  );
}

class MarketScrollStorage extends InheritedWidget {
  const MarketScrollStorage({
    super.key,
    required this.bucket,
    required super.child,
  });
  final PageStorageBucket bucket;
  @override
  bool updateShouldNotify(MarketScrollStorage oldWidget) =>
      bucket != oldWidget.bucket;
}

class PageBody extends StatelessWidget {
  const PageBody({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) {
    final bucket = context
        .dependOnInheritedWidgetOfExactType<MarketScrollStorage>()
        ?.bucket;
    final content = Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 850),
        child: children.any((child) => child is ListingGrid)
            ? CustomScrollView(
                key: key,
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.all(Tokens.gap),
                    sliver: SliverMainAxisGroup(
                      slivers: [
                        for (final child in children)
                          if (child is ListingGrid)
                            ListingGrid(
                              child.items,
                              key: child.key,
                              sliver: true,
                            )
                          else
                            SliverToBoxAdapter(child: child),
                      ],
                    ),
                  ),
                ],
              )
            : ListView(
                key: key,
                padding: const EdgeInsets.fromLTRB(
                  Tokens.gap,
                  Tokens.gap,
                  Tokens.gap,
                  Tokens.gap,
                ),
                children: children,
              ),
      ),
    );
    return bucket == null
        ? content
        : PageStorage(bucket: bucket, child: content);
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.action, this.onTap});
  final String title;
  final String? action;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 12),
    child: Row(
      children: [
        Expanded(
          child: Text(
            context.tr(title),
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ),
        if (action != null)
          TextButton(onPressed: onTap, child: Text(context.tr(action!))),
      ],
    ),
  );
}

class PhotoView extends StatelessWidget {
  const PhotoView(
    this.photo, {
    super.key,
    this.fit = BoxFit.cover,
    this.category = '',
  });
  final ListingPhoto photo;
  final BoxFit fit;
  final String category;
  @override
  Widget build(BuildContext context) {
    Widget fallback() => ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Center(
        child: Icon(categoryIcon(category), size: 60, color: Tokens.primary),
      ),
    );
    if (photo.bytes != null) {
      return Image.memory(
        photo.bytes!,
        cacheWidth: 900,
        fit: fit,
        width: double.infinity,
        height: double.infinity,
        errorBuilder: (_, _, _) => fallback(),
      );
    }
    if (photo.asset != null) {
      return Image.asset(
        photo.asset!,
        cacheWidth: 900,
        fit: fit,
        width: double.infinity,
        height: double.infinity,
        errorBuilder: (_, _, _) => fallback(),
      );
    }
    if (photo.url != null) {
      return LayoutBuilder(
        builder: (context, constraints) {
          final pixels =
              constraints.maxWidth * MediaQuery.devicePixelRatioOf(context);
          final cacheWidth = !pixels.isFinite || pixels > 640
              ? 900
              : pixels > 320
              ? 640
              : 320;
          return Image.network(
            photo.url!,
            cacheWidth: cacheWidth,
            fit: fit,
            width: double.infinity,
            height: double.infinity,
            errorBuilder: (_, _, _) => fallback(),
          );
        },
      );
    }
    return fallback();
  }
}

class ListingArt extends ConsumerWidget {
  const ListingArt(
    this.listing, {
    super.key,
    this.height = 145,
    this.variant = 0,
    this.loadRemote = true,
  });
  final Listing listing;
  final double height;
  final int variant;
  final bool loadRemote;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final photos = listing.photos.isNotEmpty || !loadRemote
        ? listing.photos
        : ref.watch(listingPhotosProvider(listing.id)).asData?.value ??
              const <ListingPhoto>[];
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: Stack(
          fit: StackFit.expand,
          children: [
            PhotoView(
              photos.isEmpty
                  ? const ListingPhoto(name: 'No photo')
                  : photos[variant % photos.length],
              category: listing.categoryId,
            ),
            if (listing.featured)
              Positioned(
                left: 8,
                bottom: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Tokens.purple,
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: const UiText(
                    'FEATURED',
                    style: TextStyle(
                      color: Tokens.white,
                      fontSize: 9,
                      fontWeight: FontWeight.w800,
                      letterSpacing: .7,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

Future<void> toggleListingFavorite(
  BuildContext context,
  WidgetRef ref,
  Listing listing,
) async {
  if (!ref.read(persistentFavoritesEnabledProvider)) {
    ref.read(marketProvider.notifier).favorite(listing.id, listing: listing);
    return;
  }
  if (ref.read(sessionProvider).userId == null) {
    context.push('/login');
    return;
  }
  final success = await ref.read(favoritesProvider.notifier).toggle(listing.id);
  if (!success && context.mounted) {
    feedback(context, 'Could not update favorites. Please try again.');
  }
}

class ListingCard extends ConsumerWidget {
  const ListingCard(this.listing, {super.key});
  final Listing listing;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final saved = ref.watch(persistentFavoritesEnabledProvider)
        ? ref.watch(
            favoritesProvider.select(
              (s) => s.asData?.value.contains(listing.id) ?? false,
            ),
          )
        : ref.watch(
            marketProvider.select((s) => s.favorites.contains(listing.id)),
          );
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(
          color: Theme.of(context).dividerColor.withValues(alpha: .08),
        ),
      ),
      child: InkWell(
        onTap: () => context.push('/listing/${listing.id}'),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                children: [
                  ListingArt(listing),
                  Positioned(
                    right: 5,
                    top: 5,
                    child: IconButton.filledTonal(
                      tooltip: context.tr('Save listing'),
                      onPressed: () =>
                          toggleListingFavorite(context, ref, listing),
                      icon: Icon(
                        saved ? Icons.favorite : Icons.favorite_border,
                        color: saved ? Tokens.coral : Tokens.ink,
                        size: 19,
                      ),
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.all(6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      listing.pricingMode == ListingPricingMode.fixed &&
                              listing.kind == ListingKind.service
                          ? context.tr(
                              'From {price}',
                              values: {
                                'price': listing.priceLabelFor(context.tr),
                              },
                            )
                          : listing.priceLabelFor(context.tr),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 5),
                    Text(
                      listing.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${listing.area}${listing.rating == null ? '' : ' · ${listing.rating}/5'}',
                      style: TextStyle(
                        fontSize: 11,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// Preserve the normal card size, but reserve the space that enlarged/wrapped
// labels actually need. Both grid variants and home rows use the same sizing.
double listingCardsHeight(
  BuildContext context,
  List<Listing> items,
  double cardWidth, {
  double minimum = 285,
}) {
  final base = DefaultTextStyle.of(context).style;
  var height = minimum;
  final textWidth = (cardWidth - 28).clamp(1.0, double.infinity);
  double measure(String text, TextStyle style, {int? maxLines}) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: maxLines,
      ellipsis: maxLines == null ? null : '…',
    )..layout(maxWidth: textWidth);
    final result = painter.height;
    painter.dispose();
    return result;
  }

  for (final listing in items) {
    final price =
        listing.pricingMode == ListingPricingMode.fixed &&
            listing.kind == ListingKind.service
        ? context.tr(
            'From {price}',
            values: {'price': listing.priceLabelFor(context.tr)},
          )
        : listing.priceLabelFor(context.tr);
    final required =
        145 +
        28 +
        13 +
        2 +
        measure(price, Theme.of(context).textTheme.titleMedium!) +
        measure(
          listing.title,
          base.copyWith(fontWeight: FontWeight.w600),
          maxLines: 2,
        ) +
        measure(
          '${listing.area}${listing.rating == null ? '' : ' · ${listing.rating}/5'}',
          base.copyWith(fontSize: 11),
        );
    if (required > height) height = required;
  }
  return height.ceilToDouble();
}

class ListingGrid extends StatelessWidget {
  const ListingGrid(this.items, {super.key, this.sliver = false});
  final List<Listing> items;
  final bool sliver;
  SliverGridDelegate _delegate(BuildContext context, double width) {
    final columns = width > 650
        ? 3
        : width < 300
        ? 1
        : 2;
    final cardWidth = (width - 12 * (columns - 1)) / columns;
    return SliverGridDelegateWithFixedCrossAxisCount(
      crossAxisCount: columns,
      mainAxisExtent: listingCardsHeight(context, items, cardWidth),
      crossAxisSpacing: 12,
      mainAxisSpacing: 12,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (sliver) {
      return items.isEmpty
          ? const SliverToBoxAdapter(
              child: EmptyState(
                Icons.search_off,
                'No matches yet',
                'Try another category or widen your filters.',
              ),
            )
          : SliverLayoutBuilder(
              builder: (context, box) => SliverGrid.builder(
                itemCount: items.length,
                gridDelegate: _delegate(context, box.crossAxisExtent),
                itemBuilder: (_, index) => ListingCard(items[index]),
              ),
            );
    }
    return items.isEmpty
        ? const EmptyState(
            Icons.search_off,
            'No matches yet',
            'Try another category or widen your filters.',
          )
        : LayoutBuilder(
            builder: (context, box) => GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: items.length,
              gridDelegate: _delegate(context, box.maxWidth),
              itemBuilder: (_, index) => ListingCard(items[index]),
            ),
          );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState(
    this.icon,
    this.title,
    this.subtitle, {
    super.key,
    this.action,
  });
  final IconData icon;
  final String title, subtitle;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 50, horizontal: 20),
    child: Column(
      children: [
        Icon(icon, size: 64, color: Tokens.primary),
        const SizedBox(height: 20),
        Text(context.tr(title), style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        Text(context.tr(subtitle), textAlign: TextAlign.center),
        if (action != null) ...[const SizedBox(height: 12), action!],
      ],
    ),
  );
}
