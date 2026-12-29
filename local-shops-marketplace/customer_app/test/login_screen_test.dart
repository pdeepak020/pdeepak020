import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:local_shops_marketplace/app.dart';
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

    await tester.tap(find.text('हिन्दी'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FilledButton, 'आगे बढ़ें'), findsOneWidget);

    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Continue'));
    await tester.pumpAndSettle();

    expect(preferences.hasSelectedLanguage, isTrue);
    expect(preferences.useHindi, isFalse);
    expect(find.textContaining('Who is signing in?'), findsOneWidget);
    expect(find.text('Mobile number'), findsNothing);

    await tester.ensureVisible(find.text('Shopkeeper'));
    await tester.tap(find.text('Shopkeeper'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Shopkeeper sign-in'), findsOneWidget);
    expect(find.text('Mobile number'), findsOneWidget);

    await tester.tap(find.text('Change account type'));
    await tester.pumpAndSettle();
    expect(find.text('Customer'), findsOneWidget);
  });

  test(
    'sign-in rejects a different account type and keeps no session',
    () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      FlutterSecureStorage.setMockInitialValues({});
      const storage = FlutterSecureStorage();
      final auth = AuthController(
        ApiClient(
          readToken: () async => null,
          baseUrl: 'http://test',
          client: MockClient(
            (request) async => http.Response(
              jsonEncode(
                request.url.path.endsWith('request')
                    ? {'challenge_id': 'one', 'dev_otp': '123456'}
                    : {
                        'access_token': 'token',
                        'user': {
                          'id': 1,
                          'phone': '+919999900001',
                          'full_name': 'Test',
                          'role': 'customer',
                        },
                      },
              ),
              200,
            ),
          ),
        ),
        storage,
      );

      await auth.requestOtp('+919999900001');
      expect(
        await auth.submitOtp('123456', expectedRole: 'shopkeeper'),
        isFalse,
      );
      expect(auth.mismatchedRole, 'customer');
      expect(auth.isAuthenticated, isFalse);
      expect(await storage.read(key: 'access_token'), isNull);

      await auth.requestOtp('+919999900001');
      expect(await auth.submitOtp('123456', expectedRole: 'customer'), isTrue);
      expect(auth.isAuthenticated, isTrue);
    },
  );

  for (final (role, details) in [
    ('shopkeeper', 'Shop name'),
    ('rider', 'Rider ID'),
  ]) {
    testWidgets('a new $role confirms the phone, registers and is signed in', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({'app_language': 'en'});
      FlutterSecureStorage.setMockInitialValues({});
      const storage = FlutterSecureStorage();
      final preferences = PreferencesController();
      await preferences.load();
      http.Request? registration;
      final auth = AuthController(
        ApiClient(
          readToken: () async => null,
          baseUrl: 'http://test',
          client: MockClient((request) async {
            if (request.url.path.endsWith('register')) registration = request;
            return http.Response(
              jsonEncode(
                request.url.path.endsWith('request')
                    ? {'challenge_id': 'one', 'dev_otp': '123456'}
                    : request.url.path.endsWith('register')
                    ? {'id': 9}
                    : {
                        'access_token': 'token',
                        'user': {
                          'id': 1,
                          'phone': '+919999900001',
                          'full_name': '',
                          'role': 'customer',
                        },
                      },
              ),
              200,
            );
          }),
        ),
        storage,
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
      Future<void> tap(String label) async {
        await tester.ensureVisible(find.text(label));
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
      }

      Future<void> fill(String label, String value) =>
          tester.enterText(find.widgetWithText(TextField, label), value);

      await tester.pumpAndSettle();
      await tap('Continue');
      await tap(role == 'rider' ? 'Rider' : 'Shopkeeper');
      await tap('New? Register');
      await fill('Mobile number', '9999900001');
      await tap('Send sign-in code');
      await fill('6-digit code', '123456');
      await tap('Continue');

      expect(find.widgetWithText(TextField, details), findsOneWidget);
      // Nobody is signed in until the details are accepted.
      expect(auth.isAuthenticated, isFalse);
      expect(await storage.read(key: 'access_token'), isNull);

      if (role == 'rider') {
        await fill('Rider ID', 'rd-7k4m2p');
        await tap('Register as rider');
        expect(jsonDecode(registration!.body), {'rider_id': 'RD-7K4M2P'});
      } else {
        await fill('Your name', 'Asha');
        await fill('Shop name', 'Asha Store');
        await fill('Shop address', 'Shop 4, Delta 1');
        await fill('GST number', '12345');
        await tap('Register my shop');
        expect(find.textContaining('Check the GST number'), findsOneWidget);
        expect(registration, isNull);
        await fill('GST number', '27aapfu0939f1zv');
        await tap('Register my shop');
        final body = jsonDecode(registration!.body) as Map<String, dynamic>;
        expect(body['gstin'], '27AAPFU0939F1ZV');
        expect(body.containsKey('pan'), isFalse);
      }
      expect(registration!.headers['Authorization'], 'Bearer token');
      expect(auth.isAuthenticated, isTrue);
      expect(auth.user!.role, role);
      expect(await storage.read(key: 'access_token'), 'token');
      expect(tester.takeException(), isNull);
    });
  }

  test('each account type has its own first page', () {
    expect(homeForRole('customer'), '/home');
    expect(homeForRole('shopkeeper'), '/shop/dashboard');
    expect(homeForRole('rider'), '/rider');
    expect(homeForRole('admin'), '/admin');
  });
}
