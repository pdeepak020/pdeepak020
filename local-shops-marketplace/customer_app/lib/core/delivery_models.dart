import 'models.dart';

class RiderDelivery {
  const RiderDelivery({
    required this.id,
    required this.status,
    required this.shopName,
    required this.shopAddress,
    required this.area,
    required this.address,
    required this.customerName,
    required this.customerPhone,
    required this.slot,
    required this.itemCount,
    required this.items,
    required this.cashPaise,
    this.checkoutId = 0,
  });

  final int checkoutId;

  final int id;
  final String status;
  final String shopName;
  final String shopAddress;
  final String area;
  final String? address;
  final String? customerName;
  final String? customerPhone;
  final String slot;
  final int itemCount;
  final List<OrderProductLine> items;
  final int cashPaise;

  /// The rider can act on this order now.
  bool get isActive => status == 'ready' || status == 'picked_up';

  /// The shop has not finished packing yet.
  bool get isPacking =>
      status == 'pending' || status == 'confirmed' || status == 'packing';

  factory RiderDelivery.fromJson(Map<String, dynamic> json) => RiderDelivery(
    id: json['id'] as int,
    status: json['status'] as String,
    shopName: json['shop_name'] as String,
    shopAddress: json['shop_address'] as String,
    area: json['delivery_area'] as String,
    address: json['delivery_address'] as String?,
    customerName: json['customer_name'] as String?,
    customerPhone: json['customer_phone'] as String?,
    slot: json['delivery_slot'] as String,
    itemCount: json['item_count'] as int,
    items: (json['items'] as List<dynamic>)
        .map((row) => OrderProductLine.fromJson(row as Map<String, dynamic>))
        .toList(),
    cashPaise: json['cash_to_collect_paise'] as int,
    checkoutId: json['checkout_id'] as int? ?? 0,
  );
}

class AdminOverview {
  const AdminOverview({
    required this.approvedShops,
    required this.pendingShops,
    required this.customers,
    required this.activeRiders,
    required this.ordersByStatus,
    required this.deliveredSalesPaise,
    this.commissionPaise = 0,
    this.activeShops = 0,
    this.activeCustomers = 0,
    this.openTickets = 0,
  });

  final int commissionPaise;
  final int activeShops;
  final int activeCustomers;
  final int openTickets;

  final int approvedShops;
  final int pendingShops;
  final int customers;
  final int activeRiders;
  final Map<String, int> ordersByStatus;
  final int deliveredSalesPaise;

  factory AdminOverview.fromJson(Map<String, dynamic> json) => AdminOverview(
    approvedShops: json['approved_shops'] as int,
    pendingShops: json['pending_shops'] as int,
    customers: json['customers'] as int,
    activeRiders: json['active_riders'] as int,
    ordersByStatus: (json['orders_by_status'] as Map<String, dynamic>)
        .cast<String, int>(),
    deliveredSalesPaise: json['delivered_sales_paise'] as int,
    commissionPaise: json['commission_paise'] as int? ?? 0,
    activeShops: json['active_shops'] as int? ?? 0,
    activeCustomers: json['active_customers'] as int? ?? 0,
    openTickets: json['open_tickets'] as int? ?? 0,
  );
}

class AdminShop {
  const AdminShop({
    required this.shop,
    required this.ownerName,
    required this.ownerPhone,
    this.gstin,
    this.pan,
    this.fssaiLicense,
  });

  final Shop shop;
  final String ownerName;
  final String ownerPhone;
  final String? gstin;
  final String? pan;
  final String? fssaiLicense;

  factory AdminShop.fromJson(Map<String, dynamic> json) => AdminShop(
    shop: Shop.fromJson(json),
    ownerName: json['owner_name'] as String,
    ownerPhone: json['owner_phone'] as String,
    gstin: json['gstin'] as String?,
    pan: json['pan'] as String?,
    fssaiLicense: json['fssai_license'] as String?,
  );
}

/// A rider ID given to a phone number that hasn't registered yet.
class RiderInvite {
  const RiderInvite({
    required this.id,
    required this.phone,
    required this.name,
    required this.riderId,
  });

  final int id;
  final String phone;
  final String name;
  final String riderId;

  factory RiderInvite.fromJson(Map<String, dynamic> json) => RiderInvite(
    id: json['id'] as int,
    phone: json['phone'] as String,
    name: json['full_name'] as String,
    riderId: json['rider_code'] as String,
  );
}

class AdminRider {
  const AdminRider({
    required this.id,
    required this.phone,
    required this.name,
    required this.isActive,
    required this.activeDeliveries,
    required this.completedDeliveries,
    this.riderId,
  });

  final int id;
  final String? riderId;
  final String phone;
  final String name;
  final bool isActive;
  final int activeDeliveries;
  final int completedDeliveries;

  factory AdminRider.fromJson(Map<String, dynamic> json) => AdminRider(
    id: json['id'] as int,
    phone: json['phone'] as String,
    name: json['full_name'] as String,
    isActive: json['is_active'] as bool,
    riderId: json['rider_code'] as String?,
    activeDeliveries: json['active_deliveries'] as int,
    completedDeliveries: json['completed_deliveries'] as int,
  );
}

class ShopReview {
  const ShopReview({
    required this.customerName,
    required this.rating,
    required this.comment,
  });

  final String customerName;
  final int rating;
  final String comment;

  factory ShopReview.fromJson(Map<String, dynamic> json) => ShopReview(
    customerName: json['customer_name'] as String,
    rating: json['rating'] as int,
    comment: json['comment'] as String,
  );
}
