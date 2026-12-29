class UserProfile {
  const UserProfile({
    required this.id,
    required this.phone,
    required this.name,
    required this.role,
    this.isSample = false,
    this.businessName,
    this.gstin,
  });

  final int id;
  final String phone;
  final String name;
  final String role;
  final bool isSample;
  final String? businessName;
  final String? gstin;

  factory UserProfile.fromJson(Map<String, dynamic> json) => UserProfile(
    id: json['id'] as int,
    phone: json['phone'] as String,
    name: json['full_name'] as String? ?? '',
    role: json['role'] as String,
    isSample: json['is_sample'] as bool? ?? false,
    businessName: json['business_name'] as String?,
    gstin: json['gstin'] as String?,
  );
}

class Shop {
  const Shop({
    required this.id,
    required this.name,
    required this.category,
    required this.description,
    required this.address,
    required this.distanceKm,
    required this.rating,
    required this.openingTime,
    required this.closingTime,
    required this.isSample,
    this.isApproved = true,
  });

  final bool isApproved;
  final int id;
  final String name;
  final String category;
  final String description;
  final String address;
  final double distanceKm;
  final double rating;
  final String openingTime;
  final String closingTime;
  final bool isSample;

  factory Shop.fromJson(Map<String, dynamic> json) => Shop(
    id: json['id'] as int,
    name: json['name'] as String,
    category: json['category'] as String,
    description: json['description'] as String? ?? '',
    address: json['address'] as String? ?? '',
    distanceKm: (json['distance_km'] as num?)?.toDouble() ?? 0,
    rating: (json['rating'] as num?)?.toDouble() ?? 0,
    openingTime: json['opening_time'] as String? ?? '',
    closingTime: json['closing_time'] as String? ?? '',
    isSample: json['is_sample'] as bool? ?? false,
    isApproved: json['is_approved'] as bool? ?? true,
  );
}

class Product {
  const Product({
    required this.id,
    required this.shopId,
    required this.name,
    required this.brand,
    this.imageUrl,
    required this.unit,
    required this.pricePaise,
    required this.mrpPaise,
    required this.stockQuantity,
    required this.isAvailable,
    required this.isSample,
    this.bulkMinQuantity,
    this.bulkPricePaise,
    this.packSize = '',
    this.nutrition = const {},
  });

  final int? bulkMinQuantity;
  final int? bulkPricePaise;

  /// What one unit holds, such as "400 g". Empty when the unit says it.
  final String packSize;

  /// Pack numbers for 100 g or 100 ml, such as `sugar_g`. Unknown ones are
  /// left out.
  final Map<String, double> nutrition;
  final int id;
  final int shopId;
  final String name;
  final String brand;
  final String? imageUrl;
  final String unit;
  final int pricePaise;
  final int mrpPaise;
  final int stockQuantity;
  final bool isAvailable;
  final bool isSample;

  factory Product.fromJson(Map<String, dynamic> json) => Product(
    id: json['id'] as int,
    shopId: json['shop_id'] as int,
    name: json['name'] as String,
    brand: json['brand'] as String? ?? '',
    imageUrl: json['image_url'] as String?,
    unit: json['unit'] as String? ?? 'piece',
    pricePaise: json['price_paise'] as int,
    mrpPaise: json['mrp_paise'] as int,
    stockQuantity: json['stock_quantity'] as int,
    isAvailable: json['is_available'] as bool? ?? false,
    isSample: json['is_sample'] as bool? ?? false,
    bulkMinQuantity: json['bulk_min_quantity'] as int?,
    bulkPricePaise: json['bulk_price_paise'] as int?,
    packSize: json['pack_size'] as String? ?? '',
    nutrition: {
      for (final MapEntry(:key, :value)
          in (json['nutrition'] as Map<String, dynamic>? ?? const {}).entries)
        if (value is num) key: value.toDouble(),
    },
  );

  /// The size to show, such as "400 g" or "1 kg".
  String get sizeLabel => packSize.isEmpty ? '1 $unit' : packSize;

  int get discountPercent => mrpPaise <= pricePaise
      ? 0
      : ((mrpPaise - pricePaise) * 100 / mrpPaise).round();
}

class ShopInventoryProduct {
  const ShopInventoryProduct({
    required this.product,
    required this.lowStockThreshold,
    required this.expiryDate,
    required this.bulkMinQuantity,
    required this.bulkPricePaise,
    this.barcode,
    this.gstPercent = 0,
    this.isBlocked = false,
    this.blockReason,
  });

