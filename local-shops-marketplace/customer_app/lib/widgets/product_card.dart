import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/catalogue_models.dart';
import '../core/design.dart';
import '../core/product_pictures.dart';
import '../core/providers.dart';
import '../core/texts.dart';
import 'product_sheet.dart';
import 'quantity_stepper.dart';

/// The product's own photo, or a clear picture of that kind of item.
class ProductPicture extends StatelessWidget {
  const ProductPicture({
    required this.name,
    this.imageUrl,
    this.size,
    this.radius = 14,
    super.key,
  });

  final String name;
  final String? imageUrl;

  /// Null fills the space given by the parent.
  final double? size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final fallback = ColoredBox(
      color: Theme.of(context).brightness == Brightness.dark
          ? const Color(0xFF22332A)
          : const Color(0xFFF1F7F1),
      child: FractionallySizedBox(
        widthFactor: 0.56,
        heightFactor: 0.56,
        child: Image.asset(
          'assets/icons/${pictureForProduct(name)}.png',
          excludeFromSemantics: true,
        ),
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox.square(
        dimension: size,
        child: imageUrl == null
            ? fallback
            : ColoredBox(
                // Packs are photographed on many backgrounds.
                color: Colors.white,
                child: Image.network(
                  imageUrl!,
                  fit: BoxFit.contain,
                  excludeFromSemantics: true,
                  // Until the photo is ready, not only while bytes arrive.
                  frameBuilder: (context, child, frame, wasInstant) =>
                      frame == null && !wasInstant ? fallback : child,
                  errorBuilder: (context, error, stack) => fallback,
                ),
              ),
      ),
    );
  }
}

/// Good choice, Okay or Have less, with its own icon so colour isn't needed.
class HealthTag extends ConsumerWidget {
  const HealthTag({required this.level, super.key});

  final String level;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tr = ref.tr;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final (icon, label, ink, fill) = switch (level) {
      'good' => (
        Icons.eco_rounded,
        tr('Healthy', 'सेहतमंद'),
        const Color(0xFF0B5D3B),
        Brand.mint,
      ),
      'okay' => (
        Icons.thumbs_up_down_rounded,
        tr('Okay', 'ठीक-ठाक'),
        const Color(0xFF6B4E00),
        Brand.yellow,
      ),
      _ => (
        Icons.error_outline_rounded,
        tr('Have less', 'कम खाएँ'),
        const Color(0xFF8A2C00),
        Brand.peach,
      ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: isDark ? ink : fill,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: isDark ? fill : ink),
          const SizedBox(width: 3),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall
                  ?.copyWith(fontSize: 11.5, color: isDark ? fill : ink),
            ),
          ),
        ],
      ),
    );
  }
}

/// The brand to show. Shops call unbranded goods "Local".
String brandLabel(String brand, Tr tr) =>
    brand.isEmpty || brand == 'Local' ? tr('Local', 'लोकल') : brand;

class PriceLine extends StatelessWidget {
  const PriceLine({
    required this.pricePaise,
    required this.mrpPaise,
    this.style,
    super.key,
  });

  final int pricePaise;
  final int mrpPaise;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Wrap(
      spacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          formatRupees(pricePaise),
          style: (style ?? text.titleSmall)?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        if (mrpPaise > pricePaise)
          Text(
            formatRupees(mrpPaise),
            style: text.bodySmall?.copyWith(
              fontSize: 12.5,
              decoration: TextDecoration.lineThrough,
            ),
          ),
      ],
    );
  }
}

/// A compact card: photo, brand, name, size, health and price, with ADD.
class ProductCard extends ConsumerWidget {
  const ProductCard({required this.item, super.key});

  final CatalogueItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tr = ref.tr;
    final text = Theme.of(context).textTheme;
    final colors = Theme.of(context).colorScheme;
    final product = item.product;
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => showProductSheet(context, item),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Stack(
            children: [
              Padding(
                // Lets ADD hang half outside the photo.
                padding: const EdgeInsets.only(bottom: 14),
                child: DecoratedBox(
                  position: DecorationPosition.foreground,
                  decoration: BoxDecoration(
                    border: Border.all(color: colors.outlineVariant),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: ProductPicture(
                      name: product.name,
                      imageUrl: product.imageUrl,
                      radius: 16,
                    ),
                  ),
                ),
              ),
              if (product.discountPercent >= 5)
                Positioned(
                  top: 0,
                  left: 0,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 3,
                    ),
                    decoration: const BoxDecoration(
                      color: Brand.green,
                      borderRadius: BorderRadius.only(
                        topLeft: Radius.circular(16),
                        bottomRight: Radius.circular(12),
                      ),
                    ),
                    child: Text(
                      tr(
                        '${product.discountPercent}% OFF',
                        '${product.discountPercent}% छूट',
                      ),
                      style: text.labelSmall?.copyWith(
                        fontSize: 11.5,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              Positioned(
                right: 4,
                bottom: 0,
                child: QuantityStepper(
                  productId: product.id,
                  productName: '${product.brand} ${product.name}',
                  stock: product.stockQuantity,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            brandLabel(product.brand, tr),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: text.labelMedium?.copyWith(
              color: colors.primary,
              fontWeight: FontWeight.w800,
              height: 1.25,
            ),
          ),
          Text(
            product.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: text.bodyMedium?.copyWith(fontSize: 14, height: 1.25),
          ),
          const SizedBox(height: 3),
          Wrap(
            spacing: 6,
            runSpacing: 3,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                product.sizeLabel,
                style: text.bodySmall?.copyWith(fontSize: 12.5),
              ),
              if (item.health case final health?)
                HealthTag(level: health.level),
            ],
          ),
          const SizedBox(height: 3),
          PriceLine(pricePaise: product.pricePaise, mrpPaise: product.mrpPaise),
          Text(
            item.isOpen
                ? tr('${item.etaMinutes} min', '${item.etaMinutes} मिनट')
                : tr(
                    'Opens ${friendlyTime(item.openingTime)}',
                    '${friendlyTime(item.openingTime)} पर खुलेगी',
                  ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: text.bodySmall?.copyWith(
              fontSize: 12.5,
              color: item.isOpen ? null : colors.error,
            ),
          ),
        ],
      ),
    );
  }
}

/// Cards that scroll sideways.
class ProductRail extends StatelessWidget {
  const ProductRail({required this.items, super.key});

  final List<CatalogueItem> items;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    clipBehavior: Clip.none,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final item in items)
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: SizedBox(width: 138, child: ProductCard(item: item)),
          ),
      ],
    ),
  );
}

/// Rows of cards; at least two across, more when there is room.
class ProductGrid extends StatelessWidget {
  const ProductGrid({required this.items, super.key});

  final List<CatalogueItem> items;

  @override
  Widget build(BuildContext context) => SliverLayoutBuilder(
    builder: (context, constraints) {
      final columns = (constraints.crossAxisExtent / 150).floor().clamp(2, 6);
      return SliverList.builder(
        itemCount: (items.length / columns).ceil(),
        itemBuilder: (context, row) => Padding(
          padding: const EdgeInsets.only(bottom: 18),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var column = 0; column < columns; column++) ...[
                if (column > 0) const SizedBox(width: 10),
                Expanded(
                  child: switch (items.elementAtOrNull(
                    row * columns + column,
                  )) {
                    final item? => ProductCard(item: item),
                    null => const SizedBox.shrink(),
                  },
                ),
              ],
            ],
          ),
        ),
      );
    },
  );
}
