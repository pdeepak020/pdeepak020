import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/api_client.dart';
import '../core/models.dart';
import '../core/providers.dart';
import '../core/texts.dart';
import '../widgets/common.dart';

class CartScreen extends ConsumerWidget {
  const CartScreen({super.key});

  Future<void> _changeQuantity(
    BuildContext context,
    WidgetRef ref,
    CartLine item,
    int quantity,
  ) async {
    try {
      if (quantity < 1) {
        await ref
            .read(apiClientProvider)
            .delete('/cart/items/${item.productId}');
      } else {
        await ref
            .read(apiClientProvider)
            .patch(
              '/cart/items/${item.productId}',
              body: {'quantity': quantity},
            );
      }
      ref.invalidate(cartProvider);
    } on ApiException catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
      ref.invalidate(cartProvider);
    }
  }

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
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
                  itemCount: value.items.length,
                  separatorBuilder: (context, index) =>
                      const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final item = value.items[index];
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                ProductIcon(name: item.productName, size: 52),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        item.productName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium
                                            ?.copyWith(
                                              fontWeight: FontWeight.w800,
                                            ),
                                      ),
                                      Text(
                                        '${item.shopName} · ${item.brand}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall,
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  tooltip: localizedText(
                                    'Remove item',
                                    'सामान हटाएँ',
                                    useHindi: useHindi,
                                  ),
                                  onPressed: () =>
                                      _changeQuantity(context, ref, item, 0),
                                  icon: const Icon(Icons.close),
                                ),
                              ],
                            ),
                            if (!item.isAvailable)
                              Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(
                                  localizedText(
                                    'Stock changed — please remove or adjust this item.',
                                    'स्टॉक बदल गया — सामान हटाएँ या मात्रा घटाएँ।',
                                    useHindi: useHindi,
                                  ),
                                  style: TextStyle(
                                    color: Theme.of(context).colorScheme.error,
                                  ),
                                ),
                              ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '${formatRupees(item.unitPricePaise)} / ${item.unit}',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium,
                                  ),
                                ),
                                Container(
                                  decoration: BoxDecoration(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .surfaceContainerLow,
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        visualDensity: VisualDensity.compact,
                                        tooltip: localizedText(
                                          'Decrease quantity',
                                          'मात्रा घटाएँ',
                                          useHindi: useHindi,
                                        ),
                                        onPressed: () => _changeQuantity(
                                          context,
                                          ref,
                                          item,
                                          item.quantity - 1,
                                        ),
                                        icon: const Icon(Icons.remove_rounded),
                                      ),
                                      Text(
                                        '${item.quantity}',
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium
                                            ?.copyWith(
                                              fontWeight: FontWeight.w800,
                                            ),
                                      ),
                                      IconButton(
                                        visualDensity: VisualDensity.compact,
                                        tooltip: localizedText(
                                          'Increase quantity',
                                          'मात्रा बढ़ाएँ',
                                          useHindi: useHindi,
                                        ),
                                        onPressed:
                                            item.quantity >=
                                                item.availableQuantity
                                            ? null
                                            : () => _changeQuantity(
                                                context,
                                                ref,
                                                item,
                                                item.quantity + 1,
                                              ),
                                        icon: const Icon(Icons.add_rounded),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            Align(
                              alignment: Alignment.centerRight,
                              child: Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(
                                  '${localizedText('Item total', 'कुल', useHindi: useHindi)}: ${formatRupees(item.lineTotalPaise)}',
                                  style: Theme.of(context).textTheme.titleSmall
                                      ?.copyWith(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .primary,
                                        fontWeight: FontWeight.w800,
                                      ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              SafeArea(
                top: false,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surface,
                    border: Border(
                      top: BorderSide(
                        color: Theme.of(context).colorScheme.outlineVariant,
                      ),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              localizedText(
                                'Items subtotal',
                                'सामान का कुल',
                                useHindi: useHindi,
                              ),
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ),
                          Text(
                            formatRupees(value.subtotalPaise),
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        localizedText(
                          'Stock and final prices are checked again before your order is sent.',
                          'ऑर्डर भेजने से पहले स्टॉक और दाम दोबारा जाँचे जाएँगे।',
                          useHindi: useHindi,
                        ),
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 10),
                      FilledButton.icon(
                        onPressed: value.items.any((item) => !item.isAvailable)
                            ? null
                            : () => context.go('/checkout'),
                        icon: const Icon(Icons.arrow_forward_rounded),
                        label: Text(
                          localizedText(
                            'Continue to checkout',
                            'ऑर्डर आगे बढ़ाएँ',
                            useHindi: useHindi,
                          ),
                        ),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => context.go('/shops'),
                        icon: const Icon(Icons.storefront_outlined),
                        label: Text(
                          localizedText(
                            'Keep shopping',
                            'खरीदारी जारी रखें',
                            useHindi: useHindi,
                          ),
                        ),
                      ),
                    ],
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