  final String? barcode;
  final int gstPercent;
  final bool isBlocked;
  final String? blockReason;
  final Product product;
  final int lowStockThreshold;
  final String? expiryDate;
  final int? bulkMinQuantity;
  final int? bulkPricePaise;

  factory ShopInventoryProduct.fromJson(Map<String, dynamic> json) =>
      ShopInventoryProduct(
        product: Product.fromJson(json),
        lowStockThreshold: json['low_stock_threshold'] as int,
        expiryDate: json['expiry_date'] as String?,
        bulkMinQuantity: json['bulk_min_quantity'] as int?,
        bulkPricePaise: json['bulk_price_paise'] as int?,
        barcode: json['barcode'] as String?,
        gstPercent: json['gst_percent'] as int? ?? 0,
        isBlocked: json['is_blocked'] as bool? ?? false,
        blockReason: json['block_reason'] as String?,
      );
}

class MissedDemandItem {
  const MissedDemandItem({
    required this.displayName,
    required this.demandCount,
    required this.lastDemandAt,
  });

  final String displayName;
  final int demandCount;
  final DateTime lastDemandAt;

  factory MissedDemandItem.fromJson(Map<String, dynamic> json) =>
      MissedDemandItem(
        displayName: json['display_name'] as String,
        demandCount: json['demand_count'] as int,
        lastDemandAt: DateTime.parse(json['last_demand_at'] as String),
      );
}

class ShopDashboard {
  const ShopDashboard({
    required this.shopId,
    required this.shopName,
    required this.todayOrders,
    required this.todaySalesPaise,
    required this.pendingOrders,
    required this.lowStock,
    required this.outOfStock,
    required this.expiringSoon,
    required this.deadStock,
    required this.missedDemand,
  });

  final int shopId;
  final String shopName;
  final int todayOrders;
  final int todaySalesPaise;
  final int pendingOrders;
  final List<ShopInventoryProduct> lowStock;
  final List<ShopInventoryProduct> outOfStock;
  final List<ShopInventoryProduct> expiringSoon;
  final List<ShopInventoryProduct> deadStock;
  final List<MissedDemandItem> missedDemand;

  factory ShopDashboard.fromJson(Map<String, dynamic> json) => ShopDashboard(
    shopId: json['shop_id'] as int,
    shopName: json['shop_name'] as String,
    todayOrders: json['today_orders'] as int,
    todaySalesPaise: json['today_sales_paise'] as int,
    pendingOrders: json['pending_orders'] as int,
    lowStock: _parseInventoryList(json['low_stock']),
    outOfStock: _parseInventoryList(json['out_of_stock']),
    expiringSoon: _parseInventoryList(json['expiring_soon']),
    deadStock: _parseInventoryList(json['dead_stock']),
    missedDemand: (json['missed_demand'] as List<dynamic>)
        .map((row) => MissedDemandItem.fromJson(row as Map<String, dynamic>))
        .toList(),
  );
}

List<ShopInventoryProduct> _parseInventoryList(dynamic rows) =>
    (rows as List<dynamic>)
        .map(
          (row) => ShopInventoryProduct.fromJson(row as Map<String, dynamic>),
        )
        .toList();

class ShopProfile {
  const ShopProfile({
    required this.id,
    required this.name,
    required this.category,
    required this.description,
    required this.address,
    required this.openingTime,
    required this.closingTime,
    required this.deliveryRadiusKm,
    required this.gstin,
    required this.pan,
    required this.fssaiLicense,
    required this.bankIfsc,
    required this.accountHolderName,
    required this.isApproved,
    required this.isSample,
    this.prepMinutes = 15,
    this.latitude,
    this.longitude,
  });

  final int prepMinutes;
  final double? latitude;
  final double? longitude;

  final int id;
  final String name;
  final String category;
  final String description;
  final String address;
  final String openingTime;
  final String closingTime;
  final double deliveryRadiusKm;
  final String? gstin;
  final String? pan;
  final String? fssaiLicense;
  final String? bankIfsc;
  final String? accountHolderName;
  final bool isApproved;
  final bool isSample;

  factory ShopProfile.fromJson(Map<String, dynamic> json) => ShopProfile(
    id: json['id'] as int,
    name: json['name'] as String,
    category: json['category'] as String,
    description: json['description'] as String,
    address: json['address'] as String,
    openingTime: json['opening_time'] as String,
    closingTime: json['closing_time'] as String,
    deliveryRadiusKm: (json['delivery_radius_km'] as num).toDouble(),
    gstin: json['gstin'] as String?,
    pan: json['pan'] as String?,
    fssaiLicense: json['fssai_license'] as String?,
    bankIfsc: json['bank_ifsc'] as String?,
    accountHolderName: json['account_holder_name'] as String?,
    isApproved: json['is_approved'] as bool,
    isSample: json['is_sample'] as bool,
    prepMinutes: json['prep_minutes'] as int? ?? 15,
    latitude: (json['latitude'] as num?)?.toDouble(),
    longitude: (json['longitude'] as num?)?.toDouble(),
  );
}

