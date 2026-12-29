import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'core/design.dart';
import 'core/growth_models.dart';
import 'core/models.dart';
import 'core/providers.dart';
import 'core/texts.dart';
import 'screens/account_pages.dart';
import 'screens/account_screen.dart';
import 'screens/admin_screen.dart';
import 'screens/browse_screen.dart';
import 'screens/cart_screen.dart';
import 'screens/checkout_screen.dart';
import 'screens/home_screen.dart';
import 'screens/list_builder_screen.dart';
import 'screens/login_screen.dart';
import 'screens/register_shop_screen.dart';
import 'screens/rider_screen.dart';
import 'screens/shopkeeper_credit_screen.dart';
import 'screens/shopkeeper_dashboard_screen.dart';
import 'screens/shopkeeper_earnings_screen.dart';
import 'screens/shopkeeper_inventory_screen.dart';
import 'screens/shopkeeper_orders_screen.dart';
import 'screens/shopkeeper_profile_screen.dart';
import 'screens/shopkeeper_reorders_screen.dart';
import 'screens/orders_screen.dart';
import 'screens/offers_screen.dart';
import 'screens/saved_lists_screen.dart';
import 'screens/shop_detail_screen.dart';
import 'screens/shopkeeper_requests_screen.dart';
import 'screens/shopkeeper_stock_screen.dart';
import 'screens/support_screen.dart';
import 'widgets/cart_deals.dart';
import 'widgets/phone_column.dart';

/// The first page for each account type.
String homeForRole(String? role) => switch (role) {
  'shopkeeper' => '/shop/dashboard',
  'rider' => '/rider',
  'admin' => '/admin',
  _ => '/home',
};

/// The account type a page belongs to.
String _roleForLocation(String location) {
  if (location.startsWith('/shop/')) return 'shopkeeper';
  if (location == '/rider') return 'rider';
  if (location == '/admin') return 'admin';
  return 'customer';
}

/// The page on top, including pages opened with push.
String _topLocation(BuildContext context) {
  final matches = GoRouter.of(context).routerDelegate.currentConfiguration;
  return matches.isEmpty ? '/' : matches.last.matchedLocation;
}

/// The phone's back button goes to the first tab before it closes the app.
class _BackToFirstTab extends StatelessWidget {
  const _BackToFirstTab({
    required this.location,
    required this.firstTab,
    required this.child,
  });

  final String location;
  final String firstTab;
  final Widget child;

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: location == firstTab,
    onPopInvokedWithResult: (didPop, result) {
      if (!didPop) context.go(firstTab);
    },
    child: child,
  );
}

