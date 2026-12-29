import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_shops_marketplace/core/design.dart';
import 'package:local_shops_marketplace/core/best_plan.dart';
import 'package:local_shops_marketplace/core/models.dart';
import 'package:local_shops_marketplace/core/providers.dart';
import 'package:local_shops_marketplace/screens/list_builder_screen.dart';
import 'package:local_shops_marketplace/widgets/active_order_card.dart';
import 'package:local_shops_marketplace/widgets/best_plan_card.dart';
import 'package:local_shops_marketplace/widgets/deal_panel.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _names = ['Atta', 'Diya', 'Sweets', 'Unicorn dust'];

/// A shop whose prices are given in list order; null means not in stock.
ShopMatch _match(
  int id,
  List<int?> prices, {
  double km = 1,
  double rating = 4,
  int minutes = 0,
  Map<int, String> picks = const {},
}) {
  final found = prices.whereType<int>();
  return ShopMatch(
    shop: Shop(
      id: id,
      name: 'Shop number $id with a long name',
      category: 'kirana',
      description: '',
      address: 'Delta 1',
      distanceKm: km,
      rating: rating,
      openingTime: '08:00',
      closingTime: '22:00',
      isSample: false,
    ),
    matchedItems: found.length,
    itemCount: prices.length,
    completenessPercent: found.length * 100 ~/ prices.length,
    subtotalPaise: found.fold(0, (total, price) => total + price),
    deliveryFeePaise: 2000,
    etaMinutes: minutes,
    missingItems: [
      for (final (index, price) in prices.indexed)
        if (price == null) _names[index],
    ],
    isComplete: found.length == prices.length,
    lines: [
      for (final (index, price) in prices.indexed)
        MatchedLine(
          requestedName: _names[index],
          requestedQuantity: 1,
          requestedUnit: null,
          product: price == null
              ? null
              : Product(
                  id: id * 10 + index,
                  shopId: id,
                  name: _names[index],
                  brand: 'Local',
                  unit: 'piece',
                  pricePaise: price,
                  mrpPaise: price,
                  stockQuantity: 5,
                  isAvailable: true,
                  isSample: false,
                ),
          productQuantity: price == null ? null : 1,
          lineTotalPaise: price,
          brandPick: picks[index],
          wantedBrand: picks[index] == null ? null : 'Amul',
          brandRating: picks[index] == 'best' ? 4.6 : null,
          brandRatingCount: picks[index] == 'best' ? 12 : 0,
          brandBuyers: picks[index] == 'best' ? 23 : 0,
          brandGapPaise: picks[index] == 'other' ? 4000 : 0,
        ),
    ],
  );
}

CheckoutRecord _checkout(String status, List<String> orders) => CheckoutRecord(
  id: 1,
  status: status,
  isSample: false,
  addressLabel: '',
  addressLine: '',
  addressArea: '',
  deliverySlot: '',
  paymentMethod: 'cod',
  couponCode: null,
  subtotalPaise: 0,
  discountPaise: 0,
  customerDeliveryFeePaise: 0,
  shopContributionPaise: 0,
  totalPaise: 0,
  createdAt: null,
  paymentStatus: null,
  paymentProvider: null,
  orders: [
    for (final (index, orderStatus) in orders.indexed)
      ShopOrderRecord(
        id: index,
        shopId: index,
        shopName: '',
        status: orderStatus,
        subtotalPaise: 0,
        discountPaise: 0,
        deliveryFeePaise: 0,
        shopContributionPaise: 0,
        totalPaise: 0,
        rejectionReason: null,
        items: const [],
        events: const [],
      ),
  ],
);

