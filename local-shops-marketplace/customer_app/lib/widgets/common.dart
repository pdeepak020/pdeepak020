import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/api_client.dart';
import '../core/models.dart';
import '../core/providers.dart';
import '../core/texts.dart';

IconData categoryIconFor(String category) {
  final value = category.toLowerCase();
  if (value.contains('kirana') || value.contains('grocery')) {
    return Icons.shopping_basket_rounded;
  }
  if (value.contains('hardware')) return Icons.handyman_rounded;
  if (value.contains('pooja')) return Icons.local_florist_rounded;
  if (value.contains('wholesale')) return Icons.warehouse_rounded;
  if (value.contains('nursery')) return Icons.yard_rounded;
  if (value.contains('medical')) return Icons.medical_services_rounded;
  if (value.contains('stationery') || value.contains('electrical')) {
    return Icons.edit_note_rounded;
  }
  if (value.contains('bakery')) return Icons.bakery_dining_rounded;
  return Icons.storefront_rounded;
}

String categoryLabelFor(String category, {required bool useHindi}) {
  final value = category.toLowerCase();
  if (value.contains('kirana') || value.contains('grocery')) {
    return localizedText('Grocery', 'किराना', useHindi: useHindi);
  }
  if (value.contains('hardware')) {
    return localizedText('Hardware', 'हार्डवेयर', useHindi: useHindi);
  }
  if (value.contains('pooja')) {
    return localizedText('Pooja', 'पूजा', useHindi: useHindi);
  }
  if (value.contains('wholesale')) {
    return localizedText('Wholesale', 'थोक', useHindi: useHindi);
  }
  if (value.contains('nursery')) {
    return localizedText('Plants', 'नर्सरी', useHindi: useHindi);
  }
  if (value.contains('medical')) {
    return localizedText('Medical', 'दवा', useHindi: useHindi);
  }
  if (value.contains('stationery') || value.contains('electrical')) {
    return localizedText(
      'Stationery / Electrical',
      'स्टेशनरी / इलेक्ट्रिकल',
      useHindi: useHindi,
    );
  }
  if (value.contains('bakery')) {
    return localizedText('Bakery', 'बेकरी', useHindi: useHindi);
  }
  return category.replaceAll('_', ' ');
}

IconData productIconFor(String name) {
  final value = name.toLowerCase();
  if (value.contains('oil')) return Icons.water_drop_outlined;
  if (value.contains('rice') ||
      value.contains('atta') ||
      value.contains('flour')) {
    return Icons.grain_rounded;
  }
  if (value.contains('tea') || value.contains('coffee')) {
    return Icons.local_cafe_rounded;
  }
  if (value.contains('medicine') || value.contains('tablet')) {
    return Icons.medication_rounded;
  }
  if (value.contains('plant') || value.contains('flower')) {
    return Icons.yard_rounded;
  }
  if (value.contains('bread') || value.contains('cake')) {
    return Icons.bakery_dining_rounded;
  }
  if (value.contains('pooja') || value.contains('incense')) {
    return Icons.local_florist_rounded;
  }
  if (value.contains('tool') || value.contains('drill')) {
    return Icons.handyman_rounded;
  }
  return Icons.shopping_bag_rounded;
}

IconData savedListIconFor(String name) {
  final value = name.toLowerCase();
  if (value.contains('pooja') || value.contains('पूजा')) {
    return Icons.local_florist_rounded;
  }
  if (value.contains('hardware') || value.contains('औज़ार')) {
    return Icons.handyman_rounded;
  }
  if (value.contains('ration') || value.contains('राशन')) {
    return Icons.shopping_basket_rounded;
  }
  return Icons.checklist_rounded;
}

class CategoryIcon extends StatelessWidget {
  const CategoryIcon({required this.category, this.size = 58, super.key});

  final String category;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final value = category.toLowerCase();
    final background = value.contains('hardware')
        ? colors.tertiaryContainer
        : value.contains('medical') || value.contains('nursery')
        ? colors.secondaryContainer
        : colors.primaryContainer;
    final foreground = value.contains('hardware')
        ? colors.onTertiaryContainer
        : value.contains('medical') || value.contains('nursery')
        ? colors.onSecondaryContainer
        : colors.onPrimaryContainer;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(size * 0.32),
      ),
      child: Icon(
        categoryIconFor(category),
        size: size * 0.5,
        color: foreground,
      ),
    );
  }
}

