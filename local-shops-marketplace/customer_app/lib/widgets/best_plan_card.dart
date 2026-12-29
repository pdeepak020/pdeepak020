import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/best_plan.dart';
import '../core/design.dart';
import '../core/models.dart';
import '../core/providers.dart';
import '../core/texts.dart';
import 'budget.dart';
import 'deal_panel.dart';

/// The shops, items and price of one plan, and why it was picked.
class BestPlanCard extends ConsumerWidget {
  const BestPlanCard({
    required this.plan,
    required this.reason,
    this.isOneShopOnly = false,
    this.notFoundHelp,
    super.key,
  });

  final ShoppingPlan plan;
  final String reason;

  /// The customer chose one shop, so other shops may have the missing items.
  final bool isOneShopOnly;

  /// What the customer can do about items no shop has.
  final Widget? notFoundHelp;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tr = ref.tr;
    final colors = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final itemCount = plan.foundCount + plan.notFound.length;
    final isComplete = plan.notFound.isEmpty;
    final eta = plan.etaMinutes;
    final discount = plan.mrpPaise - plan.itemsPaise;
    Widget amount(String label, int paise, {bool isTotal = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: isTotal ? text.titleMedium : text.bodyMedium,
            ),
          ),
          Text(
            formatRupees(paise),
            style: isTotal ? text.titleLarge : text.bodyMedium,
          ),
        ],
      ),
    );
    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ColoredBox(
            color: isComplete
                ? colors.primaryContainer
                : colors.secondaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    isComplete
                        ? Icons.check_circle_rounded
                        : Icons.info_rounded,
                    size: 28,
                    color: isComplete
                        ? colors.primary
                        : colors.onSecondaryContainer,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(foundLabel(plan, tr), style: text.titleMedium),
                        Text(reason, style: text.bodyMedium),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (plan.bestBrandCount > 0) _BestBrandNote(plan: plan),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (index, stop) in plan.stops.indexed) ...[
                  if (index > 0) const Divider(height: 26),
                  _Stop(stop: stop),
                ],
                if (!isComplete) ...[
                  const Divider(height: 26),
                  Text(
                    isOneShopOnly
                        ? tr('Not at this shop', 'इस दुकान पर नहीं है')
                        : tr(
                            '${plan.notFound.length} of $itemCount not at any nearby shop now',
                            '$itemCount में से ${plan.notFound.length} सामान अभी पास की किसी दुकान पर नहीं',
                          ),
                    style: text.titleSmall?.copyWith(color: colors.error),
                  ),
                  ?notFoundHelp,
                ],
                const Divider(height: 26),
                if (discount > 0)
                  _BillLine(
                    label: tr('Items at MRP', 'MRP पर सामान'),
                    value: formatRupees(plan.mrpPaise),
                  ),
                if (discount > 0)
                  _BillLine(
                    label: tr('Shop discount', 'दुकान की छूट'),
                    value: '– ${formatRupees(discount)}',
                    isSaving: true,
                  ),
                amount(tr('Items', 'सामान'), plan.itemsPaise),
                amount(tr('Delivery', 'डिलीवरी'), plan.deliveryPaise),
                amount(
                  tr('You pay', 'आप देंगे'),
                  plan.totalPaise,
                  isTotal: true,
                ),
                BudgetNotice(totalPaise: plan.totalPaise),
                if (eta != null)
                  Text(
                    tr(
                      'Reaches home in about $eta min',
                      'लगभग $eta मिनट में घर पहुँचेगा',
                    ),
                    style: text.bodySmall,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

String foundLabel(
  ShoppingPlan plan,
  String Function(String english, String hindi) tr,
) {
  final found = plan.foundCount;
  final total = found + plan.notFound.length;
  return plan.notFound.isEmpty
      ? tr('All $total items found', 'सभी $total सामान मिल गए')
      : tr('$found of $total items found', '$total में से $found सामान मिला');
}

/// Tells the customer that the app chose the brands, how, and what arrives.
class _BestBrandNote extends ConsumerWidget {
  const _BestBrandNote({required this.plan});

  final ShoppingPlan plan;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tr = ref.tr;
    final colors = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final count = plan.bestBrandCount;
    return ColoredBox(
      color: colors.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.workspace_premium_rounded,
              color: colors.onSecondaryContainer,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr(
                      'Best brand will be delivered for $count '
                          '${count == 1 ? 'item' : 'items'}',
                      '$count सामान में सबसे अच्छा ब्रांड आएगा',
                    ),
                    style: text.titleSmall?.copyWith(
                      color: colors.onSecondaryContainer,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    tr(
                      'Chosen by customer ratings and purchases. If a brand is '
                          'finished, the shop asks you before changing it.',
                      'ग्राहकों की रेटिंग और खरीदारी से चुना गया। ब्रांड खत्म हो '
                          'तो बदलने से पहले दुकान आपसे पूछेगी।',
                    ),
                    style: text.bodySmall?.copyWith(
                      color: colors.onSecondaryContainer,
                    ),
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

/// A line of the bill that explains the amounts below it.
class _BillLine extends StatelessWidget {
  const _BillLine({
    required this.label,
    required this.value,
    this.isSaving = false,
  });

  final String label;
  final String value;
  final bool isSaving;

  @override
  Widget build(BuildContext context) {
    final small = smallPrint(context);
    final style = isSaving
        ? small?.copyWith(
            color: Theme.of(context).colorScheme.primary,
            fontWeight: FontWeight.w600,
          )
        : small;
    return Row(
      children: [
        Expanded(child: Text(label, style: style)),
        Text(value, style: style),
      ],
    );
  }
}

class _Stop extends ConsumerWidget {
  const _Stop({required this.stop});

  final PlanStop stop;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(Icons.storefront_rounded, color: colors.primary),
            const SizedBox(width: 8),
            Expanded(child: Text(stop.shop.name, style: text.titleMedium)),
            const SizedBox(width: 8),
            Text(formatRupees(stop.itemsPaise), style: text.titleSmall),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(left: 32),
          child: Text(
            shopFacts(
              stop.shop.distanceKm,
              stop.shop.rating,
              stop.shop.closingTime,
              ref.tr,
            ),
            style: smallPrint(context),
          ),
        ),
        for (final line in stop.lines) _Line(line: line),
      ],
    );
  }
}

