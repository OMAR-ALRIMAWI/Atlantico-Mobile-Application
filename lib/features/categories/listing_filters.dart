import 'category_catalog.dart';
import '../marketplace/models.dart';

class ListingFilters {
  const ListingFilters({
    this.categoryId = CategoryCatalog.all,
    this.subcategoryId = CategoryCatalog.all,
    this.query = '',
    this.minimumPrice = 0,
    this.maximumPrice = double.infinity,
    this.verifiedOnly = false,
    this.condition = CategoryCatalog.all,
  });
  final String categoryId, subcategoryId, query, condition;
  final double minimumPrice, maximumPrice;
  final bool verifiedOnly;
  ListingFilters copyWith({
    String? subcategoryId,
    String? query,
    double? minimumPrice,
    double? maximumPrice,
    bool? verifiedOnly,
    String? condition,
  }) => ListingFilters(
    categoryId: categoryId,
    subcategoryId: subcategoryId ?? this.subcategoryId,
    query: query ?? this.query,
    minimumPrice: minimumPrice ?? this.minimumPrice,
    maximumPrice: maximumPrice ?? this.maximumPrice,
    verifiedOnly: verifiedOnly ?? this.verifiedOnly,
    condition: condition ?? this.condition,
  );
  List<Listing> apply(List<Listing> listings) => listings
      .where(
        (item) =>
            item.status == ListingStatus.active &&
            (categoryId == CategoryCatalog.all ||
                item.categoryId == categoryId) &&
            (subcategoryId == CategoryCatalog.all ||
                item.subcategoryId == subcategoryId) &&
            ((minimumPrice == 0 && !maximumPrice.isFinite) ||
                (item.priceAmount != null &&
                    item.priceAmount! >= minimumPrice &&
                    item.priceAmount! <= maximumPrice)) &&
            (!verifiedOnly || item.verified) &&
            (condition == CategoryCatalog.all || item.condition == condition) &&
            '${item.title} ${item.category} ${item.subcategory} ${item.seller} ${item.area}'
                .toLowerCase()
                .contains(query.trim().toLowerCase()),
      )
      .toList();
}

double listingPriceCeiling(List<Listing> listings, String categoryId) =>
    (listings
                .where(
                  (item) =>
                      categoryId == CategoryCatalog.all ||
                      item.categoryId == categoryId,
                )
                .fold<double>(
                  150,
                  (value, item) => (item.priceAmount ?? 0) > value
                      ? item.priceAmount!
                      : value,
                ) /
            50)
        .ceil() *
    50.0;
