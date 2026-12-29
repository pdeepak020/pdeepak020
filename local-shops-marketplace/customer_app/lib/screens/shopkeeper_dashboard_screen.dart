import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/design.dart';
import '../core/growth_models.dart';
import '../core/models.dart';
import '../core/providers.dart';
import '../core/texts.dart';
import '../widgets/account_actions.dart';
import '../widgets/common.dart';
import '../widgets/product_card.dart' show brandLabel;
import '../widgets/sales_chart.dart';
import '../widgets/whatsapp.dart';

void _refreshShop(WidgetRef ref) {
  ref
    ..invalidate(shopDashboardProvider)
    ..invalidate(shopInsightsProvider)
    ..invalidate(shopInventoryProvider);
}

String _fullName(Product product, Tr tr) =>
    '${brandLabel(product.brand, tr)} ${product.name}';

/// What the shopkeeper should do today, most urgent first.
class ShopkeeperDashboardScreen extends ConsumerWidget {
  const ShopkeeperDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tr = ref.tr;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('My shop today', 'आज की दुकान')),
        actions: [
          const NotificationsButton(),
          IconButton(
            tooltip: tr('Refresh', 'ताज़ा करें'),
            onPressed: () => _refreshShop(ref),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: AsyncPanel(
        value: ref.watch(shopDashboardProvider),
        onRetry: () => _refreshShop(ref),
        builder: (dashboard) => RefreshIndicator(
          onRefresh: () async => _refreshShop(ref),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
            children: [
              Text(dashboard.shopName, style: text.headlineSmall),
              const SizedBox(height: 12),
              if (ref.watch(shopProfileProvider).valueOrNull?.isApproved ==
                  false) ...[
                Card(
                  color: Theme.of(context).colorScheme.secondaryContainer,
                  child: ListTile(
                    minVerticalPadding: 14,
                    leading: const Icon(Icons.hourglass_top_rounded),
                    title: Text(
                      tr(
                        'Waiting for admin approval',
                        'एडमिन की मंज़ूरी बाकी है',
                      ),
                    ),
                    subtitle: Text(
                      tr(
                        'Customers will see your shop after approval. Add your stock now.',
                        'मंज़ूरी के बाद ग्राहकों को दुकान दिखेगी। अभी अपना सामान जोड़ लें।',
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              if (dashboard.pendingOrders > 0) ...[
                _LinkCard(
                  icon: Icons.notifications_active_rounded,
                  color: Theme.of(context).colorScheme.tertiaryContainer,
                  title: dashboard.pendingOrders == 1
                      ? tr('1 new order', '1 नया ऑर्डर')
                      : tr(
                          '${dashboard.pendingOrders} new orders',
                          '${dashboard.pendingOrders} नए ऑर्डर',
                        ),
                  subtitle: tr(
                    'Customers are waiting. Accept them now.',
                    'ग्राहक इंतज़ार कर रहे हैं। अभी हाँ करें।',
                  ),
                  onTap: () => context.go('/shop/orders'),
                ),
                const SizedBox(height: 12),
              ],
              _Insights(dashboard: dashboard),
            ],
          ),
        ),
      ),
    );
  }
}

class _Insights extends ConsumerWidget {
  const _Insights({required this.dashboard});

  final ShopDashboard dashboard;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tr = ref.tr;
    return AsyncPanel(
      value: ref.watch(shopInsightsProvider),
      onRetry: () => _refreshShop(ref),
      builder: (insights) {
        final requests = ref.watch(shopQuotesProvider).valueOrNull?.length ?? 0;
        final cards = <Widget>[
          _SalesCard(dashboard: dashboard, insights: insights),
          if (insights.restock.isNotEmpty) _RestockCard(insights.restock),
          if (insights.priceChecks.isNotEmpty) _PriceCard(insights),
          if (insights.expiryOffers.isNotEmpty)
            _ExpiryCard(insights.expiryOffers),
          _LinkCard(
            icon: Icons.menu_book_rounded,
            title: tr('Credit book', 'उधार खाता'),
            subtitle: insights.creditDuePaise == 0
                ? tr('Nobody owes you money.', 'किसी पर उधार बाकी नहीं है।')
                : tr(
                    '${formatRupees(insights.creditDuePaise)} to collect from ${insights.creditCustomerCount} people',
                    '${insights.creditCustomerCount} लोगों से ${formatRupees(insights.creditDuePaise)} लेने हैं',
                  ),
            onTap: () => context.push('/shop/credit'),
          ),
          if (requests > 0)
            _LinkCard(
              icon: Icons.question_answer_rounded,
              title: requests == 1
                  ? tr('1 price request', 'दाम का 1 सवाल')
                  : tr('$requests price requests', 'दाम के $requests सवाल'),
              subtitle: tr(
                'Reply and win the order.',
                'जवाब दें और ऑर्डर पाएँ।',
              ),
              onTap: () => context.push('/shop/price-requests'),
            ),
          if (dashboard.missedDemand.isNotEmpty)
            _DemandCard(dashboard.missedDemand),
          _CustomersCard(insights),
          _StockCard(dashboard),
          Row(
            children: [
              for (final (index, (icon, label, path)) in [
                (
                  Icons.document_scanner_outlined,
                  tr('Add stock', 'माल जोड़ें'),
                  '/shop/add-stock',
                ),
                (
                  Icons.bar_chart_rounded,
                  tr('Earnings', 'कमाई'),
                  '/shop/earnings',
                ),
              ].indexed) ...[
                if (index > 0) const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => context.push(path),
                    child: FittedBox(
                      child: Row(
                        children: [
                          Icon(icon, size: 20),
                          const SizedBox(width: 6),
                          Text(label),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (index, card) in cards.indexed) ...[
              if (index > 0) const SizedBox(height: 12),
              card,
            ],
          ],
        );
      },
    );
  }
}

class _LinkCard extends StatelessWidget {
  const _LinkCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.color,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Card(
      color: color,
      child: ListTile(
        minVerticalPadding: 12,
        leading: Icon(
          icon,
          size: 30,
          color: color == null ? colors.primary : colors.onTertiaryContainer,
        ),
        title: Text(title, style: text.titleMedium),
        subtitle: Text(subtitle, style: text.bodyMedium),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: onTap,
      ),
    );
  }
}

/// A titled card with a line on why it matters.
class _Section extends StatelessWidget {
  const _Section({
    required this.icon,
    required this.title,
    required this.children,
    this.hint,
  });

  final IconData icon;
  final String title;
  final String? hint;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(icon, color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 8),
                Expanded(child: Text(title, style: text.titleMedium)),
              ],
            ),
            if (hint case final hint?) Text(hint, style: text.bodySmall),
            const SizedBox(height: 6),
            ...children,
          ],
        ),
      ),
    );
  }
}

