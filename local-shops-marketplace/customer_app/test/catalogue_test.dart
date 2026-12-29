import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_shops_marketplace/core/api_client.dart';
import 'package:local_shops_marketplace/core/catalogue_models.dart';
import 'package:local_shops_marketplace/core/design.dart';
import 'package:local_shops_marketplace/core/models.dart';
import 'package:local_shops_marketplace/core/product_pictures.dart';
import 'package:local_shops_marketplace/core/providers.dart';
import 'package:local_shops_marketplace/core/texts.dart';
import 'package:local_shops_marketplace/screens/browse_screen.dart';
import 'package:local_shops_marketplace/screens/cart_screen.dart';
import 'package:local_shops_marketplace/screens/offers_screen.dart';
import 'package:local_shops_marketplace/screens/shop_detail_screen.dart';
import 'package:local_shops_marketplace/widgets/product_card.dart';
import 'package:local_shops_marketplace/widgets/quantity_stepper.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'catalogue_samples.dart';

const _shop = {
  'id': 1,
  'name': 'Sharma Daily Needs and General Store',
  'category': 'kirana',
  'description': 'Groceries',
  'address': 'Delta 1, Greater Noida, Market 1',
  'distance_km': 0.4,
  'rating': 4.6,
  'opening_time': '08:00',
  'closing_time': '22:00',
  'is_approved': true,
  'is_sample': true,
};

/// A small shop server with a working cart.
class _ShopApi extends ApiClient {
  _ShopApi() : super(readToken: () async => null);

  final quantities = <int, int>{};
  final calls = <String>[];
  bool isRefusing = false;

  Map<String, dynamic> _cart() {
    final lines = [
      for (final row in catalogueJson)
        if (quantities[(row['product'] as Map)['id']] case final quantity?)
          _line(row['product'] as Map<String, dynamic>, quantity),
    ];
    return {
      'items': lines,
      'item_count': quantities.values.fold(0, (sum, value) => sum + value),
      'subtotal_paise': lines.fold<int>(
        0,
        (sum, line) => sum + (line['line_total_paise'] as int),
      ),
    };
  }

  Map<String, dynamic> _line(Map<String, dynamic> product, int quantity) => {
    'id': product['id'],
    'product_id': product['id'],
    // Two shops, so the bill has two delivery fees.
    'shop_id': product['id'] == 3 ? 2 : 1,
    'shop_name': 'Shop ${product['id'] == 3 ? 2 : 1}',
    'product_name': product['name'],
    'brand': product['brand'],
    'pack_size': product['pack_size'],
    'unit': product['unit'],
    'quantity': quantity,
    'unit_price_paise': product['price_paise'],
    'line_total_paise': (product['price_paise'] as int) * quantity,
    'available_quantity': product['stock_quantity'],
    'is_available': true,
  };

  @override
  Future<dynamic> get(String path, {Map<String, String>? query}) async =>
      switch (path) {
        '/cart' => _cart(),
        '/catalogue' => catalogueJson,
        '/catalogue/home' => homeJson,
        '/catalogue/1' => detailJson,
        '/shops' => [_shop],
        '/shops/1' => _shop,
        _ when path.startsWith('/catalogue/') => {
          'item': catalogueJson.firstWhere(
            (row) => '${(row['product'] as Map)['id']}' == path.split('/').last,
          ),
          'other_brands': <dynamic>[],
          'healthier': null,
        },
        _ => <dynamic>[],
      };

  void _check(String call) {
    calls.add(call);
    if (isRefusing) throw const ApiException('Only 2 packet available.');
  }

  @override
  Future<dynamic> post(String path, {Object? body}) async {
    final item = body! as Map<String, dynamic>;
    _check('POST ${item['quantity']}');
    quantities[item['product_id'] as int] = item['quantity'] as int;
  }

  @override
  Future<dynamic> patch(String path, {Object? body}) async {
    final quantity = (body! as Map<String, dynamic>)['quantity'] as int;
    _check('PATCH $quantity');
    quantities[int.parse(path.split('/').last)] = quantity;
  }