final routerProvider = Provider<GoRouter>((ref) {
  final auth = ref.read(authControllerProvider);
  final router = GoRouter(
    initialLocation: '/home',
    refreshListenable: auth,
    redirect: (context, state) {
      if (auth.isLoading) {
        return state.matchedLocation == '/loading' ? null : '/loading';
      }
      final isLogin = state.matchedLocation == '/login';
      final isLoading = state.matchedLocation == '/loading';
      if (!auth.isAuthenticated && !isLogin) return '/login';
      if (auth.isAuthenticated) {
        final role = auth.user?.role ?? 'customer';
        if (isLogin ||
            isLoading ||
            _roleForLocation(state.matchedLocation) != role) {
          return homeForRole(role);
        }
      }
      return null;
    },
    routes: [
      GoRoute(path: '/login', builder: (context, state) => const LoginScreen()),
      GoRoute(
        path: '/loading',
        builder: (context, state) =>
            const Scaffold(body: Center(child: CircularProgressIndicator())),
      ),
      GoRoute(path: '/rider', builder: (context, state) => const RiderScreen()),
      GoRoute(path: '/admin', builder: (context, state) => const AdminScreen()),
      ShellRoute(
        builder: (context, state, child) =>
            CustomerShell(location: _topLocation(context), child: child),
        routes: [
          GoRoute(
            path: '/home',
            builder: (context, state) => const HomeScreen(),
          ),
          GoRoute(
            path: '/offers',
            builder: (context, state) => const OffersScreen(),
          ),
          GoRoute(
            path: '/shops',
            builder: (context, state) => BrowseScreen(
              aisle: state.uri.queryParameters['aisle'],
              category: state.uri.queryParameters['category'],
              query: state.uri.queryParameters['q'],
              showShops: state.uri.queryParameters['view'] == 'shops',
              startSearch: state.uri.queryParameters['search'] == '1',
            ),
          ),
          GoRoute(
            path: '/shops/:shopId',
            builder: (context, state) => ShopDetailScreen(
              shopId: int.parse(state.pathParameters['shopId']!),
            ),
          ),
          GoRoute(
            path: '/cart',
            builder: (context, state) => const CartScreen(),
          ),
          GoRoute(
            path: '/checkout',
            builder: (context, state) => const CheckoutScreen(),
          ),
          GoRoute(
            path: '/orders',
            builder: (context, state) => const OrdersScreen(),
          ),
          GoRoute(
            path: '/orders/:checkoutId',
            builder: (context, state) => OrderDetailScreen(
              checkoutId: int.parse(state.pathParameters['checkoutId']!),
            ),
          ),
          GoRoute(
            path: '/notifications',
            builder: (context, state) => const NotificationsScreen(),
          ),
          GoRoute(
            path: '/lists',
            builder: (context, state) => SavedListsScreen(
              createOnOpen: state.uri.queryParameters['create'] == '1',
            ),
          ),
          GoRoute(
            path: '/lists/:listId',
            builder: (context, state) => SavedListDetailScreen(
              listId: int.parse(state.pathParameters['listId']!),
            ),
          ),
          GoRoute(
            path: '/list-builder',
            builder: (context, state) {
              final extra = state.extra;
              return ListBuilderScreen(
                initialMode: state.uri.queryParameters['mode'],
                initialItems: extra is List<ParsedListItem> ? extra : null,
              );
            },
          ),
          GoRoute(
            path: '/matching',
            builder: (context, state) {
              final extra = state.extra;
              return ShopMatchingScreen(
                items: extra is List<ParsedListItem> ? extra : const [],
              );
            },
          ),
          GoRoute(
            path: '/account',
            builder: (context, state) => const AccountScreen(),
          ),
          GoRoute(
            path: '/register-shop',
            builder: (context, state) => const RegisterShopScreen(),
          ),
          GoRoute(
            path: '/favourites',
            builder: (context, state) => const FavouritesScreen(),
          ),
          GoRoute(
            path: '/addresses',
            builder: (context, state) => const AddressesScreen(),
          ),
          GoRoute(
            path: '/price-requests',
            builder: (context, state) => const PriceRequestsScreen(),
          ),
          GoRoute(
            path: '/referral',
            builder: (context, state) => const ReferralScreen(),
          ),
          GoRoute(
            path: '/support',
            builder: (context, state) => const SupportScreen(),
          ),
        ],
      ),
      ShellRoute(
        builder: (context, state, child) =>
            ShopkeeperShell(location: _topLocation(context), child: child),
        routes: [
          GoRoute(
            path: '/shop/dashboard',
            builder: (context, state) => const ShopkeeperDashboardScreen(),
          ),
          GoRoute(
            path: '/shop/inventory',
            builder: (context, state) => const ShopkeeperInventoryScreen(),
          ),
          GoRoute(
            path: '/shop/orders',
            builder: (context, state) => const ShopkeeperOrdersScreen(),
          ),
          GoRoute(
            path: '/shop/reorders',
            builder: (context, state) => const ShopkeeperReordersScreen(),
          ),
          GoRoute(
            path: '/shop/earnings',
            builder: (context, state) => const ShopkeeperEarningsScreen(),
          ),
          GoRoute(
            path: '/shop/profile',
            builder: (context, state) => const ShopkeeperProfileScreen(),
          ),
          GoRoute(
            path: '/shop/add-stock',
            builder: (context, state) => const ShopkeeperStockScreen(),
          ),
          GoRoute(
            path: '/shop/price-requests',
            builder: (context, state) => const ShopkeeperRequestsScreen(),
          ),
          GoRoute(
            path: '/shop/credit',
            builder: (context, state) => const ShopkeeperCreditScreen(),
          ),
        ],
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

class ShopkeeperShell extends ConsumerWidget {
  const ShopkeeperShell({
    required this.location,
    required this.child,
    super.key,
  });

  final String location;
  final Widget child;

  int get _selectedIndex {
    if (location.startsWith('/shop/inventory') ||
        location.startsWith('/shop/add-stock')) {
      return 1;
    }
    if (location.startsWith('/shop/orders')) return 2;
    if (location.startsWith('/shop/reorders')) return 3;
    if (location.startsWith('/shop/earnings') ||
        location.startsWith('/shop/profile')) {
      return 4;
    }
    return 0;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final useHindi = ref.watch(preferencesProvider).useHindi;
    return Scaffold(
      body: _BackToFirstTab(
        location: location,
        firstTab: '/shop/dashboard',
        child: child,
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        labelBehavior: NavigationDestinationLabelBehavior.onlyShowSelected,
        onDestinationSelected: (index) {
          const routes = [
            '/shop/dashboard',
            '/shop/inventory',
            '/shop/orders',
            '/shop/reorders',
            '/shop/profile',
          ];
          context.go(routes[index]);
        },
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.dashboard_outlined),
            selectedIcon: const Icon(Icons.dashboard_rounded),
            label: localizedText('Today', 'आज', useHindi: useHindi),
          ),
          NavigationDestination(
            icon: const Icon(Icons.inventory_2_outlined),
            selectedIcon: const Icon(Icons.inventory_2_rounded),
            label: localizedText('Stock', 'स्टॉक', useHindi: useHindi),
          ),
          NavigationDestination(
            icon: const Icon(Icons.receipt_long_outlined),
            selectedIcon: const Icon(Icons.receipt_long_rounded),
            label: localizedText('Orders', 'ऑर्डर', useHindi: useHindi),
          ),
          NavigationDestination(
            icon: const Icon(Icons.local_shipping_outlined),
            selectedIcon: const Icon(Icons.local_shipping_rounded),
            label: localizedText('Restock', 'मँगाएँ', useHindi: useHindi),
          ),
          NavigationDestination(
            icon: const Icon(Icons.storefront_outlined),
            selectedIcon: const Icon(Icons.storefront_rounded),
            label: localizedText('More', 'और', useHindi: useHindi),
          ),
        ],
      ),
    );
  }
}

class CustomerShell extends ConsumerWidget {
  const CustomerShell({required this.location, required this.child, super.key});

  final String location;
  final Widget child;

  int get _selectedIndex {
    if (location.startsWith('/shops')) return 1;
    if (location.startsWith('/cart') || location.startsWith('/checkout')) {
      return 3;
    }
    if (location.startsWith('/lists')) return 2;
    if (location.startsWith('/account') ||
        location.startsWith('/register-shop') ||
        location.startsWith('/orders') ||
        location.startsWith('/notifications') ||
        const {
          '/favourites',
          '/addresses',
          '/price-requests',
          '/referral',
          '/support',
        }.contains(location)) {
      return 4;
    }
    return 0;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final useHindi = ref.watch(preferencesProvider).useHindi;
    final cart = ref.watch(cartProvider);
    final cartCount = cart.valueOrNull?.itemCount ?? 0;
    return Scaffold(
      body: _BackToFirstTab(
        location: location,
        firstTab: '/home',
        child: child,
      ),
      bottomNavigationBar:
          location.startsWith('/list-builder') ||
              location.startsWith('/matching')
          ? null
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (location == '/home' ||
                    location == '/offers' ||
                    location.startsWith('/shops'))
                  cart.whenOrNull(
                        data: (value) => value.itemCount == 0
                            ? null
                            : _MiniCartBar(
                                gain: dealGain(
                                  ref.watch(cartDealsProvider).valueOrNull ??
                                      CartDeals.none,
                                  ref.tr,
                                ),
                                itemCount: value.itemCount,
                                subtotalPaise: value.subtotalPaise,
                                useHindi: useHindi,
                                onTap: () => context.go('/cart'),
                              ),
                      ) ??
                      const SizedBox.shrink(),
                NavigationBar(
                  selectedIndex: _selectedIndex,
                  labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
                  onDestinationSelected: (index) {
                    const routes = [
                      '/home',
                      '/shops',
                      '/lists',
                      '/cart',
                      '/account',
                    ];
                    context.go(routes[index]);
                  },
                  destinations: [
                    NavigationDestination(
                      icon: Icon(Icons.home_outlined),
                      selectedIcon: Icon(Icons.home),
                      label: localizedText('Home', 'घर', useHindi: useHindi),
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.grid_view_outlined),
                      selectedIcon: Icon(Icons.grid_view_rounded),
                      label: localizedText(
                        'Explore',
                        'सब देखें',
                        useHindi: useHindi,
                      ),
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.list_alt_outlined),
                      label: localizedText(
                        'My Lists',
                        'मेरी लिस्ट',
                        useHindi: useHindi,
                      ),
                    ),
                    NavigationDestination(
                      icon: _CartIcon(
                        count: cartCount,
                        icon: Icons.shopping_cart_outlined,
                      ),
                      selectedIcon: _CartIcon(
                        count: cartCount,
                        icon: Icons.shopping_cart_rounded,
                      ),
                      label: localizedText('Cart', 'कार्ट', useHindi: useHindi),
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.person_outline),
                      selectedIcon: Icon(Icons.person),
                      label: localizedText(
                        'Profile',
                        'प्रोफ़ाइल',
                        useHindi: useHindi,
                      ),
                    ),
                  ],
                ),
              ],
            ),
    );
  }
}

