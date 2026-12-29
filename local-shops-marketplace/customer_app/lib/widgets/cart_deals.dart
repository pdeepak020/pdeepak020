import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/design.dart';
import '../core/growth_models.dart';
import '../core/models.dart';
import '../core/providers.dart';
import '../core/texts.dart';
import 'common.dart';
import 'deal_panel.dart';
import 'product_card.dart' show brandLabel;

/// What the best deal gives over the cart as it is, or null when the cart
/// already is the best deal.
String? dealGain(CartDeals deals, Tr tr) {
  final best = deals.best;
  if (best == null || best.isCurrent) return null;
  if (best.missingItems.isEmpty && deals.current!.missingItems.isNotEmpty) {
    return tr('Get all your items in stock', 'सारा सामान स्टॉक में पाएँ');
  }
  // Lead with the bigger benefit; a rupee or two is not one.
  if (best.savingPaise >= 1000 ||
      best.savingPaise > 0 && best.minutesFaster < 3) {
    final amount = formatRupees(best.savingPaise);
    return tr('Save $amount on this cart', 'इस कार्ट पर $amount बचाएँ');
  }
  if (best.minutesFaster > 0) {
    final minutes = best.minutesFaster;
    return tr('Get it $minutes min sooner', '$minutes मिनट पहले पाएँ');
  }
  return tr('A better deal for your cart', 'आपके कार्ट के लिए बेहतर सौदा');
}

/// Tells the customer if this cart is the best deal, and otherwise compares
/// it with a better one. Tabs offer the other ways to buy; the facts behind each are one
/// tap away.
class CartDealsCard extends ConsumerStatefulWidget {
  const CartDealsCard({required this.cart, super.key});

  final ShoppingCart cart;

  @override
  ConsumerState<CartDealsCard> createState() => _CartDealsCardState();
}

class _CartDealsCardState extends ConsumerState<CartDealsCard> {
  bool _isSaving = false;
  bool _showsDetails = false;

  /// The tab the customer opened, or null for the best deal.
  String? _chosen;

