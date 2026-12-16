import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_failure.dart';
import '../auth/auth_providers.dart';
import '../categories/category_catalog.dart';
import '../categories/category_view_model.dart';
import '../marketplace/models.dart';
import '../marketplace/view_model.dart';
import '../marketplace/public_seller_screen.dart';
import 'owner_listing_providers.dart';
import 'owner_listing_repository.dart';
import 'photo_repository.dart';

final listingDraftProvider =
    NotifierProvider<ListingDraftViewModel, ListingDraft>(
      ListingDraftViewModel.new,
    );

class ListingDraft {
  const ListingDraft({
    this.step = 0,
    this.title = '',
    this.description = '',
    this.price = '',
    this.pricingMode = ListingPricingMode.fixed,
    this.currencyCode = 'USD',
    this.salaryPeriod,
    this.categoryId = CategoryCatalog.shoppingId,
    this.subcategoryId = CategoryCatalog.defaultSubcategoryId,
    this.area = 'Gombe',
    this.condition = 'Good',
    this.negotiable = false,
    this.kind = ListingKind.product,
    this.photos = const [],
    this.listingId,
    this.clientRequestId,
    this.editId,
    this.error,
    this.busy = false,
    this.loading = false,
    this.uploadCompleted = 0,
    this.uploadTotal = 0,
  });

  final int step, uploadCompleted, uploadTotal;
  final String title,
      description,
      price,
      currencyCode,
      categoryId,
      subcategoryId,
      area,
      condition;
  final bool negotiable, busy, loading;
  final ListingKind kind;
  final ListingPricingMode pricingMode;
  final SalaryPeriod? salaryPeriod;
  final List<ListingPhoto> photos;
  final String? listingId, clientRequestId, editId, error;

  String get category => CategoryCatalog.require(categoryId).name;
  String get subcategory =>
      CategoryCatalog.require(
        categoryId,
      ).findSubcategory(subcategoryId)?.name ??
      '';
  double get uploadFraction =>
      uploadTotal == 0 ? 0 : uploadCompleted / uploadTotal;

  ListingDraft copyWith({
    int? step,
    String? title,
    String? description,
    String? price,
    ListingPricingMode? pricingMode,
    String? currencyCode,
    SalaryPeriod? salaryPeriod,
    bool clearSalaryPeriod = false,
    String? categoryId,
    String? subcategoryId,
    String? area,
    String? condition,
    bool? negotiable,
    bool? busy,
    bool? loading,
    ListingKind? kind,
    List<ListingPhoto>? photos,
    String? error,
    bool clearError = false,
    int? uploadCompleted,
    int? uploadTotal,
  }) => ListingDraft(
    step: step ?? this.step,
    title: title ?? this.title,
    description: description ?? this.description,
    price: price ?? this.price,
    pricingMode: pricingMode ?? this.pricingMode,
    currencyCode: currencyCode ?? this.currencyCode,
    salaryPeriod: clearSalaryPeriod ? null : salaryPeriod ?? this.salaryPeriod,
    categoryId: categoryId ?? this.categoryId,
    subcategoryId: subcategoryId ?? this.subcategoryId,
    area: area ?? this.area,
    condition: condition ?? this.condition,
    negotiable: negotiable ?? this.negotiable,
    busy: busy ?? this.busy,
    loading: loading ?? this.loading,
    kind: kind ?? this.kind,
    photos: photos ?? this.photos,
    listingId: listingId,
    clientRequestId: clientRequestId,
    editId: editId,
    error: clearError ? null : error ?? this.error,
    uploadCompleted: uploadCompleted ?? this.uploadCompleted,
    uploadTotal: uploadTotal ?? this.uploadTotal,
  );
}

class ListingDraftViewModel extends Notifier<ListingDraft> {
  @override
  ListingDraft build() => const ListingDraft();

  void start([Listing? item]) {
    final id = item?.id ?? _uuidV4();
    state = item == null
        ? ListingDraft(
            area: ref.read(marketProvider).location == allNeighborhoods
                ? 'Gombe'
                : ref.read(marketProvider).location,
            listingId: id,
            clientRequestId: _uuidV4(),
          )
        : ListingDraft(
            listingId: item.id,
            clientRequestId: item.clientRequestId ?? item.id,
            editId: item.id,
            title: item.title,
            description: item.description,
            price: item.priceAmount == null
                ? ''
                : item.priceAmount!
                      .toStringAsFixed(2)
                      .replaceFirst(RegExp(r'\.?0+$'), ''),
            pricingMode: item.pricingMode,
            currencyCode: item.currencyCode ?? 'USD',
            salaryPeriod: item.salaryPeriod,
            categoryId: item.categoryId,
            subcategoryId: item.subcategoryId,
            area: item.area,
            condition: item.condition,
            negotiable: item.negotiable,
            photos: item.photos,
            kind: item.kind,
          );
  }

