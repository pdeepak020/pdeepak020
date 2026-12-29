import 'models.dart';

List<T> _list<T>(Object? rows, T Function(Map<String, dynamic> json) parse) => [
  for (final row in rows as List<dynamic>) parse(row as Map<String, dynamic>),
];

/// Another brand of the same item, in a deal from one shop.
class BrandSwap {
  const BrandSwap(this.item, this.from, this.to);

  final String item;
  final String from;
  final String to;
}

/// A shop in a deal, with what the customer may want to know about it.
class DealShop {
  const DealShop({
    required this.id,
    required this.name,
    required this.distanceKm,
    required this.rating,
    required this.isOpen,
    required this.openUntil,
    required this.subtotalPaise,
  });

  final int id;
  final String name;
  final double distanceKm;
  final double rating;
  final bool isOpen;
  final String openUntil;
  final int subtotalPaise;
}

/// One item of a deal and the shop it comes from.
class DealItem {
  const DealItem({
    required this.productId,
    required this.shopId,
    required this.name,
    required this.brand,
    required this.packSize,
    required this.quantity,
    required this.paise,
    required this.nowPaise,
  });

  final int productId;
  final int shopId;
  final String name;
  final String brand;
  final String packSize;
  final int quantity;
  final int paise;

  /// What it costs in the cart now, or null when the deal does not move it.
  final int? nowPaise;
}

/// What the same cart costs at one other shop.
class OtherShop {
  const OtherShop(this.name, this.totalPaise, this.etaMinutes);

  final String name;
  final int totalPaise;
  final int etaMinutes;
}

/// One way to buy everything in the cart.
class CartDeal {
  const CartDeal({
    required this.tags,
    required this.isCurrent,
    required this.isLowestPrice,
    required this.mrpPaise,
    required this.subtotalPaise,
    required this.deliveryPaise,
    required this.totalPaise,
    required this.etaMinutes,
    required this.savingPaise,
    required this.minutesFaster,
    required this.missingItems,
    required this.swaps,
    required this.allOpen,
    required this.shops,
    required this.items,
  });

  /// Any of best, cheapest, fastest and one_shop.
  final List<String> tags;
  final bool isCurrent;

  /// No other way to buy the whole cart costs less.
  final bool isLowestPrice;

  /// The same items at the prices printed on the packs.
  final int mrpPaise;
  final int subtotalPaise;
  final int deliveryPaise;
  final int totalPaise;
  final int etaMinutes;

  /// Compared with the cart as it is now; negative when it costs more.
  final int savingPaise;
  final int minutesFaster;
  final List<String> missingItems;
  final List<BrandSwap> swaps;
  final bool allOpen;
  final List<DealShop> shops;
  final List<DealItem> items;

  int get belowMrpPaise => mrpPaise - subtotalPaise;

  factory CartDeal.fromJson(Map<String, dynamic> json) => CartDeal(
    tags: (json['tags'] as List<dynamic>).cast<String>(),
    isCurrent: json['is_current'] as bool,
    isLowestPrice: json['is_lowest_price'] as bool,
    deliveryPaise: json['delivery_fee_paise'] as int,
    mrpPaise: json['mrp_paise'] as int,
    subtotalPaise: json['subtotal_paise'] as int,
    totalPaise: json['total_paise'] as int,
    etaMinutes: json['eta_minutes'] as int,
    savingPaise: json['saving_paise'] as int,
    minutesFaster: json['minutes_faster'] as int,
    missingItems: (json['missing_items'] as List<dynamic>).cast<String>(),
    swaps: _list(
      json['swaps'],
      (row) => BrandSwap(
        row['name'] as String,
        row['from_brand'] as String,
        row['to_brand'] as String,
      ),
    ),
    allOpen: json['all_open'] as bool,
    shops: _list(
      json['shops'],
      (row) => DealShop(
        id: row['id'] as int,
        name: row['name'] as String,
        distanceKm: (row['distance_km'] as num).toDouble(),
        rating: (row['rating'] as num).toDouble(),
        isOpen: row['is_open'] as bool,
        openUntil: row['open_until'] as String,
        subtotalPaise: row['subtotal_paise'] as int,
      ),
    ),
    items: _list(
      json['lines'],
      (row) => DealItem(
        productId: row['product_id'] as int,
        shopId: row['shop_id'] as int,
        name: row['name'] as String,
        brand: row['brand'] as String,
        packSize: row['pack_size'] as String,
        quantity: row['quantity'] as int,
        paise: row['paise'] as int,
        nowPaise: row['now_paise'] as int?,
      ),
    ),
  );
}