  Future<void> _use(CartDeal deal) async {
    final tr = ref.trNow;
    if (deal.missingItems.isNotEmpty) {
      final names = deal.missingItems.join(', ');
      final accepted = await confirmAction(
        context,
        title: tr('Some items will be left out', 'कुछ सामान छूट जाएगा'),
        message: tr(
          'Not available in this deal: $names',
          'इस सौदे में नहीं मिलेगा: $names',
        ),
        yes: tr('Continue', 'आगे बढ़ें'),
        no: tr('Keep my cart', 'कार्ट ऐसे ही रखें'),
      );
      if (!accepted || !mounted) return;
    }
    final before = {
      for (final line in widget.cart.items) line.productId: line.quantity,
    };
    setState(() => _isSaving = true);
    // Kept for Undo, which can be tapped after leaving this page.
    final container = ProviderScope.containerOf(context, listen: false);
    final messenger = ScaffoldMessenger.of(context);
    Future<void> save(Map<int, int> lines) async {
      await container
          .read(apiClientProvider)
          .put(
            '/cart/items',
            body: {
              'items': [
                for (final MapEntry(:key, :value) in lines.entries)
                  {'product_id': key, 'quantity': value},
              ],
            },
          );
      container.invalidate(cartProvider);
    }

    final changed = await tryAction(
      context,
      () =>
          save({for (final item in deal.items) item.productId: item.quantity}),
    );
    if (!changed) container.invalidate(cartDealsProvider);
    if (mounted) {
      setState(() {
        _isSaving = false;
        if (changed) {
          _showsDetails = false;
          _chosen = null;
        }
      });
    }
    if (!changed) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          persist: false,
          // Stays above the Order button.
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 84),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 6),
          content: Text(
            deal.savingPaise > 0
                ? tr(
                    'Done! You save ${formatRupees(deal.savingPaise)}.',
                    'हो गया! ${formatRupees(deal.savingPaise)} की बचत।',
                  )
                : tr('Your cart is updated.', 'आपका कार्ट बदल गया।'),
          ),
          action: SnackBarAction(
            label: tr('Undo', 'वापस करें'),
            onPressed: () async {
              try {
                await save(before);
              } on Object catch (error) {
                messenger.showSnackBar(SnackBar(content: Text('$error')));
              }
            },
          ),
        ),
      );
  }

  List<String> _notes(CartDeal deal, Tr tr) => [
    for (final swap in deal.swaps)
      tr(
        '${swap.item}: ${brandLabel(swap.to, tr)} instead of ${brandLabel(swap.from, tr)}',
        '${swap.item}: ${brandLabel(swap.from, tr)} की जगह ${brandLabel(swap.to, tr)}',
      ),
    if (deal.missingItems.isNotEmpty)
      tr(
        'Not available: ${deal.missingItems.join(', ')}',
        'नहीं मिलेगा: ${deal.missingItems.join(', ')}',
      ),
    if (!deal.allOpen) tr('A shop is closed now', 'एक दुकान अभी बंद है'),
  ];

  @override
  Widget build(BuildContext context) {
    final tr = ref.tr;
    final result = ref.watch(cartDealsProvider);
    final deals = result.valueOrNull;
    if (result.hasError && !result.isLoading) {
      return Card(
        child: ListTile(
          leading: const Icon(Icons.cloud_off_rounded),
          title: Text(
            tr('Could not check for deals', 'दाम की जाँच नहीं हो सकी'),
          ),
          trailing: TextButton(
            onPressed: () => ref.invalidate(cartDealsProvider),
            child: Text(tr('Try again', 'फिर कोशिश करें')),
          ),
        ),
      );
    }
    if (deals == null) {
      return DealPanel(
        title: tr('Finding your best deal…', 'सबसे अच्छा सौदा खोज रहे हैं…'),
        subtitle: tr('Checking nearby shops', 'पास की दुकानें देख रहे हैं'),
        isBusy: true,
      );
    }
    final best = deals.best;
    if (best == null) return const SizedBox.shrink();
    final isBusy = _isSaving || result.isLoading;
    final current = deals.current ?? best;
    final gain = dealGain(deals, tr);
    final options = [
      best,
      for (final deal in deals.options.skip(1))
        if (!deal.isCurrent) deal,
    ];
    final names = dealNames([
      for (final deal in options)
        // Another brand is not the same cart, so its price and time don't win.
        deal.swaps.isEmpty ? deal.tags : const ['one_shop'],
    ]);
    final index = max(0, names.indexOf(_chosen ?? 'best'));
    final deal = options[index];
    final notes = _notes(deal, tr);
    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DealHeader(
            title: gain ?? _praise(best, tr),
            subtitle: gain == null
                ? _proof(deals, best, tr)
                : best.swaps.isEmpty && best.missingItems.isEmpty
                ? tr(
                    'Same items, same brands. ${_checked(deals, tr)}',
                    'वही सामान, वही ब्रांड। ${_checked(deals, tr)}',
                  )
                : _checked(deals, tr),
            isBusy: isBusy,
          ),
          if (options.length > 1)
            DealTabs(
              choices: [
                for (final (position, option) in options.indexed)
                  DealChoice(
                    tag: names[position],
                    totalPaise: option.totalPaise,
                    etaMinutes: option.etaMinutes,
                    isSelected: position == index,
                    hasNote:
                        option.swaps.isNotEmpty ||
                        option.missingItems.isNotEmpty ||
                        !option.allOpen,
                    onTap: isBusy
                        ? null
                        : () => setState(() => _chosen = names[position]),
                  ),
              ],
            ),
          _Facts(deal: deal, now: deal.isCurrent ? null : current),
          if (notes.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
              child: DealNotes(notes),
            ),
          if (_range(deals, best) case (final low, final high)
              when deal.missingItems.isEmpty && deal.swaps.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 2, 14, 6),
              child: PriceRange(
                paise: deal.totalPaise,
                lowestPaise: min(low, deal.totalPaise),
                highestPaise: high,
                label: tr(
                  'This price among nearby shops',
                  'पास की दुकानों में यह दाम',
                ),
              ),
            ),
          if (!deal.isCurrent)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 2),
              child: FilledButton(
                onPressed: isBusy ? null : () => _use(deal),
                child: Text(
                  deal.savingPaise > 0
                      ? tr(
                          'Switch and save ${formatRupees(deal.savingPaise)}',
                          'बदलें और ${formatRupees(deal.savingPaise)} बचाएँ',
                        )
                      : tr('Switch to this deal', 'यह सौदा लें'),
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          _MoreRow(
            isOpen: _showsDetails,
            onTap: () => setState(() => _showsDetails = !_showsDetails),
          ),
          if (_showsDetails) _Details(deals: deals, deal: deal),
        ],
      ),
    );
  }

  /// The lowest and highest price of the whole cart nearby. Null when too few
  /// shops have it all to say anything.
  (int, int)? _range(CartDeals deals, CartDeal best) {
    final highest = deals.highestOtherPaise;
    if (highest == null || deals.otherShopCount < 2) return null;
    final lowest = min(
      deals.options
          .where((deal) => deal.missingItems.isEmpty && deal.swaps.isEmpty)
          .fold(best.totalPaise, (low, deal) => min(low, deal.totalPaise)),
      deals.otherShops.first.totalPaise,
    );
    return highest - lowest < 1000 ? null : (lowest, highest);
  }

  /// The title when nothing needs to change.
  String _praise(CartDeal best, Tr tr) => best.missingItems.isNotEmpty
      ? tr('Some items are not available', 'कुछ सामान नहीं मिल रहा')
      : best.isLowestPrice
      ? tr('Best price for your cart', 'आपके कार्ट का सबसे कम दाम')
      : tr('You have the best deal', 'आपके पास सबसे अच्छा सौदा है');

  /// Why the customer can believe it, in rupees when there is a shop to compare.
  String _proof(CartDeals deals, CartDeal best, Tr tr) {
    final next = deals.otherShops.firstOrNull;
    final gap = next == null ? 0 : next.totalPaise - best.totalPaise;
    if (gap < 100 || best.missingItems.isNotEmpty) return _checked(deals, tr);
    final amount = formatRupees(gap);
    return tr(
      '$amount less than the next cheapest shop',
      'अगली सबसे सस्ती दुकान से $amount कम',
    );
  }

  String _checked(CartDeals deals, Tr tr) => deals.shopsCompared == 1
      ? tr('Only 1 shop has these items.', 'यह सामान 1 ही दुकान पर है।')
      : tr(
          '${deals.shopsCompared} shops checked.',
          '${deals.shopsCompared} दुकानें देखीं।',
        );
}

