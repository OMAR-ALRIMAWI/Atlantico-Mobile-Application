import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/app_failure.dart';
import '../categories/category_catalog.dart';
import '../marketplace/models.dart';
import 'owner_listing_repository.dart';

class SupabaseOwnerListingRepository implements OwnerListingRepository {
  SupabaseOwnerListingRepository(
    this.client, {
    String? Function()? currentUserId,
    this.inlineCollectionPhotos = true,
  }) : _currentUserId = currentUserId ?? (() => client.auth.currentUser?.id);

  static const bucket = 'listing-images';
  static const maxPhotoBytes = 5 * 1024 * 1024;
  static const _signedUrlLifetimeSeconds = 900;

  final SupabaseClient client;
  final bool inlineCollectionPhotos;
  final String? Function() _currentUserId;

  @override
  Future<List<Listing>> listOwn() => _run(() async {
    final listings = <Map<String, dynamic>>[];
    while (true) {
      final previous = listings.isEmpty ? null : listings.last;
      final page = _rows(
        await client.rpc(
          'list_own_listings',
          params: {
            'p_before_created_at': previous?['created_at'],
            'p_before_id': previous?['id'],
            'p_limit': 50,
          },
        ),
      );
      listings.addAll(page);
      if (page.length < 50) break;
    }
    if (listings.isEmpty) return const [];
    if (!inlineCollectionPhotos) {
      final areas = await client.from('areas').select('id,name').order('name');
      return _hydrate(listings, const [], _rows(areas));
    }
    final responses = await Future.wait<Object?>([
      client.rpc(
        'list_own_listing_images',
        params: {'p_listing_ids': listings.map((row) => row['id']).toList()},
      ),
      client.from('areas').select('id,name').order('name'),
    ]);
    return _hydrate(listings, _rows(responses[0]), _rows(responses[1]));
  });

  @override
  Future<Listing?> getOwn(String id) => _run(() async {
    final rows = _rows(
      await client.rpc('get_own_listing', params: {'p_listing_id': id}),
    );
    if (rows.isEmpty) return null;
    final responses = await Future.wait<Object?>([
      client.rpc(
        'list_own_listing_images',
        params: {
          'p_listing_ids': [id],
        },
      ),
      client.from('areas').select('id,name').order('name'),
    ]);
    return (await _hydrate(
      rows,
      _rows(responses[0]),
      _rows(responses[1]),
    )).single;
  });

  @override
  Future<Listing> publish(
    ListingWriteRequest request, {
    void Function(ListingUploadProgress progress)? onProgress,
  }) => _run(() async {
    _validate(request);
    final userId = _currentUserId();
    if (userId == null) {
      throw const AppFailure(
        FailureKind.authentication,
        'Sign in before publishing a listing.',
      );
    }

    // Migration 6 must exist before any draft write. This prevents a partial
    // draft when an older hosted schema lacks the owner media/retry API.
    await client.rpc(
      'list_own_listings',
      params: {'p_before_created_at': null, 'p_before_id': null, 'p_limit': 1},
    );

    await _saveDraft(request, userId);
    final existing = _rows(
      await client.rpc(
        'list_own_listing_images',
        params: {
          'p_listing_ids': [request.id],
        },
      ),
    );
    await _reconcileAndUpload(request, existing, onProgress);

    final ready =
        _rows(
          await client.rpc(
            'list_own_listing_images',
            params: {
              'p_listing_ids': [request.id],
            },
          ),
        ).where(
          (row) =>
              row['listing_id'] == request.id && row['upload_state'] == 'ready',
        );
    if (ready.length != request.photos.length) {
      throw const AppFailure(
        FailureKind.validation,
        'Every selected photo must finish uploading before publication.',
      );
    }
    final updated = await client
        .from('listings')
        .update({'status': ListingStatus.active.name})
        .eq('id', request.id)
        .select('id');
    _requireUpdated(updated);
    return (await getOwn(request.id))!;
  });

  @override
  Future<void> setStatus(String id, ListingStatus status) => _run(() async {
    if (status == ListingStatus.archived) return archive(id);
    final updated = await client
        .from('listings')
        .update({'status': status.name})
        .eq('id', id)
        .select('id');
    _requireUpdated(updated);
  });

  @override
  Future<void> archive(String id) => _run(() async {
    final updated = await client
        .from('listings')
        .update({'status': ListingStatus.archived.name})
        .eq('id', id)
        .select('id');
    _requireUpdated(updated);
  });

