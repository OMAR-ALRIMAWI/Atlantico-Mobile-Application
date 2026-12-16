enum CategorySymbol {
  car,
  property,
  vehicle,
  parts,
  hardware,
  shopping,
  construction,
  machinery,
  services,
  work,
  furniture,
}

class MarketSubcategory {
  const MarketSubcategory(
    this.id,
    this.name, {
    this.isService,
    this.hasCondition,
  });
  final String id, name;
  final bool? isService, hasCondition;
}

class MarketCategory {
  const MarketCategory(
    this.id,
    this.name,
    this.icon,
    this.subcategories, {
    this.isService = false,
    this.hasCondition = true,
  });
  final String id, name;
  final CategorySymbol icon;
  final List<MarketSubcategory> subcategories;
  final bool isService, hasCondition;
  MarketSubcategory? findSubcategory(String id) {
    for (final sub in subcategories) {
      if (sub.id == id) return sub;
    }
    return null;
  }

  bool conditionApplies(String subcategoryId) =>
      findSubcategory(subcategoryId)?.hasCondition ?? hasCondition;
  bool serviceApplies(String subcategoryId) =>
      findSubcategory(subcategoryId)?.isService ?? isService;
}

/// Frontend taxonomy. IDs are API/database keys; names are presentation only.
/// Add categories/subcategories here rather than maintaining screen-specific lists.
abstract final class CategoryCatalog {
  static const all = 'all';
  static const shoppingId = 'shopping';
  static const servicesId = 'services';
  static const defaultSubcategoryId = 'shopping-electronics';
  static const itemConditions = ['New', 'Like new', 'Good', 'Used'];
  static const categories = [
    MarketCategory('cars', 'Cars', CategorySymbol.car, [
      MarketSubcategory('cars-sedan', 'Sedan'),
      MarketSubcategory('cars-suv', 'SUV'),
      MarketSubcategory('cars-hatchback', 'Hatchback'),
      MarketSubcategory('cars-coupe', 'Coupe'),
      MarketSubcategory('cars-pickup', 'Pickup'),
    ]),
    MarketCategory('real-estate', 'Real Estate', CategorySymbol.property, [
      MarketSubcategory('real-estate-apartments', 'Apartments'),
      MarketSubcategory('real-estate-houses', 'Houses'),
      MarketSubcategory('real-estate-land', 'Land'),
      MarketSubcategory('real-estate-commercial', 'Commercial Properties'),
    ], hasCondition: false),
    MarketCategory('vehicles', 'Vehicles', CategorySymbol.vehicle, [
      MarketSubcategory('vehicles-motorcycles', 'Motorcycles'),
      MarketSubcategory('vehicles-trucks', 'Trucks'),
      MarketSubcategory('vehicles-buses', 'Buses'),
      MarketSubcategory('vehicles-boats', 'Boats'),
      MarketSubcategory('vehicles-commercial', 'Commercial Vehicles'),
    ]),
    MarketCategory('spare-parts', 'Spare Parts', CategorySymbol.parts, [
      MarketSubcategory('parts-engines', 'Engine Parts'),
      MarketSubcategory('parts-brakes', 'Brakes'),
      MarketSubcategory('parts-suspension', 'Suspension'),
      MarketSubcategory('parts-body', 'Body Parts'),
      MarketSubcategory('parts-electrical', 'Electrical Parts'),
      MarketSubcategory('parts-tyres', 'Tyres & Wheels'),
    ]),
    MarketCategory(
      'accessories-hardware',
      'Accessories & Hardware',
      CategorySymbol.hardware,
      [
        MarketSubcategory('hardware-tools', 'Tools'),
        MarketSubcategory('hardware-fittings', 'Hardware & Fittings'),
        MarketSubcategory('hardware-lighting', 'Lighting'),
        MarketSubcategory(
          'hardware-vehicle-accessories',
          'Vehicle Accessories',
        ),
        MarketSubcategory('hardware-safety', 'Safety Equipment'),
      ],
    ),
    MarketCategory(
      shoppingId,
      'Second-Hand & New Shopping',
      CategorySymbol.shopping,
      [
        MarketSubcategory('shopping-electronics', 'Electronics'),
        MarketSubcategory('shopping-phones', 'Phones'),
        MarketSubcategory('shopping-clothing', 'Clothing'),
        MarketSubcategory('shopping-appliances', 'Home Appliances'),
        MarketSubcategory('shopping-books', 'Books'),
        MarketSubcategory('shopping-sports', 'Sports Equipment'),
      ],
    ),
    MarketCategory(
      'construction',
      'Construction',
      CategorySymbol.construction,
      [
        MarketSubcategory('construction-materials', 'Materials'),
        MarketSubcategory('construction-equipment', 'Equipment'),
        MarketSubcategory(
          'construction-services',
          'Construction Services',
          isService: true,
          hasCondition: false,
        ),
        MarketSubcategory('construction-flooring', 'Flooring & Tiles'),
        MarketSubcategory('construction-roofing', 'Roofing'),
      ],
    ),
    MarketCategory(
      'machinery-industry',
      'Machinery & Industry',
      CategorySymbol.machinery,
      [
        MarketSubcategory('machinery-industrial', 'Industrial Machines'),
        MarketSubcategory('machinery-generators', 'Generators'),
        MarketSubcategory('machinery-pumps', 'Pumps & Compressors'),
        MarketSubcategory('machinery-workshop', 'Workshop Equipment'),
        MarketSubcategory('machinery-agricultural', 'Agricultural Machinery'),
      ],
    ),
    MarketCategory(
      servicesId,
      'Masters & Services',
      CategorySymbol.services,
      [
        MarketSubcategory('services-plumbing', 'Plumbing'),
        MarketSubcategory('services-mechanics', 'Mechanics'),
        MarketSubcategory('services-barbers', 'Barbers'),
        MarketSubcategory('services-photography', 'Photography'),
        MarketSubcategory('services-electrical', 'Electrical Services'),
        MarketSubcategory('services-cleaning', 'Cleaning'),
      ],
      isService: true,
      hasCondition: false,
    ),
    MarketCategory(
      'tutors-jobs',
      'Private Tutors & Job Postings',
      CategorySymbol.work,
      [
        MarketSubcategory('tutors-private', 'Private Tutors'),
        MarketSubcategory('jobs-postings', 'Job Postings'),
      ],
      isService: true,
      hasCondition: false,
    ),
    MarketCategory('furniture', 'Furniture', CategorySymbol.furniture, [
      MarketSubcategory('furniture-sofas', 'Sofas'),
      MarketSubcategory('furniture-beds', 'Beds'),
      MarketSubcategory('furniture-tables', 'Tables'),
      MarketSubcategory('furniture-chairs', 'Chairs'),
      MarketSubcategory('furniture-wardrobes', 'Wardrobes'),
      MarketSubcategory('furniture-cabinets', 'Cabinets'),
      MarketSubcategory('furniture-office', 'Office Furniture'),
      MarketSubcategory('furniture-outdoor', 'Outdoor Furniture'),
    ]),
  ];

  static MarketCategory? find(String id) {
    for (final category in categories) {
      if (category.id == id) return category;
    }
    return null;
  }

  static MarketCategory require(String id) =>
      find(id) ??
      (throw ArgumentError.value(id, 'categoryId', 'Unknown category'));
  static bool contains(String categoryId, String subcategoryId) =>
      find(categoryId)?.findSubcategory(subcategoryId) != null;
}
