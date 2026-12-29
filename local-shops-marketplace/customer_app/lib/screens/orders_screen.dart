import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/api_client.dart';
import '../core/models.dart';
import '../core/providers.dart';
import '../core/server_texts.dart';
import '../core/texts.dart';
import '../widgets/bill_button.dart';
import '../widgets/common.dart';
import '../widgets/reorder_button.dart';
import '../widgets/review_dialog.dart';
import '../widgets/tracking_card.dart';
import 'support_screen.dart';

class OrdersScreen extends ConsumerWidget {
  const OrdersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final useHindi = ref.watch(preferencesProvider).useHindi;
    final checkouts = ref.watch(checkoutsProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          localizedText('My orders', 'मेरे ऑर्डर', useHindi: useHindi),
        ),
        actions: [
          IconButton(
            tooltip: localizedText(
              'Notifications',
              'सूचनाएँ',
              useHindi: useHindi,
            ),
            onPressed: () => context.push('/notifications'),
            icon: const Icon(Icons.notifications_outlined),
          ),
        ],
      ),
      body: checkouts.when(
        loading: () => const LoadingPanel(),
        error: (error, stack) => ErrorPanel(
          message: '$error',
          onRetry: () => ref.invalidate(checkoutsProvider),
        ),
        data: (items) {
          if (items.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.receipt_long_outlined,
                      size: 54,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      localizedText(
                        'No orders yet',
                        'अभी कोई ऑर्डर नहीं',
                        useHindi: useHindi,
                      ),
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      localizedText(
                        'Your orders will appear here after checkout.',
                        'ऑर्डर करने के बाद आपके ऑर्डर यहाँ दिखेंगे।',
                        useHindi: useHindi,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: () => context.go('/shops'),
                      icon: const Icon(Icons.storefront_outlined),
                      label: Text(
                        localizedText(
                          'Browse shops',
                          'दुकानें देखें',
                          useHindi: useHindi,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }
          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(checkoutsProvider),
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              itemCount: items.length,
              separatorBuilder: (context, index) => const SizedBox(height: 8),
              itemBuilder: (context, index) =>
                  _CheckoutCard(checkout: items[index]),
            ),
          );
        },
      ),
    );
  }
}

class _CheckoutCard extends ConsumerWidget {
  const _CheckoutCard({required this.checkout});

