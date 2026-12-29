import 'models.dart';

DateTime? _time(Object? value) => DateTime.tryParse(value as String? ?? '');

class AppConfig {
  const AppConfig({required this.isDevelopment, required this.paymentProvider});

  final bool isDevelopment;
  final String paymentProvider;

  factory AppConfig.fromJson(Map<String, dynamic> json) => AppConfig(
    isDevelopment: json['is_development'] as bool,
    paymentProvider: json['payment_provider'] as String,
  );
}

/// One shop on the rider's way.
class TrackingStop {
  const TrackingStop({
    required this.orderId,
    required this.shopName,
    required this.shopAddress,
    required this.status,
    this.isLate = false,
    this.legKm,
    this.legMinutes,
    this.confirmedAt,
    this.readyAt,
    this.readyEstimate,
    this.riderArrivesAt,
    this.waitMinutes = 0,
    this.pickupEstimate,
    this.pickedUpAt,
  });

  final int orderId;
  final String shopName;
  final String shopAddress;
  final String status;
  final bool isLate;
  final double? legKm;
  final int? legMinutes;
  final DateTime? confirmedAt;
  final DateTime? readyAt;
  final DateTime? readyEstimate;
  final DateTime? riderArrivesAt;
  final int waitMinutes;
  final DateTime? pickupEstimate;
  final DateTime? pickedUpAt;

  factory TrackingStop.fromJson(Map<String, dynamic> json) => TrackingStop(
    orderId: json['order_id'] as int,
    shopName: json['shop_name'] as String,
    shopAddress: json['shop_address'] as String,
    status: json['status'] as String,
    isLate: json['is_late'] as bool,
    legKm: (json['leg_km'] as num?)?.toDouble(),
    legMinutes: json['leg_minutes'] as int?,
    confirmedAt: _time(json['confirmed_at']),
    readyAt: _time(json['ready_at']),
    readyEstimate: _time(json['ready_estimate']),
    riderArrivesAt: _time(json['rider_arrives_at']),
    waitMinutes: json['wait_minutes'] as int,
    pickupEstimate: _time(json['pickup_estimate']),
    pickedUpAt: _time(json['picked_up_at']),
  );
}

class Tracking {
  const Tracking({
    required this.checkoutId,
    required this.status,
    required this.stops,
    this.isWaitingForShops = false,
    this.isDelayed = false,
    this.riderName,
    this.homeLegKm = 0,
    this.homeLegMinutes = 0,
    this.totalKm = 0,
    this.totalPickupMinutes = 0,
    this.allPickedAt,
    this.deliveryEta,
    this.deliveredAt,
  });

  final int checkoutId;
  final String status;
  final List<TrackingStop> stops;
  final bool isWaitingForShops;
  final bool isDelayed;
  final String? riderName;
  final double homeLegKm;
  final int homeLegMinutes;
  final double totalKm;
  final int totalPickupMinutes;
  final DateTime? allPickedAt;
  final DateTime? deliveryEta;
  final DateTime? deliveredAt;

  factory Tracking.fromJson(Map<String, dynamic> json) => Tracking(
    checkoutId: json['checkout_id'] as int,
    status: json['status'] as String,
    stops: (json['stops'] as List<dynamic>)
        .map((row) => TrackingStop.fromJson(row as Map<String, dynamic>))
        .toList(),
    isWaitingForShops: json['is_waiting_for_shops'] as bool,
    isDelayed: json['is_delayed'] as bool,
    riderName: json['rider_name'] as String?,
    homeLegKm: (json['home_leg_km'] as num).toDouble(),
    homeLegMinutes: json['home_leg_minutes'] as int,
    totalKm: (json['total_km'] as num).toDouble(),
    totalPickupMinutes: json['total_pickup_minutes'] as int,
    allPickedAt: _time(json['all_picked_at']),
    deliveryEta: _time(json['delivery_eta']),
    deliveredAt: _time(json['delivered_at']),
  );
}

class RiderRoute {
  const RiderRoute({
    required this.tracking,
    required this.address,
    required this.area,
  });

  final Tracking tracking;
  final String address;
  final String area;

  factory RiderRoute.fromJson(Map<String, dynamic> json) => RiderRoute(
    tracking: Tracking.fromJson(json['tracking'] as Map<String, dynamic>),
    address: json['delivery_address'] as String,
    area: json['delivery_area'] as String,
  );
}

/// A customer asking one shop for the price of an item it doesn't list.
class PriceRequest {
  const PriceRequest({
    required this.id,
    required this.shopName,
    required this.name,
    required this.quantity,
    required this.unit,
    required this.status,
    this.product,
  });

  final int id;
  final String shopName;
  final String name;
  final int quantity;
  final String? unit;
  final String status;
  final Product? product;