/// A product, one short fact about it and one button.
class _AdviceRow extends StatelessWidget {
  const _AdviceRow({required this.title, required this.fact, this.action});

  final String title;
  final String fact;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: text.titleSmall?.copyWith(height: 1.25),
                ),
                Text(fact, style: text.bodySmall),
              ],
            ),
          ),
          if (action case final action?) ...[
            const SizedBox(width: 8),
            // Long labels wrap instead of squeezing out the name.
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 140),
              child: action,
            ),
          ],
        ],
      ),
    );
  }
}

/// A small button that shows when it is working.
class _RowButton extends StatefulWidget {
  const _RowButton({required this.label, required this.onPressed});

  final String label;
  final Future<void> Function() onPressed;

  @override
  State<_RowButton> createState() => _RowButtonState();
}

class _RowButtonState extends State<_RowButton> {
  bool _isBusy = false;

  @override
  Widget build(BuildContext context) => FilledButton.tonal(
    style: FilledButton.styleFrom(
      minimumSize: const Size(88, 48),
      backgroundColor: Theme.of(context).colorScheme.secondaryContainer,
      foregroundColor: Theme.of(context).colorScheme.onSecondaryContainer,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      textStyle: Theme.of(context).textTheme.labelMedium,
    ).merge(plainButtonStyle),
    onPressed: _isBusy
        ? null
        : () async {
            setState(() => _isBusy = true);
            await widget.onPressed();
            if (mounted) setState(() => _isBusy = false);
          },
    child: Text(widget.label, textAlign: TextAlign.center),
  );
}

class _SalesCard extends ConsumerWidget {
  const _SalesCard({required this.dashboard, required this.insights});

