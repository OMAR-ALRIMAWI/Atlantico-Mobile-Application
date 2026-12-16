import '../marketplace/models.dart';

class ListingWriteRequest {
  const ListingWriteRequest({
    required this.id,
    required this.clientRequestId,
    required this.subcategoryId,
    required this.areaId,
    required this.title,
    required this.description,
    required this.pricingMode,
    required this.conditionCode,
    required this.negotiable,
    required this.photos,
    this.priceAmount,
    this.currencyCode,
    this.salaryPeriod,
  });

  final String id, clientRequestId, subcategoryId, areaId, title, description;
  final ListingPricingMode pricingMode;
  final double? priceAmount;
  final String? currencyCode, conditionCode;
  final SalaryPeriod? salaryPeriod;
  final bool negotiable;
  final List<ListingPhoto> photos;
}

class ListingUploadProgress {
  const ListingUploadProgress({required this.completed, required this.total});
  final int completed, total;

  double get fraction => total == 0 ? 1 : completed / total;
}

abstract interface class OwnerListingRepository {
  Future<List<Listing>> listOwn();
  Future<Listing?> getOwn(String id);
  Future<Listing> publish(
    ListingWriteRequest request, {
    void Function(ListingUploadProgress progress)? onProgress,
  });
  Future<void> setStatus(String id, ListingStatus status);
  Future<void> archive(String id);
}

/// Keeps uploaded slots stable. If a full listing has a gap, a newly selected
/// photo fills that slot and is shown at the corresponding cover/order position.
List<({int position, ListingPhoto photo})> assignListingPhotoPositions(
  List<ListingPhoto> photos,
) {
  final used = <int>{
    for (final photo in photos)
      if (photo.isUploaded && photo.position != null) photo.position!,
  };
  var last = used.isEmpty ? 0 : used.reduce((a, b) => a > b ? a : b);
  final assigned = <({int position, ListingPhoto photo})>[];
  for (final photo in photos) {
    if (photo.isUploaded) {
      assigned.add((position: photo.position ?? 1, photo: photo));
      continue;
    }
    final available = [
      for (var slot = 1; slot <= 8; slot++)
        if (!used.contains(slot)) slot,
    ];
    if (available.isEmpty) throw StateError('Too many listing photos.');
    final after = available.where((slot) => slot > last);
    final position = after.isEmpty ? available.first : after.first;
    used.add(position);
    last = position;
    assigned.add((position: position, photo: photo));
  }
  assigned.sort((a, b) => a.position.compareTo(b.position));
  return assigned;
}