  final CheckoutRecord checkout;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final useHindi = ref.watch(preferencesProvider).useHindi;
    final shopNames = checkout.orders
        .map((order) => order.shopName)
        .join(' · ');
    final date = checkout.createdAt == null
        ? ''
        : checkout.createdAt!.toLocal().toString().substring(0, 16);
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => context.push('/orders/${checkout.id}'),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      localizedText(
                        'Order #${checkout.id}',
                        'ऑर्डर #${checkout.id}',
                        useHindi: useHindi,
                      ),
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                  ),
                  if (checkout.isSample) const SampleBadge(),
                  if (checkout.isSample) const SizedBox(width: 6),
                  _StatusChip(status: checkout.status, useHindi: useHindi),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                shopNames,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              if (date.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    date,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              const Divider(height: 22),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${checkout.orders.length} ${localizedText('shops', 'दुकानें', useHindi: useHindi)}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  Text(
                    formatRupees(checkout.totalPaise),
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(width: 4),
                  const Icon(Icons.chevron_right_rounded),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class OrderDetailScreen extends ConsumerWidget {
  const OrderDetailScreen({required this.checkoutId, super.key});

  final int checkoutId;

  Future<void> _pay(BuildContext context, WidgetRef ref) async {
    try {
      await ref.read(apiClientProvider).post('/checkouts/$checkoutId/payment');
      ref.invalidate(checkoutProvider(checkoutId));
      ref.invalidate(checkoutsProvider);
      ref.invalidate(notificationsProvider);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              ref.trNow(
                'Development payment recorded; no money was charged.',
                'डेवलपमेंट भुगतान दर्ज हुआ; कोई पैसा नहीं लिया गया।',
              ),
            ),
          ),
        );
      }
    } on ApiException catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    }
  }

  Future<void> _cancel(BuildContext context, WidgetRef ref) async {
    final useHindi = ref.read(preferencesProvider).useHindi;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          localizedText(
            'Cancel this order?',
            'यह ऑर्डर रद्द करें?',
            useHindi: useHindi,
          ),
        ),
        content: Text(
          localizedText(
            'The shops will be told. Any online payment is refunded.',
            'दुकानों को बता दिया जाएगा। ऑनलाइन भुगतान वापस होगा।',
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
              localizedText(
                'Cancel order',
                'ऑर्डर रद्द करें',
                useHindi: useHindi,
              ),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref.read(apiClientProvider).post('/checkouts/$checkoutId/cancel');
      ref.invalidate(checkoutProvider(checkoutId));
      ref.invalidate(checkoutsProvider);
      ref.invalidate(notificationsProvider);
    } on ApiException catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final useHindi = ref.watch(preferencesProvider).useHindi;
    final checkout = ref.watch(checkoutProvider(checkoutId));
    final takesDevPayment =
        ref.watch(appConfigProvider).valueOrNull?.paymentProvider != 'razorpay';
    return Scaffold(
      appBar: AppBar(
        title: Text(
          localizedText(
            'Order tracking',
            'ऑर्डर की जानकारी',
            useHindi: useHindi,
          ),
        ),
        actions: [
          IconButton(
            tooltip: localizedText(
              'Refresh',
              'रीफ़्रेश करें',
              useHindi: useHindi,
            ),
            onPressed: () {
              ref.invalidate(checkoutProvider(checkoutId));
              ref.invalidate(trackingProvider(checkoutId));
            },
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: checkout.when(
        skipLoadingOnRefresh: true,
        loading: () => const LoadingPanel(),
        error: (error, stack) => ErrorPanel(
          message: '$error',
          onRetry: () => ref.invalidate(checkoutProvider(checkoutId)),
        ),
        data: (value) {
          final canCancel =
              !{'cancelled', 'delivered'}.contains(value.status) &&
              !value.orders.any(
                (order) => {'picked_up', 'delivered'}.contains(order.status),
              );
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
            children: [
              Card(
                color: Theme.of(context).colorScheme.primaryContainer,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              localizedText(
                                'Order #${value.id}',
                                'ऑर्डर #${value.id}',
                                useHindi: useHindi,
                              ),
                              style: Theme.of(context).textTheme.titleLarge
                                  ?.copyWith(fontWeight: FontWeight.w900),
                            ),
                          ),
                          _StatusChip(status: value.status, useHindi: useHindi),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text('${value.addressLabel} · ${value.addressLine}'),
                      Text(value.addressArea),
                      const SizedBox(height: 8),
                      Text(
                        '${localizedText('Delivery time', 'डिलीवरी समय', useHindi: useHindi)}: ${_slotLabel(value.deliverySlot, useHindi)}',
                      ),
                      Text(
                        '${localizedText('Payment', 'भुगतान', useHindi: useHindi)}: ${_paymentLabel(value.paymentMethod, useHindi)}',
                      ),
                      if (value.paymentStatus == 'due')
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            localizedText(
                              'Cash due on delivery',
                              'डिलीवरी पर नकद देना है',
                              useHindi: useHindi,
                            ),
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      if (value.paymentStatus == 'collected')
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            localizedText(
                              'Cash paid on delivery',
                              'डिलीवरी पर नकद दिया गया',
                              useHindi: useHindi,
                            ),
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      if (value.paymentStatus == 'recorded')
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            localizedText(
                              'Development mode: recorded only, no real charge.',
                              'डेवलपमेंट मोड: केवल रिकॉर्ड हुआ, असली शुल्क नहीं।',
                              useHindi: useHindi,
                            ),
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              if (value.status != 'cancelled') ...[
                LiveTracking(checkoutId: value.id),
                const SizedBox(height: 12),
              ],
              for (final order in value.orders) ...[
                _ShopTimelineCard(
                  checkoutId: value.id,
                  order: order,
                  useHindi: useHindi,
                ),
                const SizedBox(height: 10),
              ],
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      _BillRow(
                        label: localizedText(
                          'Items',
                          'सामान',
                          useHindi: useHindi,
                        ),
                        value: formatRupees(value.subtotalPaise),
                      ),
                      if (value.discountPaise > 0)
                        _BillRow(
                          label: localizedText(
                            'Savings',
                            'बचत',
                            useHindi: useHindi,
                          ),
                          value: '-${formatRupees(value.discountPaise)}',
                        ),
                      _BillRow(
                        label: localizedText(
                          'Delivery fee',
                          'डिलीवरी शुल्क',
                          useHindi: useHindi,
                        ),
                        value: formatRupees(value.customerDeliveryFeePaise),
                      ),
                      _BillRow(
                        label: localizedText(
                          'Paid by shops for delivery',
                          'डिलीवरी में दुकान का हिस्सा',
                          useHindi: useHindi,
                        ),
                        value: formatRupees(value.shopContributionPaise),
                      ),
                      const Divider(height: 20),
                      _BillRow(
                        label: localizedText(
                          'Total',
                          'कुल',
                          useHindi: useHindi,
                        ),
                        value: formatRupees(value.totalPaise),
                        emphasize: true,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              for (final order in value.orders)
                if (order.riderName != null)
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.delivery_dining_rounded),
                      title: Text(
                        '${localizedText('Rider', 'राइडर', useHindi: useHindi)}: ${order.riderName}',
                      ),
                      subtitle: SelectableText(
                        '${order.shopName}\n${order.riderPhone ?? ''}',
                      ),
                    ),
                  ),
              if (value.status == 'awaiting_payment' && !takesDevPayment)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    localizedText(
                      'Online payment is not ready in this app yet. Cancel and order again with cash on delivery.',
                      'इस ऐप में ऑनलाइन भुगतान अभी तैयार नहीं है। रद्द करके डिलीवरी पर नकद चुनें।',
                      useHindi: useHindi,
                    ),
                  ),
                ),
              if (value.status == 'awaiting_payment' && takesDevPayment)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: FilledButton.icon(
                    onPressed: () => _pay(context, ref),
                    icon: const Icon(Icons.lock_open_rounded),
                    label: Text(
                      localizedText(
                        'Record development payment',
                        'डेवलपमेंट भुगतान दर्ज करें',
                        useHindi: useHindi,
                      ),
                    ),
                  ),
                ),
              if (!canCancel) ...[
                const SizedBox(height: 12),
                ReorderButton(checkoutId: value.id),
              ],
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (context) => HelpDialog(checkoutId: value.id),
                ),
                icon: const Icon(Icons.support_agent_rounded),
                label: Text(
                  localizedText(
                    'Get help with this order',
                    'इस ऑर्डर में मदद लें',
                    useHindi: useHindi,
                  ),
                ),
              ),
              if (canCancel)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: OutlinedButton.icon(
                    onPressed: () => _cancel(context, ref),
                    icon: const Icon(Icons.cancel_outlined),
                    label: Text(
                      localizedText(
                        'Cancel order',
                        'ऑर्डर रद्द करें',
                        useHindi: useHindi,
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _ShopTimelineCard extends StatelessWidget {
  const _ShopTimelineCard({
    required this.checkoutId,
    required this.order,
    required this.useHindi,
  });

  final int checkoutId;
  final ShopOrderRecord order;
  final bool useHindi;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.storefront_outlined),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  order.shopName,
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              _StatusChip(status: order.status, useHindi: useHindi),
            ],
          ),
          const SizedBox(height: 12),
          for (final item in order.items) ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${item.name} · ${formatQuantity(item.quantity)} ${item.unit}',
                    ),
                  ),
                  Text(formatRupees(item.lineTotalPaise)),
                ],
              ),
            ),
            if (item.substitute != null && order.status == 'pending')
              _SubstituteOffer(checkoutId: checkoutId, item: item),
          ],
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            childrenPadding: EdgeInsets.zero,
            shape: const Border(),
            title: Text(
              localizedText('All updates', 'सारी जानकारी', useHindi: useHindi),
              style: Theme.of(context).textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            children: [
              for (final event in order.events)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    _eventIcon(event.status),
                    color: Theme.of(context).colorScheme.primary,
                    size: 20,
                  ),
                  title: Text(_eventMessage(event, useHindi)),
                  subtitle: event.createdAt == null
                      ? null
                      : Text(clockTime(event.createdAt)),
                ),
            ],
          ),
          if (order.rejectionReason != null)
            Text(
              order.rejectionReason!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          if (order.status == 'delivered') ...[
            BillButton(orderId: order.id),
            TextButton.icon(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (context) => ReviewDialog(
                  shopId: order.shopId,
                  shopName: order.shopName,
                  items: order.items,
                ),
              ),
              icon: const Icon(Icons.star_outline_rounded),
              label: Text(
                localizedText(
                  'Rate shop and brands',
                  'दुकान और ब्रांड को रेटिंग दें',
                  useHindi: useHindi,
                ),
              ),
            ),
          ],
          Align(
            alignment: Alignment.centerRight,
            child: Text(
              '${localizedText('Shop total', 'दुकान का कुल', useHindi: useHindi)}: ${formatRupees(order.totalPaise)}',
              style: Theme.of(context).textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    ),
  );
}