class ProductIcon extends StatelessWidget {
  const ProductIcon({required this.name, this.size = 56, super.key});

  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: colors.secondaryContainer,
        borderRadius: BorderRadius.circular(size * 0.28),
      ),
      child: Icon(
        productIconFor(name),
        size: size * 0.48,
        color: colors.onSecondaryContainer,
      ),
    );
  }
}

class InfoPill extends StatelessWidget {
  const InfoPill({required this.icon, required this.label, super.key});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: colors.primary),
          const SizedBox(width: 4),
          Text(label, style: Theme.of(context).textTheme.labelSmall),
        ],
      ),
    );
  }
}

class ErrorPanel extends StatelessWidget {
  const ErrorPanel({required this.message, required this.onRetry, super.key});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final useHindi = ProviderScope.containerOf(context)
        .read(preferencesProvider)
        .useHindi;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.cloud_off_rounded,
              size: 48,
              color: Theme.of(context).colorScheme.error,
            ),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: Text(
                localizedText(
                  'Try again',
                  'फिर कोशिश करें',
                  useHindi: useHindi,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class LoadingPanel extends StatelessWidget {
  const LoadingPanel({super.key});

  @override
  Widget build(BuildContext context) => const Center(
    child: Padding(
      padding: EdgeInsets.all(32),
      child: CircularProgressIndicator(),
    ),
  );
}

class EmptyPanel extends StatelessWidget {
  const EmptyPanel({
    required this.title,
    required this.message,
    this.icon = Icons.inbox_outlined,
    super.key,
  });

  final String title;
  final String message;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 54, color: Theme.of(context).colorScheme.primary),
          const SizedBox(height: 12),
          Text(
            title,
            style: Theme.of(context).textTheme.titleLarge,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(message, textAlign: TextAlign.center),
        ],
      ),
    ),
  );
}

class SampleBadge extends ConsumerWidget {
  const SampleBadge({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final useHindi = ref.watch(preferencesProvider).useHindi;
    return Chip(
      avatar: const Icon(Icons.info_outline, size: 18),
      label: Text(localizedText('Sample', 'नमूना', useHindi: useHindi)),
      visualDensity: VisualDensity.compact,
      side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
    );
  }
}

class ShopCard extends StatelessWidget {
  const ShopCard({required this.shop, required this.onTap, super.key});

  final Shop shop;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final useHindi = ProviderScope.containerOf(context)
        .read(preferencesProvider)
        .useHindi;
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              CategoryIcon(category: shop.category, size: 64),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      shop.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      shop.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        InfoPill(
                          icon: Icons.star_rounded,
                          label: shop.rating.toStringAsFixed(1),
                        ),
                        InfoPill(
                          icon: Icons.near_me_outlined,
                          label: '${shop.distanceKm.toStringAsFixed(1)} km',
                        ),
                        InfoPill(
                          icon: Icons.schedule_rounded,
                          label: '${shop.openingTime}–${shop.closingTime}',
                        ),
                      ],
                    ),
                    if (shop.isSample) ...[
                      const SizedBox(height: 6),
                      Text(
                        localizedText(
                          'Sample shop',
                          'नमूना दुकान',
                          useHindi: useHindi,
                        ),
                        style: Theme.of(context).textTheme.labelSmall
                            ?.copyWith(color: colorScheme.primary),
                      ),
                    ],
                  ],
                ),
              ),
              const Icon(Icons.chevron_right),
            ],
          ),
        ),
      ),
    );
  }
}

class ProductTile extends ConsumerStatefulWidget {
  const ProductTile({required this.product, super.key});

  final Product product;

  @override
  ConsumerState<ProductTile> createState() => _ProductTileState();
}

class _ProductTileState extends ConsumerState<ProductTile> {
  bool _adding = false;

