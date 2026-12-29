import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_shops_marketplace/core/api_client.dart';
import 'package:local_shops_marketplace/core/design.dart';
import 'package:local_shops_marketplace/core/providers.dart';
import 'package:local_shops_marketplace/screens/cart_screen.dart';
import 'package:local_shops_marketplace/screens/rider_screen.dart';
import 'package:local_shops_marketplace/screens/shopkeeper_credit_screen.dart';
import 'package:local_shops_marketplace/screens/shopkeeper_dashboard_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _line(int id, int quantity, int price, int shop) => {
  'id': id,
  'product_id': id,
  'product_name': 'Wheat flour',
  'brand': 'Aashirvaad',
  'pack_size': '5 kg',
  'unit': 'packet',
  'image_url': null,
  'quantity': quantity,
  'unit_price_paise': price,
  'line_total_paise': price * quantity,
  'shop_id': shop,
  'shop_name': 'Shop $shop',
  'is_available': true,
  'available_quantity': 9,
};

Map<String, dynamic> _deal(
  int id,
  List<String> tags, {
  bool current = false,
  int total = 40000,
  int saving = 0,
  int minutes = 20,
  int delivery = 2000,
  List<String> shops = const ['Gupta General Store and Provision'],
  List<String> missing = const [],
  List<Map<String, String>> swaps = const [],
  int? now,
}) => {
  'tags': tags,
  'is_current': current,
  'is_lowest_price': tags.contains('cheapest'),
  'mrp_paise': total - delivery + 9000,
  'subtotal_paise': total - delivery,
  'delivery_fee_paise': delivery,
  'total_paise': total,
  'eta_minutes': minutes,
  'saving_paise': saving,
  'minutes_faster': 0,
  'item_count': 1,
  'missing_items': missing,
  'swaps': swaps,
  'all_open': true,
  'shops': [
    for (final (index, name) in shops.indexed)
      {
        'id': index,
        'name': name,
        'distance_km': 0.8,
        'rating': 4.5,
        'is_open': true,
        'open_until': '22:00',
        'item_count': 1,
        'subtotal_paise': index == 0 ? total - delivery : 0,
      },
  ],
  'lines': [
    {
      'product_id': id,
      'shop_id': 0,
      'name': 'Wheat flour',
      'brand': 'Aashirvaad',
      'pack_size': '5 kg',
      'quantity': 2,
      'paise': total - delivery,
      'now_paise': now,
    },
  ],
};

Map<String, dynamic> _product(int id, {int stock = 2}) => {
  'id': id,
  'shop_id': 1,
  'name': 'Wheat flour with a long name',
  'brand': 'Aashirvaad',
  'image_url': null,
  'unit': 'packet',
  'pack_size': '5 kg',
  'nutrition': null,
  'price_paise': 25000,
  'mrp_paise': 27000,
  'stock_quantity': stock,
  'is_available': true,
  'is_sample': true,
  'low_stock_threshold': 5,
  'expiry_date': null,
  'bulk_min_quantity': null,
  'bulk_price_paise': null,
};

/// Answers like the server and remembers what the app sent.
class _Api extends ApiClient {
  _Api() : super(readToken: () async => null);

  int cartProduct = 1;
  bool isRefusing = false;
  final sent = <List<Object?>>[];

