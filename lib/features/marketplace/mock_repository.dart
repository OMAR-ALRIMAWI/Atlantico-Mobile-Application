import 'models.dart';
import 'marketplace_repository.dart';
import '../categories/category_catalog.dart';
import '../categories/category_fixtures.dart';

/// Local demo fixtures only. Replace this repository when the API phase starts.
class MockMarketplaceRepository implements PublicListingRepository {
  List<MarketOffer> get offers => const [
    MarketOffer('offer-1', '5', 'Sarah K.', 40),
    MarketOffer('offer-2', '6', 'Patrick M.', 85),
  ];
  Map<String, List<ChatMessage>> get messages => const {
    '1': [
      ChatMessage(
        'Hi Alex! Send me a photo of the leak and I can prepare a quote.',
        time: '10:24',
      ),
    ],
    '5': [
      ChatMessage(
        'Hello! Are the headphones still available?',
        mine: true,
        time: 'Yesterday',
      ),
      ChatMessage(
        'Yes, they are. You can try them before buying.',
        time: 'Yesterday',
      ),
    ],
    '6': [
      ChatMessage(
        'The chair is in excellent condition. Shall we arrange a viewing?',
        time: 'Monday',
      ),
    ],
  };
  static const areas = ['Gombe', 'Lingwala', 'Ngaliema', 'Limete', 'Kintambo'];
  List<MarketCategory> get categories => CategoryCatalog.categories;
  List<Listing> get listings => [
    Listing(
      id: '1',
      photos: [
        ListingPhoto(name: 'Home service', asset: 'assets/photos/home.jpg'),
      ],
      featured: true,
      subcategoryId: 'services-plumbing',
      title: 'A reliable fix, right at home',
      categoryId: 'services',
      area: 'Gombe',
      seller: 'Mwamba Plumbing',
      price: 20,
      symbol: '🚿',
      description:
          'Leaking tap or blocked drain? Our local team handles repairs and installation. Send a photo and describe the job for a personal quote.',
    ),
    Listing(
      id: '2',
      photos: [
        ListingPhoto(name: 'Garage', asset: 'assets/photos/mechanic.jpg'),
      ],
      featured: true,
      subcategoryId: 'services-mechanics',
      title: 'Keep your car running smoothly',
      categoryId: 'services',
      area: 'Lingwala',
      seller: 'Garage Kivu Auto',
      price: 35,
      symbol: '🔧',
      description:
          'Vehicle diagnostics, routine maintenance and repairs from an experienced local team. Request a quote before any work begins.',
    ),
    Listing(
      id: '3',
      photos: [ListingPhoto(name: 'Barber', asset: 'assets/photos/barber.jpg')],
      subcategoryId: 'services-barbers',
      title: 'Fresh cuts. Your place or ours.',
      categoryId: 'services',
      area: 'Gombe',
      seller: 'Maison du Style',
      price: 12,
      symbol: '✂️',
      description:
          'Modern haircuts and beard care. Tell us your preferred time and whether you would like a home visit.',
    ),
    Listing(
      id: '4',
      photos: [ListingPhoto(name: 'Camera', asset: 'assets/photos/camera.jpg')],
      subcategoryId: 'services-photography',
      title: 'Your moments, beautifully captured',
      categoryId: 'services',
      area: 'Ngaliema',
      seller: 'Studio Lumière',
      price: 60,
      symbol: '📷',
      description:
          'Portraits, family moments and celebrations. Share the occasion, date and location so we can prepare a tailored quote.',
    ),
    Listing(
      id: '5',
      photos: [
        ListingPhoto(name: 'Headphones', asset: 'assets/photos/headphones.jpg'),
      ],
      featured: true,
      subcategoryId: 'shopping-electronics',
      title: 'Wireless headphones · excellent condition',
      categoryId: 'shopping',
      area: 'Gombe',
      seller: 'Sarah K.',
      price: 45,
      symbol: '🎧',
      kind: ListingKind.product,
      description:
          'Lightly used wireless headphones with original case. Meet locally to inspect the item. No in-app payments.',
    ),
    Listing(
      id: '6',
      photos: [ListingPhoto(name: 'Chair', asset: 'assets/photos/chair.jpg')],
      featured: true,
      subcategoryId: 'furniture-chairs',
      title: 'A cozy corner for your home',
      categoryId: 'furniture',
      area: 'Limete',
      seller: 'Patrick M.',
      price: 95,
      symbol: '🛋️',
      kind: ListingKind.product,
      description:
          'Comfortable accent chair in good condition. Collection in Limete. Message me to arrange a viewing.',
    ),
    ...categoryDemoListings,
  ];

  @override
  Future<List<Listing>> search(ListingSearchRequest request) async => listings
      .where(
        (listing) =>
            (request.categoryId == null ||
                listing.categoryId == request.categoryId) &&
            (request.subcategoryId == null ||
                listing.subcategoryId == request.subcategoryId) &&
            (request.areaId == null ||
                listing.area.toLowerCase() == request.areaId) &&
            (request.verifiedOnly != true || listing.verified) &&
            listing.title.toLowerCase().contains(request.query.toLowerCase()),
      )
      .take(request.limit)
      .toList(growable: false);

  @override
  Future<Listing?> getById(String id) async {
    for (final listing in listings) {
      if (listing.id == id) return listing;
    }
    return null;
  }
}
