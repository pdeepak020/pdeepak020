import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/models.dart';
import '../core/providers.dart';
import '../core/texts.dart';
import '../widgets/common.dart';

class ShopkeeperDashboardScreen extends ConsumerWidget {
  const ShopkeeperDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final useHindi = ref.watch(preferencesProvider).useHindi;
    final dashboard = ref.watch(shopDashboardProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          localizedText('Shop dashboard', 'दुकान डैशबोर्ड', useHindi: useHindi),
        ),
        actions: [
          IconButton(
            tooltip: localizedText('Refresh', 'रिफ़्रेश', useHindi: useHindi),
            onPressed: () => ref.invalidate(shopDashboardProvider),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: dashboard.when(
        loading: () => const LoadingPanel(),
        error: (error, stack) => ErrorPanel(
          message: '$error',
          onRetry: () => ref.invalidate(shopDashboardProvider),
        ),
        data: (value) => RefreshIndicator(
          onRefresh: () async => ref.invalidate(shopDashboardProvider),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
            children: [
              Text(
                value.shopName,
                style: Theme.of(context).textTheme.headlineSmall
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(
                localizedText(
                  'Your morning stock and order summary',
                  'आज के ऑर्डर और स्टॉक की जानकारी',
                  useHindi: useHindi,
                ),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  _MetricCard(
                    label: localizedText(
                      "Today's sales",
                      'आज की बिक्री',
                      useHindi: useHindi,
                    ),
                    value: formatRupees(value.todaySalesPaise),
                    icon: Icons.currency_rupee_rounded,
                  ),
                  _MetricCard(
                    label: localizedText(
                      "Today's orders",
                      'आज के ऑर्डर',
                      useHindi: useHindi,
                    ),
                    value: '${value.todayOrders}',
                    icon: Icons.receipt_long_outlined,
                  ),
                  _MetricCard(
                    label: localizedText(
                      'Need your reply',
                      'जवाब देना है',
                      useHindi: useHindi,
                    ),
                    value: '${value.pendingOrders}',
                    icon: Icons.pending_actions_rounded,
                    onTap: () => context.go('/shop/orders'),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Text(
                localizedText('Quick actions', 'जल्दी काम', useHindi: useHindi),
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _ActionChip(
                    icon: Icons.inventory_2_outlined,
                    label: localizedText(
                      'Inventory',
                      'स्टॉक',
                      useHindi: useHindi,
                    ),
                    onTap: () => context.go('/shop/inventory'),
                  ),
                  _ActionChip(
                    icon: Icons.add_box_outlined,
                    label: localizedText(
                      'Restock',
                      'नया स्टॉक',
                      useHindi: useHindi,
                    ),
                    onTap: () => context.go('/shop/reorders'),
                  ),
                  _ActionChip(
                    icon: Icons.bar_chart_rounded,
                    label: localizedText(
                      'Earnings',
                      'कमाई',
                      useHindi: useHindi,
                    ),
                    onTap: () => context.go('/shop/earnings'),
                  ),
                  _ActionChip(
                    icon: Icons.storefront_outlined,
                    label: localizedText(
                      'Shop details',
                      'दुकान की जानकारी',
                      useHindi: useHindi,
                    ),
                    onTap: () => context.go('/shop/profile'),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              _InventoryAlertSection(
                title: localizedText(
                  'Low stock',
                  'कम स्टॉक',
                  useHindi: useHindi,
                ),
                items: value.lowStock,
                icon: Icons.warning_amber_rounded,
                emptyText: localizedText(
                  'No low-stock items',
                  'कम स्टॉक का सामान नहीं',
                  useHindi: useHindi,
                ),
                useHindi: useHindi,
                onViewAll: () => context.go('/shop/inventory'),
              ),
              _InventoryAlertSection(
                title: localizedText(
                  'Out of stock',
                  'स्टॉक ख़त्म',
                  useHindi: useHindi,
                ),
                items: value.outOfStock,
                icon: Icons.remove_shopping_cart_outlined,
                emptyText: localizedText(
                  'Nothing is out of stock',
                  'कोई सामान स्टॉक से बाहर नहीं',
                  useHindi: useHindi,
                ),
                useHindi: useHindi,
                onViewAll: () => context.go('/shop/inventory'),
              ),
              _InventoryAlertSection(
                title: localizedText(
                  'Expiry within 30 days',
                  '30 दिनों में एक्सपायर',
                  useHindi: useHindi,
                ),
                items: value.expiringSoon,
                icon: Icons.event_busy_outlined,
                emptyText: localizedText(
                  'No expiry alerts',
                  'एक्सपायरी की चेतावनी नहीं',
                  useHindi: useHindi,
                ),
                useHindi: useHindi,
                onViewAll: () => context.go('/shop/inventory'),
              ),
              _InventoryAlertSection(
                title: localizedText(
                  'No recent sales',
                  'हाल में बिक्री नहीं',
                  useHindi: useHindi,
                ),
                items: value.deadStock,
                icon: Icons.snooze_outlined,
                emptyText: localizedText(
                  'No dead-stock items',
                  'बिना बिक्री वाला स्टॉक नहीं',
                  useHindi: useHindi,
                ),
                useHindi: useHindi,
                onViewAll: () => context.go('/shop/inventory'),
              ),
              Card(
                margin: const EdgeInsets.only(top: 12),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.trending_up_rounded),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              localizedText(
                                'Items customers asked for',
                                'ग्राहकों की माँग',
                                useHindi: useHindi,
                              ),
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w800),
                            ),
                          ),
                        ],
                      ),
                      if (value.missedDemand.isEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: Text(
                            localizedText(
                              'As customers search for items you do not carry, suggestions will show here.',
                              'ग्राहक जिन सामानों को खोजेंगे और आपके पास नहीं होंगे, वे यहाँ दिखेंगे।',
                              useHindi: useHindi,
                            ),
                          ),
                        )
                      else
                        for (final item in value.missedDemand)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(item.displayName),
                            subtitle: Text(
                              '${item.demandCount} ${localizedText('requests', 'बार माँगा', useHindi: useHindi)}',
                            ),
                            trailing: const Icon(
                              Icons.arrow_forward_ios,
                              size: 16,
                            ),
                            onTap: () => context.go('/shop/inventory'),
                          ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.label,
    required this.value,
    required this.icon,
    this.onTap,
  });

  final String label;
  final String value;
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 160,
    child: Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: Theme.of(context).colorScheme.primary),
              const SizedBox(height: 9),
              Text(
                value,
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 2),
              Text(label, maxLines: 2, overflow: TextOverflow.ellipsis),
            ],
          ),
        ),
      ),
    ),
  );
}

class _ActionChip extends StatelessWidget {
  const _ActionChip({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ActionChip(
    avatar: Icon(icon, size: 18),
    label: Text(label),
    onPressed: onTap,
  );
}

class _InventoryAlertSection extends StatelessWidget {
  const _InventoryAlertSection({
    required this.title,
    required this.items,
    required this.icon,
    required this.emptyText,
    required this.useHindi,
    required this.onViewAll,
  });

  final String title;
  final List<ShopInventoryProduct> items;
  final IconData icon;
  final String emptyText;
  final bool useHindi;
  final VoidCallback onViewAll;

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(top: 12),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
      child: Column(
        children: [
          Row(
            children: [
              Icon(icon, color: Theme.of(context).colorScheme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              TextButton(
                onPressed: onViewAll,
                child: Text(localizedText('View', 'देखें', useHindi: useHindi)),
              ),
            ],
          ),
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(emptyText),
              ),
            )
          else
            for (final item in items.take(4))
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(item.product.name),
                subtitle: Text(
                  '${item.product.stockQuantity} ${item.product.unit}',
                ),
                trailing: Text(formatRupees(item.product.pricePaise)),
              ),
        ],
      ),
    ),
  );
}
