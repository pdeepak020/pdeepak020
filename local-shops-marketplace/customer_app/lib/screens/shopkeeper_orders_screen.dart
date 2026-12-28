import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/api_client.dart';
import '../core/models.dart';
import '../core/providers.dart';
import '../core/texts.dart';
import '../widgets/common.dart';

class ShopkeeperOrdersScreen extends ConsumerStatefulWidget {
  const ShopkeeperOrdersScreen({super.key});

  @override
  ConsumerState<ShopkeeperOrdersScreen> createState() =>
      _ShopkeeperOrdersScreenState();
}

class _ShopkeeperOrdersScreenState
    extends ConsumerState<ShopkeeperOrdersScreen> {
  final Set<int> _busyOrderIds = {};

  Future<void> _updateOrder(
    ShopOrderRecord order,
    String action, {
    String? status,
    bool useHindi = false,
  }) async {
    setState(() => _busyOrderIds.add(order.id));
    try {
      final api = ref.read(apiClientProvider);
      if (action == 'decision') {
        await api.post(
          '/shop/orders/${order.id}/decision',
          body: {'decision': status},
        );
      } else {
        await api.post(
          '/shop/orders/${order.id}/status',
          body: {'status': status},
        );
      }
      ref.invalidate(shopOrdersProvider);
      ref.invalidate(shopDashboardProvider);
      ref.invalidate(shopInventoryProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              localizedText(
                'Order updated.',
                'ऑर्डर अपडेट हो गया।',
                useHindi: useHindi,
              ),
            ),
          ),
        );
      }
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      if (mounted) setState(() => _busyOrderIds.remove(order.id));
    }
  }

  Future<void> _rejectOrder(ShopOrderRecord order, bool useHindi) async {
    final shouldReject = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          localizedText(
            'Reject this order?',
            'ऑर्डर मना करें?',
            useHindi: useHindi,
          ),
        ),
        content: Text(
          localizedText(
            'The customer will be notified and this split checkout will be cancelled.',
            'ग्राहक को जानकारी मिलेगी और यह पूरा बँटा ऑर्डर रद्द हो जाएगा।',
            useHindi: useHindi,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(
              localizedText('Keep order', 'ऑर्डर रखें', useHindi: useHindi),
            ),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              localizedText('Reject', 'मना करें', useHindi: useHindi),
            ),
          ),
        ],
      ),
    );
    if (shouldReject == true && mounted) {
      await _updateOrder(
        order,
        'decision',
        status: 'reject',
        useHindi: useHindi,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final useHindi = ref.watch(preferencesProvider).useHindi;
    final orders = ref.watch(shopOrdersProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(localizedText('Orders', 'ऑर्डर', useHindi: useHindi)),
        actions: [
          IconButton(
            tooltip: localizedText('Refresh', 'रिफ़्रेश', useHindi: useHindi),
            onPressed: () => ref.invalidate(shopOrdersProvider),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: orders.when(
        loading: () => const LoadingPanel(),
        error: (error, stack) => ErrorPanel(
          message: '$error',
          onRetry: () => ref.invalidate(shopOrdersProvider),
        ),
        data: (items) {
          final pending = items.where((order) => order.status == 'pending');
          final other = items.where((order) => order.status != 'pending');
          final sorted = [...pending, ...other];
          if (sorted.isEmpty) {
            return EmptyPanel(
              title: localizedText(
                'No shop orders yet',
                'अभी कोई ऑर्डर नहीं',
                useHindi: useHindi,
              ),
              message: localizedText(
                'New customer orders will appear here.',
                'ग्राहकों के नए ऑर्डर यहाँ दिखेंगे।',
                useHindi: useHindi,
              ),
              icon: Icons.receipt_long_outlined,
            );
          }
          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(shopOrdersProvider),
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              itemCount: sorted.length,
              separatorBuilder: (context, index) => const SizedBox(height: 10),
              itemBuilder: (context, index) => _ShopOrderCard(
                order: sorted[index],
                isBusy: _busyOrderIds.contains(sorted[index].id),
                useHindi: useHindi,
                onAccept: () => _updateOrder(
                  sorted[index],
                  'decision',
                  status: 'accept',
                  useHindi: useHindi,
                ),
                onReject: () => _rejectOrder(sorted[index], useHindi),
                onPacking: () => _updateOrder(
                  sorted[index],
                  'status',
                  status: 'packing',
                  useHindi: useHindi,
                ),
                onReady: () => _updateOrder(
                  sorted[index],
                  'status',
                  status: 'ready',
                  useHindi: useHindi,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _ShopOrderCard extends StatelessWidget {
  const _ShopOrderCard({
    required this.order,
    required this.isBusy,
    required this.useHindi,
    required this.onAccept,
    required this.onReject,
    required this.onPacking,
    required this.onReady,
  });

  final ShopOrderRecord order;
  final bool isBusy;
  final bool useHindi;
  final VoidCallback onAccept;
  final VoidCallback onReject;
  final VoidCallback onPacking;
  final VoidCallback onReady;

  String _statusLabel() => switch (order.status) {
    'pending' => localizedText(
      'Needs confirmation',
      'पुष्टि बाकी',
      useHindi: useHindi,
    ),
    'confirmed' => localizedText('Confirmed', 'पुष्टि हुई', useHindi: useHindi),
    'packing' => localizedText('Packing', 'पैक हो रहा है', useHindi: useHindi),
    'ready' => localizedText(
      'Ready for pickup',
      'पिकअप के लिए तैयार',
      useHindi: useHindi,
    ),
    'picked_up' => localizedText(
      'Picked up',
      'पिकअप हो गया',
      useHindi: useHindi,
    ),
    'delivered' => localizedText('Delivered', 'डिलीवर हुआ', useHindi: useHindi),
    'cancelled' => localizedText('Cancelled', 'रद्द', useHindi: useHindi),
    _ => order.status,
  };

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${localizedText('Order', 'ऑर्डर', useHindi: useHindi)} #${order.id}',
                    style: Theme.of(context).textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
                Chip(
                  label: Text(_statusLabel()),
                  backgroundColor: order.status == 'pending'
                      ? colors.tertiaryContainer
                      : null,
                ),
              ],
            ),
            Text(
              '${order.items.length} ${localizedText('items', 'सामान', useHindi: useHindi)} · ${formatRupees(order.totalPaise)}',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: colors.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
            const Divider(height: 24),
            for (final item in order.items)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  children: [
                    Expanded(child: Text(item.name)),
                    Text('${item.quantity} ${item.unit}'),
                    const SizedBox(width: 8),
                    Text(formatRupees(item.lineTotalPaise)),
                  ],
                ),
              ),
            if (order.rejectionReason != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  order.rejectionReason!,
                  style: TextStyle(color: colors.error),
                ),
              ),
            if (order.events.isNotEmpty) ...[
              const Divider(height: 24),
              for (final event in order.events.take(3))
                Padding(
                  padding: const EdgeInsets.only(bottom: 5),
                  child: Row(
                    children: [
                      const Icon(Icons.schedule_outlined, size: 16),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          event.message,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (event.createdAt != null)
                        Text(
                          TimeOfDay.fromDateTime(event.createdAt!)
                              .format(context),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                    ],
                  ),
                ),
            ],
            if (order.status == 'pending') ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: isBusy ? null : onReject,
                      child: Text(
                        localizedText('Reject', 'मना करें', useHindi: useHindi),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: isBusy ? null : onAccept,
                      icon: isBusy
                          ? const SizedBox(
                              height: 18,
                              width: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.check_rounded),
                      label: Text(
                        localizedText(
                          'Accept order',
                          'ऑर्डर लें',
                          useHindi: useHindi,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ] else if (order.status == 'confirmed')
              _OrderActionButton(
                isBusy: isBusy,
                onPressed: onPacking,
                label: localizedText(
                  'Start packing',
                  'पैक करना शुरू करें',
                  useHindi: useHindi,
                ),
              )
            else if (order.status == 'packing')
              _OrderActionButton(
                isBusy: isBusy,
                onPressed: onReady,
                label: localizedText(
                  'Mark ready for pickup',
                  'पिकअप के लिए तैयार',
                  useHindi: useHindi,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _OrderActionButton extends StatelessWidget {
  const _OrderActionButton({
    required this.isBusy,
    required this.onPressed,
    required this.label,
  });

  final bool isBusy;
  final VoidCallback onPressed;
  final String label;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: FilledButton(
      onPressed: isBusy ? null : onPressed,
      child: isBusy
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Text(label),
    ),
  );
}
