import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/localization.dart';
import '../../core/retain_market_read.dart';
import '../../core/widgets.dart';
import '../auth/session_view_model.dart';
import 'models.dart';
import 'supabase_marketplace_repository.dart';
import 'view_model.dart';

final publicSellerProvider = FutureProvider.autoDispose
    .family<Map<String, dynamic>?, String>((ref, id) async {
      ref.watch(sessionProvider.select((session) => session.userId));
      final repo = ref.watch(publicListingRepositoryProvider);
      if (repo is! SupabaseMarketplaceRepository) return null;
      final profile = await repo.publicSeller(id);
      if (ref.mounted) retainMarketRead(ref);
      return profile;
    }, retry: retryMarketRead);

typedef SellerPage = ({String id, Listing? before});

final sellerListingsProvider = FutureProvider.autoDispose
    .family<List<Listing>, SellerPage>((ref, page) async {
      ref.watch(sessionProvider.select((session) => session.userId));
      final repo = ref.watch(publicListingRepositoryProvider);
      if (repo is! SupabaseMarketplaceRepository) return const [];
      final listings = await repo.sellerListings(page.id, before: page.before);
      if (ref.mounted) retainMarketRead(ref);
      return listings;
    }, retry: retryMarketRead);

class PublicSellerScreen extends ConsumerStatefulWidget {
  const PublicSellerScreen({super.key, required this.id});
  final String id;

  @override
  ConsumerState<PublicSellerScreen> createState() => _PublicSellerScreenState();
}

class _PublicSellerScreenState extends ConsumerState<PublicSellerScreen> {
  final cursors = <Listing>[];

  @override
  Widget build(BuildContext context) {
    ref.listen(sessionProvider.select((session) => session.userId), (_, _) {
      if (cursors.isNotEmpty) setState(cursors.clear);
    });
    final seller = ref.watch(publicSellerProvider(widget.id));
    final pages = [
      for (final before in [null, ...cursors]) (id: widget.id, before: before),
    ];
    final listings = [
      for (final page in pages) ref.watch(sellerListingsProvider(page)),
    ];
    final items = {
      for (final page in listings)
        if (!page.isReloading)
          for (final listing in page.value ?? const <Listing>[])
            listing.id: listing,
    }.values.toList(growable: false);
    final last = listings.last;
    final profile = seller.isReloading ? null : seller.asData?.value;
    final name = profile?['display_name'] as String?;
    final location = profile?['location'] as String?;
    final joinedAt = DateTime.tryParse(profile?['joined_at'] as String? ?? '');
    final avatar = Uri.tryParse(profile?['avatar_url'] as String? ?? '');
    final hasAvatar =
        avatar != null && avatar.scheme == 'https' && avatar.host.isNotEmpty;
    final count = int.tryParse('${profile?['active_count']}');
    return Scaffold(
      appBar: AppBar(title: Text(name ?? context.tr('Seller profile'))),
      body: RefreshIndicator(
        onRefresh: () async {
          setState(cursors.clear);
          ref.invalidate(sellerListingsProvider);
          ref.invalidate(publicSellerProvider(widget.id));
          try {
            await (
              ref.read(publicSellerProvider(widget.id).future),
              ref.read(
                sellerListingsProvider((id: widget.id, before: null)).future,
              ),
            ).wait;
          } catch (_) {
            // The provider exposes the retry state.
          }
        },
        child: CustomScrollView(
          key: PageStorageKey('seller-${widget.id}'),
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: name == null
                    ? seller.isLoading && !seller.hasError
                          ? const ContentPlaceholder()
                          : ListTile(
                              title: const UiText('Seller profile unavailable'),
                              trailing: seller.hasError
                                  ? TextButton(
                                      onPressed: () => ref.invalidate(
                                        publicSellerProvider(widget.id),
                                      ),
                                      child: const UiText('Retry'),
                                    )
                                  : null,
                            )
                    : Card(
                        child: ListTile(
                          leading: CircleAvatar(
                            radius: 24,
                            foregroundImage: hasAvatar
                                ? ResizeImage(
                                    NetworkImage(avatar.toString()),
                                    width: 144,
                                  )
                                : null,
                            onForegroundImageError: hasAvatar
                                ? (_, _) {}
                                : null,
                            child: Text(name.characters.firstOrNull ?? '?'),
                          ),
                          title: Text(
                            name,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (location != null) Text(location),
                              if (joinedAt != null)
                                Text(
                                  context.tr(
                                    'Member since {date}',
                                    values: {
                                      'date': MaterialLocalizations.of(
                                        context,
                                      ).formatMonthYear(joinedAt.toLocal()),
                                    },
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
              ),
            ),
            if (profile != null) ...[
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: SectionTitle(
                    context.tr(
                      'Active listings ({count})',
                      values: {'count': count ?? items.length},
                    ),
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: ListingGrid(items, sliver: true),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: last.isLoading && !last.hasError
                      ? const ContentPlaceholder()
                      : last.hasError
                      ? TextButton(
                          onPressed: () => ref.invalidate(
                            sellerListingsProvider(pages.last),
                          ),
                          child: const UiText('Retry'),
                        )
                      : (count == null || count > items.length) &&
                            last.value?.length ==
                                SupabaseMarketplaceRepository.sellerPageSize
                      ? TextButton(
                          onPressed: () =>
                              setState(() => cursors.add(last.value!.last)),
                          child: const UiText('Load more'),
                        )
                      : items.isEmpty
                      ? const UiText('No active listings')
                      : null,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
