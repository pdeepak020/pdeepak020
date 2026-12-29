import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:local_shops_marketplace/core/api_client.dart';
import 'package:local_shops_marketplace/core/models.dart';
import 'package:local_shops_marketplace/core/providers.dart';
import 'package:local_shops_marketplace/screens/list_builder_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('parses typed list text into editable items', (tester) async {
    SharedPreferences.setMockInitialValues({'app_language': 'en'});
    final apiClient = ApiClient(
      readToken: () async => 'test-token',
      baseUrl: 'http://localhost/api/v1',
      client: _ParserClient(),
    );
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [apiClientProvider.overrideWithValue(apiClient)],
        child: const MaterialApp(home: ListBuilderScreen(initialMode: 'type')),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'do kg atta');
    await tester.tap(find.widgetWithText(FilledButton, 'Read my list'));
    await tester.pumpAndSettle();

    expect(find.text('Your list · 1'), findsOneWidget);
    expect(find.text('2 kg'), findsOneWidget);
    // The next step is on screen without scrolling.
    expect(find.text('Find the best deal').hitTestable(), findsOneWidget);
    expect(find.text('Allow a similar item'), findsNothing);

    await tester.tap(find.byTooltip('Increase quantity').first);
    await tester.pumpAndSettle();
    expect(find.text('3 kg'), findsOneWidget);
    await tester.tap(find.byTooltip('Reduce quantity').first);
    await tester.pumpAndSettle();
    expect(find.text('2 kg'), findsOneWidget);

    await tester.tap(find.text('Atta'));
    await tester.pumpAndSettle();
    expect(find.text('Allow a similar item'), findsOneWidget);

    final quantityField = find.byWidgetPredicate(
      (widget) => widget is TextField && widget.controller?.text == '2',
    );
    final quantityController = tester
        .widget<TextField>(quantityField)
        .controller!;
    await tester.enterText(quantityField, '2.5');
    expect(quantityController.text, '2.5');
    expect(tester.takeException(), isNull);

    tester.view.physicalSize = const Size(320, 844);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    expect(find.text('Find the best deal').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the last tap on minus removes the item', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'app_language': 'en'});
    ParsedListItem item(String name) => ParsedListItem(
      name: name,
      normalizedName: name,
      quantity: 1,
      unit: 'kg',
    );
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: ListBuilderScreen(
            initialMode: 'type',
            initialItems: [item('sugar'), item('rice')],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sugar'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Remove item').first);
    await tester.pumpAndSettle();
    expect(find.text('Sugar'), findsNothing);
    expect(find.text('Rice'), findsOneWidget);
    // Rice moved into the open row; it must not open by itself.
    expect(find.text('Allow a similar item'), findsNothing);
  });

  test('shops are searched with what the list reader understood', () {
    const item = ParsedListItem(
      name: 'doodh',
      normalizedName: 'milk',
      quantity: 1,
    );
    expect(item.toMatchPayload()['search_name'], 'milk');
    expect(item.copyWith(quantity: 2).toMatchPayload()['search_name'], 'milk');
    // Once the customer corrects the name, only their word counts.
    expect(
      item.copyWith(name: 'Curd').toMatchPayload().containsKey('search_name'),
      isFalse,
    );
  });
}

class _ParserClient extends http.BaseClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    expect(request.url.path, '/api/v1/lists/parse');
    expect(jsonDecode((request as http.Request).body), {'text': 'do kg atta'});
    final body = jsonEncode({
      'items': [
        {
          'name': 'atta',
          'normalized_name': 'wheat flour',
          'quantity': 2,
          'unit': 'kg',
        },
      ],
    });
    return http.StreamedResponse(
      Stream.value(utf8.encode(body)),
      200,
      headers: {'content-type': 'application/json'},
    );
  }
}