class ShopSupplier {
  const ShopSupplier({
    required this.id,
    required this.name,
    required this.phone,
    required this.area,
  });

  final int id;
  final String name;
  final String phone;
  final String area;

  factory ShopSupplier.fromJson(Map<String, dynamic> json) => ShopSupplier(
    id: json['id'] as int,
    name: json['name'] as String,
    phone: json['phone'] as String,
    area: json['area'] as String,
  );
}

class ShopPurchaseOrderItem {
  const ShopPurchaseOrderItem({
    required this.productId,
    required this.productName,
    required this.quantity,
    required this.receivedQuantity,
    required this.unit,
    required this.unitCostPaise,
    required this.lineTotalPaise,
  });

  final int productId;
  final String productName;
  final int quantity;
  final int receivedQuantity;
  final String unit;
  final int unitCostPaise;
  final int lineTotalPaise;

  factory ShopPurchaseOrderItem.fromJson(Map<String, dynamic> json) =>
      ShopPurchaseOrderItem(
        productId: json['product_id'] as int,
        productName: json['product_name'] as String,
        quantity: json['quantity'] as int,
        receivedQuantity: json['received_quantity'] as int,
        unit: json['unit'] as String,
        unitCostPaise: json['unit_cost_paise'] as int,
        lineTotalPaise: json['line_total_paise'] as int,
      );
}

class ShopPurchaseOrder {
  const ShopPurchaseOrder({
    required this.id,
    required this.supplierId,
    required this.supplierName,
    required this.status,
    required this.totalPaise,
    required this.createdAt,
    required this.receivedAt,
    required this.items,
  });

  final int id;
  final int supplierId;
  final String supplierName;
  final String status;
  final int totalPaise;
  final DateTime createdAt;
  final DateTime? receivedAt;
  final List<ShopPurchaseOrderItem> items;

  factory ShopPurchaseOrder.fromJson(Map<String, dynamic> json) =>
      ShopPurchaseOrder(
        id: json['id'] as int,
        supplierId: json['supplier_id'] as int,
        supplierName: json['supplier_name'] as String,
        status: json['status'] as String,
        totalPaise: json['total_paise'] as int,
        createdAt: DateTime.parse(json['created_at'] as String),
        receivedAt: json['received_at'] == null
            ? null
            : DateTime.parse(json['received_at'] as String),
        items: (json['items'] as List<dynamic>)
            .map(
              (row) =>
                  ShopPurchaseOrderItem.fromJson(row as Map<String, dynamic>),
            )
            .toList(),
      );
}

class ShopStaffMember {
  const ShopStaffMember({
    required this.id,
    required this.userId,
    required this.phone,
    required this.fullName,
    required this.designation,
  });

  final int id;
  final int userId;
  final String phone;
  final String fullName;
  final String designation;

  factory ShopStaffMember.fromJson(Map<String, dynamic> json) =>
      ShopStaffMember(
        id: json['id'] as int,
        userId: json['user_id'] as int,
        phone: json['phone'] as String,
        fullName: json['full_name'] as String,
        designation: json['designation'] as String,
      );
}

class SalesDay {
  const SalesDay({
    required this.date,
    required this.orderCount,
    required this.grossSalesPaise,
    required this.commissionPaise,
    required this.payoutEstimatePaise,
  });

  final String date;
  final int orderCount;
  final int grossSalesPaise;
  final int commissionPaise;
  final int payoutEstimatePaise;

  factory SalesDay.fromJson(Map<String, dynamic> json) => SalesDay(
    date: json['date'] as String,
    orderCount: json['order_count'] as int,
    grossSalesPaise: json['gross_sales_paise'] as int,
    commissionPaise: json['commission_paise'] as int,
    payoutEstimatePaise: json['payout_estimate_paise'] as int,
  );
}

class ShopEarnings {
  const ShopEarnings({
    required this.periodDays,
    required this.commissionPercent,
    required this.deliveredOrders,
    required this.grossSalesPaise,
    required this.commissionPaise,
    required this.payoutEstimatePaise,
    required this.dailySales,
  });

  final int periodDays;
  final int commissionPercent;
  final int deliveredOrders;
  final int grossSalesPaise;
  final int commissionPaise;
  final int payoutEstimatePaise;
  final List<SalesDay> dailySales;