  @override
  Future<dynamic> get(
    String path, {
    Map<String, String>? query,
  }) async => switch (path) {
    '/cart' => {
      'items': [_line(cartProduct, 2, 20000, cartProduct)],
      'item_count': 2,
      'subtotal_paise': 40000,
    },
    '/cart/deals' => {
      'shops_compared': 12,
      'current': cartProduct == 2
          ? _deal(2, ['best', 'cheapest'], current: true)
          : _deal(
              1,
              [],
              current: true,
              total: 44200,
              minutes: 35,
              delivery: 3000,
            ),
      'other_shop_count': 5,
      'other_shops': [
        {'name': 'Om Sai Store', 'total_paise': 42300, 'eta_minutes': 18},
        {'name': 'Delta Mart', 'total_paise': 43100, 'eta_minutes': 25},
      ],
      'highest_other_paise': 51000,
      'options': [
        _deal(
          2,
          ['best', 'cheapest'],
          current: cartProduct == 2,
          saving: cartProduct == 2 ? 0 : 4200,
          shops: ['Gupta General Store', 'Verma Kirana'],
          now: cartProduct == 2 ? null : 41200,
        ),
        _deal(3, ['fastest'], total: 43000, minutes: 9),
        _deal(
          4,
          ['one_shop'],
          total: 123800,
          swaps: [
            {
              'name': 'Wheat flour',
              'from_brand': 'Aashirvaad',
              'to_brand': 'Fortune',
            },
          ],
          missing: ['Tata Salt'],
        ),
      ],
    },
    '/shop/dashboard' => {
      'shop_id': 1,
      'shop_name': 'Sharma Daily Needs and General Store',
      'today_orders': 4,
      'today_sales_paise': 1238000,
      'pending_orders': 3,
      'low_stock': [_product(1)],
      'out_of_stock': [_product(2, stock: 0)],
      'expiring_soon': <dynamic>[],
      'dead_stock': <dynamic>[],
      'missed_demand': [
        {
          'display_name': 'Quinoa',
          'demand_count': 4,
          'last_demand_at': '2026-01-01T00:00:00Z',
        },
      ],
    },
    '/shop/insights' => {
      'sales': [
        for (var day = 1; day <= 7; day++)
          {
            'date': '2026-01-0$day',
            'sales_paise': day * 10000,
            'order_count': day,
          },
      ],
      'week_sales_paise': 280000,
      'last_week_sales_paise': 200000,
      'top_items': [
        {'name': 'Milk', 'quantity': 12, 'sales_paise': 90000},
      ],
      'customer_count': 6,
      'repeat_customer_count': 5,
      'compared_count': 80,
      'lowest_price_count': 41,
      'price_checks': [
        {
          'product': _product(1),
          'lowest_price_paise': 23800,
          'cheaper_shops': 2,
        },
      ],
      'restock': [
        {
          'product': _product(1),
          'sold_per_day': 1.4,
          'days_left': 1,
          'suggested_quantity': 14,
          'unit_cost_paise': 20000,
        },
      ],
      'expiry_offers': [
        {'product': _product(3), 'days_left': -1, 'offer_price_paise': null},
        {'product': _product(4), 'days_left': 3, 'offer_price_paise': 21600},
      ],
      'credit_due_paise': 187500,
      'credit_customer_count': 3,
    },
    '/shop/credit' => {
      'shop_name': 'Sharma Daily Needs',
      'total_due_paise': 54000,
      'accounts': [
        {
          'id': 7,
          'name': 'Ramesh Tyagi',
          'phone': '+919999906001',
          'due_paise': 54000,
          'entries': [
            {
              'amount_paise': 54000,
              'note': 'Monthly groceries',
              'created_at': '2026-01-01T00:00:00Z',
            },
          ],
        },
      ],
    },
    '/shop/suppliers' => [
      {
        'id': 5,
        'name': 'Delta Supply',
        'phone': '+919999900010',
        'area': 'Delta 1',
      },
    ],
    '/rider/summary' => {
      'today_deliveries': 4,
      'week_deliveries': 21,
      'today_cash_paise': 123800,
    },
    _ when path.startsWith('/shop/profile') => throw const ApiException(
      'Not needed here',
    ),
    _ => <dynamic>[],
  };

  Future<dynamic> _record(String path, Object? body) async {
    if (isRefusing) throw const ApiException('Stock changed.');
    sent.add([path, body]);
    return const <String, dynamic>{};
  }

  @override
  Future<dynamic> post(String path, {Object? body}) => _record(path, body);

  @override
  Future<dynamic> put(String path, {Object? body}) async {
    await _record(path, body);
    final items = (body! as Map)['items'] as List;
    cartProduct = (items.first as Map)['product_id'] as int;
  }
}