  Future<void> startById(String? id) async {
    if (id == null) {
      start();
      return;
    }
    if (!ref.read(liveBackendProvider)) {
      final matches = ref
          .read(marketProvider)
          .listings
          .where((listing) => listing.id == id);
      start(matches.isEmpty ? null : matches.first);
      return;
    }
    state = ListingDraft(
      listingId: id,
      clientRequestId: id,
      editId: id,
      loading: true,
    );
    try {
      final item = await ref.read(ownerListingRepositoryProvider).getOwn(id);
      if (item == null) {
        state = state.copyWith(
          loading: false,
          error: 'This listing is unavailable or does not belong to you.',
        );
        return;
      }
      start(item);
    } on AppFailure catch (error) {
      state = state.copyWith(loading: false, error: error.message);
    }
  }

  void update({
    String? title,
    String? description,
    String? price,
    ListingPricingMode? pricingMode,
    String? currencyCode,
    SalaryPeriod? salaryPeriod,
    String? categoryId,
    String? subcategoryId,
    String? area,
    String? condition,
    bool? negotiable,
    ListingKind? kind,
  }) {
    var selectedCategory = CategoryCatalog.require(
      categoryId ?? state.categoryId,
    );
    var selectedSubcategory =
        subcategoryId ??
        (categoryId == null
            ? state.subcategoryId
            : selectedCategory.subcategories.first.id);
    if (kind != null &&
        categoryId == null &&
        subcategoryId == null &&
        selectedCategory.serviceApplies(selectedSubcategory) !=
            (kind == ListingKind.service)) {
      selectedCategory = CategoryCatalog.require(
        kind == ListingKind.service
            ? CategoryCatalog.servicesId
            : CategoryCatalog.shoppingId,
      );
      selectedSubcategory = selectedCategory.subcategories.first.id;
    }
    if (selectedCategory.findSubcategory(selectedSubcategory) == null) {
      throw ArgumentError(
        'Choose a subcategory belonging to the selected category.',
      );
    }
    final isJob = selectedSubcategory == 'jobs-postings';
    var selectedPricing = pricingMode ?? state.pricingMode;
    if (isJob &&
        selectedPricing != ListingPricingMode.salary &&
        selectedPricing != ListingPricingMode.contact) {
      selectedPricing = ListingPricingMode.contact;
    } else if (!isJob && selectedPricing == ListingPricingMode.salary) {
      selectedPricing = ListingPricingMode.contact;
    }
    final service = selectedCategory.serviceApplies(selectedSubcategory);
    final selectedCondition = condition ?? state.condition;
    state = state.copyWith(
      title: title,
      description: description,
      price: price,
      pricingMode: selectedPricing,
      currencyCode: currencyCode,
      salaryPeriod: salaryPeriod,
      clearSalaryPeriod: selectedPricing != ListingPricingMode.salary,
      categoryId: selectedCategory.id,
      subcategoryId: selectedSubcategory,
      area: area,
      condition: selectedCategory.conditionApplies(selectedSubcategory)
          ? (CategoryCatalog.itemConditions.contains(selectedCondition)
                ? selectedCondition
                : 'Good')
          : (service ? 'Service' : 'Not applicable'),
      negotiable: selectedPricing == ListingPricingMode.free
          ? false
          : negotiable,
      kind: service ? ListingKind.service : ListingKind.product,
      clearError: true,
    );
  }

  void sample() => state = state.copyWith(
    photos: [
      ...state.photos,
      const ListingPhoto(
        name: 'Sample headphones',
        asset: 'assets/photos/headphones.jpg',
      ),
    ].take(8).toList(),
    clearError: true,
  );

  Future<void> pick(bool camera) async {
    state = state.copyWith(busy: true, clearError: true);
    try {
      final photos = await ref.read(photoPickerProvider).pick(camera: camera);
      final selected = [...state.photos, ...photos].take(8).toList();
      state = state.copyWith(
        photos: ref.read(liveBackendProvider)
            ? assignListingPhotoPositions(
                selected,
              ).map((entry) => entry.photo).toList()
            : selected,
        busy: false,
      );
    } catch (_) {
      state = state.copyWith(
        busy: false,
        error:
            'Could not open ${camera ? 'camera' : 'gallery'}. Check device permissions and retry.',
      );
    }
  }

  void removePhoto(int index) => state = state.copyWith(
    photos: [...state.photos]..removeAt(index),
    clearError: true,
  );

  void goTo(int step) =>
      state = state.copyWith(step: step.clamp(0, 4), clearError: true);

  bool next() {
    final error = _stepError(state.step);
    if (error != null) {
      state = state.copyWith(error: error);
      return false;
    }
    goTo(state.step + 1);
    return true;
  }