  Future<void> _add() async {
    setState(() => _adding = true);
    try {
      await ref
          .read(apiClientProvider)
          .post(
            '/cart/items',
            body: {'product_id': widget.product.id, 'quantity': 1},
          );
      ref.invalidate(cartProvider);
      if (mounted) {
        final useHindi = ref.read(preferencesProvider).useHindi;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              localizedText(
                'Added to your cart',
                'कार्ट में जोड़ दिया',
                useHindi: useHindi,
              ),
            ),
          ),
        );
      }
    } on ApiException catch (exception) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(exception.message)));
      }
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final product = widget.product;
    final useHindi = ref.watch(preferencesProvider).useHindi;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
        child: Row(
          children: [
            ProductPhoto(
              imageUrl: product.imageUrl,
              width: 68,
              height: 68,
              fallbackIcon: productIconFor(product.name),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    product.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  Text(
                    product.brand,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 4),
                  InfoPill(
                    icon: product.stockQuantity > 0 && product.isAvailable
                        ? Icons.inventory_2_outlined
                        : Icons.remove_shopping_cart_outlined,
                    label: product.stockQuantity > 0 && product.isAvailable
                        ? localizedText(
                            '${product.stockQuantity} in stock',
                            '${product.stockQuantity} उपलब्ध',
                            useHindi: useHindi,
                          )
                        : localizedText(
                            'Out of stock',
                            'स्टॉक ख़त्म',
                            useHindi: useHindi,
                          ),
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    children: [
                      Text(
                        '${formatRupees(product.pricePaise)} / ${product.unit}',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(
                              color: Theme.of(context).colorScheme.primary,
                              fontWeight: FontWeight.w800,
                            ),
                      ),
                      if (product.mrpPaise > product.pricePaise)
                        Text(
                          formatRupees(product.mrpPaise),
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                decoration: TextDecoration.lineThrough,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                        ),
                    ],
                  ),
                  if (product.isSample)
                    Text(
                      localizedText(
                        'Sample item',
                        'नमूना सामान',
                        useHindi: useHindi,
                      ),
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            FilledButton.icon(
              onPressed: _adding || product.stockQuantity < 1 ? null : _add,
              icon: const Icon(Icons.add, size: 18),
              label: _adding
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(localizedText('Add', 'जोड़ें', useHindi: useHindi)),
            ),
          ],
        ),
      ),
    );
  }
}

class ProductOfferCard extends StatelessWidget {
  const ProductOfferCard({
    required this.offer,
    required this.useHindi,
    required this.onTap,
    super.key,
  });

  final ProductOffer offer;
  final bool useHindi;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final product = offer.product;
    final colors = Theme.of(context).colorScheme;
    return SizedBox(
      width: 208,
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                children: [
                  ProductPhoto(
                    imageUrl: product.imageUrl,
                    width: 208,
                    height: 112,
                    borderRadius: BorderRadius.zero,
                    fallbackIcon: Icons.shopping_bag_outlined,
                  ),
                  Positioned(
                    top: 8,
                    left: 8,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: colors.tertiaryContainer,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 5,
                        ),
                        child: Text(
                          '-${offer.discountPercent}%',
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(
                                color: colors.onTertiaryContainer,
                                fontWeight: FontWeight.w800,
                              ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 9, 12, 11),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      product.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    Text(
                      '${product.brand} · ${offer.shopName}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        Text(
                          formatRupees(product.pricePaise),
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(
                                color: colors.primary,
                                fontWeight: FontWeight.w800,
                              ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          formatRupees(product.mrpPaise),
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                decoration: TextDecoration.lineThrough,
                                color: colors.onSurfaceVariant,
                              ),
                        ),
                      ],
                    ),
                    if (product.isSample)
                      Text(
                        localizedText(
                          'Sample catalog',
                          'नमूना कैटलॉग',
                          useHindi: useHindi,
                        ),
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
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

class ProductPhoto extends StatelessWidget {
  const ProductPhoto({
    required this.imageUrl,
    required this.width,
    required this.height,
    this.borderRadius = const BorderRadius.all(Radius.circular(16)),
    this.fallbackIcon = Icons.image_outlined,
    super.key,
  });

  final String? imageUrl;
  final double width;
  final double height;
  final BorderRadius borderRadius;
  final IconData fallbackIcon;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final fallback = ColoredBox(
      color: colors.surfaceContainerHigh,
      child: Center(
        child: Icon(fallbackIcon, size: 30, color: colors.onSecondaryContainer),
      ),
    );
    return ClipRRect(
      borderRadius: borderRadius,
      child: SizedBox(
        width: width,
        height: height,
        child: imageUrl == null
            ? fallback
            : Image.network(
                imageUrl!,
                width: width,
                height: height,
                fit: BoxFit.cover,
                loadingBuilder: (context, child, progress) =>
                    progress == null ? child : fallback,
                errorBuilder: (context, error, stackTrace) => fallback,
              ),
      ),
    );
  }
}

class SectionHeading extends StatelessWidget {
  const SectionHeading({required this.title, this.trailing, super.key});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 10),
    child: Row(
      children: [
        Expanded(
          child: Text(title, style: Theme.of(context).textTheme.titleLarge),
        ),
        ?trailing,
      ],
    ),
  );
}
