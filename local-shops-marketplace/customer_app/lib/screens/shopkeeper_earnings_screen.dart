import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/providers.dart';
import '../core/texts.dart';
import '../widgets/common.dart';

class ShopkeeperEarningsScreen extends ConsumerWidget {
  const ShopkeeperEarningsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final useHindi = ref.watch(preferencesProvider).useHindi;
    final earnings = ref.watch(shopEarningsProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(localizedText('Earnings', 'कमाई', useHindi: useHindi)),
        actions: [
          IconButton(
            tooltip: localizedText('Refresh', 'ताज़ा करें', useHindi: useHindi),
            onPressed: () => ref.invalidate(shopEarningsProvider),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: earnings.when(
        loading: () => const LoadingPanel(),
        error: (error, stack) => ErrorPanel(
          message: '$error',
          onRetry: () => ref.invalidate(shopEarningsProvider),
        ),
        data: (value) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            Text(
              localizedText(
                'Last ${value.periodDays} days',
                'पिछले ${value.periodDays} दिन',
                useHindi: useHindi,
              ),
              style: Theme.of(context).textTheme.headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 14),
            _EarningsMetric(
              label: localizedText(
                'Delivered sales',
                'डिलीवर हुई बिक्री',
                useHindi: useHindi,
              ),
              amount: value.grossSalesPaise,
              icon: Icons.point_of_sale_rounded,
            ),
            const SizedBox(height: 8),
            _EarningsMetric(
              label:
                  '${localizedText('Marketplace commission', 'मार्केटप्लेस कमीशन', useHindi: useHindi)} · ${value.commissionPercent}%',
              amount: value.commissionPaise,
              icon: Icons.percent_rounded,
            ),
            const SizedBox(height: 8),
            _EarningsMetric(
              label: localizedText(
                'Estimated payout',
                'अनुमानित भुगतान',
                useHindi: useHindi,
              ),
              amount: value.payoutEstimatePaise,
              icon: Icons.account_balance_wallet_outlined,
              highlighted: true,
            ),
            const SizedBox(height: 8),
            Text(
              localizedText(
                'Estimate only. No payout is initiated from this screen.',
                'यह केवल अनुमान है। यहाँ से भुगतान नहीं भेजा जाता।',
                useHindi: useHindi,
              ),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 20),
            Text(
              localizedText(
                'Sales by day',
                'दिन के हिसाब से बिक्री',
                useHindi: useHindi,
              ),
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            if (value.dailySales.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Text(
                    localizedText(
                      'Delivered orders will appear here.',
                      'डिलीवर हुए ऑर्डर यहाँ दिखेंगे।',
                      useHindi: useHindi,
                    ),
                  ),
                ),
              )
            else
              for (final day in value.dailySales.reversed)
                Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    leading: const CircleAvatar(
                      child: Icon(Icons.calendar_today_outlined),
                    ),
                    title: Text(day.date),
                    subtitle: Text(
                      '${day.orderCount} ${localizedText('delivered orders', 'डिलीवर ऑर्डर', useHindi: useHindi)} · ${localizedText('commission', 'कमीशन', useHindi: useHindi)} ${formatRupees(day.commissionPaise)}',
                    ),
                    trailing: Text(
                      formatRupees(day.payoutEstimatePaise),
                      style: Theme.of(context).textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

class _EarningsMetric extends StatelessWidget {
  const _EarningsMetric({
    required this.label,
    required this.amount,
    required this.icon,
    this.highlighted = false,
  });

  final String label;
  final int amount;
  final IconData icon;
  final bool highlighted;

  @override
  Widget build(BuildContext context) => Card(
    color: highlighted ? Theme.of(context).colorScheme.primaryContainer : null,
    child: ListTile(
      leading: Icon(icon, color: Theme.of(context).colorScheme.primary),
      title: Text(label),
      trailing: Text(
        formatRupees(amount),
        style: Theme.of(context).textTheme.titleMedium
            ?.copyWith(fontWeight: FontWeight.w800),
      ),
    ),
  );
}