  factory ShopEarnings.fromJson(Map<String, dynamic> json) => ShopEarnings(
    periodDays: json['period_days'] as int,
    commissionPercent: json['commission_percent'] as int,
    deliveredOrders: json['delivered_orders'] as int,
    grossSalesPaise: json['gross_sales_paise'] as int,
    commissionPaise: json['commission_paise'] as int,
    payoutEstimatePaise: json['payout_estimate_paise'] as int,
    dailySales: (json['daily_sales'] as List<dynamic>)
        .map((row) => SalesDay.fromJson(row as Map<String, dynamic>))
        .toList(),
  );
}

class CartLine {
  const CartLine({
    required this.id,
    required this.productId,
    required this.shopId,
    required this.shopName,
    required this.productName,
    required this.brand,
    required this.unit,
    required this.quantity,
    required this.unitPricePaise,
    required this.lineTotalPaise,
    required this.availableQuantity,
    required this.isAvailable,
    this.imageUrl,
    this.packSize = '',
  });

  final String? imageUrl;
  final String packSize;

  final int id;
  final int productId;
  final int shopId;
  final String shopName;
  final String productName;
  final String brand;
  final String unit;
  final int quantity;
  final int unitPricePaise;
  final int lineTotalPaise;
  final int availableQuantity;
  final bool isAvailable;

  factory CartLine.fromJson(Map<String, dynamic> json) => CartLine(
    id: json['id'] as int,
    productId: json['product_id'] as int,
    shopId: json['shop_id'] as int,
    shopName: json['shop_name'] as String,
    productName: json['product_name'] as String,
    brand: json['brand'] as String? ?? '',
    unit: json['unit'] as String? ?? 'piece',
    quantity: json['quantity'] as int,
    unitPricePaise: json['unit_price_paise'] as int,
    lineTotalPaise: json['line_total_paise'] as int,
    availableQuantity: json['available_quantity'] as int,
    isAvailable: json['is_available'] as bool,
    imageUrl: json['image_url'] as String?,
    packSize: json['pack_size'] as String? ?? '',
  );
}

/// The customer's delivery fee for each shop in an order.
const deliveryFeePerShopPaise = 1000;

class ShoppingCart {
  const ShoppingCart({
    required this.items,
    required this.itemCount,
    required this.subtotalPaise,
  });

  final List<CartLine> items;
  final int itemCount;
  final int subtotalPaise;

  /// Lines by shop, in the order they were added.
  Map<int, List<CartLine>> get byShop {
    final shops = <int, List<CartLine>>{};
    for (final line in items) {
      (shops[line.shopId] ??= []).add(line);
    }
    return shops;
  }

  int get deliveryPaise => byShop.length * deliveryFeePerShopPaise;

  factory ShoppingCart.fromJson(Map<String, dynamic> json) => ShoppingCart(
    items: (json['items'] as List<dynamic>)
        .map((item) => CartLine.fromJson(item as Map<String, dynamic>))
        .toList(),
    itemCount: json['item_count'] as int,
    subtotalPaise: json['subtotal_paise'] as int,
  );
}

class SavedListItem {
  const SavedListItem({
    required this.id,
    required this.name,
    required this.quantity,
    required this.unit,
    required this.brandPreference,
    required this.allowSubstitution,
  });

  final int id;
  final String name;
  final double quantity;
  final String unit;
  final String? brandPreference;
  final bool allowSubstitution;

  factory SavedListItem.fromJson(Map<String, dynamic> json) => SavedListItem(
    id: json['id'] as int,
    name: json['name'] as String,
    quantity: (json['quantity'] as num).toDouble(),
    unit: json['unit'] as String? ?? 'piece',
    brandPreference: json['brand_preference'] as String?,
    allowSubstitution: json['allow_substitution'] as bool? ?? true,
  );

  Map<String, dynamic> toPayload() => {
    'name': name,
    'quantity': quantity,
    'unit': unit,
    'brand_preference': brandPreference,
    'allow_substitution': allowSubstitution,
  };
}

class SavedList {
  const SavedList({
    required this.id,
    required this.name,
    required this.items,
    this.isOwner = true,
    this.ownerName = '',
    this.shareCode,
    this.memberCount = 0,
  });

  final bool isOwner;
  final String ownerName;
  final String? shareCode;
  final int memberCount;

  final int id;
  final String name;
  final List<SavedListItem> items;