  void _requireUpdated(List<Map<String, dynamic>> rows) {
    if (rows.length != 1) {
      throw const AppFailure(
        FailureKind.unavailable,
        'The listing was not updated. Refresh My Ads and retry.',
      );
    }
  }

  Future<void> _saveDraft(ListingWriteRequest request, String userId) async {
    final existing = await getOwn(request.id);
    final values = <String, Object?>{
      'subcategory_id': request.subcategoryId,
      'area_id': request.areaId,
      'title': request.title.trim(),
      'description': request.description.trim(),
      'pricing_mode': request.pricingMode.name,
      'price_amount': request.priceAmount,
      'currency_code': request.currencyCode,
      'salary_period': request.salaryPeriod?.name,
      'condition_code': request.conditionCode,
      'negotiable': request.negotiable,
    };
    if (existing == null) {
      try {
        await client.from('listings').insert({
          'id': request.id,
          'owner_id': userId,
          'client_request_id': request.clientRequestId,
          ...values,
        });
      } on PostgrestException {
        // The first request may have committed even if its response was lost.
        final recovered = await getOwn(request.id);
        if (recovered == null) rethrow;
        if (recovered.clientRequestId != request.clientRequestId) {
          throw const AppFailure(
            FailureKind.validation,
            'This draft does not match the original retry request.',
          );
        }
      }
      return;
    }
    if (existing.clientRequestId != request.clientRequestId) {
      throw const AppFailure(
        FailureKind.validation,
        'This draft does not match the original retry request.',
      );
    }
    if (existing.status != ListingStatus.draft) {
      final updated = await client
          .from('listings')
          .update({'status': ListingStatus.draft.name})
          .eq('id', request.id)
          .select('id');
      _requireUpdated(updated);
    }
    final updated = await client
        .from('listings')
        .update(values)
        .eq('id', request.id)
        .select('id');
    _requireUpdated(updated);
  }

  Future<void> _reconcileAndUpload(
    ListingWriteRequest request,
    List<Map<String, dynamic>> existing,
    void Function(ListingUploadProgress progress)? onProgress,
  ) async {
    final planned = assignListingPhotoPositions(request.photos);
    final desiredRemoteIds = request.photos
        .map((photo) => photo.id)
        .whereType<String>()
        .toSet();
    final localPhotos = planned
        .where((entry) => !entry.photo.isUploaded)
        .toList(growable: false);
    final localByPosition = {
      for (final entry in localPhotos) entry.position: entry.photo,
    };

    for (final row in existing) {
      final id = row['id'] as String;
      final position = (row['position'] as num).toInt();
      final localPhoto = localByPosition[position];
      final expectedExtension = localPhoto?.bytes == null
          ? null
          : _imageType(localPhoto!.name, localPhoto.bytes!).extension;
      final keepPendingRetry =
          row['upload_state'] == 'pending' &&
          expectedExtension != null &&
          (row['object_key'] as String).endsWith('.$expectedExtension');
      if (desiredRemoteIds.contains(id) || keepPendingRetry) continue;
      final key = row['object_key'] as String;
      await client.storage.from(bucket).remove([key]);
      await client.rpc('remove_listing_image', params: {'p_image_id': id});
    }

    final current = _rows(
      await client.rpc(
        'list_own_listing_images',
        params: {
          'p_listing_ids': [request.id],
        },
      ),
    );

    onProgress?.call(
      ListingUploadProgress(completed: 0, total: localPhotos.length),
    );
    var completed = 0;
    for (final entry in localPhotos) {
      final bytes = entry.photo.bytes!;
      final type = _imageType(entry.photo.name, bytes);
      final pending = current.cast<Map<String, dynamic>?>().firstWhere(
        (row) =>
            row!['upload_state'] == 'pending' &&
            (row['position'] as num).toInt() == entry.position,
        orElse: () => null,
      );
      final reservation =
          pending ??
          _singleRow(
            await client.rpc(
              'reserve_listing_image',
              params: {
                'p_listing_id': request.id,
                'p_position': entry.position,
                'p_extension': type.extension,
              },
            ),
          );
      final key = reservation['object_key'] as String;
      try {
        await client.storage
            .from(bucket)
            .uploadBinary(
              key,
              bytes,
              fileOptions: FileOptions(contentType: type.contentType),
            );
      } on StorageException catch (error) {
        final duplicate =
            (error.statusCode == '400' || error.statusCode == '409') &&
            (error.message.toLowerCase().contains('already exists') ||
                error.error?.toLowerCase() == 'duplicate');
        if (!duplicate) rethrow;
      }
      await client.rpc(
        'finalize_listing_image',
        params: {'p_image_id': reservation['id']},
      );
      completed++;
      onProgress?.call(
        ListingUploadProgress(completed: completed, total: localPhotos.length),
      );
    }
  }

