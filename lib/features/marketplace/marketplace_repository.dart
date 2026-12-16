import 'models.dart';

class ListingSearchRequest {
  const ListingSearchRequest({
    this.query = '',
    this.categoryId,
    this.subcategoryId,
    this.areaId,
    this.currencyCode,
    this.minimumPrice,
    this.maximumPrice,
    this.conditionCode,
    this.verifiedOnly,
    this.limit = 50,
  });

  final String query;
  final String? categoryId, subcategoryId, areaId, currencyCode, conditionCode;
  final double? minimumPrice, maximumPrice;
  final bool? verifiedOnly;
  final int limit;
}

/// Read-only public marketplace boundary. Private/member features use separate
/// repositories when their integration phase begins.
abstract interface class PublicListingRepository {
  Future<List<Listing>> search(ListingSearchRequest request);
  Future<Listing?> getById(String id);
}