  factory SavedList.fromJson(Map<String, dynamic> json) => SavedList(
    id: json['id'] as int,
    name: json['name'] as String,
    items: (json['items'] as List<dynamic>)
        .map((item) => SavedListItem.fromJson(item as Map<String, dynamic>))
        .toList(),
    isOwner: json['is_owner'] as bool? ?? true,
    ownerName: json['owner_name'] as String? ?? '',
    shareCode: json['share_code'] as String?,
    memberCount: json['member_count'] as int? ?? 0,
  );
}

class ParsedListItem {
  const ParsedListItem({
    required this.name,
    required this.normalizedName,
    required this.quantity,
    this.unit,
    this.brandPreference,
    this.allowSubstitution = true,
  });

  final String name;
  final String normalizedName;
  final double quantity;
  final String? unit;
  final String? brandPreference;
  final bool allowSubstitution;

  factory ParsedListItem.fromJson(Map<String, dynamic> json) => ParsedListItem(
    name: json['name'] as String,
    normalizedName:
        json['normalized_name'] as String? ?? json['name'] as String,
    quantity: (json['quantity'] as num).toDouble(),
    unit: json['unit'] as String?,
    brandPreference: json['brand_preference'] as String?,
    allowSubstitution: json['allow_substitution'] as bool? ?? true,
  );

  ParsedListItem copyWith({
    String? name,
    double? quantity,
    String? unit,
    String? brandPreference,
    bool? allowSubstitution,
    bool clearUnit = false,
    bool clearBrandPreference = false,
  }) => ParsedListItem(
    name: name ?? this.name,
    // A corrected name replaces what the list reader understood.
    normalizedName: name == null || name == this.name
        ? normalizedName
        : name.trim().toLowerCase(),
    quantity: quantity ?? this.quantity,
    unit: clearUnit ? null : unit ?? this.unit,
    brandPreference: clearBrandPreference
        ? null
        : brandPreference ?? this.brandPreference,
    allowSubstitution: allowSubstitution ?? this.allowSubstitution,
  );

  Map<String, dynamic> toMatchPayload() => {
    'name': name,
    if (normalizedName.isNotEmpty && normalizedName != name.toLowerCase())
      'search_name': normalizedName,
    'quantity': quantity,
    if (unit != null) 'unit': unit,
    if (brandPreference?.trim().isNotEmpty == true)
      'brand_preference': brandPreference!.trim(),
    'allow_substitution': allowSubstitution,
  };
}

class MatchedLine {
  const MatchedLine({
    required this.requestedName,
    required this.requestedQuantity,
    required this.requestedUnit,
    required this.product,
    required this.productQuantity,
    required this.lineTotalPaise,
    this.brandPick,
    this.wantedBrand,
    this.brandRating,
    this.brandRatingCount = 0,
    this.brandBuyers = 0,
    this.brandGapPaise = 0,
  });

  /// `best`, `yours` (the customer named it), `other`, or null when there was
  /// no brand to choose.
  final String? brandPick;
  final String? wantedBrand;
  final double? brandRating;
  final int brandRatingCount;

  /// Different people who got it in the last 90 days.
  final int brandBuyers;

  /// What missing the wanted brand is worth. Only for ranking, never shown.
  final int brandGapPaise;

  final String requestedName;
  final double requestedQuantity;
  final String? requestedUnit;
  final Product? product;
  final double? productQuantity;
  final int? lineTotalPaise;

  factory MatchedLine.fromJson(Map<String, dynamic> json) => MatchedLine(
    requestedName: json['requested_name'] as String,
    requestedQuantity: (json['requested_quantity'] as num).toDouble(),
    requestedUnit: json['requested_unit'] as String?,
    product: json['product'] == null
        ? null
        : Product.fromJson(json['product'] as Map<String, dynamic>),
    productQuantity: (json['product_quantity'] as num?)?.toDouble(),
    lineTotalPaise: json['line_total_paise'] as int?,
    brandPick: json['brand_pick'] as String?,
    wantedBrand: json['wanted_brand'] as String?,
    brandRating: (json['brand_rating'] as num?)?.toDouble(),
    brandRatingCount: json['brand_rating_count'] as int? ?? 0,
    brandBuyers: json['brand_buyers'] as int? ?? 0,
    brandGapPaise: json['brand_gap_paise'] as int? ?? 0,
  );
}

class ShopMatch {
  const ShopMatch({
    required this.shop,
    required this.matchedItems,
    required this.itemCount,
    required this.completenessPercent,
    required this.subtotalPaise,
    required this.missingItems,
    required this.lines,
    required this.isComplete,
    this.deliveryFeePaise = 0,
    this.shopContributionPaise = 0,
    this.etaMinutes = 0,
  });

