import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/app_failure.dart';
import '../../core/retain_market_read.dart';
import '../auth/auth_providers.dart';
import '../auth/session_view_model.dart';
import '../account/profile_repository.dart';
import '../account/profile_view_model.dart';
import 'mock_repository.dart';
import 'marketplace_repository.dart';
import 'models.dart';
import 'supabase_marketplace_repository.dart';
import '../categories/category_catalog.dart';
import '../categories/listing_filters.dart';

final repositoryProvider = Provider((ref) => MockMarketplaceRepository());
final publicListingRepositoryProvider = Provider<PublicListingRepository>((
  ref,
) {
  if (ref.watch(liveBackendProvider)) {
    ref.watch(sessionProvider.select((session) => session.userId));
    return SupabaseMarketplaceRepository(
      ref.watch(supabaseClientProvider),
      inlinePhotos: false,
      loadAreaNames: () async => {
        for (final area in await ref.read(profileAreasProvider.future))
          area.id: area.name,
      },
    );
  }
  return ref.watch(repositoryProvider);
});
final marketProvider = NotifierProvider<MarketViewModel, MarketState>(
  MarketViewModel.new,
);
const allNeighborhoods = 'All neighborhoods';
final selectedNeighborhoodProvider = FutureProvider<ProfileArea?>((ref) async {
  final name = ref.watch(marketProvider.select((state) => state.location));
  if (name == allNeighborhoods) return null;
  final areas = await ref.watch(profileAreasProvider.future);
  return _findNeighborhood(name, areas);
});

ProfileArea _findNeighborhood(String name, List<ProfileArea> areas) {
  final match = areas.where((area) => area.name == name).firstOrNull;
  if (match == null) {
    throw const AppFailure(
      FailureKind.validation,
      'Choose an available neighborhood.',
    );
  }
  return match;
}

final listingDetailProvider = FutureProvider.autoDispose
    .family<Listing?, String>((ref, id) async {
      final value = await ref
          .watch(publicListingRepositoryProvider)
          .getById(id);
      if (ref.mounted) retainMarketRead(ref);
      return value;
    }, retry: retryMarketRead);

final listingPhotosProvider = FutureProvider.autoDispose
    .family<List<ListingPhoto>, String>((ref, id) async {
      final repository = ref.watch(publicListingRepositoryProvider);
      if (repository is! SupabaseMarketplaceRepository) return const [];
      final pictures = await repository.photosFor(id);
      if (ref.mounted) {
        retainMarketRead(ref, freshFor: const Duration(minutes: 4));
      }
      return pictures;
    });