  final ShopDashboard dashboard;
  final ShopInsights insights;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tr = ref.tr;
    final text = Theme.of(context).textTheme;
    final change = insights.weekPaise - insights.lastWeekPaise;
    final amount = formatRupees(change.abs());
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(tr("Today's sales", 'आज की बिक्री'), style: text.bodyMedium),
            Text(
              formatRupees(dashboard.todaySalesPaise),
              style: text.headlineMedium,
            ),
            const SizedBox(height: 10),
            SalesChart(sales: insights.sales),
            const Divider(height: 22),
            Row(
              children: [
                Icon(
                  change < 0
                      ? Icons.trending_down_rounded
                      : Icons.trending_up_rounded,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    [
                      tr(
                        'Last 7 days: ${formatRupees(insights.weekPaise)}.',
                        'पिछले 7 दिन: ${formatRupees(insights.weekPaise)}।',
                      ),
                      if (insights.lastWeekPaise > 0)
                        change < 0
                            ? tr(
                                '$amount less than the week before.',
                                'उससे पहले के हफ़्ते से $amount कम।',
                              )
                            : tr(
                                '$amount more than the week before.',
                                'उससे पहले के हफ़्ते से $amount ज़्यादा।',
                              ),
                    ].join(' '),
                    style: text.bodyMedium,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _RestockCard extends ConsumerWidget {
  const _RestockCard(this.advice);

  final List<RestockAdvice> advice;

  Future<void> _order(BuildContext context, WidgetRef ref) async {
    final tr = ref.trNow;
    final supplier = await showModalBottomSheet<ShopSupplier>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _OrderSheet(advice: advice),
    );
    if (supplier == null || !context.mounted) return;
    final shopName =
        ref.read(shopDashboardProvider).valueOrNull?.shopName ?? '';
    final messenger = ScaffoldMessenger.of(context);
    final saved = await tryAction(
      context,
      () => ref
          .read(apiClientProvider)
          .post(
            '/shop/purchase-orders',
            body: {
              'supplier_id': supplier.id,
              'items': [
                for (final row in advice)
                  {
                    'product_id': row.product.id,
                    'quantity': row.quantity,
                    'unit_cost_paise': row.unitCostPaise,
                  },
              ],
            },
          ),
    );
    if (!saved || !context.mounted) return;
    ref.invalidate(shopPurchaseOrdersProvider);
    _refreshShop(ref);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          persist: false,
          duration: const Duration(seconds: 10),
          content: Text(
            tr(
              'Saved in Restock. Now send it to the supplier.',
              '“मँगाएँ” में जुड़ गया। अब सप्लायर को भेजें।',
            ),
          ),
          action: SnackBarAction(
            label: 'WhatsApp',
            onPressed: () => openWhatsApp(
              messenger.context,
              tr,
              phone: supplier.phone,
              message: [
                tr('Order from $shopName', '$shopName का ऑर्डर'),
                for (final row in advice)
                  '${_fullName(row.product, tr)} ${row.product.packSize} - '
                      '${row.quantity} ${row.product.unit}',
              ].join('\n'),
            ),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tr = ref.tr;
    return _Section(
      icon: Icons.local_shipping_rounded,
      title: tr('Order these soon', 'यह माल जल्दी मँगाएँ'),
      hint: tr(
        'Worked out from what you sold in 14 days.',
        '14 दिन की बिक्री देखकर बताया है।',
      ),
      children: [
        for (final row in advice.take(3))
          _AdviceRow(
            title: _fullName(row.product, tr),
            fact: _stockFact(row, tr),
            action: Text(
              '+${row.quantity} ${row.product.unit}',
              style: Theme.of(context).textTheme.labelLarge,
            ),
          ),
        const SizedBox(height: 6),
        FilledButton.icon(
          onPressed: () => _order(context, ref),
          icon: const Icon(Icons.playlist_add_check_rounded),
          label: Text(
            tr(
              advice.length == 1
                  ? 'Make order for 1 item'
                  : 'Make order for ${advice.length} items',
              '${advice.length} सामान का ऑर्डर बनाएँ',
            ),
          ),
        ),
      ],
    );
  }
}

String _stockFact(RestockAdvice row, Tr tr) {
  final stock = row.product.stockQuantity;
  if (stock <= 0) return tr('Sold out', 'ख़त्म हो गया');
  final left = tr('$stock left', '$stock बचे');
  return switch (row.daysLeft) {
    null => left,
    0 => '$left · ${tr('may finish today', 'आज ख़त्म हो सकता है')}',
    1 => '$left · ${tr('finishes in 1 day', '1 दिन चलेगा')}',
    final days => '$left · ${tr('finishes in $days days', '$days दिन चलेगा')}',
  };
}

/// Shows the whole order and asks which supplier to buy from.
class _OrderSheet extends ConsumerWidget {
  const _OrderSheet({required this.advice});

  final List<RestockAdvice> advice;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tr = ref.tr;
    final text = Theme.of(context).textTheme;
    final total = advice.fold(
      0,
      (sum, row) => sum + row.quantity * row.unitCostPaise,
    );
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(tr('Your order', 'आपका ऑर्डर'), style: text.titleLarge),
            for (final row in advice)
              _AdviceRow(
                title: _fullName(row.product, tr),
                fact: _stockFact(row, tr),
                action: Text(
                  '${row.quantity} ${row.product.unit}',
                  style: text.labelLarge,
                ),
              ),
            const Divider(),
            Text(
              tr(
                'About ${formatRupees(total)} at your last buying price',
                'पिछली ख़रीद के दाम से लगभग ${formatRupees(total)}',
              ),
              style: text.bodyMedium,
            ),
            const SizedBox(height: 12),
            Text(tr('Buy from', 'किससे मँगाना है?'), style: text.titleMedium),
            AsyncPanel(
              value: ref.watch(shopSuppliersProvider),
              onRetry: () => ref.invalidate(shopSuppliersProvider),
              builder: (suppliers) => suppliers.isEmpty
                  ? Text(tr('No supplier yet.', 'अभी कोई सप्लायर नहीं है।'))
                  : Column(
                      children: [
                        for (final supplier in suppliers)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.warehouse_outlined),
                            title: Text(supplier.name),
                            subtitle: Text(supplier.area),
                            trailing: const Icon(Icons.chevron_right_rounded),
                            onTap: () => Navigator.pop(context, supplier),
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

/// Changes a price and offers to put the old one back.
Future<void> _setPrice(
  BuildContext context,
  WidgetRef ref,
  Product product,
  int paise,
) async {
  final tr = ref.trNow;
  final container = ProviderScope.containerOf(context, listen: false);
  final messenger = ScaffoldMessenger.of(context);
  Future<void> save(int price) async {
    await container
        .read(apiClientProvider)
        .post(
          '/shop/products/${product.id}/price',
          body: {'price_paise': price},
        );
    container
      ..invalidate(shopInsightsProvider)
      ..invalidate(shopInventoryProvider);
  }

  if (!await tryAction(context, () => save(paise))) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        persist: false,
        duration: const Duration(seconds: 6),
        content: Text(
          '${product.name}: ${tr('new price', 'नया दाम')} ${formatRupees(paise)}',
        ),
        action: SnackBarAction(
          label: tr('Undo', 'वापस करें'),
          onPressed: () async {
            try {
              await save(product.pricePaise);
            } on Object catch (error) {
              messenger.showSnackBar(SnackBar(content: Text('$error')));
            }
          },
        ),
      ),
    );
}

class _PriceCard extends ConsumerWidget {
  const _PriceCard(this.insights);

  final ShopInsights insights;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tr = ref.tr;
    final lowest = insights.lowestPriceCount;
    final compared = insights.comparedCount;
    return _Section(
      icon: Icons.sell_rounded,
      title: tr('Price check', 'दाम की जाँच'),
      hint: tr(
        'You have the lowest price on $lowest of $compared items. Lower prices get you more list orders.',
        '$compared में से $lowest सामान पर आपका दाम सबसे कम है। कम दाम से लिस्ट वाले ऑर्डर ज़्यादा मिलते हैं।',
      ),
      children: [
        for (final row in insights.priceChecks.take(3))
          _AdviceRow(
            title: _fullName(row.product, tr),
            fact: tr(
              'You ${formatRupees(row.product.pricePaise)} · nearby ${formatRupees(row.lowestPaise)}',
              'आपका ${formatRupees(row.product.pricePaise)} · पास में ${formatRupees(row.lowestPaise)}',
            ),
            action: _RowButton(
              label: tr(
                'Sell at ${formatRupees(row.lowestPaise)}',
                '${formatRupees(row.lowestPaise)} करें',
              ),
              onPressed: () =>
                  _setPrice(context, ref, row.product, row.lowestPaise),
            ),
          ),
      ],
    );
  }
}

class _ExpiryCard extends ConsumerWidget {
  const _ExpiryCard(this.offers);

  final List<ExpiryOffer> offers;

  Future<void> _remove(
    BuildContext context,
    WidgetRef ref,
    Product product,
  ) async {
    final tr = ref.trNow;
    final confirmed = await confirmAction(
      context,
      title: tr('Take it off the shelf?', 'शेल्फ़ से हटा दें?'),
      message: tr(
        'All ${product.stockQuantity} of ${product.name} will leave your stock.',
        '${product.name} के सभी ${product.stockQuantity} स्टॉक से हट जाएँगे।',
      ),
      yes: tr('Remove', 'हटाएँ'),
      no: tr('Not now', 'अभी नहीं'),
    );
    if (!confirmed || !context.mounted) return;
    if (await tryAction(
      context,
      () => ref
          .read(apiClientProvider)
          .post(
            '/shop/products/${product.id}/stock',
            body: {'delta': -product.stockQuantity},
          ),
    )) {
      if (context.mounted) _refreshShop(ref);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tr = ref.tr;
    return _Section(
      icon: Icons.event_busy_rounded,
      title: tr('Sell before it expires', 'ख़राब होने से पहले बेचें'),
      hint: tr(
        'A 20% offer now is better than a full loss later.',
        'बाद के पूरे नुकसान से अभी 20% की छूट अच्छी है।',
      ),
      children: [
        for (final row in offers.take(4))
          _AdviceRow(
            title: _fullName(row.product, tr),
            fact:
                '${switch (row.daysLeft) {
                  < 0 => tr('Expired', 'तारीख़ निकल गई'),
                  0 => tr('Expires today', 'आज आख़िरी दिन'),
                  1 => tr('1 day left', '1 दिन बाकी'),
                  final days => tr('$days days left', '$days दिन बाकी'),
                }} · ${tr('${row.product.stockQuantity} in stock', 'स्टॉक ${row.product.stockQuantity}')}',
            action: switch (row.offerPaise) {
              final paise? => _RowButton(
                label: tr(
                  'Offer ${formatRupees(paise)}',
                  '${formatRupees(paise)} में दें',
                ),
                onPressed: () => _setPrice(context, ref, row.product, paise),
              ),
              null => _RowButton(
                label: tr('Remove', 'हटाएँ'),
                onPressed: () => _remove(context, ref, row.product),
              ),
            },
          ),
      ],
    );
  }
}

class _DemandCard extends ConsumerWidget {
  const _DemandCard(this.items);

  final List<MissedDemandItem> items;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tr = ref.tr;
    return _Section(
      icon: Icons.lightbulb_rounded,
      title: tr('Customers looked for', 'ग्राहकों ने यह ढूँढा'),
      hint: tr(
        'You do not have these. Keep them to get these orders.',
        'यह आपके पास नहीं है। रखेंगे तो ये ऑर्डर आपको मिलेंगे।',
      ),
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final item in items.take(6))
              InfoPill(
                icon: Icons.search_rounded,
                label: '${item.displayName} × ${item.demandCount}',
              ),
          ],
        ),
      ],
    );
  }
}

