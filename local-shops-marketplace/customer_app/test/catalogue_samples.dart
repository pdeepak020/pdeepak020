import 'package:local_shops_marketplace/core/catalogue_models.dart';

Map<String, dynamic> _health(
  String level,
  String nutrient,
  double amount,
  String rating,
) => {
  'level': level,
  'nutrient': nutrient,
  'amount': amount,
  'rating': rating,
  'per': '100 g',
};

Map<String, dynamic> itemJson(
  int id,
  String brand,
  String name, {
  int price = 1000,
  int mrp = 1200,
  int stock = 9,
  String pack = '100 g',
  Map<String, dynamic>? health,
  Map<String, double>? nutrition,
}) => {
  'product': {
    'id': id,
    'shop_id': 1,
    'name': name,
    'brand': brand,
    'image_url': null,
    'unit': 'packet',
    'pack_size': pack,
    'nutrition': nutrition,
    'price_paise': price,
    'mrp_paise': mrp,
    'stock_quantity': stock,
    'is_available': true,
    'is_sample': true,
  },
  'aisle': 'biscuits',
  'kind': 'biscuits',
  'health': health,
  'shop_name': 'Sharma Daily Needs and General Store',
  'distance_km': 0.4,
  'is_open': true,
  'opening_time': '08:00',
  'eta_minutes': 16,
  'shop_count': 3,
};

final glucose = itemJson(
  1,
  'Parle-G',
  'Glucose biscuits',
  health: _health('limit', 'sugar_g', 25.5, 'high'),
  nutrition: {'sugar_g': 25.5, 'saturated_fat_g': 6, 'salt_g': 0.74},
);
final marie = itemJson(
  2,
  'Britannia NutriChoice Family Pack',
  'Marie biscuits with a rather long product name',
  price: 90000,
  mrp: 123800,
  pack: '248 g',
  stock: 2,
  health: _health('okay', 'sugar_g', 12, 'medium'),
);
final makhana = itemJson(
  3,
  'Zoff',
  'Makhana',
  price: 500,
  health: _health('good', 'fibre_g', 11.6, 'high'),
);
final soap = itemJson(4, 'Local', 'Bath soap', mrp: 1000);

final catalogueJson = [glucose, marie, makhana, soap];

final homeJson = <String, dynamic>{
  'aisles': [
    for (final (key, english, hindi) in [
      ('atta', 'Atta, Rice & Dal', 'आटा, चावल, दाल'),
      ('masala', 'Masala, Salt & Sugar', 'मसाले, नमक, चीनी'),
      ('breakfast', 'Breakfast & Spreads', 'नाश्ता'),
      ('biscuits', 'Biscuits', 'बिस्कुट'),
      ('sweets', 'Sweets & Chocolate', 'मिठाई, चॉकलेट'),
    ])
      {'key': key, 'english': english, 'hindi': hindi, 'item_count': 4},
  ],
  'rails': [
    for (final key in ['daily', 'deals', 'healthy'])
      {'key': key, 'items': catalogueJson},
  ],
  'fastest_minutes': 16,
};

CatalogueHome sampleHome() => CatalogueHome.fromJson(homeJson);

final detailJson = <String, dynamic>{
  'item': glucose,
  'other_brands': [marie],
  'healthier': {
    'item': makhana,
    'nutrient': 'sugar_g',
    'amount': 0.0,
    'current_amount': 25.5,
    'is_same_kind': false,
  },
};
