import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_client.dart';
import 'models.dart';

final secureStorageProvider = Provider<FlutterSecureStorage>(
  (ref) => const FlutterSecureStorage(),
);

final apiClientProvider = Provider<ApiClient>((ref) {
  final storage = ref.watch(secureStorageProvider);
  return ApiClient(readToken: () => storage.read(key: 'access_token'));
});

class AuthController extends ChangeNotifier {
  AuthController(this._api, this._storage);

  final ApiClient _api;
  final FlutterSecureStorage _storage;

  String? _token;
  UserProfile? user;
  String? challengeId;
  String? developmentCode;
  String? error;
  bool isBusy = false;
  bool isLoading = true;

  bool get isAuthenticated => _token != null;

  Future<void> restore() async {
    _token = await _storage.read(key: 'access_token');
    if (_token != null) {
      try {
        user = UserProfile.fromJson(
          await _api.get('/auth/me') as Map<String, dynamic>,
        );
      } on ApiException catch (exception) {
        if (exception.statusCode == 401) {
          await _storage.delete(key: 'access_token');
          _token = null;
        }
      }
    }
    isLoading = false;
    notifyListeners();
  }

  Future<bool> requestOtp(String phone) async {
    isBusy = true;
    error = null;
    notifyListeners();
    try {
      final response = await _api.post(
        '/auth/otp/request',
        body: {'phone': phone},
      ) as Map<String, dynamic>;
      challengeId = response['challenge_id'] as String;
      _challengePhone = phone;
      developmentCode = response['dev_otp'] as String?;
      return true;
    } on ApiException catch (exception) {
      error = exception.message;
      return false;
    } finally {
      isBusy = false;
      notifyListeners();
    }
  }

  String? _challengePhone;

  Future<bool> submitOtp(String code) async {
    final activeChallenge = challengeId;
    final phone = _challengePhone;
    if (activeChallenge == null || phone == null) {
      error = 'Request a sign-in code first.';
      notifyListeners();
      return false;
    }
    isBusy = true;
    error = null;
    notifyListeners();
    try {
      final response = await _api.post(
        '/auth/otp/verify',
        body: {'challenge_id': activeChallenge, 'phone': phone, 'code': code},
      ) as Map<String, dynamic>;
      _token = response['access_token'] as String;
      user = UserProfile.fromJson(response['user'] as Map<String, dynamic>);
      await _storage.write(key: 'access_token', value: _token);
      challengeId = null;
      _challengePhone = null;
      developmentCode = null;
      return true;
    } on ApiException catch (exception) {
      error = exception.message;
      return false;
    } finally {
      isBusy = false;
      notifyListeners();
    }
  }

  Future<void> signOut() async {
    await _storage.delete(key: 'access_token');
    _token = null;
    user = null;
    challengeId = null;
    developmentCode = null;
    notifyListeners();
  }
}

final authControllerProvider = ChangeNotifierProvider<AuthController>((ref) {
  final controller = AuthController(
    ref.watch(apiClientProvider),
    ref.watch(secureStorageProvider),
  );
  unawaited(controller.restore());
  return controller;
});

class PreferencesController extends ChangeNotifier {
  ThemeMode themeMode = ThemeMode.system;
  bool largeText = false;
  bool useHindi = true;
  bool hasSelectedLanguage = false;
  bool isLoaded = false;

  Future<void> load() async {
    final preferences = await SharedPreferences.getInstance();
    themeMode = preferences.getBool('dark_mode') == true
        ? ThemeMode.dark
        : ThemeMode.light;
    largeText = preferences.getBool('large_text') ?? false;
    final savedLanguage = preferences.getString('app_language')?.toLowerCase();
    hasSelectedLanguage =
        preferences.getBool('language_selected') ??
        preferences.containsKey('app_language');
    useHindi = switch (savedLanguage) {
      'hi' => true,
      'en' => false,
      _ => preferences.getBool('hindi_first') ?? true,
    };
    isLoaded = true;
    notifyListeners();
  }

  Future<void> toggleTheme() async {
    themeMode = themeMode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool('dark_mode', themeMode == ThemeMode.dark);
    notifyListeners();
  }

  Future<void> toggleLargeText() async {
    largeText = !largeText;
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool('large_text', largeText);
    notifyListeners();
  }

  Future<void> setLanguage(bool hindi) async {
    useHindi = hindi;
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString('app_language', hindi ? 'hi' : 'en');
    await preferences.setBool('hindi_first', hindi);
    await preferences.setBool('language_selected', true);
    hasSelectedLanguage = true;
    notifyListeners();
  }
}

final preferencesProvider = ChangeNotifierProvider<PreferencesController>((
  ref,
) {
  final controller = PreferencesController();
  unawaited(controller.load());
  return controller;
});

typedef ShopFilter = ({String? category, String? query});

final shopsProvider = FutureProvider.family<List<Shop>, ShopFilter>((
  ref,
  filter,
) async {
  final response =
      await ref
              .read(apiClientProvider)
              .get(
                '/shops',
                query: {
                  if (filter.category != null && filter.category!.isNotEmpty)
                    'category': filter.category!,
                  if (filter.query != null && filter.query!.isNotEmpty)
                    'q': filter.query!,
                },
              )
          as List<dynamic>;
  return response
      .map((row) => Shop.fromJson(row as Map<String, dynamic>))
      .toList();
});

final shopProvider = FutureProvider.family<Shop, int>((ref, id) async {
  final response =
      await ref.read(apiClientProvider).get('/shops/$id')
          as Map<String, dynamic>;
  return Shop.fromJson(response);
});