  final int deliveryFeePaise;
  final int shopContributionPaise;
  final int etaMinutes;

  /// What the customer pays: items and delivery.
  int get totalPaise => subtotalPaise + deliveryFeePaise;

  final Shop shop;
  final int matchedItems;
  final int itemCount;
  final int completenessPercent;
  final int subtotalPaise;
  final List<String> missingItems;
  final List<MatchedLine> lines;
  final bool isComplete;

  factory ShopMatch.fromJson(Map<String, dynamic> json) => ShopMatch(
    shop: Shop.fromJson(json['shop'] as Map<String, dynamic>),
    matchedItems: json['matched_items'] as int,
    itemCount: json['item_count'] as int,
    completenessPercent: json['completeness_percent'] as int,
    subtotalPaise: json['subtotal_paise'] as int,
    missingItems: (json['missing_items'] as List<dynamic>).cast<String>(),
    lines: (json['lines'] as List<dynamic>)
        .map((row) => MatchedLine.fromJson(row as Map<String, dynamic>))
        .toList(),
    isComplete: json['is_complete'] as bool,
    deliveryFeePaise: json['delivery_fee_paise'] as int? ?? 0,
    shopContributionPaise: json['shop_contribution_paise'] as int? ?? 0,
    etaMinutes: json['eta_minutes'] as int? ?? 0,
  );
}

class SplitShopMatch {
  const SplitShopMatch({
    required this.shop,
    required this.subtotalPaise,
    required this.lines,
  });

  final Shop shop;
  final int subtotalPaise;
  final List<MatchedLine> lines;

  factory SplitShopMatch.fromJson(Map<String, dynamic> json) => SplitShopMatch(
    shop: Shop.fromJson(json['shop'] as Map<String, dynamic>),
    subtotalPaise: json['subtotal_paise'] as int,
    lines: (json['lines'] as List<dynamic>)
        .map((row) => MatchedLine.fromJson(row as Map<String, dynamic>))
        .toList(),
  );
}

class SplitShopMatchResult {
  const SplitShopMatchResult({
    required this.shops,
    required this.matchedItems,
    required this.itemCount,
    required this.completenessPercent,
    required this.subtotalPaise,
    required this.missingItems,
    required this.savedPaiseVsBestSingle,
    this.deliveryFeePaise = 0,
    this.shopContributionPaise = 0,
    this.etaMinutes = 0,
    this.extraPickupMinutes = 0,
  });

  final int deliveryFeePaise;
  final int shopContributionPaise;
  final int etaMinutes;
  final int extraPickupMinutes;

  /// What the customer pays: items and delivery.
  int get totalPaise => subtotalPaise + deliveryFeePaise;

  final List<SplitShopMatch> shops;
  final int matchedItems;
  final int itemCount;
  final int completenessPercent;
  final int subtotalPaise;
  final List<String> missingItems;
  final int? savedPaiseVsBestSingle;

  factory SplitShopMatchResult.fromJson(Map<String, dynamic> json) =>
      SplitShopMatchResult(
        shops: (json['shops'] as List<dynamic>)
            .map((row) => SplitShopMatch.fromJson(row as Map<String, dynamic>))
            .toList(),
        matchedItems: json['matched_items'] as int,
        itemCount: json['item_count'] as int,
        completenessPercent: json['completeness_percent'] as int,
        subtotalPaise: json['subtotal_paise'] as int,
        missingItems: (json['missing_items'] as List<dynamic>).cast<String>(),
        savedPaiseVsBestSingle: json['saved_paise_vs_best_single'] as int?,
        deliveryFeePaise: json['delivery_fee_paise'] as int? ?? 0,
        shopContributionPaise: json['shop_contribution_paise'] as int? ?? 0,
        etaMinutes: json['eta_minutes'] as int? ?? 0,
        extraPickupMinutes: json['extra_pickup_minutes'] as int? ?? 0,
      );
}

class ShopComparisonResult {
  const ShopComparisonResult({
    required this.itemCount,
    required this.bestShop,
    required this.cheapestSplit,
    required this.fastestNearby,
    required this.comparisons,
    required this.estimateNote,
    this.bestBrandSplit,
  });

  /// The best brands from up to three shops.
  final SplitShopMatchResult? bestBrandSplit;

  final int itemCount;
  final ShopMatch? bestShop;
  final SplitShopMatchResult? cheapestSplit;
  final ShopMatch? fastestNearby;
  final List<ShopMatch> comparisons;
  final String estimateNote;

