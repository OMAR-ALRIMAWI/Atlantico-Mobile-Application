import 'dart:async';
import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/app_failure.dart';
import '../categories/category_catalog.dart';
import 'marketplace_repository.dart';
import 'models.dart';

class SupabaseMarketplaceRepository implements PublicListingRepository {
  SupabaseMarketplaceRepository(
    this.client, {
    this.inlinePhotos = true,
    this.loadAreaNames,
  });

  static const _listingColumns =
      'id,subcategory_id,area_id,title,description,pricing_mode,price_amount,'
      'currency_code,salary_period,condition_code,negotiable,created_at,updated_at';
  static const _signedUrlLifetimeSeconds = 900;

  final SupabaseClient client;
  final bool inlinePhotos;
  final Future<Map<String, String>> Function()? loadAreaNames;
  Future<Map<String, String>>? _areaNames;
  final _signedUrls = <String, ({String url, DateTime expires})>{};
  final _inFlightSearch = <String, Future<List<Listing>>>{};
  final _photoBatch = <String, Completer<List<ListingPhoto>>>{};
  bool _photoFlushScheduled = false;

  Future<T> _run<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on AppFailure {
      rethrow;
    } on PostgrestException {
      throw const AppFailure(
        FailureKind.unavailable,
        'Listings are temporarily unavailable. Please retry.',
      );
    } on StorageException {
      throw const AppFailure(
        FailureKind.unavailable,
        'Listing photos are temporarily unavailable. Please retry.',
      );
    } catch (_) {
      throw const AppFailure(
        FailureKind.network,
        'Could not connect to the marketplace. Check your connection and retry.',
      );
    }
  }

  @override
  Future<List<Listing>> search(ListingSearchRequest request) {
    final params = <String, Object?>{
      'p_query': request.query.trim(),
      'p_category': request.categoryId,
      'p_subcategory': request.subcategoryId,
      'p_area': request.areaId,
      'p_currency': request.currencyCode,
      'p_min_price': request.minimumPrice,
      'p_max_price': request.maximumPrice,
      'p_condition': request.conditionCode,
      'p_verified': request.verifiedOnly,
      'p_before_created_at': null,
      'p_before_id': null,
      'p_limit': request.limit,
    };
    final key = jsonEncode(params);
    return _inFlightSearch.putIfAbsent(key, () {
      return _run(() async {
        if (!inlinePhotos) _areaNames ??= _loadAreasWithRetry();
        final response = await client.rpc('search_listings', params: params);
        return _hydrate(_rows(response));
      }).whenComplete(() {
        _inFlightSearch.remove(key);
      });
    });
  }

  @override
  Future<Listing?> getById(String id) => _run(() async {
    if (!inlinePhotos) _areaNames ??= _loadAreasWithRetry();
    final (row, sellers) = await (
      client
          .from('listings')
          .select(_listingColumns)
          .eq('id', id)
          .maybeSingle(),
      listingSeller(id),
    ).wait;
    if (row == null) return null;
    if (sellers.isEmpty) return null;
    final seller = sellers.single;
    final enriched = <String, dynamic>{
      ...row,
      'seller_id': seller['id'],
      'seller_display_name': seller['display_name'],
      'seller_verified': seller['verified'],
      'seller_joined_at': seller['joined_at'],
      'is_featured': false,
    };
    return (await _hydrate([enriched])).single;
  });

  Future<List<Map<String, dynamic>>> listingSeller(String id) async => _rows(
    await client.rpc('get_listing_seller', params: {'p_listing_id': id}),
  );

  Future<Map<String, dynamic>?> publicSeller(String id) => _run(
    () async => await client
        .rpc('get_public_seller', params: {'p_seller_id': id})
        .maybeSingle(),
  );

  Future<List<Listing>> sellerListings(String id, {Listing? before}) => _run(
    () async {
      final rows = _rows(
        await client.rpc(
          'list_public_seller_listings',
          params: {
            'p_seller_id': id,
            'p_before_created_at': before?.createdAt?.toUtc().toIso8601String(),
            'p_before_id': before?.id,
            'p_limit': sellerPageSize,
          },
        ),
      );
      return _hydrate(rows);
    },
  );

  static const sellerPageSize = 24;

  List<Map<String, dynamic>> _rows(Object? response) => (response as List)
      .map((row) => Map<String, dynamic>.from(row as Map))
      .toList(growable: false);

  Future<List<Listing>> _hydrate(List<Map<String, dynamic>> rows) async {
    if (rows.isEmpty) return const [];
    final (areas, photos) = await (
      _areaNames ??= _loadAreasWithRetry(),
      inlinePhotos
          ? _loadPhotos(rows.map((row) => row['id'] as String))
          : Future.value(const <String, List<ListingPhoto>>{}),
    ).wait;
    return rows
        .map((row) => _mapListing(row, areas, photos[row['id']] ?? const []))
        .toList(growable: false);
  }

  Future<List<ListingPhoto>> photosFor(String listingId) {
    final existing = _photoBatch[listingId];
    if (existing != null) return existing.future;
    final result = _photoBatch[listingId] = Completer<List<ListingPhoto>>();
    if (!_photoFlushScheduled) {
      _photoFlushScheduled = true;
      Timer.run(_flushPhotos);
    }
    return result.future;
  }

  Future<void> _flushPhotos() async {
    _photoFlushScheduled = false;
    final pending = {
      for (final entry in _photoBatch.entries)
        if (!_photoFetching.contains(entry.key)) entry.key: entry.value,
    };
    if (pending.isEmpty) return;
    _photoFetching.addAll(pending.keys);
    final results = await _loadPhotos(pending.keys);
    for (final entry in pending.entries) {
      _photoFetching.remove(entry.key);
      _photoBatch.remove(entry.key);
      entry.value.complete(results[entry.key] ?? const []);
    }
  }

  final _photoFetching = <String>{};

  Future<Map<String, String>> _loadAreasWithRetry() async {
    try {
      return await (loadAreaNames?.call() ?? _loadAreaNames());
    } catch (_) {
      _areaNames = null;
      return const {};
    }
  }

  Future<Map<String, String>> _loadAreaNames() async {
    final rows = await client.from('areas').select('id,name').order('name');
    return {for (final row in rows) row['id'] as String: row['name'] as String};
  }

  Future<Map<String, List<ListingPhoto>>> _loadPhotos(
    Iterable<String> listingIds,
  ) async {
    try {
      final ids = listingIds.toList(growable: false);
      final rows = await client
          .from('listing_images')
          .select('listing_id,object_key,position')
          .inFilter('listing_id', ids)
          .order('position');
      if (rows.isEmpty) return const {};
      final now = DateTime.now();
      _signedUrls.removeWhere((_, entry) => !entry.expires.isAfter(now));
      final paths = rows
          .map((row) => row['object_key'] as String)
          .where((key) => !_signedUrls.containsKey(key))
          .toSet()
          .toList(growable: false);
      if (paths.isNotEmpty) {
        final signed = await client.storage
            .from('listing-images')
            .createSignedUrlsResult(paths, _signedUrlLifetimeSeconds);
        for (final result in signed.whereType<SignedUrlSuccess>()) {
          _signedUrls[result.path] = (
            url: result.signedUrl,
            expires: now.add(const Duration(minutes: 12)),
          );
        }
      }
      final photos = <String, List<ListingPhoto>>{};
      for (final row in rows) {
        final key = row['object_key'] as String;
        final url = _signedUrls[key]?.url;
        if (url == null) continue;
        photos
            .putIfAbsent(row['listing_id'] as String, () => [])
            .add(ListingPhoto(name: key.split('/').last, url: url));
      }
      while (_signedUrls.length > 512) {
        _signedUrls.remove(_signedUrls.keys.first);
      }
      return photos;
    } catch (_) {
      // A media failure must not hide otherwise readable listing text.
      return const {};
    }
  }

  Listing _mapListing(
    Map<String, dynamic> row,
    Map<String, String> areas,
    List<ListingPhoto> photos,
  ) {
    final subcategoryId = row['subcategory_id'] as String;
    final category = CategoryCatalog.categories.firstWhere(
      (entry) => entry.findSubcategory(subcategoryId) != null,
      orElse: () => throw const AppFailure(
        FailureKind.unavailable,
        'A listing uses an unsupported category.',
      ),
    );
    final pricingMode = ListingPricingMode.values.byName(
      row['pricing_mode'] as String,
    );
    final salaryValue = row['salary_period'] as String?;
    return Listing(
      id: row['id'] as String,
      title: row['title'] as String,
      categoryId: category.id,
      subcategoryId: subcategoryId,
      area: areas[row['area_id']] ?? row['area_id'] as String,
      seller: row['seller_display_name'] as String,
      sellerId: row['seller_id'] as String,
      price: _number(row['price_amount']),
      pricingMode: pricingMode,
      currencyCode: row['currency_code'] as String?,
      salaryPeriod: salaryValue == null
          ? null
          : SalaryPeriod.values.byName(salaryValue),
      symbol: '',
      description: row['description'] as String,
      kind: category.serviceApplies(subcategoryId)
          ? ListingKind.service
          : ListingKind.product,
      rating: null,
      verified: row['seller_verified'] as bool,
      photos: photos,
      condition: _condition(row['condition_code'] as String?),
      negotiable: row['negotiable'] as bool,
      featured: row['is_featured'] as bool? ?? false,
      createdAt: _date(row['created_at']),
      updatedAt: _date(row['updated_at']),
      sellerJoinedAt: _date(row['seller_joined_at']),
    );
  }

  double? _number(Object? value) => switch (value) {
    null => null,
    num number => number.toDouble(),
    String text => double.tryParse(text),
    _ => null,
  };

  DateTime? _date(Object? value) => value is String
      ? DateTime.tryParse(value)
      : value is DateTime
      ? value
      : null;

  String _condition(String? value) => switch (value) {
    'new' => 'New',
    'like_new' => 'Like new',
    'good' => 'Good',
    'used' => 'Used',
    _ => 'Not applicable',
  };
}