/// The shop's replacement for an item it can't supply.
class _SubstituteOffer extends ConsumerStatefulWidget {
  const _SubstituteOffer({required this.checkoutId, required this.item});

  final int checkoutId;
  final OrderProductLine item;

  @override
  ConsumerState<_SubstituteOffer> createState() => _SubstituteOfferState();
}

class _SubstituteOfferState extends ConsumerState<_SubstituteOffer> {
  bool _isBusy = false;

  Future<void> _answer(bool accept) async {
    setState(() => _isBusy = true);
    await tryAction(
      context,
      () => ref
          .read(apiClientProvider)
          .post(
            '/checkouts/${widget.checkoutId}/items/${widget.item.id}/substitution',
            body: {'accept': accept},
          ),
    );
    if (!mounted) return;
    setState(() => _isBusy = false);
    ref.invalidate(checkoutProvider(widget.checkoutId));
    ref.invalidate(checkoutsProvider);
  }

  @override
  Widget build(BuildContext context) {
    final tr = ref.tr;
    final colors = Theme.of(context).colorScheme;
    final offer = widget.item.substitute!;
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.tertiaryContainer,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            tr(
              '${widget.item.name} is not available. Take this instead?',
              '${widget.item.name} नहीं है। इसकी जगह यह लेंगे?',
            ),
            style: TextStyle(color: colors.onTertiaryContainer),
          ),
          Text(
            '${offer.name} · ${offer.quantity} ${offer.unit} · ${formatRupees(offer.lineTotalPaise)}',
            style: TextStyle(
              color: colors.onTertiaryContainer,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _isBusy ? null : () => _answer(false),
                  child: Text(tr('No, remove', 'नहीं, हटाएँ')),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton(
                  onPressed: _isBusy ? null : () => _answer(true),
                  child: Text(tr('Yes', 'हाँ')),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final useHindi = ref.watch(preferencesProvider).useHindi;
    final notifications = ref.watch(notificationsProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          localizedText('Notifications', 'सूचनाएँ', useHindi: useHindi),
        ),
      ),
      body: notifications.when(
        loading: () => const LoadingPanel(),
        error: (error, stack) => ErrorPanel(
          message: '$error',
          onRetry: () => ref.invalidate(notificationsProvider),
        ),
        data: (items) {
          if (items.isEmpty) {
            return EmptyPanel(
              title: localizedText(
                'You’re all caught up',
                'अभी कोई नई सूचना नहीं',
                useHindi: useHindi,
              ),
              message: localizedText(
                'Order updates will show here.',
                'ऑर्डर की जानकारी यहाँ आएगी।',
                useHindi: useHindi,
              ),
              icon: Icons.notifications_none_rounded,
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: items.length,
            separatorBuilder: (context, index) => const SizedBox(height: 6),
            itemBuilder: (context, index) {
              final item = items[index];
              return Card(
                child: ListTile(
                  leading: Icon(
                    item.isRead
                        ? Icons.notifications_none
                        : Icons.notifications_active_outlined,
                    color: item.isRead
                        ? null
                        : Theme.of(context).colorScheme.primary,
                  ),
                  title: Text(
                    serverTitle(item.title, useHindi: useHindi),
                    style: TextStyle(
                      fontWeight: item.isRead
                          ? FontWeight.normal
                          : FontWeight.w800,
                    ),
                  ),
                  subtitle: Text(serverBody(item.body, useHindi: useHindi)),
                  onTap: item.isRead
                      ? null
                      : () async {
                          try {
                            await ref
                                .read(apiClientProvider)
                                .patch('/notifications/${item.id}/read');
                            ref.invalidate(notificationsProvider);
                          } on ApiException catch (error) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text(error.message)),
                              );
                            }
                          }
                        },
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status, required this.useHindi});

  final String status;
  final bool useHindi;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: colors.secondaryContainer,
        borderRadius: BorderRadius.circular(30),
      ),
      child: Text(
        orderStatusLabel(status, useHindi),
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          fontWeight: FontWeight.w800,
          color: colors.onSecondaryContainer,
        ),
      ),
    );
  }
}

