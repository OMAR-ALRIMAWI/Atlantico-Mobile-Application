import 'dart:typed_data';
import '../categories/category_catalog.dart';

enum ListingKind { service, product }

enum ListingStatus { draft, active, pending, sold, archived }

enum ListingPricingMode { fixed, free, contact, salary }

enum SalaryPeriod { hour, month, year }

class ListingPhoto {
  const ListingPhoto({
    required this.name,
    this.asset,
    this.url,
    this.bytes,
    this.id,
    this.objectKey,
    this.position,
  });
  final String name;
  final String? asset, url, id, objectKey;
  final Uint8List? bytes;
  final int? position;

  bool get isUploaded => id != null && objectKey != null;
}

class Listing {
  const Listing({
    required this.id,
    required this.title,
    required this.categoryId,
    required this.subcategoryId,
    required this.area,
    required this.seller,
    required this.symbol,
    required this.description,
    double? price,
    this.pricingMode = ListingPricingMode.fixed,
    this.currencyCode = 'USD',
    this.salaryPeriod,
    this.kind = ListingKind.service,
    this.rating = 4.8,
    this.verified = true,
    this.photos = const [],
    this.condition = 'Good',
    this.negotiable = false,
    this.status = ListingStatus.active,
    this.featured = false,
    this.sellerId,
    this.createdAt,
    this.updatedAt,
    this.sellerJoinedAt,
    this.clientRequestId,
  }) : priceAmount = price;
  final String id,
      title,
      categoryId,
      subcategoryId,
      area,
      seller,
      symbol,
      description;
  final String? sellerId, currencyCode, clientRequestId;
  String get category => CategoryCatalog.require(categoryId).name;
  String get subcategory =>
      CategoryCatalog.require(
        categoryId,
      ).findSubcategory(subcategoryId)?.name ??
      '';
  final double? priceAmount, rating;
  final ListingPricingMode pricingMode;
  final SalaryPeriod? salaryPeriod;
  final DateTime? createdAt, updatedAt, sellerJoinedAt;
  final bool verified;
  final ListingKind kind;
  final List<ListingPhoto> photos;
  final String condition;
  final bool negotiable, featured;
  final ListingStatus status;
  // Compatibility for the mocked listing editor until creation moves to Supabase.
  double get price => priceAmount ?? 0;
  String get priceLabel => priceLabelFor((message) => message);

  String priceLabelFor(String Function(String) translate) {
    final amount = priceAmount;
    final formatted = amount == null
        ? ''
        : amount == amount.roundToDouble()
        ? amount.toStringAsFixed(0)
        : amount.toStringAsFixed(2);
    final currency = switch (currencyCode) {
      'USD' => r'$',
      'EUR' => '€',
      'GBP' => '£',
      'TRY' => '₺',
      null || '' => '',
      final code => '$code ',
    };
    return switch (pricingMode) {
      ListingPricingMode.fixed => '$currency$formatted',
      ListingPricingMode.free => translate('Free'),
      ListingPricingMode.contact => translate('Contact seller'),
      ListingPricingMode.salary =>
        '$currency$formatted / ${translate(salaryPeriod?.name ?? 'period')}',
    };
  }

  Listing copyWith({
    String? title,
    String? categoryId,
    String? subcategoryId,
    String? area,
    double? price,
    String? description,
    ListingStatus? status,
    bool? featured,
    ListingPricingMode? pricingMode,
    String? currencyCode,
    SalaryPeriod? salaryPeriod,
    List<ListingPhoto>? photos,
    String? condition,
    bool? negotiable,
  }) => Listing(
    id: id,
    title: title ?? this.title,
    categoryId: categoryId ?? this.categoryId,
    subcategoryId: subcategoryId ?? this.subcategoryId,
    area: area ?? this.area,
    seller: seller,
    price: price ?? this.price,
    pricingMode: pricingMode ?? this.pricingMode,
    currencyCode: currencyCode ?? this.currencyCode,
    salaryPeriod: salaryPeriod ?? this.salaryPeriod,
    symbol: symbol,
    description: description ?? this.description,
    kind: kind,
    rating: rating,
    verified: verified,
    photos: photos ?? this.photos,
    condition: condition ?? this.condition,
    negotiable: negotiable ?? this.negotiable,
    status: status ?? this.status,
    featured: featured ?? this.featured,
    sellerId: sellerId,
    createdAt: createdAt,
    updatedAt: updatedAt,
    sellerJoinedAt: sellerJoinedAt,
    clientRequestId: clientRequestId,
  );
}

class ChatMessage {
  const ChatMessage(this.text, {this.mine = false, this.time = 'Now'});
  final String text;
  final bool mine;
  final String time;
}

class MarketOffer {
  const MarketOffer(
    this.id,
    this.listingId,
    this.sender,
    this.amount, {
    this.status = 'Waiting for your reply',
  });
  final String id, listingId, sender, status;
  final double amount;
  MarketOffer respond(String response) =>
      MarketOffer(id, listingId, sender, amount, status: response);
}

class ServiceRequest {
  const ServiceRequest(this.title, this.category, this.description, this.area);
  final String title, category, description, area;
}
