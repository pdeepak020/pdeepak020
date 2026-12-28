import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:local_shops_marketplace/core/api_client.dart';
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

    expect(find.text('Check and edit items'), findsOneWidget);
    expect(find.text('Find the best shops'), findsOneWidget);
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
