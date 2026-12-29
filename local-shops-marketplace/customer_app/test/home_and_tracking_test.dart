import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_shops_marketplace/core/design.dart';
import 'package:local_shops_marketplace/core/models.dart';
import 'package:local_shops_marketplace/core/providers.dart';
import 'package:local_shops_marketplace/core/server_texts.dart';
import 'package:local_shops_marketplace/core/service_models.dart';
import 'package:local_shops_marketplace/core/texts.dart';
import 'package:local_shops_marketplace/screens/home_screen.dart';
import 'package:local_shops_marketplace/widgets/tracking_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'catalogue_samples.dart';

const _shop = Shop(
  id: 1,
  name: 'Sharma Daily Needs and General Store',
  category: 'kirana',
  description: 'Groceries',
  address: 'Delta 1',
  distanceKm: 0.4,
  rating: 4.6,
  openingTime: '08:00',
  closingTime: '22:00',
  isSample: false,
);

const _list = SavedList(
  id: 1,
  name: 'Monthly Ration',
  items: [
    SavedListItem(
      id: 1,
      name: 'atta',
      quantity: 2,
      unit: 'kg',
      brandPreference: null,
      allowSubstitution: true,
    ),
  ],
);

Future<void> _pump(
  WidgetTester tester,
  Widget page, {
  required double width,
  double height = 844,
  required bool hindi,
  Brightness brightness = Brightness.light,
}) async {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({'app_language': hindi ? 'hi' : 'en'});
  final preferences = PreferencesController();
  await preferences.load();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        preferencesProvider.overrideWith((ref) => preferences),
        shopsProvider.overrideWith((ref, _) async => [_shop]),
        cartProvider.overrideWith(
          (ref) async =>
              const ShoppingCart(items: [], itemCount: 0, subtotalPaise: 0),
        ),
        catalogueHomeProvider.overrideWith((ref) async => sampleHome()),
        checkoutsProvider.overrideWith((ref) async => []),
        notificationsProvider.overrideWith((ref) async => []),
        favouritesProvider.overrideWith((ref) async => []),
        addressesProvider.overrideWith((ref) async => []),
        savedListsProvider.overrideWith((ref) async => [_list, _list]),
        shopComparisonProvider.overrideWith(
          (ref, _) async => const ShopComparisonResult(
            itemCount: 1,
            bestShop: null,
            cheapestSplit: null,
            fastestNearby: null,
            comparisons: [],
            estimateNote: '',
          ),
        ),
      ],
      child: MaterialApp(theme: brandTheme(brightness), home: page),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  for (final width in [320.0, 390.0]) {
    for (final hindi in [true, false]) {
      testWidgets('home fits a $width px phone, hindi: $hindi', (tester) async {
        await _pump(
          tester,
          const HomeScreen(),
          width: width,
          hindi: hindi,
          brightness: hindi ? Brightness.dark : Brightness.light,
        );
        for (final way
            in hindi
                ? ['लिस्ट की फ़ोटो लें', 'लिस्ट बोलें', 'लिस्ट लिखें']
                : ['Photo of your list', 'Speak your list', 'Type your list']) {
          expect(find.byTooltip(way).hitTestable(), findsOneWidget);
        }
        expect(
          find.text(hindi ? '16 मिनट से डिलीवरी' : 'Delivery from 16 min'),
          findsOneWidget,
        );
        await tester.scrollUntilVisible(
          find.textContaining('Sharma'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('a low browser window shows the main things at once', (
    tester,
  ) async {
    // What a 650 px window leaves above the tabs and the cart strip.
    await _pump(
      tester,
      const HomeScreen(),
      width: 480,
      height: 514,
      hindi: false,
    );
    expect(find.byTooltip('Speak your list').hitTestable(), findsOneWidget);
    for (final aisle in sampleHome().aisles.take(8)) {
      final label = find.text(aisle.english).first;
      expect(tester.getRect(label).bottom, lessThanOrEqualTo(514));
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('tracking shows the total pickup time and each clock time', (
    tester,
  ) async {
    final pickup = DateTime(2026, 1, 1, 10, 18);
    await _pump(
      tester,
      Scaffold(
        body: ListView(
          children: [
            TrackingCard(
              tracking: Tracking(
                checkoutId: 1,
                status: 'confirmed',
                isDelayed: true,
                totalPickupMinutes: 26,
                deliveryEta: DateTime(2026, 1, 1, 10, 31),
                stops: [
                  TrackingStop(
                    orderId: 1,
                    shopName: 'Sharma Kirana',
                    shopAddress: 'Delta 1',
                    status: 'packing',
                    isLate: true,
                    legKm: 0.8,
                    legMinutes: 4,
                    pickupEstimate: pickup,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      width: 320,
      hindi: false,
    );
    expect(find.text('Collecting from all shops: 26 min'), findsOneWidget);
    expect(find.text('Reaches home about 10:31'), findsOneWidget);
    expect(find.text('Picks up 10:18'), findsOneWidget);
    expect(find.text('Running late'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('money, opening hours and Hindi server messages', () {
    expect(formatRupees(123800), 'Rs 1,238');
    expect(parseRupees('99.5'), 9950);
    expect(parseRupees('1.234'), isNull);
    expect(friendlyTime('22:00'), '10 PM');
    expect(friendlyTime('00:30'), '12:30 AM');
    expect(isOpenAt('08:00', '22:00', DateTime(2026, 1, 1, 21, 59)), isTrue);
    expect(isOpenAt('08:00', '22:00', DateTime(2026, 1, 1, 22)), isFalse);
    expect(isOpenAt('18:00', '02:00', DateTime(2026, 1, 1, 1)), isTrue);
    expect(
      serverBody('Order #7 is waiting for your confirmation.', useHindi: true),
      contains('#7'),
    );
    expect(serverBody('Unknown text', useHindi: true), 'Unknown text');
  });
}
