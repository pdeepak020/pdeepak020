import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'core/models.dart';
import 'core/providers.dart';
import 'core/texts.dart';
import 'screens/account_screen.dart';
import 'screens/browse_screen.dart';
import 'screens/cart_screen.dart';
import 'screens/checkout_screen.dart';
import 'screens/home_screen.dart';
import 'screens/list_builder_screen.dart';
import 'screens/login_screen.dart';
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
      final isShopkeeper = auth.user?.role == 'shopkeeper';
      final isShopkeeperRoute = state.matchedLocation.startsWith('/shop/');
      if (!auth.isAuthenticated && !isLogin) return '/login';
      if (auth.isAuthenticated && (isLogin || isLoading)) {
        return isShopkeeper ? '/shop/dashboard' : '/home';
      }
      if (auth.isAuthenticated && isShopkeeper && !isShopkeeperRoute) {
        return '/shop/dashboard';
      }
      if (auth.isAuthenticated && !isShopkeeper && isShopkeeperRoute) {
        return '/home';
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
      ShellRoute(
        builder: (context, state, child) =>
            CustomerShell(location: state.uri.path, child: child),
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
              category: state.uri.queryParameters['category'],
              query: state.uri.queryParameters['q'],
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
        ],
      ),
      ShellRoute(
        builder: (context, state, child) =>
            ShopkeeperShell(location: state.uri.path, child: child),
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
    if (location.startsWith('/shop/inventory')) return 1;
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
      body: child,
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
      return 2;
    }
    if (location.startsWith('/lists')) return 3;
    if (location.startsWith('/account') ||
        location.startsWith('/orders') ||
        location.startsWith('/notifications')) {
      return 4;
    }
    return 0;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final useHindi = ref.watch(preferencesProvider).useHindi;
    final cart = ref.watch(cartProvider);
    return Scaffold(
      body: child,
      bottomNavigationBar:
          location.startsWith('/list-builder') ||
              location.startsWith('/matching')
          ? null
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!location.startsWith('/cart') &&
                    !location.startsWith('/checkout'))
                  cart.whenOrNull(
                        data: (value) => value.itemCount == 0
                            ? null
                            : _MiniCartBar(
                                itemCount: value.itemCount,
                                subtotalPaise: value.subtotalPaise,
                                useHindi: useHindi,
                                onTap: () => context.go('/cart'),
                              ),
                      ) ??
                      const SizedBox.shrink(),
                NavigationBar(
                  selectedIndex: _selectedIndex,
                  labelBehavior:
                      NavigationDestinationLabelBehavior.onlyShowSelected,
                  onDestinationSelected: (index) {
                    const routes = [
                      '/home',
                      '/shops',
                      '/cart',
                      '/lists',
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
                      icon: Icon(Icons.storefront_outlined),
                      selectedIcon: Icon(Icons.storefront),
                      label: localizedText(
                        'Shops',
                        'दुकान',
                        useHindi: useHindi,
                      ),
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.shopping_bag_outlined),
                      selectedIcon: Icon(Icons.shopping_bag),
                      label: localizedText('Cart', 'कार्ट', useHindi: useHindi),
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.list_alt_outlined),
                      label: localizedText(
                        'Lists',
                        'लिस्ट',
                        useHindi: useHindi,
                      ),
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.person_outline),
                      selectedIcon: Icon(Icons.person),
                      label: localizedText(
                        'Account',
                        'खाता',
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

class _MiniCartBar extends StatelessWidget {
  const _MiniCartBar({
    required this.itemCount,
    required this.subtotalPaise,
    required this.useHindi,
    required this.onTap,
  });

  final int itemCount;
  final int subtotalPaise;
  final bool useHindi;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Material(
        color: colors.primary,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                Icon(Icons.shopping_bag_outlined, color: colors.onPrimary),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    '${localizedText('View cart', 'कार्ट देखें', useHindi: useHindi)}  ·  $itemCount ${localizedText('items', 'सामान', useHindi: useHindi)}',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: colors.onPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  formatRupees(subtotalPaise),
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: colors.onPrimary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(width: 8),
                Icon(Icons.arrow_forward, color: colors.onPrimary),
              ],
            ),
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
    const seedColor = Color(0xFF176B45);
    ThemeData theme(Brightness brightness) => ThemeData(
      useMaterial3: true,
      colorScheme:
          ColorScheme.fromSeed(
            seedColor: seedColor,
            brightness: brightness,
          ).copyWith(
            secondary: const Color(0xFFF2C94C),
            tertiary: const Color(0xFFE88D45),
            secondaryContainer: brightness == Brightness.light
                ? const Color(0xFFFFF1B8)
                : const Color(0xFF4A3A0A),
            onSecondaryContainer: brightness == Brightness.light
                ? const Color(0xFF493A00)
                : const Color(0xFFFFE9A0),
            tertiaryContainer: brightness == Brightness.light
                ? const Color(0xFFFFE2CC)
                : const Color(0xFF55321C),
            onTertiaryContainer: brightness == Brightness.light
                ? const Color(0xFF6A3200)
                : const Color(0xFFFFD8B8),
          ),
      scaffoldBackgroundColor: brightness == Brightness.light
          ? const Color(0xFFF6F7F2)
          : const Color(0xFF101712),
      appBarTheme: AppBarTheme(
        centerTitle: false,
        scrolledUnderElevation: 0,
        backgroundColor: brightness == Brightness.light
            ? const Color(0xFFF6F7F2)
            : const Color(0xFF101712),
        surfaceTintColor: Colors.transparent,
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 76,
        backgroundColor: brightness == Brightness.light
            ? const Color(0xFFFFFFFF)
            : const Color(0xFF171F1A),
        indicatorColor: ColorScheme.fromSeed(
          seedColor: seedColor,
          brightness: brightness,
        ).primaryContainer,
        labelTextStyle: WidgetStatePropertyAll(
          TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: brightness == Brightness.light
                ? const Color(0xFF33413A)
                : const Color(0xFFE2E9E3),
          ),
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        margin: EdgeInsets.zero,
        color: brightness == Brightness.light
            ? const Color(0xFFFFFFFF)
            : const Color(0xFF171F1A),
        surfaceTintColor: Colors.transparent,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: brightness == Brightness.light
            ? const Color(0xFFFFFFFF)
            : const Color(0xFF171F1A),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(
            color: brightness == Brightness.light
                ? const Color(0xFFE2E8E2)
                : const Color(0xFF344039),
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(
            color: ColorScheme.fromSeed(
              seedColor: seedColor,
              brightness: brightness,
            ).primary,
            width: 1.5,
          ),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: 16,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );

    return MaterialApp.router(
      title: 'Local Shops Marketplace',
      debugShowCheckedModeBanner: false,
      theme: theme(Brightness.light),
      darkTheme: theme(Brightness.dark),
      themeMode: preferences.themeMode,
      routerConfig: router,
      builder: (context, child) {
        final media = MediaQuery.of(context);
        return MediaQuery(
          data: media.copyWith(
            textScaler: TextScaler.linear(preferences.largeText ? 1.18 : 1),
          ),
          child: child ?? const SizedBox.shrink(),
        );
      },
    );
  }
}