  String? _stepError(int step) {
    switch (step) {
      case 0:
        if (state.photos.isEmpty || state.photos.length > 8) {
          return 'Add between 1 and 8 photos to continue.';
        }
        if (ref.read(liveBackendProvider) &&
            state.photos.any(
              (photo) => !photo.isUploaded && photo.bytes == null,
            )) {
          return 'Choose real gallery or camera photos before publishing.';
        }
      case 1:
        if (!CategoryCatalog.contains(state.categoryId, state.subcategoryId)) {
          return 'Choose a valid category and subcategory.';
        }
      case 2:
        if (state.title.trim().length < 5 ||
            state.description.trim().length < 15) {
          return 'Add a title of at least 5 characters and a description of at least 15 characters.';
        }
      case 3:
        final amount = double.tryParse(state.price);
        final needsAmount =
            state.pricingMode == ListingPricingMode.fixed ||
            state.pricingMode == ListingPricingMode.salary;
        if (needsAmount &&
            (amount == null || !amount.isFinite || amount <= 0)) {
          return 'Fixed prices and salaries need an amount greater than zero.';
        }
        if (needsAmount &&
            (amount! - double.parse(amount.toStringAsFixed(2))).abs() >
                0.00000001) {
          return 'Use no more than two decimal places.';
        }
        if (state.pricingMode == ListingPricingMode.salary &&
            state.salaryPeriod == null) {
          return 'Choose whether the salary is hourly, monthly, or yearly.';
        }
        if (state.subcategoryId == 'jobs-postings' &&
            state.pricingMode != ListingPricingMode.salary &&
            state.pricingMode != ListingPricingMode.contact) {
          return 'Job postings use salary or contact pricing.';
        }
      default:
        return null;
    }
    return null;
  }

  Listing preview() {
    final amount = switch (state.pricingMode) {
      ListingPricingMode.fixed ||
      ListingPricingMode.salary => double.tryParse(state.price),
      _ => null,
    };
    return Listing(
      id: state.editId ?? state.listingId ?? 'preview',
      clientRequestId: state.clientRequestId,
      title: state.title.trim(),
      categoryId: state.categoryId,
      subcategoryId: state.subcategoryId,
      area: state.area,
      seller: ref.read(marketProvider).name,
      price: amount,
      pricingMode: state.pricingMode,
      currencyCode: amount == null ? null : state.currencyCode,
      salaryPeriod: state.pricingMode == ListingPricingMode.salary
          ? state.salaryPeriod
          : null,
      symbol: '',
      description: state.description.trim(),
      kind: state.kind,
      verified: false,
      photos: state.photos,
      condition: state.condition,
      negotiable: state.negotiable,
      status: ListingStatus.active,
    );
  }

  Future<bool> publish() async {
    for (var step = 0; step < 4; step++) {
      final error = _stepError(step);
      if (error != null) {
        state = state.copyWith(step: step, error: error);
        return false;
      }
    }
    state = state.copyWith(
      busy: true,
      uploadCompleted: 0,
      uploadTotal: state.photos.where((photo) => !photo.isUploaded).length,
      clearError: true,
    );
    if (!ref.read(liveBackendProvider)) {
      final item = preview();
      ref
          .read(marketProvider.notifier)
          .saveListing(
            Listing(
              id:
                  state.editId ??
                  'local-${DateTime.now().microsecondsSinceEpoch}',
              clientRequestId: item.clientRequestId,
              title: item.title,
              categoryId: item.categoryId,
              subcategoryId: item.subcategoryId,
              area: item.area,
              seller: item.seller,
              price: item.priceAmount,
              pricingMode: item.pricingMode,
              currencyCode: item.currencyCode,
              salaryPeriod: item.salaryPeriod,
              symbol: '',
              description: item.description,
              kind: item.kind,
              verified: false,
              photos: item.photos,
              condition: item.condition,
              negotiable: item.negotiable,
            ),
          );
      state = state.copyWith(busy: false);
      return true;
    }

    try {
      final item = preview();
      final published = await ref
          .read(ownerListingRepositoryProvider)
          .publish(
            ListingWriteRequest(
              id: state.listingId!,
              clientRequestId: state.clientRequestId!,
              subcategoryId: state.subcategoryId,
              areaId: state.area.toLowerCase().replaceAll(' ', '-'),
              title: item.title,
              description: item.description,
              pricingMode: state.pricingMode,
              priceAmount: item.priceAmount,
              currencyCode: item.currencyCode,
              salaryPeriod: item.salaryPeriod,
              conditionCode: _conditionCode(state.condition),
              negotiable: state.negotiable,
              photos: state.photos,
            ),
            onProgress: (progress) {
              state = state.copyWith(
                uploadCompleted: progress.completed,
                uploadTotal: progress.total,
              );
            },
          );
      start(published);
      ref.invalidate(myListingsProvider);
      ref.invalidate(marketProvider);
      ref.invalidate(listingDetailProvider);
      ref.invalidate(listingPhotosProvider);
      ref.invalidate(publicSellerProvider);
      ref.invalidate(sellerListingsProvider);
      ref.invalidate(categorySourceProvider);
      ref.invalidate(categoryQueryProvider);
      return true;
    } on AppFailure catch (error) {
      state = state.copyWith(busy: false, error: error.message);
      return false;
    }
  }

  String? _conditionCode(String condition) => switch (condition) {
    'New' => 'new',
    'Like new' => 'like_new',
    'Good' => 'good',
    'Used' => 'used',
    _ => null,
  };

  String _uuidV4() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }
}