void main() {
  List<int> shopIds(ShoppingPlan plan) =>
      plan.stops.map((stop) => stop.shop.id).toList();
  ShoppingPlan best(List<ShopMatch> shops) => rankPlans(
    ShopComparisonResult(
      itemCount: 4,
      bestShop: null,
      cheapestSplit: null,
      fastestNearby: null,
      comparisons: shops,
      estimateNote: '',
    ),
  ).first;

  test('missing items come from as few other shops as possible', () {
    final plan = planFrom(_match(1, [5000, null, null, null]), [
      _match(2, [null, 100, null, null]),
      _match(3, [null, null, 100, null]),
      _match(4, [4000, 900, 900, null]),
    ]);
    expect(shopIds(plan), [1, 4]);
    expect(plan.notFound, [3]);
    // Atta stays at shop 1 and is not bought twice.
    expect(plan.foundCount, 3);
    expect(plan.totalPaise, 5000 + 2000 + 1800 + 2000);
  });

  test('a shop with one cheap item does not win', () {
    final plan = best([
      _match(1, [100, null, null, null]),
      _match(2, [300, 5000, 5000, 5000]),
    ]);
    expect(shopIds(plan), [2]);
    expect(plan.notFound, isEmpty);
  });

  test('a second shop must save enough to be worth it', () {
    final all = _match(1, [5000, 5000, 5000, 5000]);
    // Rs 20 cheaper after delivery: not worth another shop.
    expect(
      shopIds(
        best([
          all,
          _match(2, [1000, null, null, null]),
        ]),
      ),
      [1],
    );
    // Rs 100 cheaper after delivery.
    final cheap = _match(2, [1000, 1000, null, null]);
    final split = _match(3, [null, null, 2000, 2000]);
    expect(shopIds(best([all, cheap, split])).toSet(), {2, 3});
  });

  test('a cheaper shop without the best brand is not the best plan', () {
    final amul = _match(1, [6000], picks: {0: 'best'});
    final plan = best([
      _match(2, [5000], picks: {0: 'other'}),
      amul,
    ]);
    expect(shopIds(plan), [1]);
    expect((plan.bestBrandCount, plan.otherBrandCount), (1, 0));
    // The price shown never includes what a brand is worth.
    expect(plan.totalPaise, 8000);
  });

  test('a better rated shop wins when the price is the same', () {
    final plan = best([
      _match(1, [5000], rating: 3.2),
      _match(2, [5000], rating: 4.8, km: 2),
    ]);
    expect(shopIds(plan), [2]);
  });

  test('every choice gets its own name', () {
    expect(
      dealNames([
        ['best', 'cheapest', 'fastest'],
        ['fastest', 'one_shop'],
        ['fastest', 'one_shop'],
      ]),
      ['best', 'fastest', 'one_shop'],
    );
  });

  for (final hindi in [true, false]) {
    testWidgets('a list offers each way to buy in a tab, hindi: $hindi', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({
        'app_language': hindi ? 'hi' : 'en',
      });
      final preferences = PreferencesController();
      await preferences.load();
      final comparison = ShopComparisonResult(
        itemCount: 1,
        bestShop: null,
        cheapestSplit: null,
        fastestNearby: null,
        comparisons: [
          _match(1, [10000], minutes: 20),
          _match(2, [8000], minutes: 60),
          _match(3, [13000], minutes: 9),
        ],
        estimateNote: '',
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            preferencesProvider.overrideWith((ref) => preferences),
            shopComparisonProvider.overrideWith((ref, _) async => comparison),
          ],
          child: MaterialApp(
            theme: brandTheme(hindi ? Brightness.dark : Brightness.light),
            home: const ShopMatchingScreen(
              items: [
                ParsedListItem(
                  name: 'Atta',
                  normalizedName: 'atta',
                  quantity: 1,
                  unit: null,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining(' · Rs 120'), findsOneWidget);
      await tester.tap(find.text(hindi ? 'सबसे सस्ता' : 'Cheapest'));
      await tester.pumpAndSettle();
      expect(find.textContaining(' · Rs 100'), findsOneWidget);
      expect(find.text(hindi ? '9 मिनट' : '9 min'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  test('a customer can still take one shop only', () {
    final shops = [
      _match(1, [100, null, null, null]),
      _match(2, [5000, 5000, null, null]),
    ];
    final plans = singleShopPlans(
      ShopComparisonResult(
        itemCount: 4,
        bestShop: null,
        cheapestSplit: null,
        fastestNearby: null,
        comparisons: shops,
        estimateNote: '',
      ),
    );
    expect(plans.map(shopIds), [
      [2],
      [1],
    ]);
    expect(plans.first.notFound, [2, 3]);
  });

  test('no shop with any item gives no plan', () {
    expect(
      rankPlans(
        const ShopComparisonResult(
          itemCount: 1,
          bestShop: null,
          cheapestSplit: null,
          fastestNearby: null,
          comparisons: [],
          estimateNote: '',
        ),
      ),
      isEmpty,
    );
  });

  test('says what is happening to the current order', () {
    String message(String status, List<String> orders) =>
        activeOrderProgress(_checkout(status, orders), useHindi: false).message;
    expect(
      message('pending_confirmation', ['confirmed', 'pending']),
      startsWith('1 of 2 shops said yes'),
    );
    expect(message('awaiting_payment', ['confirmed']), contains('Pay'));
    expect(
      message('confirmed', ['ready', 'packing']),
      contains('1 of 2 shops ready'),
    );
    expect(message('confirmed', ['picked_up']), contains('coming to you'));
    expect(isActiveCheckout(_checkout('delivered', [])), isFalse);
  });

  for (final hindi in [true, false]) {
    testWidgets('the best plan fits a small phone, hindi: $hindi', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({
        'app_language': hindi ? 'hi' : 'en',
      });
      final preferences = PreferencesController();
      await preferences.load();
      final shops = [
        _match(2, [5000, 5000, null, null], picks: {0: 'best', 1: 'other'}),
        _match(3, [null, null, 100, null]),
      ];
      await tester.pumpWidget(
        ProviderScope(
          overrides: [preferencesProvider.overrideWith((ref) => preferences)],
          child: MaterialApp(
            theme: brandTheme(hindi ? Brightness.dark : Brightness.light),
            home: Scaffold(
              body: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  BestPlanCard(
                    plan: best(shops),
                    reason: 'Because it has the most items from your list.',
                    notFoundHelp: const Text('Unicorn dust'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text(hindi ? '4 में से 3 सामान मिला' : '3 of 4 items found'),
        findsOneWidget,
      );
      expect(find.text('Rs 141'), findsOneWidget);
      expect(
        find.text(
          hindi
              ? '1 सामान में सबसे अच्छा ब्रांड आएगा'
              : 'Best brand will be delivered for 1 item',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('4.6 ★ (12) · 23'), findsOneWidget);
      expect(
        find.text(
          hindi ? 'दूसरा ब्रांड, Amul नहीं' : 'Another brand, not Amul',
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  }
}