  factory ShopComparisonResult.fromJson(Map<String, dynamic> json) =>
      ShopComparisonResult(
        itemCount: json['item_count'] as int,
        bestShop: json['best_shop'] == null
            ? null
            : ShopMatch.fromJson(json['best_shop'] as Map<String, dynamic>),
        cheapestSplit: json['cheapest_split'] == null
            ? null
            : SplitShopMatchResult.fromJson(
                json['cheapest_split'] as Map<String, dynamic>,
              ),
        bestBrandSplit: json['best_brand_split'] == null
            ? null
            : SplitShopMatchResult.fromJson(
                json['best_brand_split'] as Map<String, dynamic>,
              ),
        fastestNearby: json['fastest_nearby'] == null
            ? null
            : ShopMatch.fromJson(
                json['fastest_nearby'] as Map<String, dynamic>,
              ),
        comparisons: (json['comparisons'] as List<dynamic>)
            .map((row) => ShopMatch.fromJson(row as Map<String, dynamic>))
            .toList(),
        estimateNote: json['estimate_note'] as String,
      );
}

class DeliveryAddress {
  const DeliveryAddress({
    required this.id,
    required this.label,
    required this.line,
    required this.area,
    required this.isDefault,
  });

  final int id;
  final String label;
  final String line;
  final String area;
  final bool isDefault;

  factory DeliveryAddress.fromJson(Map<String, dynamic> json) =>
      DeliveryAddress(
        id: json['id'] as int,
        label: json['label'] as String,
        line: json['line'] as String,
        area: json['area'] as String,
        isDefault: json['is_default'] as bool? ?? false,
      );
}

class OrderTimelineEvent {
  const OrderTimelineEvent({
    required this.status,
    required this.message,
    required this.createdAt,
  });

  final String status;
  final String message;
  final DateTime? createdAt;

  factory OrderTimelineEvent.fromJson(Map<String, dynamic> json) =>
      OrderTimelineEvent(
        status: json['status'] as String,
        message: json['message'] as String,
        createdAt: DateTime.tryParse(json['created_at'] as String? ?? ''),
      );
}

/// A replacement the shop offered; the customer must accept it first.
class OfferedSubstitute {
  const OfferedSubstitute({
    required this.name,
    required this.quantity,
    required this.unit,
    required this.lineTotalPaise,
  });

  final String name;
  final int quantity;
  final String unit;
  final int lineTotalPaise;

  factory OfferedSubstitute.fromJson(Map<String, dynamic> json) =>
      OfferedSubstitute(
        name: _nameWithBrand(json),
        quantity: json['quantity'] as int,
        unit: json['unit'] as String,
        lineTotalPaise: json['line_total_paise'] as int,
      );
}

/// "Aashirvaad Wheat flour", so the shop and customer see the same brand.
String _nameWithBrand(Map<String, dynamic> json) {
  final name = json['product_name'] as String;
  final brand = json['brand'] as String? ?? '';
  return brand.isEmpty || brand == 'Local' ? name : '$brand $name';
}

class OrderProductLine {
  const OrderProductLine({
    required this.name,
    required this.quantity,
    required this.unit,
    required this.unitPricePaise,
    required this.lineTotalPaise,
    this.id,
    this.productId,
    this.isPacked = false,
    this.substitute,
    this.brand = '',
  });

  final String brand;

  /// Unbranded goods have nothing to rate.
  bool get canRateBrand =>
      productId != null && brand.isNotEmpty && brand != 'Local';

  final int? id;
  final int? productId;
  final bool isPacked;
  final OfferedSubstitute? substitute;

  final String name;
  final double quantity;
  final String unit;
  final int unitPricePaise;
  final int lineTotalPaise;

  factory OrderProductLine.fromJson(Map<String, dynamic> json) =>
      OrderProductLine(
        id: json['id'] as int?,
        productId: json['product_id'] as int?,
        isPacked: json['is_packed'] as bool? ?? false,
        substitute: json['substitute'] == null
            ? null
            : OfferedSubstitute.fromJson(
                json['substitute'] as Map<String, dynamic>,
              ),
        brand: json['brand'] as String? ?? '',
        name: _nameWithBrand(json),
        quantity: (json['quantity'] as num).toDouble(),
        unit: json['unit'] as String,
        unitPricePaise: json['unit_price_paise'] as int,
        lineTotalPaise: json['line_total_paise'] as int,
      );
}

class ShopOrderRecord {
  const ShopOrderRecord({
    required this.id,
    required this.shopId,
    required this.shopName,
    required this.status,
    required this.subtotalPaise,
    required this.discountPaise,
    required this.deliveryFeePaise,
    required this.shopContributionPaise,
    required this.totalPaise,
    required this.rejectionReason,
    required this.items,
    required this.events,
    this.riderName,
    this.riderPhone,
    this.readyBy,
  });