class CartDeals {
  const CartDeals({
    required this.shopsCompared,
    required this.current,
    required this.options,
    required this.otherShopCount,
    required this.otherShops,
    required this.highestOtherPaise,
  });

  static const none = CartDeals(
    shopsCompared: 0,
    current: null,
    options: [],
    otherShopCount: 0,
    otherShops: [],
    highestOtherPaise: null,
  );

  final int shopsCompared;

  /// The cart as it is now.
  final CartDeal? current;

  /// The recommended deal comes first.
  final List<CartDeal> options;

  /// Shops besides the best deal that sell the whole cart, in the same brands.
  final int otherShopCount;

  /// The cheapest few of those.
  final List<OtherShop> otherShops;

  /// What the dearest of them asks.
  final int? highestOtherPaise;

  CartDeal? get best => options.firstOrNull;

  factory CartDeals.fromJson(Map<String, dynamic> json) => CartDeals(
    shopsCompared: json['shops_compared'] as int,
    current: switch (json['current']) {
      final Map<String, dynamic> row => CartDeal.fromJson(row),
      _ => null,
    },
    options: _list(json['options'], CartDeal.fromJson),
    otherShopCount: json['other_shop_count'] as int,
    otherShops: _list(
      json['other_shops'],
      (row) => OtherShop(
        row['name'] as String,
        row['total_paise'] as int,
        row['eta_minutes'] as int,
      ),
    ),
    highestOtherPaise: json['highest_other_paise'] as int?,
  );
}

class SalesDay {
  const SalesDay(this.date, this.salesPaise, this.orderCount);

  final DateTime date;
  final int salesPaise;
  final int orderCount;
}

class TopItem {
  const TopItem(this.name, this.quantity, this.salesPaise);

  final String name;
  final double quantity;
  final int salesPaise;
}

/// An item that another nearby shop sells for less.
class PriceCheck {
  const PriceCheck(this.product, this.lowestPaise, this.cheaperShops);

  final Product product;
  final int lowestPaise;
  final int cheaperShops;
}

class RestockAdvice {
  const RestockAdvice({
    required this.product,
    required this.soldPerDay,
    required this.daysLeft,
    required this.quantity,
    required this.unitCostPaise,
  });

  final Product product;
  final double soldPerDay;

  /// Null when it has not sold lately.
  final int? daysLeft;
  final int quantity;
  final int unitCostPaise;
}

class ExpiryOffer {
  const ExpiryOffer(this.product, this.daysLeft, this.offerPaise);

  final Product product;
  final int daysLeft;

  /// Null once it has expired.
  final int? offerPaise;
}

class ShopInsights {
  const ShopInsights({
    required this.sales,
    required this.weekPaise,
    required this.lastWeekPaise,
    required this.topItems,
    required this.customerCount,
    required this.repeatCustomerCount,
    required this.comparedCount,
    required this.lowestPriceCount,
    required this.priceChecks,
    required this.restock,
    required this.expiryOffers,
    required this.creditDuePaise,
    required this.creditCustomerCount,
  });

  final List<SalesDay> sales;
  final int weekPaise;
  final int lastWeekPaise;
  final List<TopItem> topItems;
  final int customerCount;
  final int repeatCustomerCount;
  final int comparedCount;
  final int lowestPriceCount;
  final List<PriceCheck> priceChecks;
  final List<RestockAdvice> restock;
  final List<ExpiryOffer> expiryOffers;
  final int creditDuePaise;
  final int creditCustomerCount;