class _CartIcon extends StatelessWidget {
  const _CartIcon({required this.count, required this.icon});

  final int count;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Badge(
    isLabelVisible: count > 0,
    backgroundColor: Brand.red,
    textColor: Colors.white,
    label: Text('$count'),
    child: Icon(icon),
  );
}

class _MiniCartBar extends StatelessWidget {
  const _MiniCartBar({
    required this.gain,
    required this.itemCount,
    required this.subtotalPaise,
    required this.useHindi,
    required this.onTap,
  });

  /// What the best deal would give, or null when the cart already has it.
  final String? gain;
  final int itemCount;
  final int subtotalPaise;
  final bool useHindi;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
      child: Material(
        color: colors.primary,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (gain case final gain?)
                Ink(
                  width: double.infinity,
                  color: colors.secondaryContainer,
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                  child: Row(
                    children: [
                      Icon(
                        Icons.workspace_premium_rounded,
                        size: 20,
                        color: colors.onSecondaryContainer,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          gain,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(color: colors.onSecondaryContainer),
                        ),
                      ),
                    ],
                  ),
                ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    Icon(Icons.shopping_cart_rounded, color: colors.onPrimary),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '$itemCount ${localizedText(itemCount == 1 ? 'item' : 'items', 'सामान', useHindi: useHindi)}  ·  ${formatRupees(subtotalPaise)}',
                          maxLines: 1,
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(
                                color: colors.onPrimary,
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      localizedText(
                        'View cart',
                        'कार्ट देखें',
                        useHindi: useHindi,
                      ),
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: colors.onPrimary,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(Icons.arrow_forward, color: colors.onPrimary),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class MarketplaceApp extends ConsumerWidget {
  const MarketplaceApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final preferences = ref.watch(preferencesProvider);
    final router = ref.watch(routerProvider);
    return MaterialApp.router(
      title: 'MarketPlace',
      debugShowCheckedModeBanner: false,
      theme: brandTheme(Brightness.light),
      darkTheme: brandTheme(Brightness.dark),
      themeMode: preferences.themeMode,
      routerConfig: router,
      builder: (context, child) {
        final media = MediaQuery.of(context);
        final page = child ?? const SizedBox.shrink();
        return MediaQuery(
          data: media.copyWith(
            textScaler: TextScaler.linear(preferences.largeText ? 1.18 : 1),
          ),
          child: kIsWeb ? PhoneColumn(child: page) : page,
        );
      },
    );
  }
}