Future<_Api> _pump(
  WidgetTester tester,
  Widget page, {
  double width = 390,
  double height = 844,
  bool hindi = false,
  bool largeText = false,
  _Api? api,
}) async {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({'app_language': hindi ? 'hi' : 'en'});
  final preferences = PreferencesController();
  await preferences.load();
  api ??= _Api();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        apiClientProvider.overrideWithValue(api),
        preferencesProvider.overrideWith((ref) => preferences),
      ],
      child: MaterialApp(
        theme: brandTheme(hindi ? Brightness.dark : Brightness.light),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(largeText ? 1.18 : 1)),
          child: child!,
        ),
        home: page,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return api;
}

void main() {
  for (final hindi in [true, false]) {
    for (final largeText in [true, false]) {
      testWidgets('new pages fit 320 px, hindi: $hindi, large: $largeText', (
        tester,
      ) async {
        for (final page in const [
          CartScreen(),
          ShopkeeperDashboardScreen(),
          ShopkeeperCreditScreen(),
          RiderScreen(),
        ]) {
          await _pump(
            tester,
            KeyedSubtree(key: UniqueKey(), child: page),
            width: 320,
            height: 3200,
            hindi: hindi,
            largeText: largeText,
          );
          expect(tester.takeException(), isNull, reason: '$page');
        }
        for (final cartProduct in [1, 2]) {
          await _pump(
            tester,
            KeyedSubtree(key: UniqueKey(), child: const CartScreen()),
            width: 320,
            height: 3200,
            hindi: hindi,
            largeText: largeText,
            api: _Api()..cartProduct = cartProduct,
          );
          await tester.tap(find.byIcon(Icons.expand_more_rounded));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: 'cart $cartProduct');
        }
      });
    }
  }

  testWidgets('shows both carts, and one tap switches and can be undone', (
    tester,
  ) async {
    final api = await _pump(tester, const CartScreen());
    expect(find.text('Save Rs 42 on this cart'), findsOneWidget);
    expect(
      find.text('Same items, same brands. 12 shops checked.'),
      findsOneWidget,
    );
    expect(find.text('Now Rs 442'), findsOneWidget);
    expect(find.text('Now 35 min'), findsOneWidget);
    expect(find.text('Rs 42 less'), findsOneWidget);
    expect(find.text('15 min sooner'), findsOneWidget);
    // Each way to buy has a tab with its price and time.
    expect(find.text('Rs 430'), findsOneWidget);
    expect(find.text('9 min'), findsOneWidget);
    expect(find.text('Low Rs 400'), findsOneWidget);
    expect(find.text('High Rs 510'), findsOneWidget);

    expect(find.text('Rs 412'), findsNothing);
    await tester.tap(find.text('See shops, items and bill'));
    await tester.pumpAndSettle();
    expect(find.text('Aashirvaad Wheat flour 5 kg × 2'), findsOneWidget);
    // The old price of the item that would come from another shop.
    expect(find.text('Rs 412'), findsOneWidget);
    expect(find.text('0.8 km · 4.5 ★ · Open till 10 PM'), findsNWidgets(2));
    expect(find.text('Rs 470'), findsOneWidget);
    expect(find.text('– Rs 90'), findsOneWidget);
    expect(find.text('Delivery from 2 shops'), findsOneWidget);

    await tester.tap(find.text('Switch and save Rs 42'));
    await tester.pumpAndSettle();
    expect(api.sent.single, [
      '/cart/items',
      {
        'items': [
          {'product_id': 2, 'quantity': 2},
        ],
      },
    ]);
    expect(find.text('Best price for your cart'), findsOneWidget);
    expect(find.textContaining('Switch and save'), findsNothing);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(api.cartProduct, 1);
    expect(find.text('Save Rs 42 on this cart'), findsOneWidget);
  });

  testWidgets('the best cart proves its price with other shops', (
    tester,
  ) async {
    final api = _Api()..cartProduct = 2;
    await _pump(tester, const CartScreen(), api: api);
    expect(find.text('Best price for your cart'), findsOneWidget);
    expect(find.text('Rs 23 less than the next cheapest shop'), findsOneWidget);
    expect(find.text('Less than MRP'), findsOneWidget);
    expect(find.text('Rs 90'), findsOneWidget);

    expect(find.textContaining('Om Sai Store'), findsNothing);
    await tester.tap(find.text('See shops, items and bill'));
    await tester.pumpAndSettle();
    expect(find.text('Om Sai Store · 18 min'), findsOneWidget);
    expect(find.text('Rs 423'), findsOneWidget);
    expect(find.text('The 2 cheapest of 5'), findsOneWidget);

    // Nothing to switch to, until the customer opens another tab.
    expect(find.textContaining('Switch'), findsNothing);
    await tester.tap(find.text('Fastest'));
    await tester.pumpAndSettle();
    expect(find.text('Rs 30 more'), findsOneWidget);
    expect(find.text('11 min sooner'), findsOneWidget);
    await tester.tap(find.text('Switch to this deal'));
    await tester.pumpAndSettle();
    expect(api.cartProduct, 3);
  });

  testWidgets('a deal that leaves items out asks first', (tester) async {
    final api = await _pump(tester, const CartScreen(), height: 1400);
    const swap = 'Wheat flour: Fortune instead of Aashirvaad';
    expect(find.text(swap), findsNothing);
    await tester.tap(find.text('One shop'));
    await tester.pumpAndSettle();
    expect(find.text(swap), findsOneWidget);
    expect(find.text('Not available: Tata Salt'), findsOneWidget);
    // Fewer items must not look like a cheaper or dearer cart.
    expect(find.textContaining(RegExp(r'^Rs .* (more|less)$')), findsNothing);
    await tester.tap(find.text('Switch to this deal'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Keep my cart'));
    await tester.pumpAndSettle();
    expect(api.sent, isEmpty);
    await tester.tap(find.text('Switch to this deal'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(api.cartProduct, 4);
  });

  testWidgets('a refused deal says why and keeps the cart', (tester) async {
    final api = await _pump(tester, const CartScreen());
    api.isRefusing = true;
    await tester.tap(find.text('Switch and save Rs 42'));
    await tester.pumpAndSettle();
    expect(find.text('Stock changed.'), findsOneWidget);
    expect(api.cartProduct, 1);
    expect(find.text('Save Rs 42 on this cart'), findsOneWidget);
  });

  testWidgets('dashboard shows sales by day and acts on advice', (
    tester,
  ) async {
    final api = await _pump(
      tester,
      const ShopkeeperDashboardScreen(),
      height: 3200,
    );
    expect(find.text('Today · Rs 700 · 7 orders'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Thu · Rs 100 · 1 order'));
    await tester.pumpAndSettle();
    expect(find.text('Thu · Rs 100 · 1 order'), findsOneWidget);

    await tester.tap(find.text('Sell at Rs 238'));
    await tester.pumpAndSettle();
    expect(api.sent.last, [
      '/shop/products/1/price',
      {'price_paise': 23800},
    ]);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(api.sent.last, [
      '/shop/products/1/price',
      {'price_paise': 25000},
    ]);

    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove').last);
    await tester.pumpAndSettle();
    expect(api.sent.last, [
      '/shop/products/3/stock',
      {'delta': -2},
    ]);

    await tester.tap(find.text('Make order for 1 item'));
    await tester.pumpAndSettle();
    expect(find.textContaining('About Rs 2,800'), findsOneWidget);
    await tester.tap(find.text('Delta Supply'));
    await tester.pumpAndSettle();
    expect(api.sent.last.first, '/shop/purchase-orders');
    expect(find.text('WhatsApp'), findsOneWidget);
  });

  testWidgets('credit book checks the amount before saving', (tester) async {
    final api = await _pump(tester, const ShopkeeperCreditScreen());
    await tester.tap(find.text('Ramesh Tyagi'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Got money'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, '541');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Only Rs 540 is due.'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).first, '200');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(api.sent.single, [
      '/shop/credit/7/entries',
      {'kind': 'received', 'amount_paise': 20000, 'note': ''},
    ]);
  });
}