  @override
  Future<dynamic> delete(String path) async {
    _check('DELETE');
    quantities.remove(int.parse(path.split('/').last));
  }
}

Future<_ShopApi> _pump(
  WidgetTester tester,
  Widget page, {
  double width = 390,
  bool hindi = false,
  Map<int, int> cart = const {},
}) async {
  tester.view.physicalSize = Size(width, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({'app_language': hindi ? 'hi' : 'en'});
  final preferences = PreferencesController();
  await preferences.load();
  final api = _ShopApi()..quantities.addAll(cart);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        apiClientProvider.overrideWithValue(api),
        preferencesProvider.overrideWith((ref) => preferences),
      ],
      child: MaterialApp(
        theme: brandTheme(hindi ? Brightness.dark : Brightness.light),
        home: page,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return api;
}

Finder _stepperOf(int id) => find.byKey(ValueKey(id));

void main() {
  for (final width in [320.0, 390.0]) {
    for (final hindi in [true, false]) {
      final name = '$width px, hindi: $hindi';
      testWidgets('shopping pages fit a phone, $name', (tester) async {
        for (final page in const [
          BrowseScreen(),
          BrowseScreen(query: 'biscuit'),
          BrowseScreen(showShops: true),
          ShopDetailScreen(shopId: 1),
          OffersScreen(),
          CartScreen(),
        ]) {
          await _pump(
            tester,
            KeyedSubtree(key: UniqueKey(), child: page),
            width: width,
            hindi: hindi,
            cart: {1: 2, 2: 1, 3: 9},
          );
          expect(tester.takeException(), isNull, reason: 'page: $page');
        }
      });

      testWidgets('product page fits a phone, $name', (tester) async {
        await _pump(
          tester,
          const BrowseScreen(),
          width: width,
          hindi: hindi,
          cart: {3: 2},
        );
        await tester.tap(find.text('Glucose biscuits'));
        await tester.pumpAndSettle();
        expect(
          find.text(hindi ? 'ज़्यादा सेहतमंद' : 'Healthier choice'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('ADD, more and less change the cart at once', (tester) async {
    final api = await _pump(tester, const BrowseScreen());
    final stepper = _stepperOf(2);
    await tester.ensureVisible(stepper);
    await tester.tap(find.descendant(of: stepper, matching: find.text('ADD')));
    await tester.pumpAndSettle();
    expect(api.quantities, {2: 1});

    final more = find.descendant(
      of: stepper,
      matching: find.byIcon(Icons.add_rounded),
    );
    await tester.tap(more);
    await tester.pumpAndSettle();
    expect(find.descendant(of: stepper, matching: find.text('2')), findsOne);
    // Only two are in stock.
    await tester.tap(more);
    await tester.pumpAndSettle();
    expect(api.calls, ['POST 1', 'PATCH 2']);
    expect(find.text('Only 2 left'), findsOneWidget);
    expect(find.byType(BottomSheet), findsNothing);

    final less = find.descendant(
      of: stepper,
      matching: find.byIcon(Icons.remove_rounded),
    );
    await tester.tap(less);
    await tester.pump();
    await tester.tap(less);
    await tester.pumpAndSettle();
    expect(api.quantities, isEmpty);
    expect(find.descendant(of: stepper, matching: find.text('ADD')), findsOne);
  });

  testWidgets('a refused change shows why and goes back', (tester) async {
    final api = await _pump(tester, const BrowseScreen());
    api.isRefusing = true;
    await tester.tap(
      find.descendant(of: _stepperOf(1), matching: find.text('ADD')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Only 2 packet available.'), findsOneWidget);
    expect(
      find.descendant(of: _stepperOf(1), matching: find.text('ADD')),
      findsOneWidget,
    );
  });

  testWidgets('filters by health, brand and price', (tester) async {
    await _pump(tester, const BrowseScreen());
    List<String> brands() => [
      for (final card in tester.widgetList<ProductCard>(
        find.byType(ProductCard, skipOffstage: false),
      ))
        card.item.product.brand,
    ];
    await tester.tap(find.widgetWithText(FilterChip, 'Healthy'));
    await tester.pumpAndSettle();
    expect(brands(), ['Zoff']);
    await tester.tap(find.widgetWithText(FilterChip, 'Healthy'));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(FilterChip, 'Brand'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(CheckboxListTile, 'Parle-G'));
    await tester.pump();
    await tester.tap(find.widgetWithText(CheckboxListTile, 'Zoff'));
    await tester.pump();
    await tester.tap(find.text('Show items'));
    await tester.pumpAndSettle();
    expect(brands(), ['Parle-G', 'Zoff']);

    await tester.ensureVisible(find.text('Low price'));
    await tester.tap(find.text('Low price'));
    await tester.pumpAndSettle();
    expect(brands(), ['Zoff', 'Parle-G']);
  });

  testWidgets('shows the better items when none is healthy', (tester) async {
    await _pump(tester, const BrowseScreen());
    await tester.tap(find.widgetWithText(FilterChip, 'Brand'));
    await tester.pumpAndSettle();
    for (final brand in ['Britannia NutriChoice Family Pack', 'Parle-G']) {
      await tester.tap(find.widgetWithText(CheckboxListTile, brand));
      await tester.pump();
    }
    await tester.tap(find.text('Show items'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilterChip, 'Healthy'));
    await tester.pumpAndSettle();
    expect(find.textContaining('better than the rest'), findsOneWidget);
    expect(
      tester.widget<ProductCard>(find.byType(ProductCard)).item.product.brand,
      startsWith('Britannia'),
    );
  });

  testWidgets('product page compares brands and goes back', (tester) async {
    await _pump(tester, const BrowseScreen());
    await tester.tap(find.text('Glucose biscuits'));
    await tester.pumpAndSettle();
    expect(find.text('Brand: Parle-G'), findsOneWidget);
    expect(find.text('High sugar: 25.5 g in 100 g'), findsOneWidget);
    expect(find.text('Less sugar: 0 g, not 25.5 g'), findsOneWidget);
    expect(find.textContaining('not medical advice'), findsOneWidget);

    await tester.tap(find.text('Zoff Makhana'));
    await tester.pumpAndSettle();
    expect(find.text('Brand: Zoff'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Brand: Parle-G'), findsOneWidget);
  });

  testWidgets('cart groups shops and adds a fee for each', (tester) async {
    await _pump(tester, const CartScreen(), cart: {1: 2, 3: 1});
    expect(find.text('Shop 1'), findsOneWidget);
    expect(find.text('Shop 2'), findsOneWidget);
    expect(find.text('Delivery from 2 shops'), findsOneWidget);
    expect(find.text('Order now · Rs 45'), findsOneWidget);
    expect(find.byType(QuantityStepper), findsNWidgets(2));
  });

  test('health reasons read well in both languages', () {
    final guide = CatalogueItem.fromJson(marie).health!;
    expect(guide.reason(trFor(false)), 'Some sugar: 12 g in 100 g');
    expect(guide.reason(trFor(true)), 'थोड़ा चीनी: 100 g में 12 g');
    final choice = HealthierChoice.fromJson({
      'item': marie,
      'nutrient': 'fibre_g',
      'amount': 6.74,
      'current_amount': 1.6,
      'is_same_kind': false,
    });
    expect(choice.reason(trFor(false)), 'More fibre: 6.7 g, not 1.6 g');
  });

  test('products get a picture of the right kind', () {
    expect(pictureForProduct('Milk bread'), 'bread');
    expect(pictureForProduct('Toned milk'), 'milk');
    expect(pictureForProduct('Neem cake'), 'plant');
    expect(pictureForProduct('Dishwash bar'), 'sponge');
    expect(pictureForProduct('Something new'), 'more');
    final product = Product.fromJson(marie['product'] as Map<String, dynamic>);
    expect((product.sizeLabel, product.discountPercent), ('248 g', 27));
  });
}