class _BillRow extends StatelessWidget {
  const _BillRow({
    required this.label,
    required this.value,
    this.emphasize = false,
  });

  final String label;
  final String value;
  final bool emphasize;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: emphasize
                ? Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w800)
                : null,
          ),
        ),
        Text(
          value,
          style: emphasize
              ? Theme.of(context).textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w900)
              : null,
        ),
      ],
    ),
  );
}

String orderStatusLabel(String status, bool useHindi) => switch (status) {
  'pending' => localizedText(
    'Waiting for this shop',
    'दुकान की पुष्टि बाकी',
    useHindi: useHindi,
  ),
  'pending_confirmation' => localizedText(
    'Waiting for shops',
    'दुकान की पुष्टि बाकी',
    useHindi: useHindi,
  ),
  'awaiting_payment' => localizedText(
    'Payment needed',
    'भुगतान बाकी',
    useHindi: useHindi,
  ),
  'confirmed' => localizedText('Confirmed', 'पुष्ट', useHindi: useHindi),
  'packing' => localizedText('Packing', 'पैक हो रहा है', useHindi: useHindi),
  'ready' => localizedText(
    'Ready for pickup',
    'पिकअप के लिए तैयार',
    useHindi: useHindi,
  ),
  'picked_up' => localizedText('Picked up', 'पिकअप हो गया', useHindi: useHindi),
  'delivered' => localizedText('Delivered', 'डिलीवर हुआ', useHindi: useHindi),
  'cancelled' => localizedText('Cancelled', 'रद्द', useHindi: useHindi),
  _ => localizedText('In progress', 'प्रक्रिया में', useHindi: useHindi),
};

