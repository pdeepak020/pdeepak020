import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_client.dart';
import 'catalogue_models.dart';
import 'delivery_models.dart';
import 'growth_models.dart';
import 'models.dart';
import 'service_models.dart';
import 'texts.dart';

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
    mismatchedRole = null;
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

  // Set when the phone is confirmed but has no shop or rider account yet.
  // It is never saved, so nobody is signed in until registration succeeds.
  String? _registrationToken;
  UserProfile? _registrationUser;

  /// Whether the confirmed phone can register as a shopkeeper or rider.
  bool get canRegister => _registrationToken != null;

  /// Registers the confirmed phone as a shopkeeper or rider and signs in.
  Future<bool> register(String role, Map<String, Object?> details) async {
    final token = _registrationToken;
    final profile = _registrationUser;
    if (token == null || profile == null) return false;
    error = null;
    notifyListeners();
    try {
      final response = await _api.postAs(
        token,
        role == 'rider' ? '/riders/register' : '/shops/register',
        body: details,
      ) as Map<String, dynamic>;
      await _storage.write(key: 'access_token', value: token);
      _token = token;
      user = UserProfile(
        id: profile.id,
        phone: profile.phone,
        name:
            (details['owner_name'] ?? response['full_name']) as String? ??
            profile.name,
        role: role,
      );
      _registrationToken = null;
      _registrationUser = null;
      mismatchedRole = null;
      return true;
    } on ApiException catch (exception) {
      error = exception.message;
      return false;
    } finally {
      notifyListeners();
    }
  }

  /// The account's real role when the last sign-in chose a different one.
  String? mismatchedRole;

  /// Forgets a pending code so another number or account type can be used.
  void clearChallenge() {
    challengeId = null;
    _challengePhone = null;
    developmentCode = null;
    mismatchedRole = null;
    _registrationToken = null;
    _registrationUser = null;
    error = null;
    notifyListeners();
  }

  Future<void> refreshUser() async {
    user = UserProfile.fromJson(
      await _api.get('/auth/me') as Map<String, dynamic>,
    );
    notifyListeners();
  }

  /// Signs in only when the account matches [expectedRole], so the router never
  /// opens a page for the wrong account type.
  Future<bool> submitOtp(String code, {String? expectedRole}) async {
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
      final profile = UserProfile.fromJson(
        response['user'] as Map<String, dynamic>,
      );
      challengeId = null;
      _challengePhone = null;
      developmentCode = null;
      if (expectedRole != null && profile.role != expectedRole) {
        mismatchedRole = profile.role;
        if (profile.role == 'customer' &&
            const {'shopkeeper', 'rider'}.contains(expectedRole)) {
          _registrationToken = response['access_token'] as String;
          _registrationUser = profile;
        }
        return false;
      }
      final token = response['access_token'] as String;
      await _storage.write(key: 'access_token', value: token);
      _token = token;
      user = profile;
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

  /// The most the customer wants to spend on one shop trip.
  int? budgetPaise;

  Future<void> load() async {
    final preferences = await SharedPreferences.getInstance();
    themeMode = preferences.getBool('dark_mode') == true
        ? ThemeMode.dark
        : ThemeMode.light;
    largeText = preferences.getBool('large_text') ?? false;
    budgetPaise = preferences.getInt('budget_paise');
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

  Future<void> setBudget(int? paise) async {
    budgetPaise = paise;
    notifyListeners();
    final preferences = await SharedPreferences.getInstance();
    if (paise == null) {
      await preferences.remove('budget_paise');
    } else {
      await preferences.setInt('budget_paise', paise);
    }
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

extension TranslateRef on WidgetRef {
  Tr get tr =>
      trFor(watch(preferencesProvider.select((value) => value.useHindi)));

  /// For button handlers, which must not watch providers.
  Tr get trNow => trFor(read(preferencesProvider).useHindi);
}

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

/// Rebuilds account data when a different person signs in on this device.
ApiClient _accountApi(Ref ref) {
  ref.watch(authControllerProvider.select((auth) => auth.user?.id));
  return ref.read(apiClientProvider);
}

final cartProvider = FutureProvider<ShoppingCart>((ref) async {
  final response = await _accountApi(ref).get('/cart') as Map<String, dynamic>;
  return ShoppingCart.fromJson(response);
});

/// The shops in the cart. Cards prefer these, so they reload when it changes.
final _cartShopsProvider = Provider<String>((ref) {
  final items = ref.watch(cartProvider).valueOrNull?.items ?? const [];
  return ({for (final line in items) line.shopId}.toList()..sort()).join(',');
});

/// What is in the cart, so deals are found again only when that changes.
final _cartLinesProvider = Provider<String>((ref) {
  final items = ref.watch(cartProvider).valueOrNull?.items ?? const [];
  return [for (final line in items) '${line.productId}x${line.quantity}']
      .join(',');
});

final cartDealsProvider = FutureProvider<CartDeals>((ref) async {
  if (ref.watch(_cartLinesProvider).isEmpty) return CartDeals.none;
  return CartDeals.fromJson(
    await _accountApi(ref).get('/cart/deals') as Map<String, dynamic>,
  );
});

final catalogueHomeProvider = FutureProvider<CatalogueHome>((ref) async {
  ref.watch(_cartShopsProvider);
  final response =
      await _accountApi(ref).get('/catalogue/home') as Map<String, dynamic>;
  return CatalogueHome.fromJson(response);
});

typedef CatalogueFilter = ({String? aisle, String? query, int? shopId});

/// Products of an aisle, a search or one shop.
final catalogueProvider =
    FutureProvider.family<List<CatalogueItem>, CatalogueFilter>((
      ref,
      filter,
    ) async {
      ref.watch(_cartShopsProvider);
      final response = await _accountApi(ref).get(
        '/catalogue',
        query: {
          'aisle': ?filter.aisle,
          'q': ?filter.query,
          'shop_id': ?filter.shopId?.toString(),
        },
      );
      return CatalogueItem.listFrom(response);
    });

final productDetailProvider = FutureProvider.autoDispose
    .family<ProductDetail, int>((ref, productId) async {
      final response = await _accountApi(
        ref,
      ).get('/catalogue/$productId') as Map<String, dynamic>;
      return ProductDetail.fromJson(response);
    });

final savedListsProvider = FutureProvider<List<SavedList>>((ref) async {
  final response = await _accountApi(ref).get('/lists') as List<dynamic>;
  return response
      .map((row) => SavedList.fromJson(row as Map<String, dynamic>))
      .toList();
});

final savedListProvider = FutureProvider.family<SavedList, int>((
  ref,
  id,
) async {
  final response =
      await _accountApi(ref).get('/lists/$id') as Map<String, dynamic>;
  return SavedList.fromJson(response);
});

final addressesProvider = FutureProvider<List<DeliveryAddress>>((ref) async {
  final response = await _accountApi(ref).get('/addresses') as List<dynamic>;
  return response
      .map((row) => DeliveryAddress.fromJson(row as Map<String, dynamic>))
      .toList();
});

/// Used until the customer adds an address.
const defaultLocation = 'Delta 1, Greater Noida';

/// The address orders go to: the default one, or the first.
final deliveryAddressProvider = Provider<DeliveryAddress?>((ref) {
  final addresses = ref.watch(addressesProvider).valueOrNull ?? const [];
  return addresses.where((row) => row.isDefault).firstOrNull ??
      addresses.firstOrNull;
});

/// The area shown to the customer as their location.
final locationProvider = Provider<String>(
  (ref) => ref.watch(deliveryAddressProvider)?.area ?? defaultLocation,
);

final checkoutsProvider = FutureProvider<List<CheckoutRecord>>((ref) async {
  final response = await _accountApi(ref).get('/checkouts') as List<dynamic>;
  return response
      .map((row) => CheckoutRecord.fromJson(row as Map<String, dynamic>))
      .toList();
});

final checkoutProvider = FutureProvider.family<CheckoutRecord, int>((
  ref,
  checkoutId,
) async {
  final response = await _accountApi(
    ref,
  ).get('/checkouts/$checkoutId') as Map<String, dynamic>;
  return CheckoutRecord.fromJson(response);
});

final notificationsProvider = FutureProvider<List<AppNotification>>((
  ref,
) async {
  final response =
      await _accountApi(ref).get('/notifications') as List<dynamic>;
  return response
      .map((row) => AppNotification.fromJson(row as Map<String, dynamic>))
      .toList();
});

final shopDashboardProvider = FutureProvider<ShopDashboard>((ref) async {
  final response =
      await _accountApi(ref).get('/shop/dashboard') as Map<String, dynamic>;
  return ShopDashboard.fromJson(response);
});

final shopInsightsProvider = FutureProvider<ShopInsights>(
  (ref) async => ShopInsights.fromJson(
    await _accountApi(ref).get('/shop/insights') as Map<String, dynamic>,
  ),
);

final creditBookProvider = FutureProvider<CreditBook>(
  (ref) async => CreditBook.fromJson(
    await _accountApi(ref).get('/shop/credit') as Map<String, dynamic>,
  ),
);

final riderSummaryProvider = FutureProvider<RiderSummary>(
  (ref) async => RiderSummary.fromJson(
    await _accountApi(ref).get('/rider/summary') as Map<String, dynamic>,
  ),
);

final shopInventoryProvider = FutureProvider<List<ShopInventoryProduct>>((
  ref,
) async {
  final response =
      await _accountApi(ref).get('/shop/products') as List<dynamic>;
  return response
      .map((row) => ShopInventoryProduct.fromJson(row as Map<String, dynamic>))
      .toList();
});

final shopOrdersProvider = FutureProvider<List<ShopOrderRecord>>((ref) async {
  final response = await _accountApi(ref).get('/shop/orders') as List<dynamic>;
  return response
      .map((row) => ShopOrderRecord.fromJson(row as Map<String, dynamic>))
      .toList();
});

final shopSuppliersProvider = FutureProvider<List<ShopSupplier>>((ref) async {
  final response =
      await _accountApi(ref).get('/shop/suppliers') as List<dynamic>;
  return response
      .map((row) => ShopSupplier.fromJson(row as Map<String, dynamic>))
      .toList();
});

final shopPurchaseOrdersProvider = FutureProvider<List<ShopPurchaseOrder>>((
  ref,
) async {
  final response =
      await _accountApi(ref).get('/shop/purchase-orders') as List<dynamic>;
  return response
      .map((row) => ShopPurchaseOrder.fromJson(row as Map<String, dynamic>))
      .toList();
});

final shopEarningsProvider = FutureProvider<ShopEarnings>((ref) async {
  final response = await _accountApi(
    ref,
  ).get('/shop/earnings', query: {'period_days': '30'}) as Map<String, dynamic>;
  return ShopEarnings.fromJson(response);
});

final shopProfileProvider = FutureProvider<ShopProfile>((ref) async {
  final response =
      await _accountApi(ref).get('/shop/profile') as Map<String, dynamic>;
  return ShopProfile.fromJson(response);
});

final shopStaffProvider = FutureProvider<List<ShopStaffMember>>((ref) async {
  final response = await _accountApi(ref).get('/shop/staff') as List<dynamic>;
  return response
      .map((row) => ShopStaffMember.fromJson(row as Map<String, dynamic>))
      .toList();
});

final shopReviewsProvider = FutureProvider.family<List<ShopReview>, int>((
  ref,
  shopId,
) async {
  final response =
      await ref.read(apiClientProvider).get('/shops/$shopId/reviews')
          as List<dynamic>;
  return response
      .map((row) => ShopReview.fromJson(row as Map<String, dynamic>))
      .toList();
});

Future<List<RiderDelivery>> _deliveries(Ref ref, String path) async {
  final response = await _accountApi(ref).get(path) as List<dynamic>;
  return response
      .map((row) => RiderDelivery.fromJson(row as Map<String, dynamic>))
      .toList();
}

final availableDeliveriesProvider = FutureProvider<List<RiderDelivery>>(
  (ref) => _deliveries(ref, '/rider/deliveries/available'),
);

final myDeliveriesProvider = FutureProvider<List<RiderDelivery>>(
  (ref) => _deliveries(ref, '/rider/deliveries'),
);

final adminOverviewProvider = FutureProvider<AdminOverview>((ref) async {
  final response =
      await _accountApi(ref).get('/admin/overview') as Map<String, dynamic>;
  return AdminOverview.fromJson(response);
});

final adminShopsProvider = FutureProvider<List<AdminShop>>((ref) async {
  final response = await _accountApi(ref).get('/admin/shops') as List<dynamic>;
  return response
      .map((row) => AdminShop.fromJson(row as Map<String, dynamic>))
      .toList();
});

final riderInvitesProvider = FutureProvider<List<RiderInvite>>((ref) async {
  final response =
      await _accountApi(ref).get('/admin/rider-invites') as List<dynamic>;
  return response
      .map((row) => RiderInvite.fromJson(row as Map<String, dynamic>))
      .toList();
});

final adminRidersProvider = FutureProvider<List<AdminRider>>((ref) async {
  final response = await _accountApi(ref).get('/admin/riders') as List<dynamic>;
  return response
      .map((row) => AdminRider.fromJson(row as Map<String, dynamic>))
      .toList();
});

Future<List<T>> _rows<T>(
  Ref ref,
  String path,
  T Function(Map<String, dynamic> json) parse, {
  Map<String, String>? query,
}) async {
  final response =
      await _accountApi(ref).get(path, query: query) as List<dynamic>;
  return response.map((row) => parse(row as Map<String, dynamic>)).toList();
}

final appConfigProvider = FutureProvider<AppConfig>(
  (ref) async => AppConfig.fromJson(
    await ref.read(apiClientProvider).get('/config') as Map<String, dynamic>,
  ),
);

final trackingProvider = FutureProvider.autoDispose.family<Tracking, int>(
  (ref, checkoutId) async => Tracking.fromJson(
    await _accountApi(ref).get('/checkouts/$checkoutId/tracking')
        as Map<String, dynamic>,
  ),
);

final favouritesProvider = FutureProvider<List<Shop>>(
  (ref) => _rows(ref, '/favourites', Shop.fromJson),
);

final quotesProvider = FutureProvider<List<PriceRequest>>(
  (ref) => _rows(ref, '/quotes', PriceRequest.fromJson),
);

final shopQuotesProvider = FutureProvider<List<PriceRequest>>(
  (ref) => _rows(ref, '/shop/quotes', PriceRequest.fromJson),
);

final ticketsProvider = FutureProvider<List<HelpTicket>>(
  (ref) => _rows(ref, '/support/tickets', HelpTicket.fromJson),
);

final referralProvider = FutureProvider<Referral>(
  (ref) async => Referral.fromJson(
    await _accountApi(ref).get('/referral') as Map<String, dynamic>,
  ),
);

final riderRoutesProvider = FutureProvider<List<RiderRoute>>(
  (ref) => _rows(ref, '/rider/routes', RiderRoute.fromJson),
);

final adminOrdersProvider = FutureProvider<List<AdminOrder>>(
  (ref) => _rows(ref, '/admin/orders', AdminOrder.fromJson),
);

final adminProductsProvider = FutureProvider.autoDispose
    .family<List<AdminProduct>, String>(
      (ref, query) => _rows(
        ref,
        '/admin/products',
        AdminProduct.fromJson,
        query: query.isEmpty ? null : {'q': query},
      ),
    );

final adminTicketsProvider = FutureProvider<List<HelpTicket>>(
  (ref) => _rows(
    ref,
    '/admin/tickets',
    HelpTicket.fromJson,
    query: const {'status': 'open'},
  ),
);