  void _validate(ListingWriteRequest request) {
    if (request.title.trim().length < 5 ||
        request.description.trim().length < 15 ||
        !CategoryCatalog.categories.any(
          (category) => category.findSubcategory(request.subcategoryId) != null,
        )) {
      throw const AppFailure(
        FailureKind.validation,
        'Complete the required listing details before publication.',
      );
    }
    if (request.photos.isEmpty || request.photos.length > 8) {
      throw const AppFailure(
        FailureKind.validation,
        'Choose between 1 and 8 photos.',
      );
    }
    for (final photo in request.photos.where((photo) => !photo.isUploaded)) {
      final bytes = photo.bytes;
      if (bytes == null || bytes.isEmpty || bytes.length > maxPhotoBytes) {
        throw const AppFailure(
          FailureKind.validation,
          'Each new photo must be a JPEG, PNG, or WebP file up to 5 MiB.',
        );
      }
      _imageType(photo.name, bytes);
    }
    final needsAmount =
        request.pricingMode == ListingPricingMode.fixed ||
        request.pricingMode == ListingPricingMode.salary;
    if (needsAmount &&
        (request.priceAmount == null ||
            !request.priceAmount!.isFinite ||
            request.priceAmount! <= 0 ||
            !const [
              'USD',
              'CDF',
              'EUR',
              'TRY',
            ].contains(request.currencyCode))) {
      throw const AppFailure(
        FailureKind.validation,
        'Fixed prices and salaries require a currency and amount greater than zero.',
      );
    }
    if (needsAmount &&
        (request.priceAmount! -
                    double.parse(request.priceAmount!.toStringAsFixed(2)))
                .abs() >
            0.00000001) {
      throw const AppFailure(
        FailureKind.validation,
        'Use no more than two decimal places.',
      );
    }
    final isJob = request.subcategoryId == 'jobs-postings';
    if (isJob &&
        request.pricingMode != ListingPricingMode.salary &&
        request.pricingMode != ListingPricingMode.contact) {
      throw const AppFailure(
        FailureKind.validation,
        'Job postings use salary or contact pricing.',
      );
    }
    if (request.pricingMode == ListingPricingMode.salary &&
        (!isJob || request.salaryPeriod == null)) {
      throw const AppFailure(
        FailureKind.validation,
        'Salary pricing requires a job posting and salary period.',
      );
    }
    if (!needsAmount &&
        (request.priceAmount != null ||
            request.currencyCode != null ||
            request.salaryPeriod != null)) {
      throw const AppFailure(
        FailureKind.validation,
        'Free and contact pricing cannot include an amount or salary period.',
      );
    }
    if (request.pricingMode == ListingPricingMode.free && request.negotiable) {
      throw const AppFailure(
        FailureKind.validation,
        'Free listings cannot be negotiable.',
      );
    }
  }

  ({String extension, String contentType}) _imageType(
    String name,
    Uint8List bytes,
  ) {
    final lower = name.toLowerCase();
    if ((lower.endsWith('.jpg') || lower.endsWith('.jpeg')) &&
        bytes.length >= 3 &&
        bytes[0] == 0xff &&
        bytes[1] == 0xd8 &&
        bytes[2] == 0xff) {
      return (extension: 'jpg', contentType: 'image/jpeg');
    }
    if (lower.endsWith('.png') &&
        bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4e &&
        bytes[3] == 0x47) {
      return (extension: 'png', contentType: 'image/png');
    }
    if (lower.endsWith('.webp') &&
        bytes.length >= 12 &&
        String.fromCharCodes(bytes.sublist(0, 4)) == 'RIFF' &&
        String.fromCharCodes(bytes.sublist(8, 12)) == 'WEBP') {
      return (extension: 'webp', contentType: 'image/webp');
    }
    throw const AppFailure(
      FailureKind.validation,
      'Only genuine JPEG, PNG, and WebP photos are supported.',
    );
  }