class MarketState {
  const MarketState({
    required this.listings,
    this.homeListings,
    this.homeLocation,
    this.favorites = const {},
    this.localListings = const {},
    this.query = '',
    this.categoryId = CategoryCatalog.all,
    this.subcategoryId = CategoryCatalog.all,
    this.condition = CategoryCatalog.all,
    this.maximumPrice = double.infinity,
    this.verifiedOnly = false,
    this.messages = const {},
    this.requests = const [],
    this.name = 'Alex',
    this.notifications = true,
    this.reports = const {},
    this.location = allNeighborhoods,
    this.offers = const [],
    this.readConversations = const {},
    this.loading = false,
    this.loadError,
  });
  final List<Listing> listings;
  final List<Listing>? homeListings;
  final String? homeLocation;
  final Set<String> favorites;
  // Session-only metadata for local saves/conversations, independent of search.
  final Map<String, Listing> localListings;
  final Set<String> reports;
  final String location;
  final List<MarketOffer> offers;
  final Set<String> readConversations;
  final String query, categoryId, subcategoryId, condition, name;
  final double maximumPrice;
  final bool verifiedOnly, notifications;
  final bool loading;
  final String? loadError;
  final Map<String, List<ChatMessage>> messages;
  final List<ServiceRequest> requests;
  List<Listing> get visibleListings => location == allNeighborhoods
      ? listings
      : listings.where((listing) => listing.area == location).toList();
  List<Listing> get homeFeed => homeLocation == location
      ? homeListings ?? visibleListings
      : visibleListings;
  bool get defaultSearch =>
      query.isEmpty &&
      categoryId == CategoryCatalog.all &&
      subcategoryId == CategoryCatalog.all &&
      condition == CategoryCatalog.all &&
      !maximumPrice.isFinite &&
      !verifiedOnly;
  double get priceCeiling => listingPriceCeiling(listings, categoryId);
  MarketState copyWith({
    List<Listing>? listings,
    List<Listing>? homeListings,
    String? homeLocation,
    Set<String>? favorites,
    Map<String, Listing>? localListings,
    String? query,
    String? categoryId,
    String? subcategoryId,
    String? condition,
    double? maximumPrice,
    bool? verifiedOnly,
    Map<String, List<ChatMessage>>? messages,
    List<ServiceRequest>? requests,
    String? name,
    bool? notifications,
    Set<String>? reports,
    String? location,
    List<MarketOffer>? offers,
    Set<String>? readConversations,
    bool? loading,
    String? loadError,
    bool clearLoadError = false,
  }) => MarketState(
    listings: listings ?? this.listings,
    homeListings: homeListings ?? this.homeListings,
    homeLocation: homeLocation ?? this.homeLocation,
    favorites: favorites ?? this.favorites,
    localListings: localListings ?? this.localListings,
    query: query ?? this.query,
    categoryId: categoryId ?? this.categoryId,
    subcategoryId: subcategoryId ?? this.subcategoryId,
    condition: condition ?? this.condition,
    maximumPrice: maximumPrice ?? this.maximumPrice,
    verifiedOnly: verifiedOnly ?? this.verifiedOnly,
    messages: messages ?? this.messages,
    requests: requests ?? this.requests,
    name: name ?? this.name,
    notifications: notifications ?? this.notifications,
    reports: reports ?? this.reports,
    location: location ?? this.location,
    offers: offers ?? this.offers,
    readConversations: readConversations ?? this.readConversations,
    loading: loading ?? this.loading,
    loadError: clearLoadError ? null : loadError ?? this.loadError,
  );
  List<Listing> get results => ListingFilters(
    categoryId: categoryId,
    subcategoryId: subcategoryId,
    query: query,
    maximumPrice: maximumPrice,
    verifiedOnly: verifiedOnly,
    condition: condition,
  ).apply(visibleListings);
}

class MarketViewModel extends Notifier<MarketState> {
  Timer? _refreshTimer;
  int _requestSerial = 0;
  DateTime? _feedLoadedAt;

  void location(String area) {
    if (area == state.location) return;
    state = state.copyWith(location: area);
    _refreshTimer?.cancel();
    if (ref.read(liveBackendProvider)) unawaited(refresh());
  }

  void readConversation(String id) => state = state.copyWith(
    readConversations: {...state.readConversations, id},
  );
  void respondToOffer(String id, String response) => state = state.copyWith(
    offers: state.offers
        .map((o) => o.id == id ? o.respond(response) : o)
        .toList(),
  );
  void setStatus(String id, ListingStatus status) => state = state.copyWith(
    listings: state.listings
        .map((l) => l.id == id ? l.copyWith(status: status) : l)
        .toList(),
    localListings: {
      for (final entry in state.localListings.entries)
        entry.key: entry.key == id
            ? entry.value.copyWith(status: status)
            : entry.value,
    },
  );
  void promote(String id) => state = state.copyWith(
    listings: state.listings
        .map((l) => l.id == id ? l.copyWith(featured: true) : l)
        .toList(),
    localListings: {
      for (final entry in state.localListings.entries)
        entry.key: entry.key == id
            ? entry.value.copyWith(featured: true)
            : entry.value,
    },
  );
  void report(String id) =>
      state = state.copyWith(reports: {...state.reports, id});
  void blockSeller(String seller) {
    final ids =
        [
              ...state.listings,
              ...?state.homeListings,
              ...state.localListings.values,
            ]
            .where((listing) => listing.seller == seller)
            .map((listing) => listing.id)
            .toSet();
    state = state.copyWith(
      listings: state.listings
          .where((listing) => !ids.contains(listing.id))
          .toList(),
      homeListings: state.homeListings
          ?.where((listing) => !ids.contains(listing.id))
          .toList(),
      localListings: {
        for (final entry in state.localListings.entries)
          if (!ids.contains(entry.key)) entry.key: entry.value,
      },
      favorites: state.favorites.difference(ids),
      messages: {
        for (final entry in state.messages.entries)
          if (!ids.contains(entry.key)) entry.key: entry.value,
      },
    );
  }