class _CustomersCard extends ConsumerWidget {
  const _CustomersCard(this.insights);

  final ShopInsights insights;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tr = ref.tr;
    final total = insights.customerCount;
    final repeat = insights.repeatCustomerCount;
    return _Section(
      icon: Icons.groups_rounded,
      title: tr('Your customers this month', 'इस महीने के ग्राहक'),
      hint: total == 0
          ? tr(
              'Your first order will show here.',
              'पहला ऑर्डर आते ही यहाँ दिखेगा।',
            )
          : tr(
              '$repeat of $total customers ordered again.',
              '$total में से $repeat ग्राहकों ने फिर से ऑर्डर किया।',
            ),
      children: [
        if (insights.topItems.isNotEmpty)
          Text(
            tr('Best sellers', 'सबसे ज़्यादा बिका'),
            style: Theme.of(context).textTheme.titleSmall,
          ),
        for (final item in insights.topItems)
          _AdviceRow(
            title: item.name,
            fact: tr(
              '${formatQuantity(item.quantity)} sold',
              '${formatQuantity(item.quantity)} बिके',
            ),
            action: Text(
              formatRupees(item.salesPaise),
              style: Theme.of(context).textTheme.labelLarge,
            ),
          ),
      ],
    );
  }
}

/// How many products need a look, one tap from the stock page.
class _StockCard extends ConsumerWidget {
  const _StockCard(this.dashboard);

  final ShopDashboard dashboard;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tr = ref.tr;
    final text = Theme.of(context).textTheme;
    return Card(
      child: InkWell(
        onTap: () => context.go('/shop/inventory'),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (label, items) in [
                (tr('Low stock', 'कम बचा'), dashboard.lowStock),
                (tr('Sold out', 'ख़त्म'), dashboard.outOfStock),
                (tr('Not selling', 'नहीं बिक रहा'), dashboard.deadStock),
              ])
                Expanded(
                  child: Column(
                    children: [
                      Text(
                        // The server lists at most 20.
                        items.length < 20 ? '${items.length}' : '20+',
                        style: text.titleLarge,
                      ),
                      Text(
                        label,
                        textAlign: TextAlign.center,
                        style: text.bodySmall,
                      ),
                    ],
                  ),
                ),
              const Icon(Icons.chevron_right_rounded),
            ],
          ),
        ),
      ),
    );
  }
}
