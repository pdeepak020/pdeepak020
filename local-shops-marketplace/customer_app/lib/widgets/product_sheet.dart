import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/catalogue_models.dart';
import '../core/providers.dart';
import '../core/texts.dart';
import 'product_card.dart';
import 'quantity_stepper.dart';

/// Opens a product: brand, health, a better choice and other brands.
Future<void> showProductSheet(BuildContext context, CatalogueItem item) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (context) => _ProductSheet(first: item),
    );

class _ProductSheet extends ConsumerStatefulWidget {
  const _ProductSheet({required this.first});

  final CatalogueItem first;

  @override
  ConsumerState<_ProductSheet> createState() => _ProductSheetState();
}

class _ProductSheetState extends ConsumerState<_ProductSheet> {
  /// Another brand opens in the same sheet, and Back returns to the last one.
  late final List<CatalogueItem> _opened = [widget.first];
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _show(CatalogueItem item) {
    setState(() => _opened.add(item));
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  @override
  Widget build(BuildContext context) {
    final tr = ref.tr;
    final text = Theme.of(context).textTheme;
    final colors = Theme.of(context).colorScheme;
    final item = _opened.last;
    final product = item.product;
    final detail = ref.watch(productDetailProvider(product.id));
    final value = detail.valueOrNull;
    final healthier = value?.healthier;
    final others = [
      for (final other in value?.otherBrands ?? const <CatalogueItem>[])
        if (other.product.id != healthier?.item.product.id) other,
    ];
    Widget heading(String label) => Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 10),
      child: Text(label, style: text.titleMedium),
    );
    return PopScope(
      canPop: _opened.length == 1,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) setState(_opened.removeLast);
      },
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.86,
        ),
        child: SingleChildScrollView(
          controller: _scroll,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ProductPicture(
                    name: product.name,
                    imageUrl: product.imageUrl,
                    size: 112,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${tr('Brand', 'ब्रांड')}: '
                          '${brandLabel(product.brand, tr)}',
                          style: text.titleSmall?.copyWith(
                            color: colors.primary,
                          ),
                        ),
                        Text(product.name, style: text.titleLarge),
                        Text(product.sizeLabel, style: text.bodySmall),
                        const SizedBox(height: 4),
                        PriceLine(
                          pricePaise: product.pricePaise,
                          mrpPaise: product.mrpPaise,
                          style: text.titleLarge,
                        ),
                        Align(
                          alignment: Alignment.centerRight,
                          child: QuantityStepper(
                            productId: product.id,
                            productName: '${product.brand} ${product.name}',
                            stock: product.stockQuantity,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (item.health case final health?) ...[
                const SizedBox(height: 12),
                _HealthBox(health: health, nutrition: product.nutrition),
              ],
              if (detail.isLoading && value == null)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                ),
              if (detail.hasError && value == null)
                TextButton.icon(
                  onPressed: () =>
                      ref.invalidate(productDetailProvider(product.id)),
                  icon: const Icon(Icons.refresh_rounded),
                  label: Text(
                    tr(
                      "Couldn't load other brands. Try again",
                      'दूसरे ब्रांड नहीं दिखे। फिर कोशिश करें',
                    ),
                  ),
                ),
              if (healthier != null) ...[
                heading(tr('Healthier choice', 'ज़्यादा सेहतमंद')),
                _HealthierCard(
                  choice: healthier,
                  onOpen: () => _show(healthier.item),
                ),
              ],
              if (others.isNotEmpty) ...[
                heading(tr('Similar from other brands', 'दूसरे ब्रांड')),
                for (final other in others)
                  _BrandRow(
                    item: other,
                    pricePaise: product.pricePaise,
                    sizeLabel: product.sizeLabel,
                    onOpen: () => _show(other),
                  ),
              ],
              const Divider(height: 30),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.storefront_rounded, color: colors.primary),
                title: Text(
                  tr('Sold by ${item.shopName}', '${item.shopName} से'),
                  style: text.titleSmall,
                ),
                subtitle: Text(
                  [
                    '${item.distanceKm.toStringAsFixed(1)} km',
                    item.isOpen
                        ? tr(
                            'about ${item.etaMinutes} min',
                            'लगभग ${item.etaMinutes} मिनट',
                          )
                        : tr(
                            'opens ${friendlyTime(item.openingTime)}',
                            '${friendlyTime(item.openingTime)} पर खुलेगी',
                          ),
                    if (item.shopCount > 1)
                      tr(
                        'also at ${item.shopCount - 1} more shops',
                        '${item.shopCount - 1} और दुकानों पर भी',
                      ),
                  ].join(' · '),
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () {
                  // The sheet closes even when another brand was opened in it.
                  final router = GoRouter.of(context);
                  Navigator.of(context)
                      .popUntil((route) => route is! PopupRoute);
                  router.push('/shops/${product.shopId}');
                },
              ),
              if (item.health != null || product.isSample)
                Text(
                  [
                    if (item.health != null)
                      tr(
                        'The health guide uses the numbers on the pack. It is not medical advice.',
                        'सेहत की जानकारी पैक पर लिखे अंकों से है, डॉक्टर की सलाह नहीं।',
                      ),
                    if (product.isSample)
                      tr(
                        'Sample item: price and stock are examples. Pack photos and numbers: Open Food Facts, may have mistakes.',
                        'नमूना सामान: दाम और स्टॉक उदाहरण हैं। पैक की फ़ोटो और अंक: Open Food Facts, गलती हो सकती है।',
                      ),
                  ].join(' '),
                  style: text.bodySmall?.copyWith(fontSize: 12),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HealthBox extends ConsumerWidget {
  const _HealthBox({required this.health, required this.nutrition});

  final HealthGuide health;
  final Map<String, double> nutrition;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tr = ref.tr;
    final text = Theme.of(context).textTheme;
    final colors = Theme.of(context).colorScheme;
    final shown = [
      for (final nutrient in const [
        'sugar_g',
        'saturated_fat_g',
        'salt_g',
        'fibre_g',
        'protein_g',
      ])
        if (nutrition[nutrient] case final amount?) (nutrient, amount),
    ];
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: colors.outlineVariant),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              HealthTag(level: health.level),
              Text(health.reason(tr), style: text.titleSmall),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '${tr('In ${health.per}', '${health.per} में')}: '
            '${[for (final (nutrient, amount) in shown) '${nutrientName(nutrient, tr)} ${formatGrams(amount)}'].join(' · ')}',
            style: text.bodySmall,
          ),
        ],
      ),
    );
  }
}

