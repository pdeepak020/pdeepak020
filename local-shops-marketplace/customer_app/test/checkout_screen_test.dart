import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_shops_marketplace/core/models.dart';
import 'package:local_shops_marketplace/core/providers.dart';
import 'package:local_shops_marketplace/screens/checkout_screen.dart';
import 'package:local_shops_marketplace/screens/orders_screen.dart';

void main() {
  testWidgets(
    'checkout fits narrow phone widths with address and pay choices',
    (tester) async {
      final preferences = PreferencesController()..useHindi = false;
      tester.view.physicalSize = const Size(320, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            preferencesProvider.overrideWith((ref) => preferences),
            cartProvider.overrideWith(
              (ref) async => const ShoppingCart(
                items: [
                  CartLine(
                    id: 1,
                    productId: 1,
                    shopId: 1,
                    shopName: 'Sample Kirana',
                    productName: 'Wheat flour',
                    brand: 'Local',
                    unit: 'kg',
                    quantity: 2,
                    unitPricePaise: 5500,
                    lineTotalPaise: 11000,
                    availableQuantity: 5,
                    isAvailable: true,
                  ),
                ],
                itemCount: 2,
                subtotalPaise: 11000,
              ),
            ),
            addressesProvider.overrideWith(
              (ref) async => const [
                DeliveryAddress(
                  id: 10,
                  label: 'Home',
                  line: 'Delta 1, near Community Centre',
                  area: 'Greater Noida',
                  isDefault: true,
                ),
              ],
            ),
          ],
          child: const MaterialApp(home: CheckoutScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('How would you like to pay?'), findsOneWidget);
      expect(find.text('Cash on delivery'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Send order request'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Send order request'), findsOneWidget);
      expect(tester.takeException(), isNull);

      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('sample order history fits a narrow phone width', (tester) async {
    final preferences = PreferencesController()..useHindi = true;
    tester.view.physicalSize = const Size(320, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          preferencesProvider.overrideWith((ref) => preferences),
          checkoutsProvider.overrideWith(
            (ref) async => const [
              CheckoutRecord(
                id: 21,
                status: 'delivered',
                isSample: true,
                addressLabel: 'Home',
                addressLine: 'Delta 1',
                addressArea: 'Greater Noida',
                deliverySlot: 'asap',
                paymentMethod: 'cod',
                couponCode: null,
                subtotalPaise: 25000,
                discountPaise: 0,
                customerDeliveryFeePaise: 1000,
                shopContributionPaise: 500,
                totalPaise: 26000,
                createdAt: null,
                paymentStatus: null,
                paymentProvider: null,
                orders: [],
              ),
            ],
          ),
        ],
        child: const MaterialApp(home: OrdersScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('मेरे ऑर्डर'), findsOneWidget);
    expect(find.text('नमूना'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