  @override
  MarketState build() {
    _requestSerial++;
    _feedLoadedAt = null;
    final mock = ref.watch(repositoryProvider);
    final live = ref.watch(liveBackendProvider);
    if (live) ref.watch(publicListingRepositoryProvider);
    ref.onDispose(() => _refreshTimer?.cancel());
    if (live) Future<void>.microtask(refresh);
    return MarketState(
      listings: live ? const [] : mock.listings,
      offers: live ? const [] : mock.offers,
      messages: live ? const {} : mock.messages,
      localListings: live
          ? const {}
          : {
              for (final listing in mock.listings)
                if (mock.messages.containsKey(listing.id)) listing.id: listing,
            },
      loading: live,
    );
  }

  Future<void> refresh() async {
    if (!ref.read(liveBackendProvider)) return;
    final serial = ++_requestSerial;
    final requestState = state;
    state = state.copyWith(loading: true, clearLoadError: true);
    try {
      // Resolve directly here: selectedNeighborhoodProvider observes this
      // notifier, so reading its future from refresh would create a cycle.
      final name = requestState.location;
      final area = name == allNeighborhoods
          ? null
          : _findNeighborhood(
              name,
              await ref.read(profileAreasProvider.future),
            );
      if (!ref.mounted || serial != _requestSerial) return;
      final listings = await ref
          .read(publicListingRepositoryProvider)
          .search(_requestFrom(requestState, areaId: area?.id));
      if (!ref.mounted || serial != _requestSerial) return;
      final defaultSearch = requestState.defaultSearch;
      if (defaultSearch) _feedLoadedAt = DateTime.now();
      state = state.copyWith(
        listings: listings,
        homeListings: defaultSearch ? listings : null,
        homeLocation: defaultSearch ? name : null,
        localListings: {
          ...state.localListings,
          for (final listing in listings)
            if (state.localListings.containsKey(listing.id))
              listing.id: listing,
        },
        loading: false,
        clearLoadError: true,
      );
    } catch (error) {
      if (!ref.mounted || serial != _requestSerial) return;
      state = state.copyWith(
        loading: false,
        loadError: error is AppFailure
            ? error.message
            : 'Listings could not be loaded. Please retry.',
      );
    }
  }

  void refreshHomeIfStale() {
    final loadedAt = _feedLoadedAt;
    if (loadedAt != null &&
        !state.loading &&
        state.defaultSearch &&
        DateTime.now().difference(loadedAt) >= const Duration(minutes: 2)) {
      unawaited(refresh());
    }
  }

  ListingSearchRequest _requestFrom(MarketState value, {String? areaId}) =>
      ListingSearchRequest(
        query: value.query,
        areaId: areaId,
        categoryId: value.categoryId == CategoryCatalog.all
            ? null
            : value.categoryId,
        subcategoryId: value.subcategoryId == CategoryCatalog.all
            ? null
            : value.subcategoryId,
        currencyCode: value.maximumPrice.isFinite ? 'USD' : null,
        maximumPrice: value.maximumPrice.isFinite ? value.maximumPrice : null,
        conditionCode: value.condition == CategoryCatalog.all
            ? null
            : value.condition.toLowerCase().replaceAll(' ', '_'),
        verifiedOnly: value.verifiedOnly ? true : null,
      );