  Future<List<Listing>> _hydrate(
    List<Map<String, dynamic>> listingRows,
    List<Map<String, dynamic>> imageRows,
    List<Map<String, dynamic>> areaRows,
  ) async {
    final areas = {
      for (final row in areaRows) row['id'] as String: row['name'] as String,
    };
    final ready = imageRows
        .where((row) => row['upload_state'] == 'ready')
        .toList(growable: false);
    final urls = <String, String>{};
    if (ready.isNotEmpty) {
      final signed = await client.storage
          .from(bucket)
          .createSignedUrlsResult(
            ready.map((row) => row['object_key'] as String).toList(),
            _signedUrlLifetimeSeconds,
          );
      for (final result in signed) {
        if (result is SignedUrlSuccess) urls[result.path] = result.signedUrl;
      }
    }
    final photos = <String, List<ListingPhoto>>{};
    for (final row in ready) {
      final key = row['object_key'] as String;
      photos
          .putIfAbsent(row['listing_id'] as String, () => [])
          .add(
            ListingPhoto(
              id: row['id'] as String,
              objectKey: key,
              position: (row['position'] as num).toInt(),
              name: key.split('/').last,
              url: urls[key],
            ),
          );
    }
    for (final value in photos.values) {
      value.sort((left, right) => left.position!.compareTo(right.position!));
    }
    return listingRows
        .map(
          (row) => _mapListing(
            row,
            areas[row['area_id']] ?? row['area_id'] as String,
            photos[row['id']] ?? const [],
          ),
        )
        .toList(growable: false);
  }

  Listing _mapListing(
    Map<String, dynamic> row,
    String area,
    List<ListingPhoto> photos,
  ) {
    final subcategoryId = row['subcategory_id'] as String;
    final category = CategoryCatalog.categories.firstWhere(
      (entry) => entry.findSubcategory(subcategoryId) != null,
    );
    final period = row['salary_period'] as String?;
    return Listing(
      id: row['id'] as String,
      clientRequestId: row['client_request_id'] as String,
      title: row['title'] as String,
      categoryId: category.id,
      subcategoryId: subcategoryId,
      area: area,
      seller: 'You',
      symbol: '',
      description: row['description'] as String,
      price: _number(row['price_amount']),
      pricingMode: ListingPricingMode.values.byName(
        row['pricing_mode'] as String,
      ),
      currencyCode: row['currency_code'] as String?,
      salaryPeriod: period == null ? null : SalaryPeriod.values.byName(period),
      kind: category.serviceApplies(subcategoryId)
          ? ListingKind.service
          : ListingKind.product,
      rating: null,
      verified: false,
      photos: photos,
      condition: _condition(row['condition_code'] as String?),
      negotiable: row['negotiable'] as bool,
      status: ListingStatus.values.byName(row['status'] as String),
      featured: _date(row['featured_until'])?.isAfter(DateTime.now()) ?? false,
      createdAt: _date(row['created_at']),
      updatedAt: _date(row['updated_at']),
    );
  }

  List<Map<String, dynamic>> _rows(Object? response) {
    if (response == null) return const [];
    if (response is Map) return [Map<String, dynamic>.from(response)];
    return (response as List)
        .map((row) => Map<String, dynamic>.from(row as Map))
        .toList(growable: false);
  }

  Map<String, dynamic> _singleRow(Object? response) {
    final rows = _rows(response);
    if (rows.length != 1) {
      throw const AppFailure(
        FailureKind.unavailable,
        'The image reservation could not be created.',
      );
    }
    return rows.single;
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

  Future<T> _run<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on AppFailure {
      rethrow;
    } on AuthException {
      throw const AppFailure(
        FailureKind.authentication,
        'Your session expired. Sign in and retry.',
      );
    } on PostgrestException {
      throw const AppFailure(
        FailureKind.unavailable,
        'The listing could not be saved. Your draft is safe to retry.',
      );
    } on StorageException {
      throw const AppFailure(
        FailureKind.unavailable,
        'A photo could not be uploaded. Retry to continue the same draft.',
      );
    } catch (_) {
      throw const AppFailure(
        FailureKind.network,
        'Could not connect. Check your connection and retry this draft.',
      );
    }
  }
}
