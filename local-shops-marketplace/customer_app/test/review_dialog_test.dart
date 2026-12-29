import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_shops_marketplace/core/api_client.dart';
import 'package:local_shops_marketplace/core/models.dart';
import 'package:local_shops_marketplace/core/providers.dart';
import 'package:local_shops_marketplace/widgets/review_dialog.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('rates only brands, also without rating the shop', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'app_language': 'en'});
    final api = _Api();
    OrderProductLine item(int id, String brand, String name) =>
        OrderProductLine.fromJson({
          'product_id': id,
          'product_name': name,
          'brand': brand,
          'quantity': 1,
          'unit': 'kg',
          'unit_price_paise': 100,
          'line_total_paise': 100,
        });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [apiClientProvider.overrideWithValue(api)],
        child: MaterialApp(
          home: ReviewDialog(
            shopId: 3,
            shopName: 'Sharma Kirana',
            items: [item(7, 'Tata', 'Salt'), item(8, 'Local', 'Tomato')],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Tata Salt'), findsOneWidget);
    expect(find.textContaining('Tomato'), findsNothing);
    await tester.tap(find.byTooltip('Tata Salt: 4 / 5'));
    await tester.pump();
    await tester.tap(find.text('Save rating'));
    await tester.pump();
    expect(api.calls, ['/products/7/rating {rating: 4}']);
    expect(tester.takeException(), isNull);
  });
}

class _Api extends ApiClient {
  _Api() : super(readToken: () async => 'token');

  final calls = <String>[];

  @override
  Future<dynamic> put(String path, {Object? body}) async {
    calls.add('$path $body');
    return const {};
  }
}