final productsForShopProvider = FutureProvider.family<List<Product>, int>((
  ref,
  shopId,
) async {
  final response =
      await ref
              .read(apiClientProvider)
              .get('/products', query: {'shop_id': '$shopId'})
          as List<dynamic>;
  return response
      .map((row) => Product.fromJson(row as Map<String, dynamic>))
      .toList();
});

final productSearchProvider = FutureProvider.family<List<Product>, String>((
  ref,
  query,
) async {
  final response =
      await ref.read(apiClientProvider).get('/products', query: {'q': query})
          as List<dynamic>;
  return response
      .map((row) => Product.fromJson(row as Map<String, dynamic>))
      .toList();
});

final offersProvider = FutureProvider<List<ProductOffer>>((ref) async {
  final response =
      await ref.read(apiClientProvider).get('/offers') as List<dynamic>;
  return response
      .map((row) => ProductOffer.fromJson(row as Map<String, dynamic>))
      .toList();
});

final shopComparisonProvider =
    FutureProvider.family<ShopComparisonResult, String>((
      ref,
      encodedItems,
    ) async {
      final items = jsonDecode(encodedItems) as List<dynamic>;
      final response =
          await ref
                  .read(apiClientProvider)
                  .post('/matching/compare', body: {'items': items})
              as Map<String, dynamic>;
      return ShopComparisonResult.fromJson(response);
    });

final cartProvider = FutureProvider<ShoppingCart>((ref) async {
  final response =
      await ref.read(apiClientProvider).get('/cart') as Map<String, dynamic>;
  return ShoppingCart.fromJson(response);
});

final savedListsProvider = FutureProvider<List<SavedList>>((ref) async {
  final response =
      await ref.read(apiClientProvider).get('/lists') as List<dynamic>;
  return response
      .map((row) => SavedList.fromJson(row as Map<String, dynamic>))
      .toList();
});

final savedListProvider = FutureProvider.family<SavedList, int>((
  ref,
  id,
) async {
  final response =
      await ref.read(apiClientProvider).get('/lists/$id')
          as Map<String, dynamic>;
  return SavedList.fromJson(response);
});

final addressesProvider = FutureProvider<List<DeliveryAddress>>((ref) async {
  final response =
      await ref.read(apiClientProvider).get('/addresses') as List<dynamic>;
  return response
      .map((row) => DeliveryAddress.fromJson(row as Map<String, dynamic>))
      .toList();
});

final checkoutsProvider = FutureProvider<List<CheckoutRecord>>((ref) async {
  final response =
      await ref.read(apiClientProvider).get('/checkouts') as List<dynamic>;
  return response
      .map((row) => CheckoutRecord.fromJson(row as Map<String, dynamic>))
      .toList();
});

final checkoutProvider = FutureProvider.family<CheckoutRecord, int>((
  ref,
  checkoutId,
) async {
  final response =
      await ref.read(apiClientProvider).get('/checkouts/$checkoutId')
          as Map<String, dynamic>;
  return CheckoutRecord.fromJson(response);
});

final notificationsProvider = FutureProvider<List<AppNotification>>((
  ref,
) async {
  final response =
      await ref.read(apiClientProvider).get('/notifications') as List<dynamic>;
  return response
      .map((row) => AppNotification.fromJson(row as Map<String, dynamic>))
      .toList();
});

final shopDashboardProvider = FutureProvider<ShopDashboard>((ref) async {
  final response =
      await ref.read(apiClientProvider).get('/shop/dashboard')
          as Map<String, dynamic>;
  return ShopDashboard.fromJson(response);
});

final shopInventoryProvider = FutureProvider<List<ShopInventoryProduct>>((
  ref,
) async {
  final response =
      await ref.read(apiClientProvider).get('/shop/products') as List<dynamic>;
  return response
      .map((row) => ShopInventoryProduct.fromJson(row as Map<String, dynamic>))
      .toList();
});

final shopOrdersProvider = FutureProvider<List<ShopOrderRecord>>((ref) async {
  final response =
      await ref.read(apiClientProvider).get('/shop/orders') as List<dynamic>;
  return response
      .map((row) => ShopOrderRecord.fromJson(row as Map<String, dynamic>))
      .toList();
});

final shopSuppliersProvider = FutureProvider<List<ShopSupplier>>((ref) async {
  final response =
      await ref.read(apiClientProvider).get('/shop/suppliers') as List<dynamic>;
  return response
      .map((row) => ShopSupplier.fromJson(row as Map<String, dynamic>))
      .toList();
});

final shopPurchaseOrdersProvider = FutureProvider<List<ShopPurchaseOrder>>((
  ref,
) async {
  final response =
      await ref.read(apiClientProvider).get('/shop/purchase-orders')
          as List<dynamic>;
  return response
      .map((row) => ShopPurchaseOrder.fromJson(row as Map<String, dynamic>))
      .toList();
});

final shopEarningsProvider = FutureProvider<ShopEarnings>((ref) async {
  final response =
      await ref
              .read(apiClientProvider)
              .get('/shop/earnings', query: {'period_days': '30'})
          as Map<String, dynamic>;
  return ShopEarnings.fromJson(response);
});

final shopProfileProvider = FutureProvider<ShopProfile>((ref) async {
  final response =
      await ref.read(apiClientProvider).get('/shop/profile')
          as Map<String, dynamic>;
  return ShopProfile.fromJson(response);
});

final shopStaffProvider = FutureProvider<List<ShopStaffMember>>((ref) async {
  final response =
      await ref.read(apiClientProvider).get('/shop/staff') as List<dynamic>;
  return response
      .map((row) => ShopStaffMember.fromJson(row as Map<String, dynamic>))
      .toList();
});