  factory ShopInsights.fromJson(Map<String, dynamic> json) {
    Product product(Map<String, dynamic> row) =>
        Product.fromJson(row['product'] as Map<String, dynamic>);
    return ShopInsights(
      sales: _list(
        json['sales'],
        (row) => SalesDay(
          DateTime.parse(row['date'] as String),
          row['sales_paise'] as int,
          row['order_count'] as int,
        ),
      ),
      weekPaise: json['week_sales_paise'] as int,
      lastWeekPaise: json['last_week_sales_paise'] as int,
      topItems: _list(
        json['top_items'],
        (row) => TopItem(
          row['name'] as String,
          (row['quantity'] as num).toDouble(),
          row['sales_paise'] as int,
        ),
      ),
      customerCount: json['customer_count'] as int,
      repeatCustomerCount: json['repeat_customer_count'] as int,
      comparedCount: json['compared_count'] as int,
      lowestPriceCount: json['lowest_price_count'] as int,
      priceChecks: _list(
        json['price_checks'],
        (row) => PriceCheck(
          product(row),
          row['lowest_price_paise'] as int,
          row['cheaper_shops'] as int,
        ),
      ),
      restock: _list(
        json['restock'],
        (row) => RestockAdvice(
          product: product(row),
          soldPerDay: (row['sold_per_day'] as num).toDouble(),
          daysLeft: row['days_left'] as int?,
          quantity: row['suggested_quantity'] as int,
          unitCostPaise: row['unit_cost_paise'] as int,
        ),
      ),
      expiryOffers: _list(
        json['expiry_offers'],
        (row) => ExpiryOffer(
          product(row),
          row['days_left'] as int,
          row['offer_price_paise'] as int?,
        ),
      ),
      creditDuePaise: json['credit_due_paise'] as int,
      creditCustomerCount: json['credit_customer_count'] as int,
    );
  }
}

/// Goods given on credit (positive) or money received (negative).
class CreditEntry {
  const CreditEntry(this.amountPaise, this.note, this.createdAt);

  final int amountPaise;
  final String note;
  final DateTime createdAt;
}

class CreditAccount {
  const CreditAccount({
    required this.id,
    required this.name,
    required this.phone,
    required this.duePaise,
    required this.entries,
  });

  final int id;
  final String name;
  final String phone;
  final int duePaise;

  /// Newest first.
  final List<CreditEntry> entries;

  factory CreditAccount.fromJson(Map<String, dynamic> json) => CreditAccount(
    id: json['id'] as int,
    name: json['name'] as String,
    phone: json['phone'] as String,
    duePaise: json['due_paise'] as int,
    entries: _list(
      json['entries'],
      (row) => CreditEntry(
        row['amount_paise'] as int,
        row['note'] as String,
        DateTime.parse(row['created_at'] as String),
      ),
    ),
  );
}

class CreditBook {
  const CreditBook({
    required this.shopName,
    required this.totalDuePaise,
    required this.accounts,
  });

  final String shopName;
  final int totalDuePaise;
  final List<CreditAccount> accounts;

  factory CreditBook.fromJson(Map<String, dynamic> json) => CreditBook(
    shopName: json['shop_name'] as String,
    totalDuePaise: json['total_due_paise'] as int,
    accounts: _list(json['accounts'], CreditAccount.fromJson),
  );
}

class RiderSummary {
  const RiderSummary({
    required this.todayDeliveries,
    required this.weekDeliveries,
    required this.todayCashPaise,
  });

  final int todayDeliveries;
  final int weekDeliveries;
  final int todayCashPaise;

  factory RiderSummary.fromJson(Map<String, dynamic> json) => RiderSummary(
    todayDeliveries: json['today_deliveries'] as int,
    weekDeliveries: json['week_deliveries'] as int,
    todayCashPaise: json['today_cash_paise'] as int,
  );
}