  final DateTime? readyBy;

  final String? riderName;
  final String? riderPhone;

  final int id;
  final int shopId;
  final String shopName;
  final String status;
  final int subtotalPaise;
  final int discountPaise;
  final int deliveryFeePaise;
  final int shopContributionPaise;
  final int totalPaise;
  final String? rejectionReason;
  final List<OrderProductLine> items;
  final List<OrderTimelineEvent> events;

  factory ShopOrderRecord.fromJson(
    Map<String, dynamic> json,
  ) => ShopOrderRecord(
    id: json['id'] as int,
    shopId: json['shop_id'] as int,
    shopName: json['shop_name'] as String,
    status: json['status'] as String,
    subtotalPaise: json['subtotal_paise'] as int,
    discountPaise: json['discount_paise'] as int,
    deliveryFeePaise: json['delivery_fee_paise'] as int,
    shopContributionPaise: json['shop_delivery_contribution_paise'] as int,
    totalPaise: json['total_paise'] as int,
    rejectionReason: json['rejection_reason'] as String?,
    riderName: json['rider_name'] as String?,
    riderPhone: json['rider_phone'] as String?,
    readyBy: DateTime.tryParse(json['ready_by'] as String? ?? ''),
    items: (json['items'] as List<dynamic>)
        .map((row) => OrderProductLine.fromJson(row as Map<String, dynamic>))
        .toList(),
    events: (json['events'] as List<dynamic>)
        .map((row) => OrderTimelineEvent.fromJson(row as Map<String, dynamic>))
        .toList(),
  );
}

class CheckoutRecord {
  const CheckoutRecord({
    required this.id,
    required this.status,
    required this.isSample,
    required this.addressLabel,
    required this.addressLine,
    required this.addressArea,
    required this.deliverySlot,
    required this.paymentMethod,
    required this.couponCode,
    required this.subtotalPaise,
    required this.discountPaise,
    required this.customerDeliveryFeePaise,
    required this.shopContributionPaise,
    required this.totalPaise,
    required this.createdAt,
    required this.paymentStatus,
    required this.paymentProvider,
    required this.orders,
  });

  final int id;
  final String status;
  final bool isSample;
  final String addressLabel;
  final String addressLine;
  final String addressArea;
  final String deliverySlot;
  final String paymentMethod;
  final String? couponCode;
  final int subtotalPaise;
  final int discountPaise;
  final int customerDeliveryFeePaise;
  final int shopContributionPaise;
  final int totalPaise;
  final DateTime? createdAt;
  final String? paymentStatus;
  final String? paymentProvider;
  final List<ShopOrderRecord> orders;

  factory CheckoutRecord.fromJson(Map<String, dynamic> json) {
    final payment = json['payment'] as Map<String, dynamic>?;
    return CheckoutRecord(
      id: json['id'] as int,
      status: json['status'] as String,
      isSample: json['is_sample'] as bool? ?? false,
      addressLabel: json['address_label'] as String,
      addressLine: json['address_line'] as String,
      addressArea: json['address_area'] as String,
      deliverySlot: json['delivery_slot'] as String,
      paymentMethod: json['payment_method'] as String,
      couponCode: json['coupon_code'] as String?,
      subtotalPaise: json['subtotal_paise'] as int,
      discountPaise: json['discount_paise'] as int,
      customerDeliveryFeePaise: json['customer_delivery_fee_paise'] as int,
      shopContributionPaise: json['shop_contribution_paise'] as int,
      totalPaise: json['total_paise'] as int,
      createdAt: DateTime.tryParse(json['created_at'] as String? ?? ''),
      paymentStatus: payment?['status'] as String?,
      paymentProvider: payment?['provider'] as String?,
      orders: (json['orders'] as List<dynamic>)
          .map((row) => ShopOrderRecord.fromJson(row as Map<String, dynamic>))
          .toList(),
    );
  }
}

class AppNotification {
  const AppNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.isRead,
    required this.createdAt,
  });

  final int id;
  final String title;
  final String body;
  final bool isRead;
  final DateTime? createdAt;

  factory AppNotification.fromJson(Map<String, dynamic> json) =>
      AppNotification(
        id: json['id'] as int,
        title: json['title'] as String,
        body: json['body'] as String,
        isRead: json['is_read'] as bool,
        createdAt: DateTime.tryParse(json['created_at'] as String? ?? ''),
      );
}
