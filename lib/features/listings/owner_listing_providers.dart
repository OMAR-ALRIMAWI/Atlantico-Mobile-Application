import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/retain_market_read.dart';

import '../auth/auth_providers.dart';
import '../auth/session_view_model.dart';
import '../categories/category_view_model.dart';
import '../marketplace/models.dart';
import '../marketplace/public_seller_screen.dart';
import '../marketplace/view_model.dart';
import 'owner_listing_repository.dart';
import 'supabase_owner_listing_repository.dart';

final ownerListingRepositoryProvider = Provider<OwnerListingRepository>((ref) {
  return SupabaseOwnerListingRepository(
    ref.watch(supabaseClientProvider),
    inlineCollectionPhotos: false,
  );
});

final myListingsProvider = FutureProvider<List<Listing>>((ref) async {
  if (!ref.watch(liveBackendProvider)) {
    return ref
        .watch(marketProvider)
        .listings
        .where((listing) => listing.id.startsWith('local-'))
        .toList(growable: false);
  }
  final user = ref.watch(sessionProvider.select((session) => session.userId));
  if (user == null) return const [];
  return ref.watch(ownerListingRepositoryProvider).listOwn();
}, retry: retryMarketRead);

final ownerListingActionsProvider = Provider(OwnerListingActions.new);

class OwnerListingActions {
  OwnerListingActions(this.ref);
  final Ref ref;

  Future<void> setStatus(String id, ListingStatus status) async {
    final live = ref.read(liveBackendProvider);
    if (live) {
      await ref.read(ownerListingRepositoryProvider).setStatus(id, status);
    } else {
      ref.read(marketProvider.notifier).setStatus(id, status);
    }
    ref.invalidate(myListingsProvider);
    ref.invalidate(listingDetailProvider(id));
    ref.invalidate(listingPhotosProvider(id));
    ref.invalidate(publicSellerProvider);
    ref.invalidate(sellerListingsProvider);
    ref.invalidate(categorySourceProvider);
    ref.invalidate(categoryQueryProvider);
    if (live) ref.invalidate(marketProvider);
  }

  Future<void> archive(String id) async {
    final live = ref.read(liveBackendProvider);
    if (live) {
      await ref.read(ownerListingRepositoryProvider).archive(id);
    } else {
      ref.read(marketProvider.notifier).setStatus(id, ListingStatus.archived);
    }
    ref.invalidate(myListingsProvider);
    ref.invalidate(listingDetailProvider(id));
    ref.invalidate(listingPhotosProvider(id));
    ref.invalidate(publicSellerProvider);
    ref.invalidate(sellerListingsProvider);
    ref.invalidate(categorySourceProvider);
    ref.invalidate(categoryQueryProvider);
    if (live) ref.invalidate(marketProvider);
  }
}
