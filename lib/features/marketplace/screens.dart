import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../core/swipe_back_page.dart';
import 'models.dart';
import 'view_model.dart';
import 'favorites.dart';
import '../categories/category_catalog.dart';
import '../auth/auth_providers.dart';
import '../auth/session_view_model.dart';
import '../../core/localization.dart';

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});
  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  late final TextEditingController query;
  @override
  void initState() {
    super.initState();
    query = TextEditingController(text: ref.read(marketProvider).query);
  }

  @override
  void dispose() {
    query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(marketProvider);
    final vm = ref.read(marketProvider.notifier);
    final results = state.results;
    final effectivePrice = state.maximumPrice.isFinite
        ? state.maximumPrice.clamp(0, state.priceCeiling).toDouble()
        : state.priceCeiling;
    return PageBody(
      children: [
        UiText(
          'Find your next great thing',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 18),
        SwipeBackExclusion(
          child: TextFormField(
            key: const ValueKey('search-query'),
            controller: query,
            onChanged: vm.search,
            decoration: InputDecoration(
              hintText: context.tr('Services, items, people...'),
              prefixIcon: const Icon(Icons.search),
              suffixIcon: IconButton(
                tooltip: context.tr('Clear filters'),
                onPressed: () {
                  query.clear();
                  vm.resetFilters();
                },
                icon: const Icon(Icons.restart_alt),
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        SwipeBackExclusion(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children:
                  [
                        CategoryCatalog.all,
                        ...CategoryCatalog.categories.map((c) => c.id),
                      ]
                      .map(
                        (c) => Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(
                              c == CategoryCatalog.all
                                  ? 'All'
                                  : CategoryCatalog.require(c).name,
                            ),
                            selected: state.categoryId == c,
                            onSelected: (_) => vm.filter(categoryId: c),
                          ),
                        ),
                      )
                      .toList(),
            ),
          ),
        ),
        if (state.categoryId != CategoryCatalog.all) ...[
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            key: ValueKey('sub-${state.categoryId}-${state.subcategoryId}'),
            initialValue: state.subcategoryId,
            isExpanded: true,
            decoration: InputDecoration(labelText: context.tr('Subcategory')),
            items: [
              const DropdownMenuItem(
                value: CategoryCatalog.all,
                child: UiText('All subcategories'),
              ),
              ...CategoryCatalog.require(state.categoryId).subcategories.map(
                (sub) => DropdownMenuItem(
                  value: sub.id,
                  child: UiText(sub.name, overflow: TextOverflow.ellipsis),
                ),
              ),
            ],
            onChanged: (value) => vm.filter(subcategoryId: value),
          ),
        ],
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: Text(
            state.maximumPrice.isFinite
                ? 'Filters · up to \$${effectivePrice.round()}'
                : 'Filters · Any price',
          ),
          children: [
            Slider(
              value: effectivePrice,
              min: 0,
              max: state.priceCeiling,
              divisions: 30,
              label: '\$${effectivePrice.round()}',
              onChanged: (v) => vm.filter(price: v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const UiText('Verified sellers only'),
              value: state.verifiedOnly,
              onChanged: (v) => vm.filter(verified: v),
            ),
            if (state.categoryId == CategoryCatalog.all ||
                CategoryCatalog.require(
                  state.categoryId,
                ).conditionApplies(state.subcategoryId))
              DropdownButtonFormField<String>(
                key: ValueKey('search-condition-${state.condition}'),
                initialValue: state.condition,
                isExpanded: true,
                decoration: InputDecoration(labelText: context.tr('Condition')),
                items: [
                  const DropdownMenuItem(
                    value: CategoryCatalog.all,
                    child: UiText('Any condition'),
                  ),
                  ...CategoryCatalog.itemConditions.map(
                    (value) =>
                        DropdownMenuItem(value: value, child: Text(value)),
                  ),
                ],
                onChanged: (value) => vm.filter(condition: value),
              ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Text(
            context.tr(
              '{count} results near Kinshasa',
              values: {'count': state.results.length},
            ),
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        if (state.loading && results.isEmpty) const ContentPlaceholder(),
        if (state.loadError != null)
          Card(
            child: ListTile(
              leading: const Icon(Icons.cloud_off_outlined),
              title: UiText(state.loadError!),
              trailing: TextButton(
                onPressed: vm.refresh,
                child: const UiText('Retry'),
              ),
            ),
          ),
        if (!state.loading && state.loadError == null) ListingGrid(results),
      ],
    );
  }
}

class CategoriesScreen extends ConsumerWidget {
  const CategoriesScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(title: const UiText('All categories')),
    body: PageBody(
      children: CategoryCatalog.categories
          .map(
            (c) => Card(
              elevation: 0,
              child: ExpansionTile(
                leading: Icon(categoryIcon(c.id), size: 28),
                title: UiText(c.name),
                children: [
                  ListTile(
                    title: Text(
                      context.tr(
                        'All {category} listings',
                        values: {'category': context.tr(c.name)},
                      ),
                    ),
                    trailing: const Icon(Icons.arrow_forward, size: 18),
                    onTap: () => context.push('/categories/${c.id}'),
                  ),
                  ...c.subcategories.map(
                    (sub) => ListTile(
                      title: UiText(sub.name),
                      trailing: const Icon(Icons.arrow_forward, size: 18),
                      onTap: () {
                        context.push(
                          '/categories/${c.id}?subcategory=${sub.id}',
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          )
          .toList(),
    ),
  );
}

class FavoritesScreen extends ConsumerStatefulWidget {
  const FavoritesScreen({super.key});
  @override
  ConsumerState<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends ConsumerState<FavoritesScreen> {
  late final AppLifecycleListener lifecycle;
  int limit = 12;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _refreshIfStale();
    });
    lifecycle = AppLifecycleListener(onResume: _refreshIfStale);
  }

  void _refreshIfStale() {
    if (ref.read(persistentFavoritesEnabledProvider)) {
      ref.read(favoritesProvider.notifier).refresh(force: false);
    }
  }

  @override
  void dispose() {
    lifecycle.dispose();
    super.dispose();
  }

  void refresh() {
    if (!ref.read(persistentFavoritesEnabledProvider)) return;
    for (final id
        in (ref.read(favoritesProvider).asData?.value ?? <String>{}).take(
          limit,
        )) {
      ref.invalidate(listingDetailProvider(id));
    }
    ref.read(favoritesProvider.notifier).refresh();
  }

  @override
  Widget build(BuildContext context) {
    final live = ref.watch(persistentFavoritesEnabledProvider);
    final state = live ? null : ref.watch(marketProvider);
    final remote = live ? ref.watch(favoritesProvider) : null;
    final ids = remote?.isReloading == true
        ? <String>{}
        : remote?.value ?? <String>{};
    final details = [
      for (final id in ids.take(limit))
        (id, ref.watch(listingDetailProvider(id))),
    ];
    final saved = live
        ? <Listing>[
            for (final (_, result) in details)
              if (!result.isReloading) ?result.value,
          ]
        : [
            for (final id in state!.favorites)
              state.localListings[id] ??
                  state.listings.where((item) => item.id == id).firstOrNull,
          ].whereType<Listing>().toList();
    return PageBody(
      children: [
        UiText(
          'Your little collection',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 8),
        if (!live) const UiText('Local demo · saved for this session only.'),
        if (live) ...[
          TextButton(
            onPressed: refresh,
            child: const UiText('Refresh favorites'),
          ),
          if (remote!.hasError || details.any((item) => item.$2.hasError))
            const UiText('Could not load all favorites. Please refresh.'),
          if (saved.isEmpty &&
              (remote.isLoading || details.any((item) => item.$2.isLoading)))
            const ContentPlaceholder(),
          for (final (id, result) in details)
            if (result is AsyncData<Listing?> && result.value == null)
              ListTile(
                title: const UiText('Listing unavailable'),
                trailing: TextButton(
                  onPressed: () async {
                    final success = await ref
                        .read(favoritesProvider.notifier)
                        .toggle(id);
                    if (!success && context.mounted) {
                      feedback(
                        context,
                        'Could not remove favorite. Please try again.',
                      );
                    }
                  },
                  child: const UiText('Remove'),
                ),
              ),
        ],
        const SizedBox(height: 24),
        if (saved.isEmpty && (!live || (remote!.hasValue && ids.isEmpty)))
          const EmptyState(
            Icons.favorite_outline,
            'Save something you love',
            'Tap the heart on any listing to find it here.',
          )
        else if (saved.isNotEmpty)
          ListingGrid(saved),
        if (live && ids.length > limit)
          TextButton(
            onPressed: () => setState(() => limit += 12),
            child: const UiText('Load more'),
          ),
      ],
    );
  }
}

class DetailScreen extends ConsumerStatefulWidget {
  const DetailScreen({super.key, required this.id});
  final String id;
  @override
  ConsumerState<DetailScreen> createState() => _DetailScreenState();
}

class _DetailScreenState extends ConsumerState<DetailScreen> {
  int photo = 0;
  @override
  Widget build(BuildContext context) {
    final live = ref.watch(liveBackendProvider);
    final remote = live ? ref.watch(listingDetailProvider(widget.id)) : null;
    final preview = ref.watch(
      marketProvider.select(
        (state) => state.listings
            .where((listing) => listing.id == widget.id)
            .firstOrNull,
      ),
    );
    final item = live
        ? remote!.isReloading
              ? null
              : remote.hasValue
              ? remote.value
              : remote.isLoading
              ? preview
              : null
        : preview;
    if (item == null && remote?.isLoading == true && !remote!.hasError) {
      return Scaffold(
        appBar: AppBar(),
        body: const PageBody(children: [ContentPlaceholder()]),
      );
    }
    if (item == null && remote?.hasError == true) {
      return Scaffold(
        appBar: AppBar(),
        body: EmptyState(
          Icons.cloud_off_outlined,
          'Listing could not be loaded',
          remote!.error.toString(),
          action: TextButton(
            onPressed: () => ref.invalidate(listingDetailProvider(widget.id)),
            child: const UiText('Retry'),
          ),
        ),
      );
    }
    if (item == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const EmptyState(
          Icons.search_off,
          'Listing unavailable',
          'This advertisement was removed.',
        ),
      );
    }
    final photos = item.photos.isNotEmpty
        ? item.photos
        : ref.watch(listingPhotosProvider(item.id)).asData?.value ??
              const <ListingPhoto>[];
    final gallery = item.copyWith(photos: photos);
    final canMessage =
        !live ||
        item.sellerId == null ||
        item.sellerId !=
            ref.watch(sessionProvider.select((session) => session.userId));
    void messageSeller() => context.push('/chat/${item.id}');
    final saved = ref.watch(persistentFavoritesEnabledProvider)
        ? ref.watch(
            favoritesProvider.select(
              (s) => s.asData?.value.contains(item.id) ?? false,
            ),
          )
        : ref.watch(
            marketProvider.select((state) => state.favorites.contains(item.id)),
          );
    return Scaffold(
      appBar: AppBar(
        title: UiText(item.category),
        actions: [
          IconButton(
            tooltip: context.tr('Save listing'),
            onPressed: () => toggleListingFavorite(context, ref, item),
            icon: Icon(saved ? Icons.favorite : Icons.favorite_border),
          ),
          PopupMenuButton<String>(
            onSelected: (v) {
              if (v == 'Report') {
                ref.read(marketProvider.notifier).report(item.id);
                feedback(context, 'Report recorded for review in this demo.');
              } else {
                ref.read(marketProvider.notifier).blockSeller(item.seller);
                context.go('/home');
                feedback(context, 'Provider blocked for this session.');
              }
            },
            itemBuilder: (_) => [
              'Report',
              'Block provider',
            ].map((s) => PopupMenuItem(value: s, child: UiText(s))).toList(),
          ),
        ],
      ),
      body: PageBody(
        children: [
          SizedBox(
            height: 260,
            child: SwipeBackExclusion(
              child: PageView(
                onPageChanged: (v) => setState(() => photo = v),
                children: List.generate(
                  photos.isEmpty ? 1 : photos.length,
                  (i) => Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: ListingArt(
                      gallery,
                      height: 260,
                      variant: i,
                      loadRemote: false,
                    ),
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(
                photos.isEmpty ? 1 : photos.length,
                (i) => AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  margin: const EdgeInsets.all(3),
                  width: photo == i ? 22 : 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: photo == i
                        ? Tokens.primary
                        : Tokens.muted.withValues(alpha: .25),
                    borderRadius: BorderRadius.circular(5),
                  ),
                ),
              ),
            ),
          ),
          Row(
            children: [
              Chip(
                label: UiText(
                  item.kind == ListingKind.service ? 'SERVICE' : 'PRE-LOVED',
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  '${item.area}, Kinshasa',
                  style: const TextStyle(fontSize: 12),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(item.title, style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              ActionChip(
                label: UiText(item.category),
                onPressed: () => context.push('/categories/${item.categoryId}'),
              ),
              ActionChip(
                label: UiText(item.subcategory),
                onPressed: () => context.push(
                  '/categories/${item.categoryId}?subcategory=${item.subcategoryId}',
                ),
              ),
              if (CategoryCatalog.require(
                item.categoryId,
              ).conditionApplies(item.subcategoryId))
                Chip(label: UiText(item.condition)),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            item.pricingMode == ListingPricingMode.fixed &&
                    item.kind == ListingKind.service
                ? context.tr(
                    'From {price}',
                    values: {'price': item.priceLabelFor(context.tr)},
                  )
                : item.priceLabelFor(context.tr),
            style: const TextStyle(
              color: Tokens.primary,
              fontSize: 28,
              fontWeight: FontWeight.w800,
            ),
          ),
          if (item.pricingMode == ListingPricingMode.contact)
            const UiText(
              'Ask the seller for current pricing.',
              style: TextStyle(color: Tokens.muted, fontSize: 12),
            )
          else if (item.pricingMode == ListingPricingMode.salary)
            Text(
              context.tr(
                'Salary shown per {period}.',
                values: {
                  'period': context.tr(item.salaryPeriod?.name ?? 'period'),
                },
              ),
              style: const TextStyle(color: Tokens.muted, fontSize: 12),
            )
          else if (item.kind == ListingKind.service &&
              item.pricingMode == ListingPricingMode.fixed)
            const UiText(
              'Final price agreed after your quote',
              style: TextStyle(color: Tokens.muted, fontSize: 12),
            ),
          const SectionTitle('Meet your local expert'),
          ListTile(
            contentPadding: EdgeInsets.zero,
            onTap: live && item.sellerId != null
                ? () => context.push(
                    '/seller/${Uri.encodeComponent(item.sellerId!)}',
                  )
                : null,
            leading: CircleAvatar(
              child: Text(item.seller.characters.firstOrNull ?? '?'),
            ),
            title: Text(item.seller),
            subtitle: item.rating == null
                ? Text(
                    item.sellerJoinedAt == null
                        ? context.tr('Atlantiko seller')
                        : context.tr(
                            'Member since {date}',
                            values: {
                              'date': MaterialLocalizations.of(
                                context,
                              ).formatMonthYear(item.sellerJoinedAt!.toLocal()),
                            },
                          ),
                  )
                : Text(
                    context.tr(
                      '{rating}/5 · 24 reviews · Joined 2024',
                      values: {'rating': item.rating ?? ''},
                    ),
                  ),
            trailing: item.verified
                ? const Icon(Icons.verified, color: Tokens.teal)
                : null,
          ),
          const SectionTitle('About this listing'),
          Text(item.description, style: const TextStyle(height: 1.6)),
          if (!live) const SectionTitle('What neighbors say'),
          if (!live)
            const Card(
              elevation: 0,
              child: ListTile(
                title: UiText('5/5 · Friendly and professional'),
                subtitle: UiText(
                  '“Great communication and arrived on time.”\nMarie · Gombe',
                ),
              ),
            ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: item.kind == ListingKind.service
                ? () => context.push('/request')
                : canMessage
                ? messageSeller
                : null,
            icon: Icon(
              item.kind == ListingKind.service
                  ? Icons.assignment_outlined
                  : Icons.chat_bubble_outline,
            ),
            label: UiText(
              item.kind == ListingKind.service
                  ? 'Request a quote'
                  : 'Message seller',
            ),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: canMessage ? messageSeller : null,
            icon: const Icon(Icons.chat_bubble_outline),
            label: const UiText('Start a conversation'),
          ),
        ],
      ),
    );
  }
}