/// Price, time and shops of a deal in one row, over what the cart gives now.
class _Facts extends ConsumerWidget {
  const _Facts({required this.deal, this.now});

  final CartDeal deal;

  /// The cart to compare with, or null when the deal is the cart.
  final CartDeal? now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tr = ref.tr;
    final colors = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final small = smallPrint(context);
    final now = this.now;
    String minutes(CartDeal deal) =>
        tr('${deal.etaMinutes} min', '${deal.etaMinutes} मिनट');
    final facts = [
      (
        tr('You pay', 'आप देंगे'),
        formatRupees(deal.totalPaise),
        now == null ? null : formatRupees(now.totalPaise),
      ),
      (
        tr('Delivery in', 'डिलीवरी'),
        minutes(deal),
        now == null ? null : minutes(now),
      ),
      if (now != null)
        (tr('Shops', 'दुकानें'), '${deal.shops.length}', '${now.shops.length}')
      else if (deal.belowMrpPaise >= 100)
        (
          tr('Less than MRP', 'MRP से कम'),
          formatRupees(deal.belowMrpPaise),
          null,
        ),
    ];
    final canCompare =
        now != null && now.missingItems.isEmpty && deal.missingItems.isEmpty;
    final extra = canCompare ? deal.totalPaise - now.totalPaise : 0;
    final later = canCompare ? deal.etaMinutes - now.etaMinutes : 0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (label, value, was) in facts)
                Expanded(
                  child: Column(
                    children: [
                      Text(label, textAlign: TextAlign.center, style: small),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(value, style: text.titleLarge),
                      ),
                      if (was != null)
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            tr('Now $was', 'अभी $was'),
                            style: small?.copyWith(color: colors.onSurface),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
          if (extra != 0 || later != 0)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Wrap(
                alignment: WrapAlignment.center,
                spacing: 6,
                runSpacing: 6,
                children: [
                  if (extra < 0)
                    _Change(
                      icon: Icons.savings_rounded,
                      label: tr(
                        '${formatRupees(-extra)} less',
                        '${formatRupees(-extra)} कम',
                      ),
                      isGood: true,
                    )
                  else if (extra > 0)
                    _Change(
                      icon: Icons.trending_up_rounded,
                      label: tr(
                        '${formatRupees(extra)} more',
                        '${formatRupees(extra)} ज़्यादा',
                      ),
                    ),
                  if (later < 0)
                    _Change(
                      icon: Icons.bolt_rounded,
                      label: tr('${-later} min sooner', '${-later} मिनट पहले'),
                      isGood: true,
                    )
                  else if (later > 0)
                    _Change(
                      icon: Icons.schedule_rounded,
                      label: tr('$later min later', '$later मिनट देर से'),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// One thing that gets better or worse, such as "15 min sooner".
class _Change extends StatelessWidget {
  const _Change({required this.icon, required this.label, this.isGood = false});

  final IconData icon;
  final String label;
  final bool isGood;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final color = isGood
        ? colors.onSecondaryContainer
        : colors.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 3, 10, 3),
      decoration: BoxDecoration(
        color: isGood ? colors.secondaryContainer : null,
        border: isGood ? null : Border.all(color: colors.outlineVariant),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: [
          Icon(icon, size: 14, color: color),
          Flexible(
            child: Text(
              label,
              style: smallPrint(context)
                  ?.copyWith(color: color, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

/// Opens and closes the facts behind the deal.
class _MoreRow extends ConsumerWidget {
  const _MoreRow({required this.isOpen, required this.onTap});

  final bool isOpen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      expanded: isOpen,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  isOpen
                      ? ref.tr('Hide details', 'जानकारी छिपाएँ')
                      : ref.tr(
                          'See shops, items and bill',
                          'दुकान, सामान और बिल देखें',
                        ),
                  style: Theme.of(context).textTheme.labelMedium
                      ?.copyWith(color: colors.primary),
                ),
              ),
              Icon(
                isOpen ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                color: colors.primary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The shops, items, bill and other shops behind a deal, in small print.
class _Details extends ConsumerWidget {
  const _Details({required this.deals, required this.deal});

  final CartDeals deals;
  final CartDeal deal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tr = ref.tr;
    final colors = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final small = smallPrint(context);
    final ink = small?.copyWith(color: colors.onSurface);
    final bold = ink?.copyWith(fontWeight: FontWeight.w600);

    Widget row(String label, String value, {TextStyle? style, String? was}) =>
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: Text(label, style: style ?? ink)),
              const SizedBox(width: 8),
              if (was != null) ...[
                Text(
                  was,
                  style: small?.copyWith(
                    decoration: TextDecoration.lineThrough,
                  ),
                ),
                const SizedBox(width: 6),
              ],
              Text(value, style: style ?? ink),
            ],
          ),
        );
    Widget section(List<Widget> children) => Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(11, 8, 11, 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final shop in deal.shops)
            section([
              row(
                shop.name,
                formatRupees(shop.subtotalPaise),
                style: text.labelMedium,
              ),
              Text(
                shopFacts(
                  shop.distanceKm,
                  shop.rating,
                  shop.openUntil,
                  tr,
                  isOpen: shop.isOpen,
                ),
                style: small,
              ),
              const Divider(height: 12),
              for (final item in deal.items)
                if (item.shopId == shop.id)
                  row(
                    [
                      brandLabel(item.brand, tr),
                      item.name,
                      if (item.packSize.isNotEmpty) item.packSize,
                      if (item.quantity > 1) '× ${item.quantity}',
                    ].join(' '),
                    formatRupees(item.paise),
                    was: switch (item.nowPaise) {
                      final now? when now != item.paise => formatRupees(now),
                      _ => null,
                    },
                  ),
            ]),
          section([
            if (deal.belowMrpPaise > 0) ...[
              row(
                tr('Items at MRP', 'MRP पर सामान'),
                formatRupees(deal.mrpPaise),
              ),
              row(
                tr('Shop discount', 'दुकान की छूट'),
                '– ${formatRupees(deal.belowMrpPaise)}',
                style: bold?.copyWith(color: colors.primary),
              ),
            ] else
              row(tr('Items', 'सामान'), formatRupees(deal.subtotalPaise)),
            row(
              deal.shops.length == 1
                  ? tr('Delivery', 'डिलीवरी')
                  : tr(
                      'Delivery from ${deal.shops.length} shops',
                      '${deal.shops.length} दुकानों से डिलीवरी',
                    ),
              formatRupees(deal.deliveryPaise),
            ),
            const Divider(height: 12),
            row(
              tr('You pay', 'आप देंगे'),
              formatRupees(deal.totalPaise),
              style: text.labelMedium,
            ),
          ]),
          if (deals.otherShops.isNotEmpty)
            section([
              Text(
                tr(
                  'Same cart at other shops, with delivery',
                  'दूसरी दुकानों पर यही कार्ट, डिलीवरी जोड़कर',
                ),
                style: bold,
              ),
              for (final shop in deals.otherShops)
                row(
                  tr(
                    '${shop.name} · ${shop.etaMinutes} min',
                    '${shop.name} · ${shop.etaMinutes} मिनट',
                  ),
                  formatRupees(shop.totalPaise),
                ),
              if (deals.otherShopCount > deals.otherShops.length)
                Text(
                  tr(
                    'The ${deals.otherShops.length} cheapest of ${deals.otherShopCount}',
                    '${deals.otherShopCount} में से सबसे सस्ती ${deals.otherShops.length}',
                  ),
                  style: small,
                ),
            ]),
          Text(
            tr(
              'Best deal = low price, short wait, few shops and good ratings.',
              'सबसे अच्छा सौदा = कम दाम, कम इंतज़ार, कम दुकानें और अच्छी रेटिंग।',
            ),
            style: small,
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}