  void _scheduleRefresh() {
    if (!ref.read(liveBackendProvider)) return;
    _refreshTimer?.cancel();
    _refreshTimer = Timer(const Duration(milliseconds: 300), refresh);
  }

  void favorite(String id, {Listing? listing}) {
    final ids = {...state.favorites};
    ids.contains(id) ? ids.remove(id) : ids.add(id);
    final metadata = {...state.localListings};
    final item =
        listing ??
        state.listings.where((item) => item.id == id).firstOrNull ??
        metadata[id];
    if (ids.contains(id) && item != null) metadata[id] = item;
    if (!ids.contains(id) && !state.messages.containsKey(id)) {
      metadata.remove(id);
    }
    state = state.copyWith(favorites: ids, localListings: metadata);
  }

  void search(String query) {
    state = state.copyWith(query: query);
    _scheduleRefresh();
  }

  void filter({
    String? categoryId,
    String? subcategoryId,
    String? condition,
    double? price,
    bool? verified,
  }) {
    final selectedCategory = categoryId ?? state.categoryId;
    final selectedSubcategory =
        subcategoryId ??
        (categoryId != null ? CategoryCatalog.all : state.subcategoryId);
    if (selectedCategory != CategoryCatalog.all) {
      final selected = CategoryCatalog.require(selectedCategory);
      if (selectedSubcategory != CategoryCatalog.all &&
          selected.findSubcategory(selectedSubcategory) == null) {
        throw ArgumentError('Invalid subcategory');
      }
    }
    state = state.copyWith(
      categoryId: selectedCategory,
      subcategoryId: selectedSubcategory,
      condition:
          CategoryCatalog.find(
                selectedCategory,
              )?.conditionApplies(selectedSubcategory) ==
              false
          ? CategoryCatalog.all
          : condition,
      maximumPrice: price,
      verifiedOnly: verified,
    );
    _scheduleRefresh();
  }

  void resetFilters() {
    if (state.defaultSearch) return;
    final loadedAt = _feedLoadedAt;
    final freshFeed =
        state.homeLocation == state.location &&
        loadedAt != null &&
        DateTime.now().difference(loadedAt) < const Duration(minutes: 2);
    _refreshTimer?.cancel();
    _requestSerial++;
    state = state.copyWith(
      categoryId: CategoryCatalog.all,
      subcategoryId: CategoryCatalog.all,
      condition: CategoryCatalog.all,
      query: '',
      maximumPrice: double.infinity,
      verifiedOnly: false,
      listings: state.homeLocation == state.location
          ? state.homeListings
          : null,
      loading: false,
      clearLoadError: true,
    );
    if (!freshFeed) _scheduleRefresh();
  }

  void saveListing(Listing listing) => state = state.copyWith(
    listings: [listing, ...state.listings.where((l) => l.id != listing.id)],
    localListings: {
      ...state.localListings,
      if (state.localListings.containsKey(listing.id)) listing.id: listing,
    },
  );
  void removeListing(String id) => state = state.copyWith(
    listings: state.listings.where((l) => l.id != id).toList(),
  );
  void send(String id, String text, {Listing? listing}) {
    if (text.trim().isEmpty) return;
    final item =
        listing ??
        state.localListings[id] ??
        state.listings.where((item) => item.id == id).firstOrNull;
    final metadata = {...state.localListings};
    if (item != null) metadata[id] = item;
    state = state.copyWith(
      localListings: metadata,
      messages: {
        ...state.messages,
        id: [...?state.messages[id], ChatMessage(text.trim(), mine: true)],
      },
    );
  }

  void request(ServiceRequest request) =>
      state = state.copyWith(requests: [request, ...state.requests]);
  void account({String? name}) => state = state.copyWith(name: name);
  void settings({bool? notifications}) =>
      state = state.copyWith(notifications: notifications);
}
