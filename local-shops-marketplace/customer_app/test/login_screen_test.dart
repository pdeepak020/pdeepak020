import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_shops_marketplace/core/api_client.dart';
import 'package:local_shops_marketplace/core/providers.dart';
import 'package:local_shops_marketplace/screens/login_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('asks for language before showing mobile sign-in', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'app_language': 'en',
      'language_selected': true,
    });
    final preferences = PreferencesController();
    await preferences.load();
    final auth = AuthController(
      ApiClient(readToken: () async => null),
      const FlutterSecureStorage(),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          preferencesProvider.overrideWith((ref) => preferences),
          authControllerProvider.overrideWith((ref) => auth),
        ],
        child: const MaterialApp(home: LoginScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('English'), findsOneWidget);
    expect(find.text('हिन्दी'), findsOneWidget);
    expect(find.text('Mobile number'), findsNothing);

    await tester.tap(find.text('English'));
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Continue'));
    await tester.pumpAndSettle();

    expect(preferences.hasSelectedLanguage, isTrue);
    expect(preferences.useHindi, isFalse);
    expect(find.textContaining('Sign in with your mobile'), findsOneWidget);
    expect(find.text('Mobile number'), findsOneWidget);
  });
}
