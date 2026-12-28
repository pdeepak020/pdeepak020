import 'package:flutter_test/flutter_test.dart';
import 'package:local_shops_marketplace/core/models.dart';
import 'package:local_shops_marketplace/core/providers.dart';
import 'package:local_shops_marketplace/core/texts.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('shows only the selected app language', () {
    expect(
      localizedText('Shop by category', 'कैटेगरी चुनें', useHindi: false),
      'Shop by category',
    );
    expect(
      localizedText('Shop by category', 'कैटेगरी चुनें', useHindi: true),
      'कैटेगरी चुनें',
    );
  });

  test('persists the selected app language', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = PreferencesController();

    await preferences.load();
    expect(preferences.useHindi, isTrue);
    expect(preferences.hasSelectedLanguage, isFalse);
    await preferences.setLanguage(false);
    expect(preferences.hasSelectedLanguage, isTrue);

    final restored = PreferencesController();
    await restored.load();
    expect(restored.useHindi, isFalse);
    expect(restored.hasSelectedLanguage, isTrue);
  });

  test('formats paise without losing or rounding fractional rupees', () {
    expect(formatRupees(123450), '₹1,234.50');
    expect(formatRupees(5), '₹0.05');
  });

  test('parses catalog offers with photo URLs and paise prices', () {
    final offer = ProductOffer.fromJson({
      'product': {
        'id': 12,
        'shop_id': 3,
        'name': 'Basmati rice',
        'brand': 'India Gate',
        'image_url': 'https://images.unsplash.com/photo-rice',
        'unit': 'kg',
        'price_paise': 11500,
        'mrp_paise': 12000,
        'stock_quantity': 8,
        'is_available': true,
        'is_sample': true,
      },
      'shop_name': 'Sample Kirana',
      'discount_percent': 4,
    });

    expect(offer.product.imageUrl, 'https://images.unsplash.com/photo-rice');
    expect(offer.product.pricePaise, 11500);
    expect(offer.product.mrpPaise, 12000);
    expect(offer.discountPercent, 4);
    expect(offer.shopName, 'Sample Kirana');
  });

  test('parses cart line totals and stock availability from the API', () {
    final cart = ShoppingCart.fromJson({
      'items': [
        {
          'id': 7,
          'product_id': 12,
          'shop_id': 3,
          'shop_name': 'Sample Kirana',
          'product_name': 'Atta',
          'brand': 'Local',
          'unit': 'kg',
          'quantity': 2,
          'unit_price_paise': 5500,
          'line_total_paise': 11000,
          'available_quantity': 5,
          'is_available': true,
        },
      ],
      'item_count': 2,
      'subtotal_paise': 11000,
    });

    expect(cart.itemCount, 2);
    expect(cart.subtotalPaise, 11000);
    expect(cart.items.single.isAvailable, isTrue);
    expect(cart.items.single.lineTotalPaise, 11000);
  });

  test('parses split checkout totals and per-shop order timelines', () {
    final checkout = CheckoutRecord.fromJson({
      'id': 42,
      'status': 'awaiting_payment',
      'is_sample': true,
      'address_label': 'Home',
      'address_line': 'Delta 1, near Community Centre',
      'address_area': 'Delta 1, Greater Noida',
      'delivery_slot': 'asap',
      'payment_method': 'upi',
      'coupon_code': 'DELTA10',
      'subtotal_paise': 65000,
      'discount_paise': 5000,
      'customer_delivery_fee_paise': 2000,
      'shop_contribution_paise': 1000,
      'total_paise': 62000,
      'created_at': '2025-01-01T10:00:00+00:00',
      'payment': null,
      'orders': [
        {
          'id': 70,
          'shop_id': 3,
          'shop_name': 'Sample Kirana',
          'status': 'confirmed',
          'subtotal_paise': 50000,
          'discount_paise': 3846,
          'delivery_fee_paise': 1000,
          'shop_delivery_contribution_paise': 500,
          'total_paise': 47154,
          'rejection_reason': null,
          'items': [
            {
              'product_name': 'Wheat flour',
              'quantity': 4,
              'unit': 'kg',
              'unit_price_paise': 12500,
              'line_total_paise': 50000,
            },
          ],
          'events': [
            {
              'status': 'confirmed',
              'message': 'Shop confirmed the items and reserved stock.',
              'created_at': '2025-01-01T10:01:00+00:00',
            },
          ],
        },
        {
          'id': 71,
          'shop_id': 4,
          'shop_name': 'Second Test Shop',
          'status': 'pending',
          'subtotal_paise': 15000,
          'discount_paise': 1154,
          'delivery_fee_paise': 1000,
          'shop_delivery_contribution_paise': 500,
          'total_paise': 14846,
          'rejection_reason': null,
          'items': [],
          'events': [],
        },
      ],
    });

    expect(checkout.id, 42);
    expect(checkout.status, 'awaiting_payment');
    expect(checkout.isSample, isTrue);
    expect(checkout.totalPaise, 62000);
    expect(
      checkout.orders.map((order) => order.totalPaise).reduce((a, b) => a + b),
      62000,
    );
    expect(checkout.orders.first.events.single.status, 'confirmed');
    expect(checkout.orders.first.items.single.lineTotalPaise, 50000);
  });

  test('keeps edited list preferences in matching requests', () {
    final parsed = ParsedListItem.fromJson({
      'name': 'atta',
      'normalized_name': 'wheat flour',
      'quantity': 1,
      'unit': 'kg',
    });
    final edited = parsed.copyWith(
      quantity: 2,
      brandPreference: 'Local',
      allowSubstitution: false,
    );

    expect(edited.toMatchPayload(), {
      'name': 'atta',
      'quantity': 2,
      'unit': 'kg',
      'brand_preference': 'Local',
      'allow_substitution': false,
    });
  });
}
