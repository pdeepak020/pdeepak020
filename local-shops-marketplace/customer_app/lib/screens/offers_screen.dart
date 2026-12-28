import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/models.dart';
import '../core/providers.dart';
import '../core/texts.dart';
import '../widgets/common.dart';

class OffersScreen extends ConsumerWidget {
  const OffersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final useHindi = ref.watch(preferencesProvider).useHindi;
    final offers = ref.watch(offersProvider);
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          localizedText("Today's offers", 'आज के ऑफ़र', useHindi: useHindi),
        ),
      ),
      body: offers.when(
        loading: () => const LoadingPanel(),
        error: (error, stack) => ErrorPanel(
          message: '$error',
          onRetry: () => ref.invalidate(offersProvider),
        ),
        data: (items) => items.isEmpty
            ? EmptyPanel(
                title: localizedText(
                  'No offers right now',
                  'अभी कोई ऑफ़र नहीं है',
                  useHindi: useHindi,
                ),
                message: localizedText(
                  'Check back later for local shop prices below MRP.',
                  'MRP से कम स्थानीय दाम के लिए बाद में देखें।',
                  useHindi: useHindi,
                ),
                icon: Icons.local_offer_outlined,
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: colors.secondaryContainer,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.sell_rounded,
                          size: 30,
                          color: colors.onSecondaryContainer,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            localizedText(
                              'Current local shop prices below MRP',
                              'स्थानीय दुकानों के MRP से कम मौजूदा दाम',
                              useHindi: useHindi,
                            ),
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(
                                  color: colors.onSecondaryContainer,
                                  fontWeight: FontWeight.w800,
                                ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  SectionHeading(
                    title: localizedText(
                      'Available offers',
                      'मौजूदा ऑफ़र',
                      useHindi: useHindi,
                    ),
                    trailing: Text(
                      '${items.length}',
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                  ),
                  for (final offer in items)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _OfferListTile(
                        offer: offer,
                        useHindi: useHindi,
                        onTap: () =>
                            context.go('/shops/${offer.product.shopId}'),
                      ),
                    ),
                  if (items.any((offer) => offer.product.isSample))
                    const SampleBadge(),
                ],
              ),
      ),
    );
  }
}

class _OfferListTile extends StatelessWidget {
  const _OfferListTile({
    required this.offer,
    required this.useHindi,
    required this.onTap,
  });

  final ProductOffer offer;
  final bool useHindi;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final product = offer.product;
    final colors = Theme.of(context).colorScheme;
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Stack(
                children: [
                  ProductPhoto(
                    imageUrl: product.imageUrl,
                    width: 82,
                    height: 82,
                    fallbackIcon: productIconFor(product.name),
                  ),
                  Positioned(
                    top: 4,
                    left: 4,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: colors.tertiaryContainer,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 3,
                        ),
                        child: Text(
                          '-${offer.discountPercent}%',
                          style: Theme.of(context).textTheme.labelSmall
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
                      '${product.brand} · ${offer.shopName}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          formatRupees(product.pricePaise),
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(
                                color: colors.primary,
                                fontWeight: FontWeight.w800,
                              ),
                        ),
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
              Icon(Icons.chevron_right_rounded, color: colors.primary),
            ],
          ),
        ),
      ),
    );
  }
}
