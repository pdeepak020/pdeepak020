import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/models.dart';
import '../core/providers.dart';
import '../core/texts.dart';
import '../widgets/common.dart';
import '../widgets/product_card.dart';

/// One shop: a short header, then everything it sells.
class ShopDetailScreen extends ConsumerStatefulWidget {
  const ShopDetailScreen({required this.shopId, super.key});

  final int shopId;

  @override
  ConsumerState<ShopDetailScreen> createState() => _ShopDetailScreenState();
}

class _ShopDetailScreenState extends ConsumerState<ShopDetailScreen> {
  /// Null shows every aisle.
  String? _aisle;

  @override
  Widget build(BuildContext context) {
    final tr = ref.tr;
    final shopId = widget.shopId;
    final filter = (aisle: null, query: null, shopId: shopId);
    final shop = ref.watch(shopProvider(shopId));
    final reviews = ref.watch(shopReviewsProvider(shopId)).valueOrNull ?? [];
    return Scaffold(
      appBar: AppBar(
        title: Text(
          shop.valueOrNull?.name ?? tr('Shop', 'दुकान'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [FavouriteButton(shopId: shopId)],
      ),
      body: AsyncPanel(
        value: shop,
        onRetry: () => ref.invalidate(shopProvider(shopId)),
        builder: (value) => AsyncPanel(
          value: ref.watch(catalogueProvider(filter)),
          onRetry: () => ref.invalidate(catalogueProvider(filter)),
          builder: (items) {
            final sold = {for (final item in items) item.aisle};
            final aisles = [
              for (final aisle
                  in ref.watch(catalogueHomeProvider).valueOrNull?.aisles ??
                      const [])
                if (sold.contains(aisle.key)) aisle,
            ];
            final shown = [
              for (final item in items)
                if (_aisle == null || item.aisle == _aisle) item,
            ];
            return CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                  sliver: SliverToBoxAdapter(child: _ShopHeader(shop: value)),
                ),
                if (aisles.length > 1)
                  SliverToBoxAdapter(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                      child: Row(
                        spacing: 8,
                        children: [
                          ChoiceChip(
                            showCheckmark: false,
                            label: Text(tr('All', 'सभी')),
                            selected: _aisle == null,
                            onSelected: (_) => setState(() => _aisle = null),
                          ),
                          for (final aisle in aisles)
                            ChoiceChip(
                              showCheckmark: false,
                              label: Text(tr(aisle.english, aisle.hindi)),
                              selected: _aisle == aisle.key,
                              onSelected: (_) =>
                                  setState(() => _aisle = aisle.key),
                            ),
                        ],
                      ),
                    ),
                  ),
                if (items.isEmpty)
                  SliverToBoxAdapter(
                    child: EmptyPanel(
                      title: tr('No items available', 'अभी सामान नहीं है'),
                      message: tr(
                        'Please check back later.',
                        'थोड़ी देर बाद फिर देखें।',
                      ),
                    ),
                  ),
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  sliver: ProductGrid(items: shown),
                ),
                if (reviews.isNotEmpty)
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                    sliver: SliverList.list(
                      children: [
                        SectionHeading(
                          title: tr('Customer reviews', 'ग्राहकों की राय'),
                        ),
                        for (final review in reviews)
                          Card(
                            child: ListTile(
                              title: Text(
                                '${review.customerName} · ${review.rating} ★',
                              ),
                              subtitle: review.comment.isEmpty
                                  ? null
                                  : Text(review.comment),
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ShopHeader extends ConsumerWidget {
  const _ShopHeader({required this.shop});

  final Shop shop;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tr = ref.tr;
    final useHindi = ref.watch(preferencesProvider).useHindi;
    final text = Theme.of(context).textTheme;
    final colors = Theme.of(context).colorScheme;
    final isOpen = isOpenAt(shop.openingTime, shop.closingTime, DateTime.now());
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CategoryIcon(category: shop.category, size: 58),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                [
                  categoryLabelFor(shop.category, useHindi: useHindi),
                  '★ ${ratingLabel(shop.rating, useHindi: useHindi)}',
                  '${shop.distanceKm.toStringAsFixed(1)} km',
                  if (shop.isSample) tr('Sample', 'नमूना'),
                ].join(' · '),
                style: text.titleSmall,
              ),
              Text(
                isOpen
                    ? tr(
                        'Open till ${friendlyTime(shop.closingTime)}',
                        '${friendlyTime(shop.closingTime)} तक खुली',
                      )
                    : tr(
                        'Closed. Opens ${friendlyTime(shop.openingTime)}',
                        'बंद है। ${friendlyTime(shop.openingTime)} पर खुलेगी',
                      ),
                style: text.labelMedium?.copyWith(
                  color: isOpen ? colors.primary : colors.error,
                ),
              ),
              Text(shop.address, style: text.bodySmall),
            ],
          ),
        ),
      ],
    );
  }
}
