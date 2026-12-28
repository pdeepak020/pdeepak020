import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:local_shops_marketplace/core/api_client.dart';
import 'package:local_shops_marketplace/core/models.dart';
import 'package:local_shops_marketplace/core/providers.dart';
import 'package:local_shops_marketplace/screens/list_builder_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('adds whole matched list items to cart in one request', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'app_language': 'en'});
    final preferences = PreferencesController();
    await preferences.load();
    final apiClient = _CartApiClient();
    final comparison = _comparisonWithOneMatchedItem();
    final router = GoRouter(
      initialLocation: '/matching',
      routes: [
        GoRoute(
          path: '/matching',
          builder: (context, state) => const ShopMatchingScreen(
            items: [
              ParsedListItem(
                name: 'atta',
                normalizedName: 'wheat flour',
                quantity: 2,
                unit: 'kg',
              ),
            ],
          ),
        ),
        GoRoute(
          path: '/cart',
          builder: (context, state) => const Scaffold(
            body: Center(child: Text('Cart screen')),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          apiClientProvider.overrideWithValue(apiClient),
          preferencesProvider.overrideWith((ref) => preferences),
          shopComparisonProvider.overrideWith((ref, _) async => comparison),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    final addButton = find.text('Add available items to cart');
    await tester.ensureVisible(addButton);
    await tester.tap(addButton);
    await tester.pumpAndSettle();

    expect(apiClient.lastPath, '/cart/items/batch');
    expect(apiClient.lastBody, {
      'items': [
        {'product_id': 45, 'quantity': 2},
      ],
    });
    expect(find.text('Cart screen'), findsOneWidget);
    expect(
      find.textContaining(
        '1 custom, unavailable, or fractional item(s) still need attention.',
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}

ShopComparisonResult _comparisonWithOneMatchedItem() {
  const shop = Shop(
    id: 8,
    name: 'Sample Kirana',
    category: 'kirana',
    description: 'Daily groceries',
    address: 'Delta 1',
    distanceKm: 0.4,
    rating: 4.5,
    openingTime: '08:00',
    closingTime: '22:00',
    isSample: true,
  );
  const product = Product(
    id: 45,
    shopId: 8,
    name: 'Wheat flour',
    brand: 'Aashirvaad',
    unit: 'kg',
    pricePaise: 5500,
    mrpPaise: 6000,
    stockQuantity: 8,
    isAvailable: true,
    isSample: true,
  );
  const fractionalProduct = Product(
    id: 46,
    shopId: 8,
    name: 'Mustard oil',
    brand: 'Fortune',
    unit: 'litre',
    pricePaise: 15500,
    mrpPaise: 17000,
    stockQuantity: 8,
    isAvailable: true,
    isSample: true,
  );
  return const ShopComparisonResult(
    itemCount: 2,
    bestShop: ShopMatch(
      shop: shop,
      matchedItems: 2,
      itemCount: 2,
      completenessPercent: 100,
      subtotalPaise: 18750,
      missingItems: [],
      lines: [
        MatchedLine(
          requestedName: 'atta',
          requestedQuantity: 2,
          requestedUnit: 'kg',
          product: product,
          productQuantity: 2,
          lineTotalPaise: 11000,
        ),
        MatchedLine(
          requestedName: 'half litre sarso tel',
          requestedQuantity: 0.5,
          requestedUnit: 'litre',
          product: fractionalProduct,
          productQuantity: 0.5,
          lineTotalPaise: 7750,
        ),
      ],
      isComplete: true,
    ),
    cheapestSplit: null,
    fastestNearby: null,
    comparisons: [],
    estimateNote: 'Test estimate',
  );
}

class _CartApiClient extends ApiClient {
  _CartApiClient() : super(readToken: () async => 'test-token');

  String? lastPath;
  Object? lastBody;

  @override
  Future<dynamic> post(String path, {Object? body}) async {
    lastPath = path;
    lastBody = body;
    return const {};
  }
}