  factory PriceRequest.fromJson(Map<String, dynamic> json) => PriceRequest(
    id: json['id'] as int,
    shopName: json['shop_name'] as String,
    name: json['name'] as String,
    quantity: json['quantity'] as int,
    unit: json['unit'] as String?,
    status: json['status'] as String,
    product: json['product'] == null
        ? null
        : Product.fromJson(json['product'] as Map<String, dynamic>),
  );
}

class HelpTicket {
  const HelpTicket({
    required this.id,
    required this.kind,
    required this.message,
    required this.status,
    required this.reply,
    required this.refundPaise,
    required this.checkoutId,
    this.createdAt,
    this.customerName = '',
    this.customerPhone = '',
    this.refundablePaise = 0,
  });

  final int id;
  final String kind;
  final String message;
  final String status;
  final String reply;
  final int refundPaise;
  final int? checkoutId;
  final DateTime? createdAt;
  final String customerName;
  final String customerPhone;
  final int refundablePaise;

  factory HelpTicket.fromJson(Map<String, dynamic> json) => HelpTicket(
    id: json['id'] as int,
    kind: json['kind'] as String,
    message: json['message'] as String,
    status: json['status'] as String,
    reply: json['reply'] as String,
    refundPaise: json['refund_paise'] as int,
    checkoutId: json['checkout_id'] as int?,
    createdAt: _time(json['created_at']),
    customerName: json['customer_name'] as String? ?? '',
    customerPhone: json['customer_phone'] as String? ?? '',
    refundablePaise: json['refundable_paise'] as int? ?? 0,
  );
}

class ReferralCoupon {
  const ReferralCoupon({
    required this.code,
    required this.discountPercent,
    required this.maxDiscountPaise,
    required this.minimumSubtotalPaise,
    required this.isUsed,
  });

  final String code;
  final int discountPercent;
  final int maxDiscountPaise;
  final int minimumSubtotalPaise;
  final bool isUsed;

  factory ReferralCoupon.fromJson(Map<String, dynamic> json) => ReferralCoupon(
    code: json['code'] as String,
    discountPercent: json['discount_percent'] as int,
    maxDiscountPaise: json['max_discount_paise'] as int,
    minimumSubtotalPaise: json['minimum_subtotal_paise'] as int,
    isUsed: json['is_used'] as bool,
  );
}

class Referral {
  const Referral({
    required this.code,
    required this.invitedCount,
    required this.hasUsedCode,
    required this.coupons,
  });

  final String code;
  final int invitedCount;
  final bool hasUsedCode;
  final List<ReferralCoupon> coupons;

  factory Referral.fromJson(Map<String, dynamic> json) => Referral(
    code: json['code'] as String,
    invitedCount: json['invited_count'] as int,
    hasUsedCode: json['has_used_code'] as bool,
    coupons: (json['coupons'] as List<dynamic>)
        .map((row) => ReferralCoupon.fromJson(row as Map<String, dynamic>))
        .toList(),
  );
}

class AdminOrder {
  const AdminOrder({
    required this.checkoutId,
    required this.status,
    required this.area,
    required this.totalPaise,
    required this.shops,
    required this.riderId,
    required this.riderName,
    required this.isLate,
    required this.canAssign,
  });

  final int checkoutId;
  final String status;
  final String area;
  final int totalPaise;
  final List<String> shops;
  final int? riderId;
  final String? riderName;
  final bool isLate;
  final bool canAssign;

  factory AdminOrder.fromJson(Map<String, dynamic> json) => AdminOrder(
    checkoutId: json['checkout_id'] as int,
    status: json['status'] as String,
    area: json['area'] as String,
    totalPaise: json['total_paise'] as int,
    shops: (json['shops'] as List<dynamic>).cast<String>(),
    riderId: json['rider_id'] as int?,
    riderName: json['rider_name'] as String?,
    isLate: json['is_late'] as bool,
    canAssign: json['can_assign'] as bool,
  );
}

class AdminProduct {
  const AdminProduct({
    required this.id,
    required this.name,
    required this.brand,
    required this.unit,
    required this.pricePaise,
    required this.shopName,
    required this.isBlocked,
    required this.blockReason,
  });

  final int id;
  final String name;
  final String brand;
  final String unit;
  final int pricePaise;
  final String shopName;
  final bool isBlocked;
  final String? blockReason;

  factory AdminProduct.fromJson(Map<String, dynamic> json) => AdminProduct(
    id: json['id'] as int,
    name: json['name'] as String,
    brand: json['brand'] as String,
    unit: json['unit'] as String,
    pricePaise: json['price_paise'] as int,
    shopName: json['shop_name'] as String,
    isBlocked: json['is_blocked'] as bool,
    blockReason: json['block_reason'] as String?,
  );
}