class _HealthierCard extends ConsumerWidget {
  const _HealthierCard({required this.choice, required this.onOpen});

  final HealthierChoice choice;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tr = ref.tr;
    final text = Theme.of(context).textTheme;
    final colors = Theme.of(context).colorScheme;
    final product = choice.item.product;
    return Material(
      color: colors.primaryContainer,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              ProductPicture(
                name: product.name,
                imageUrl: product.imageUrl,
                size: 66,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${brandLabel(product.brand, tr)} ${product.name}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: text.titleSmall?.copyWith(height: 1.25),
                    ),
                    Text(
                      choice.reason(tr),
                      style: text.labelSmall?.copyWith(color: colors.primary),
                    ),
                    Text(
                      '${formatRupees(product.pricePaise)} · ${product.sizeLabel}',
                      style: text.bodySmall,
                    ),
                  ],
                ),
              ),
              QuantityStepper(
                productId: product.id,
                productName: '${product.brand} ${product.name}',
                stock: product.stockQuantity,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BrandRow extends ConsumerWidget {
  const _BrandRow({
    required this.item,
    required this.pricePaise,
    required this.sizeLabel,
    required this.onOpen,
  });

  final CatalogueItem item;

  /// The price and size of the product being compared with.
  final int pricePaise;
  final String sizeLabel;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tr = ref.tr;
    final text = Theme.of(context).textTheme;
    final colors = Theme.of(context).colorScheme;
    final product = item.product;
    // Prices compare only when both packs hold the same amount.
    final saving = product.sizeLabel == sizeLabel
        ? pricePaise - product.pricePaise
        : 0;
    return InkWell(
      onTap: onOpen,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            ProductPicture(
              name: product.name,
              imageUrl: product.imageUrl,
              size: 58,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    brandLabel(product.brand, tr),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.titleSmall,
                  ),
                  Text(
                    '${product.name} · ${product.sizeLabel}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodySmall,
                  ),
                  Wrap(
                    spacing: 6,
                    runSpacing: 2,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        formatRupees(product.pricePaise),
                        style: text.labelLarge,
                      ),
                      if (saving >= 100)
                        Text(
                          tr(
                            '${formatRupees(saving)} less',
                            '${formatRupees(saving)} सस्ता',
                          ),
                          style: text.labelSmall?.copyWith(
                            color: colors.primary,
                          ),
                        ),
                      if (item.health case final health?)
                        HealthTag(level: health.level),
                    ],
                  ),
                ],
              ),
            ),
            QuantityStepper(
              productId: product.id,
              productName: '${product.brand} ${product.name}',
              stock: product.stockQuantity,
            ),
          ],
        ),
      ),
    );
  }
}
