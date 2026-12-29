import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/api_client.dart';
import '../core/delivery_models.dart';
import '../core/design.dart';
import '../core/providers.dart';
import '../core/texts.dart';
import '../widgets/account_actions.dart';
import '../widgets/common.dart';
import '../widgets/tracking_card.dart';

class RiderScreen extends ConsumerStatefulWidget {
  const RiderScreen({super.key});

  @override
  ConsumerState<RiderScreen> createState() => _RiderScreenState();
}

class _RiderScreenState extends ConsumerState<RiderScreen> {
  final Set<int> _busy = {};

  void _refresh() {
    ref.invalidate(availableDeliveriesProvider);
    ref.invalidate(myDeliveriesProvider);
    ref.invalidate(riderRoutesProvider);
    ref.invalidate(riderSummaryProvider);
  }

  Future<void> _send(int id, String path, [Object? body]) async {
    setState(() => _busy.add(id));
    try {
      await ref
          .read(apiClientProvider)
          .post('/rider/deliveries/$id/$path', body: body);
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      if (mounted) {
        setState(() => _busy.remove(id));
        _refresh();
      }
    }
  }

  Future<void> _deliver(RiderDelivery delivery, bool useHindi) async {
    final cash = delivery.cashPaise > 0;
    final amount = formatRupees(delivery.cashPaise);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          localizedText(
            'Complete delivery?',
            'डिलीवरी पूरी करें?',
            useHindi: useHindi,
          ),
        ),
        content: Text(
          cash
              ? localizedText(
                  'Confirm that you handed over the items and collected $amount in cash.',
                  'पुष्टि करें कि सामान दे दिया और $amount नकद ले लिया।',
                  useHindi: useHindi,
                )
              : localizedText(
                  'Confirm that you handed over the items. Do not collect cash.',
                  'पुष्टि करें कि सामान दे दिया। नकद न लें।',
                  useHindi: useHindi,
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(
              localizedText('Not yet', 'अभी नहीं', useHindi: useHindi),
            ),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              localizedText('Delivered', 'डिलीवर हुआ', useHindi: useHindi),
            ),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await _send(delivery.id, 'status', {
        'status': 'delivered',
        'cash_collected': cash,
      });
    }
  }

  Widget _list(
    AsyncValue<List<RiderDelivery>> deliveries,
    bool useHindi, {
    required bool mine,
  }) => deliveries.when(
    loading: () => const LoadingPanel(),
    error: (error, stack) => ErrorPanel(message: '$error', onRetry: _refresh),
    data: (items) {
      if (items.isEmpty) {
        return EmptyPanel(
          icon: Icons.delivery_dining_rounded,
          title: mine
              ? localizedText(
                  'No deliveries yet',
                  'अभी कोई डिलीवरी नहीं',
                  useHindi: useHindi,
                )
              : localizedText(
                  'Nothing to pick up',
                  'अभी कोई पिकअप नहीं',
                  useHindi: useHindi,
                ),
          message: mine
              ? localizedText(
                  'Accept one from the Available tab.',
                  '“उपलब्ध” टैब से डिलीवरी लें।',
                  useHindi: useHindi,
                )
              : localizedText(
                  'Orders appear here once a shop has packed them. Tap refresh to check.',
                  'दुकान के पैक करने पर ऑर्डर यहाँ दिखेंगे। देखने के लिए ताज़ा करें।',
                  useHindi: useHindi,
                ),
        );
      }
      final sorted = [
        ...items.where((item) => item.isActive),
        ...items.where((item) => item.isPacking),
        ...items.where((item) => !item.isActive && !item.isPacking),
      ];
      return RefreshIndicator(
        onRefresh: () async => _refresh(),
        child: ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: sorted.length,
          separatorBuilder: (context, index) => const SizedBox(height: 10),
          itemBuilder: (context, index) {
            final item = sorted[index];
            return _DeliveryCard(
              delivery: item,
              mine: mine,
              useHindi: useHindi,
              busy: _busy.contains(item.id),
              onClaim: () => _send(item.id, 'claim'),
              onPickUp: () => _send(item.id, 'status', {'status': 'picked_up'}),
              onDeliver: () => _deliver(item, useHindi),
            );
          },
        ),
      );
    },
  );

  Widget _routes() {
    final tr = ref.tr;
    return AsyncPanel(
      value: ref.watch(riderRoutesProvider),
      onRetry: () => ref.invalidate(riderRoutesProvider),
      builder: (routes) => routes.isEmpty
          ? EmptyPanel(
              icon: Icons.route_rounded,
              title: tr('No route yet', 'अभी कोई रास्ता नहीं'),
              message: tr(
                'Accept a delivery to see the best order of shops.',
                'डिलीवरी लें, फिर दुकानों का सही क्रम दिखेगा।',
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                for (final route in routes) ...[
                  Text(
                    '${route.address}\n${route.area}',
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 8),
                  TrackingCard(tracking: route.tracking, forRider: true),
                  const SizedBox(height: 18),
                ],
              ],
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final useHindi = ref.watch(preferencesProvider).useHindi;
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            localizedText('Deliveries', 'डिलीवरी', useHindi: useHindi),
          ),
          actions: [
            IconButton(
              tooltip: localizedText(
                'Refresh',
                'ताज़ा करें',
                useHindi: useHindi,
              ),
              onPressed: _refresh,
              icon: const Icon(Icons.refresh_rounded),
            ),
            const AccountActions(),
          ],
          bottom: TabBar(
            tabs: [
              Tab(
                text: localizedText('Available', 'उपलब्ध', useHindi: useHindi),
              ),
              Tab(text: localizedText('Route', 'रास्ता', useHindi: useHindi)),
              Tab(
                text: localizedText(
                  'My deliveries',
                  'मेरी डिलीवरी',
                  useHindi: useHindi,
                ),
              ),
            ],
          ),
        ),
        body: Column(
          children: [
            const _TodayCard(),
            Expanded(
              child: TabBarView(
                children: [
                  _list(
                    ref.watch(availableDeliveriesProvider),
                    useHindi,
                    mine: false,
                  ),
                  _routes(),
                  _list(ref.watch(myDeliveriesProvider), useHindi, mine: true),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Today's work, and the cash to hand over at the end of the day.
class _TodayCard extends ConsumerWidget {
  const _TodayCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tr = ref.tr;
    final summary = ref.watch(riderSummaryProvider).valueOrNull;
    if (summary == null) return const SizedBox.shrink();
    final text = Theme.of(context).textTheme;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        gradient: Brand.greenGradient,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (value, label) in [
            ('${summary.todayDeliveries}', tr('Done today', 'आज पूरी')),
            ('${summary.weekDeliveries}', tr('In 7 days', '7 दिन में')),
            (
              formatRupees(summary.todayCashPaise),
              tr('Cash to hand over', 'जमा करने का नकद'),
            ),
          ])
            Expanded(
              child: Column(
                children: [
                  FittedBox(
                    child: Text(
                      value,
                      style: text.titleLarge?.copyWith(color: Colors.white),
                    ),
                  ),
                  Text(
                    label,
                    textAlign: TextAlign.center,
                    style: text.bodySmall?.copyWith(color: Colors.white),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _DeliveryCard extends StatelessWidget {
  const _DeliveryCard({
    required this.delivery,
    required this.mine,
    required this.useHindi,
    required this.busy,
    required this.onClaim,
    required this.onPickUp,
    required this.onDeliver,
  });

  final RiderDelivery delivery;
  final bool mine;
  final bool useHindi;
  final bool busy;
  final VoidCallback onClaim;
  final VoidCallback onPickUp;
  final VoidCallback onDeliver;

  @override
  Widget build(BuildContext context) {
    final status = switch (delivery.status) {
      'ready' => localizedText(
        'Ready for pickup',
        'पिकअप के लिए तैयार',
        useHindi: useHindi,
      ),
      'picked_up' => localizedText(
        'On the way',
        'रास्ते में',
        useHindi: useHindi,
      ),
      'delivered' => localizedText(
        'Delivered',
        'डिलीवर हुआ',
        useHindi: useHindi,
      ),
      'cancelled' => localizedText('Cancelled', 'रद्द', useHindi: useHindi),
      _ => localizedText(
        'Shop is still packing',
        'दुकान पैक कर रही है',
        useHindi: useHindi,
      ),
    };
    final (label, action) = !mine
        ? (
            localizedText('Accept delivery', 'डिलीवरी लें', useHindi: useHindi),
            onClaim,
          )
        : delivery.status == 'ready'
        ? (
            localizedText(
              'Picked up from shop',
              'दुकान से ले लिया',
              useHindi: useHindi,
            ),
            onPickUp,
          )
        : (
            localizedText('Mark delivered', 'डिलीवर हुआ', useHindi: useHindi),
            onDeliver,
          );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${localizedText('Order', 'ऑर्डर', useHindi: useHindi)} #${delivery.id} · $status',
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 10),
            _Line(
              Icons.storefront_outlined,
              '${delivery.shopName}\n${delivery.shopAddress}',
            ),
            _Line(
              Icons.location_on_outlined,
              [?delivery.address, delivery.area].join('\n'),
            ),
            if (delivery.customerPhone != null)
              _Line(
                Icons.phone_outlined,
                [
                  if (delivery.customerName?.isNotEmpty == true)
                    delivery.customerName!,
                  delivery.customerPhone!,
                ].join(' · '),
              ),
            if (delivery.slot != 'asap')
              _Line(Icons.schedule_rounded, delivery.slot),
            for (final item
                in delivery.isActive || delivery.isPacking
                    ? delivery.items
                    : const [])
              _Line(
                Icons.shopping_basket_outlined,
                '${item.name} · ${item.quantity.toStringAsFixed(item.quantity % 1 == 0 ? 0 : 1)} ${item.unit}',
              ),
            if (!mine)
              _Line(
                Icons.shopping_basket_outlined,
                '${delivery.itemCount} ${localizedText('items', 'सामान', useHindi: useHindi)}',
              ),
            if (delivery.isActive)
              _Line(
                Icons.payments_outlined,
                delivery.cashPaise > 0
                    ? '${localizedText('Collect cash', 'नकद लें', useHindi: useHindi)}: ${formatRupees(delivery.cashPaise)}'
                    : localizedText(
                        'Already paid online',
                        'ऑनलाइन भुगतान हो चुका',
                        useHindi: useHindi,
                      ),
              ),
            if (delivery.isActive) ...[
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: busy ? null : action,
                  child: Text(label),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.icon, this.text);

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: Theme.of(context).colorScheme.primary),
        const SizedBox(width: 10),
        Expanded(child: SelectableText(text)),
      ],
    ),
  );
}