String _eventMessage(OrderTimelineEvent event, bool useHindi) {
  final text = serverBody(event.message, useHindi: useHindi);
  if (text != event.message || !useHindi) return text;
  return switch (event.status) {
    'pending' => 'दुकान सामान की उपलब्धता की पुष्टि कर रही है।',
    'confirmed' => 'दुकान ने सामान की पुष्टि की और स्टॉक सुरक्षित किया।',
    'packing' => 'दुकान आपका सामान पैक कर रही है।',
    'ready' when event.message.startsWith('A rider') =>
      'राइडर दुकान की ओर जा रहा है।',
    'ready' => 'आपका सामान पिकअप के लिए तैयार है।',
    'picked_up' => 'राइडर ने दुकान से सामान ले लिया।',
    'delivered' => 'आपका सामान डिलीवर हो गया।',
    'cancelled' => 'ऑर्डर रद्द हुआ; पुष्टि किया हुआ स्टॉक वापस जोड़ा गया।',
    _ => event.message,
  };
}

String _slotLabel(String slot, bool useHindi) => slot == 'asap'
    ? localizedText(
        'After shop confirmation',
        'दुकान की पुष्टि के बाद',
        useHindi: useHindi,
      )
    : slot.replaceAll('-', '–');

String _paymentLabel(String method, bool useHindi) => switch (method) {
  'cod' => localizedText(
    'Cash on delivery',
    'डिलीवरी पर नकद',
    useHindi: useHindi,
  ),
  'upi' => 'UPI',
  'card' => localizedText('Card', 'कार्ड', useHindi: useHindi),
  _ => method,
};

IconData _eventIcon(String status) => switch (status) {
  'pending' => Icons.hourglass_top_rounded,
  'confirmed' => Icons.check_circle_outline_rounded,
  'packing' => Icons.inventory_2_outlined,
  'ready' => Icons.inventory_rounded,
  'picked_up' => Icons.delivery_dining_rounded,
  'delivered' => Icons.home_rounded,
  'cancelled' => Icons.cancel_outlined,
  _ => Icons.circle_outlined,
};
