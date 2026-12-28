import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/providers.dart';
import '../core/texts.dart';
import '../widgets/common.dart';

class ShopDetailScreen extends ConsumerWidget {
  const ShopDetailScreen({required this.shopId, super.key});

  final int shopId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final useHindi = ref.watch(preferencesProvider).useHindi;
    final shop = ref.watch(shopProvider(shopId));
    final products = ref.watch(productsForShopProvider(shopId));
    return Scaffold(
      appBar: AppBar(
        title: shop.when(
          data: (value) =>
              Text(value.name, maxLines: 1, overflow: TextOverflow.ellipsis),
          loading: () =>
              Text(localizedText('Shop', 'दुकान', useHindi: useHindi)),
          error: (error, stack) =>
              Text(localizedText('Shop', 'दुकान', useHindi: useHindi)),
        ),
        actions: [
          IconButton(
            tooltip: localizedText(
              'View cart',
              'कार्ट देखें',
              useHindi: useHindi,
            ),
            onPressed: () => context.go('/cart'),
            icon: const Icon(Icons.shopping_bag_outlined),
          ),
        ],
      ),
      body: shop.when(
        loading: () => const LoadingPanel(),
        error: (error, stack) => ErrorPanel(
          message: '$error',
          onRetry: () => ref.invalidate(shopProvider(shopId)),
        ),
        data: (value) => ListView(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        CategoryIcon(category: value.category, size: 68),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                value.name,
                                style: Theme.of(context).textTheme.titleLarge
                                    ?.copyWith(fontWeight: FontWeight.w800),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                categoryLabelFor(
                                  value.category,
                                  useHindi: useHindi,
                                ),
                                style: Theme.of(context).textTheme.labelLarge
                                    ?.copyWith(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .primary,
                                      fontWeight: FontWeight.w700,
                                    ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(value.description),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        InfoPill(
                          icon: Icons.star_rounded,
                          label: value.rating.toStringAsFixed(1),
                        ),
                        InfoPill(
                          icon: Icons.near_me_outlined,
                          label: '${value.distanceKm.toStringAsFixed(1)} km',
                        ),
                        InfoPill(
                          icon: Icons.schedule_rounded,
                          label: '${value.openingTime}–${value.closingTime}',
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.location_on_outlined,
                          size: 18,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        const SizedBox(width: 6),
                        Expanded(child: Text(value.address)),
                      ],
                    ),
                    if (value.isSample) ...[
                      const SizedBox(height: 8),
                      SampleBadge(),
                    ],
                  ],
                ),
              ),
            ),
            SectionHeading(
              title: localizedText(
                'Available products',
                'मिलने वाला सामान',
                useHindi: useHindi,
              ),
            ),
            products.when(
              loading: () => const LoadingPanel(),
              error: (error, stack) => ErrorPanel(
                message: '$error',
                onRetry: () => ref.invalidate(productsForShopProvider(shopId)),
              ),
              data: (items) => items.isEmpty
                  ? EmptyPanel(
                      title: localizedText(
                        'No items available',
                        'अभी सामान नहीं है',
                        useHindi: useHindi,
                      ),
                      message: localizedText(
                        'Please check back later.',
                        'थोड़ी देर बाद फिर देखें।',
                        useHindi: useHindi,
                      ),
                    )
                  : Column(
                      children: items
                          .map(
                            (product) => Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: ProductTile(product: product),
                            ),
                          )
                          .toList(),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
