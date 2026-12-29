import 'models.dart';
import 'texts.dart';

/// A guide worked out from the numbers on the pack, not medical advice.
class HealthGuide {
  const HealthGuide({
    required this.level,
    required this.nutrient,
    required this.amount,
    required this.rating,
    required this.per,
  });

  /// good, okay or limit.
  final String level;
  final String nutrient;
  final double amount;
  final String rating;
  final String per;

  factory HealthGuide.fromJson(Map<String, dynamic> json) => HealthGuide(
    level: json['level'] as String,
    nutrient: json['nutrient'] as String,
    amount: (json['amount'] as num).toDouble(),
    rating: json['rating'] as String,
    per: json['per'] as String,
  );

  /// Why it has this level, such as "High sugar: 25.5 g in 100 g".
  String reason(Tr tr) {
    if (nutrient == 'sweetener') {
      return tr('No sugar, but has sweetener', 'चीनी नहीं, पर स्वीटनर है');
    }
    final how = switch (rating) {
      'low' => tr('Low', 'कम'),
      'high' => tr('High', 'ज़्यादा'),
      _ => tr('Some', 'थोड़ा'),
    };
    final name = nutrientName(nutrient, tr);
    final grams = formatGrams(amount);
    return tr('$how $name: $grams in $per', '$how $name: $per में $grams');
  }
}

String nutrientName(String nutrient, Tr tr) => switch (nutrient) {
  'sugar_g' => tr('sugar', 'चीनी'),
  'saturated_fat_g' => tr('saturated fat', 'सैचुरेटेड फ़ैट'),
  'salt_g' => tr('salt', 'नमक'),
  'fibre_g' => tr('fibre', 'फ़ाइबर'),
  'protein_g' => tr('protein', 'प्रोटीन'),
  _ => nutrient,
};

/// 25.5 g or 3 g.
String formatGrams(double amount) =>
    '${formatQuantity(double.parse(amount.toStringAsFixed(1)))} g';

/// One product card: the best shop's offer for a brand and pack size.
class CatalogueItem {
  const CatalogueItem({
    required this.product,
    required this.aisle,
    required this.shopName,
    required this.distanceKm,
    required this.isOpen,
    required this.openingTime,
    required this.etaMinutes,
    required this.shopCount,
    this.kind,
    this.health,
  });

  final Product product;
  final String aisle;
  final String? kind;
  final HealthGuide? health;
  final String shopName;
  final double distanceKm;
  final bool isOpen;
  final String openingTime;
  final int etaMinutes;
  final int shopCount;

  factory CatalogueItem.fromJson(Map<String, dynamic> json) => CatalogueItem(
    product: Product.fromJson(json['product'] as Map<String, dynamic>),
    aisle: json['aisle'] as String,
    kind: json['kind'] as String?,
    health: json['health'] == null
        ? null
        : HealthGuide.fromJson(json['health'] as Map<String, dynamic>),
    shopName: json['shop_name'] as String,
    distanceKm: (json['distance_km'] as num).toDouble(),
    isOpen: json['is_open'] as bool,
    openingTime: json['opening_time'] as String,
    etaMinutes: json['eta_minutes'] as int,
    shopCount: json['shop_count'] as int,
  );

  static List<CatalogueItem> listFrom(Object? json) => [
    for (final row in json! as List<dynamic>)
      CatalogueItem.fromJson(row as Map<String, dynamic>),
  ];
}

class Aisle {
  const Aisle({
    required this.key,
    required this.english,
    required this.hindi,
    required this.itemCount,
  });

  final String key;
  final String english;
  final String hindi;
  final int itemCount;

  factory Aisle.fromJson(Map<String, dynamic> json) => Aisle(
    key: json['key'] as String,
    english: json['english'] as String,
    hindi: json['hindi'] as String,
    itemCount: json['item_count'] as int,
  );
}

class CatalogueHome {
  const CatalogueHome({
    required this.aisles,
    required this.rails,
    this.fastestMinutes,
  });

  final List<Aisle> aisles;

  /// Items by row: daily, deals and healthy. Empty rows are left out.
  final Map<String, List<CatalogueItem>> rails;

  /// Null when every shop is closed.
  final int? fastestMinutes;

  factory CatalogueHome.fromJson(Map<String, dynamic> json) => CatalogueHome(
    aisles: [
      for (final row in json['aisles'] as List<dynamic>)
        Aisle.fromJson(row as Map<String, dynamic>),
    ],
    rails: {
      for (final row in json['rails'] as List<dynamic>)
        (row as Map<String, dynamic>)['key'] as String: CatalogueItem.listFrom(
          row['items'],
        ),
    },
    fastestMinutes: json['fastest_minutes'] as int?,
  );
}

class HealthierChoice {
  const HealthierChoice({
    required this.item,
    required this.nutrient,
    required this.amount,
    required this.currentAmount,
    required this.isSameKind,
  });

  final CatalogueItem item;
  final String nutrient;
  final double amount;
  final double currentAmount;

  /// False when it is another kind of item, such as makhana for chips.
  final bool isSameKind;

  factory HealthierChoice.fromJson(Map<String, dynamic> json) =>
      HealthierChoice(
        item: CatalogueItem.fromJson(json['item'] as Map<String, dynamic>),
        nutrient: json['nutrient'] as String,
        amount: (json['amount'] as num).toDouble(),
        currentAmount: (json['current_amount'] as num).toDouble(),
        isSameKind: json['is_same_kind'] as bool,
      );

  /// "Less sugar: 3 g, not 16 g".
  String reason(Tr tr) {
    final name = nutrientName(nutrient, tr);
    final now = formatGrams(currentAmount);
    final then = formatGrams(amount);
    return amount > currentAmount
        ? tr('More $name: $then, not $now', '$name ज़्यादा: $now नहीं, $then')
        : tr('Less $name: $then, not $now', '$name कम: $now नहीं, $then');
  }
}

class ProductDetail {
  const ProductDetail({
    required this.item,
    required this.otherBrands,
    this.healthier,
  });

  final CatalogueItem item;
  final List<CatalogueItem> otherBrands;
  final HealthierChoice? healthier;

  factory ProductDetail.fromJson(Map<String, dynamic> json) => ProductDetail(
    item: CatalogueItem.fromJson(json['item'] as Map<String, dynamic>),
    otherBrands: CatalogueItem.listFrom(json['other_brands']),
    healthier: json['healthier'] == null
        ? null
        : HealthierChoice.fromJson(json['healthier'] as Map<String, dynamic>),
  );
}