class _Line extends ConsumerWidget {
  const _Line({required this.line});

  final MatchedLine line;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final product = line.product!;
    final size = product.packSize.isEmpty ? '' : ' (${product.packSize})';
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${product.brand.isEmpty ? '' : '${product.brand} '}'
                  '${product.name}$size · '
                  '${formatQuantity(line.productQuantity ?? 0)} ${product.unit}',
                ),
                if (line.brandPick != null) _BrandReason(line: line),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(formatRupees(line.lineTotalPaise ?? 0)),
        ],
      ),
    );
  }
}

/// Why this brand: the stars and buyers behind it.
class _BrandReason extends ConsumerWidget {
  const _BrandReason({required this.line});

  final MatchedLine line;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tr = ref.tr;
    final colors = Theme.of(context).colorScheme;
    final rating = line.brandRating;
    final buyers = line.brandBuyers;
    final isOther = line.brandPick == 'other';
    final color = isOther ? colors.onSurfaceVariant : colors.primary;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(
            isOther ? Icons.info_outline_rounded : Icons.verified_rounded,
            size: 15,
            color: color,
          ),
        ),
        const SizedBox(width: 4),
        Expanded(
          child: Text(
            [
              switch (line.brandPick) {
                'best' => tr('Best brand', 'सबसे अच्छा ब्रांड'),
                'yours' => tr('Your brand', 'आपका ब्रांड'),
                _ => tr(
                  'Another brand, not ${line.wantedBrand}',
                  'दूसरा ब्रांड, ${line.wantedBrand} नहीं',
                ),
              },
              if (rating != null) '$rating ★ (${line.brandRatingCount})',
              if (buyers > 0)
                tr(
                  '$buyers ${buyers == 1 ? 'person' : 'people'} bought it',
                  '$buyers लोगों ने खरीदा',
                ),
            ].join(' · '),
            style: smallPrint(context)?.copyWith(color: color),
          ),
        ),
      ],
    );
  }
}
