import '../marketplace/models.dart';
import 'category_catalog.dart';

/// Additional local fixtures, never presented as live inventory.
final categoryDemoListings =
    [
          ('cars', 'cars-sedan', 'Toyota Corolla sedan, 2017', 11500.0, 'Used'),
          ('cars', 'cars-suv', 'Hyundai Tucson SUV, 2020', 22000.0, 'Good'),
          (
            'real-estate',
            'real-estate-apartments',
            'Two-bedroom apartment in Gombe',
            85000.0,
            'Not applicable',
          ),
          (
            'real-estate',
            'real-estate-houses',
            'Family house with a private garden',
            145000.0,
            'Not applicable',
          ),
          (
            'vehicles',
            'vehicles-motorcycles',
            'City motorcycle, 150 cc',
            1100.0,
            'Used',
          ),
          (
            'vehicles',
            'vehicles-trucks',
            'Light delivery truck',
            18500.0,
            'Good',
          ),
          (
            'spare-parts',
            'parts-engines',
            'Replacement engine water pump',
            65.0,
            'New',
          ),
          ('spare-parts', 'parts-brakes', 'Front brake pad set', 38.0, 'New'),
          (
            'accessories-hardware',
            'hardware-tools',
            'Cordless drill with charger',
            70.0,
            'Good',
          ),
          (
            'accessories-hardware',
            'hardware-fittings',
            'Stainless door handle set',
            18.0,
            'New',
          ),
          (
            'shopping',
            'shopping-phones',
            'Unlocked smartphone, 128 GB',
            180.0,
            'Good',
          ),
          (
            'shopping',
            'shopping-books',
            'French learning book collection',
            25.0,
            'Used',
          ),
          (
            'construction',
            'construction-materials',
            'Cement bags, priced per bag',
            11.0,
            'New',
          ),
          (
            'construction',
            'construction-equipment',
            'Heavy-duty wheelbarrow',
            85.0,
            'Good',
          ),
          (
            'construction',
            'construction-services',
            'Small renovation and tiling team',
            40.0,
            'Service',
          ),
          (
            'machinery-industry',
            'machinery-generators',
            '5 kVA workshop generator',
            950.0,
            'Used',
          ),
          (
            'machinery-industry',
            'machinery-pumps',
            'Industrial water pump',
            320.0,
            'New',
          ),
          (
            'tutors-jobs',
            'tutors-private',
            'Mathematics tutor, secondary level',
            15.0,
            'Service',
          ),
          (
            'tutors-jobs',
            'jobs-postings',
            'Office assistant, local business',
            350.0,
            'Not applicable',
          ),
          (
            'furniture',
            'furniture-sofas',
            'Three-seat fabric sofa',
            240.0,
            'Used',
          ),
          (
            'furniture',
            'furniture-tables',
            'Solid wood dining table',
            150.0,
            'Good',
          ),
        ]
        .asMap()
        .entries
        .map((entry) {
          final (categoryId, subcategoryId, title, price, condition) =
              entry.value;
          final category = CategoryCatalog.require(categoryId);
          return Listing(
            id: 'demo-${entry.key + 7}',
            title: title,
            categoryId: categoryId,
            subcategoryId: subcategoryId,
            area: entry.key.isEven ? 'Gombe' : 'Limete',
            seller: entry.key.isEven ? 'Daniel M.' : 'Amina K.',
            price: price,
            symbol: '',
            description:
                '$title. Local demonstration listing in Kinshasa. Contact the seller for details and arrange an inspection before agreeing any transaction.',
            kind: category.serviceApplies(subcategoryId)
                ? ListingKind.service
                : ListingKind.product,
            condition: condition,
            verified: entry.key % 3 == 0,
            negotiable: entry.key.isEven,
          );
        })
        .toList(growable: false);
