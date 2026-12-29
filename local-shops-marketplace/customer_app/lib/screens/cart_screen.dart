import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/api_client.dart';
import '../core/models.dart';
import '../core/providers.dart';
import '../core/texts.dart';
import '../widgets/budget.dart';
import '../widgets/cart_deals.dart';
import '../widgets/common.dart';
import '../widgets/product_card.dart';
import '../widgets/quantity_stepper.dart';

class CartScreen extends ConsumerWidget {
  const CartScreen({super.key});

  Future<void> _clearCart(
    BuildContext context,
    WidgetRef ref,
    bool useHindi,
  ) async {
    final clear = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          localizedText(
            'Clear your cart?',
            'कार्ट खाली करें?',
            useHindi: useHindi,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(
              localizedText('Keep items', 'सामान रहने दें', useHindi: useHindi),
            ),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              localizedText(
                'Clear cart',
                'कार्ट खाली करें',
                useHindi: useHindi,
              ),
            ),
          ),
        ],
      ),
    );
    if (clear != true) return;
    try {
      await ref.read(apiClientProvider).delete('/cart');
      ref.invalidate(cartProvider);
    } on ApiException catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final useHindi = ref.watch(preferencesProvider).useHindi;
    final cart = ref.watch(cartProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          localizedText('Your cart', 'आपका कार्ट', useHindi: useHindi),
        ),
        actions: [
          cart.whenOrNull(
                data: (value) => value.items.isEmpty
                    ? null
                    : IconButton(
                        tooltip: localizedText(
                          'Clear cart',
                          'कार्ट खाली करें',
                          useHindi: useHindi,
                        ),
                        onPressed: () => _clearCart(context, ref, useHindi),
                        icon: const Icon(Icons.delete_sweep_outlined),
                      ),
              ) ??
              const SizedBox.shrink(),
        ],
      ),
      body: cart.when(
        loading: () => const LoadingPanel(),
        error: (error, stack) => ErrorPanel(
          message: '$error',
          onRetry: () => ref.invalidate(cartProvider),
        ),
        data: (value) {
          if (value.items.isEmpty) {
            return EmptyPanel(
              title: localizedText(
                'Your cart is empty',
                'आपका कार्ट खाली है',
                useHindi: useHindi,
              ),
              message: localizedText(
                'Choose a nearby shop and add what you need.',
                'पास की दुकान से अपना सामान जोड़ें।',
                useHindi: useHindi,
              ),
              icon: Icons.shopping_bag_outlined,
            );
          }
          return Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
                  children: [
                    CartDealsCard(cart: value),
                    const SizedBox(height: 14),
                    for (final lines in value.byShop.values) ...[
                      _ShopLines(lines: lines),
                      const SizedBox(height: 12),
                    ],
                    _Bill(cart: value),
                    BudgetNotice(
                      totalPaise: value.subtotalPaise + value.deliveryPaise,
                    ),
                    TextButton.icon(
                      onPressed: () => context.go('/shops'),
                      icon: const Icon(Icons.add_rounded),
                      label: Text(
                        localizedText(
                          'Add more items',
                          'और सामान जोड़ें',
                          useHindi: useHindi,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surface,
                  border: Border(
                    top: BorderSide(
                      color: Theme.of(context).colorScheme.outlineVariant,
                    ),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(54),
                    ),
                    onPressed: value.items.any((item) => !item.isAvailable)
                        ? null
                        : () => context.push('/checkout'),
                    child: FittedBox(
                      child: Text(
                        '${localizedText('Order now', 'ऑर्डर करें', useHindi: useHindi)}'
                        ' · ${formatRupees(value.subtotalPaise + value.deliveryPaise)}',
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// The items bought from one shop.
class _ShopLines extends ConsumerWidget {
  const _ShopLines({required this.lines});

  final List<CartLine> lines;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tr = ref.tr;
    final text = Theme.of(context).textTheme;
    final colors = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.storefront_rounded, size: 20, color: colors.primary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    lines.first.shopName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.titleSmall,
                  ),
                ),
              ],
            ),
            for (final line in lines)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  children: [
                    ProductPicture(
                      name: line.productName,
                      imageUrl: line.imageUrl,
                      size: MediaQuery.sizeOf(context).width < 360 ? 40 : 54,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${brandLabel(line.brand, tr)} ${line.productName}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: text.labelLarge?.copyWith(height: 1.25),
                          ),
                          Text(
                            line.packSize.isEmpty
                                ? '1 ${line.unit}'
                                : line.packSize,
                            style: text.bodySmall,
                          ),
                          if (!line.isAvailable)
                            Text(
                              tr(
                                'Only ${line.availableQuantity} left. Lower the quantity.',
                                'सिर्फ़ ${line.availableQuantity} बचे हैं। मात्रा घटाएँ।',
                              ),
                              style: text.labelSmall?.copyWith(
                                color: colors.error,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        QuantityStepper(
                          productId: line.productId,
                          productName: '${line.brand} ${line.productName}',
                          stock: line.availableQuantity,
                        ),
                        Text(
                          formatRupees(line.lineTotalPaise),
                          style: text.labelLarge,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Bill extends ConsumerWidget {
  const _Bill({required this.cart});

  final ShoppingCart cart;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tr = ref.tr;
    final text = Theme.of(context).textTheme;
    final shops = cart.byShop.length;
    Widget row(String label, int paise, {TextStyle? style}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(child: Text(label, style: style)),
          Text(formatRupees(paise), style: style),
        ],
      ),
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            row(tr('Items', 'सामान'), cart.subtotalPaise),
            row(
              shops == 1
                  ? tr('Delivery', 'डिलीवरी')
                  : tr(
                      'Delivery from $shops shops',
                      '$shops दुकानों से डिलीवरी',
                    ),
              cart.deliveryPaise,
            ),
            const Divider(),
            row(
              tr('You pay', 'आप देंगे'),
              cart.subtotalPaise + cart.deliveryPaise,
              style: text.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              tr(
                'We check price and stock again before ordering.',
                'ऑर्डर से पहले दाम और स्टॉक फिर जाँचेंगे।',
              ),
              style: text.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
