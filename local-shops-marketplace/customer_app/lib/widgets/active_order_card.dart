import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/models.dart';
import '../core/providers.dart';
import '../core/texts.dart';

bool isActiveCheckout(CheckoutRecord checkout) =>
    checkout.status != 'delivered' && checkout.status != 'cancelled';

/// What is happening now: 0 shop to accept, 1 packing, 2 on the way.
({int step, String message}) activeOrderProgress(
  CheckoutRecord checkout, {
  required bool useHindi,
}) {
  String tr(String english, String hindi) =>
      localizedText(english, hindi, useHindi: useHindi);
  final orders = checkout.orders
      .where((row) => row.status != 'cancelled' && row.status != 'rejected')
      .toList();
  final total = orders.length;
  int count(Set<String> statuses) =>
      orders.where((row) => statuses.contains(row.status)).length;
  if (checkout.status == 'awaiting_payment') {
    return (
      step: 0,
      message: tr(
        'Shops said yes. Pay to start packing.',
        'दुकानों ने हाँ कर दी। पैकिंग के लिए पैसे दें।',
      ),
    );
  }
  final waiting = count({'pending'});
  if (waiting > 0 || checkout.status == 'pending_confirmation') {
    return (
      step: 0,
      message: tr(
        '${total - waiting} of $total shops said yes. Waiting for the rest.',
        '$total में से ${total - waiting} दुकानों ने हाँ की। बाकी का इंतज़ार है।',
      ),
    );
  }
  final pickedUp = count({'picked_up', 'delivered'});
  if (total > 0 && pickedUp == total) {
    return (
      step: 2,
      message: tr(
        'The rider has everything and is coming to you.',
        'राइडर ने सब सामान ले लिया, आपके पास आ रहा है।',
      ),
    );
  }
  final ready = count({'ready', 'picked_up', 'delivered'});
  return (
    step: 1,
    message: tr(
      'Packing your order: $ready of $total shops ready.',
      'सामान पैक हो रहा है: $total में से $ready दुकानें तैयार।',
    ),
  );
}

/// The order being prepared, refreshed every 30 seconds while on screen.
class ActiveOrderCard extends ConsumerStatefulWidget {
  const ActiveOrderCard({required this.checkout, super.key});

  final CheckoutRecord checkout;

  @override
  ConsumerState<ActiveOrderCard> createState() => _ActiveOrderCardState();
}

class _ActiveOrderCardState extends ConsumerState<ActiveOrderCard> {
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => ref.invalidate(checkoutsProvider),
    );
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tr = ref.tr;
    final useHindi = ref.watch(preferencesProvider).useHindi;
    final colors = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final progress = activeOrderProgress(widget.checkout, useHindi: useHindi);
    final steps = [
      tr('Shop says yes', 'दुकान की हाँ'),
      tr('Packing', 'पैकिंग'),
      tr('On the way', 'रास्ते में'),
    ];
    return Card(
      child: InkWell(
        onTap: () => context.push('/orders/${widget.checkout.id}'),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.delivery_dining_rounded, color: colors.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      tr('Your order now', 'आपका ऑर्डर अभी'),
                      style: text.titleMedium,
                    ),
                  ),
                  Text(
                    tr('Track', 'देखें'),
                    style: text.labelLarge?.copyWith(color: colors.primary),
                  ),
                  Icon(Icons.chevron_right_rounded, color: colors.primary),
                ],
              ),
              const SizedBox(height: 6),
              Text(progress.message, style: text.bodyLarge),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final (index, label) in steps.indexed) ...[
                    if (index > 0) const SizedBox(width: 6),
                    Expanded(
                      child: Column(
                        children: [
                          Container(
                            height: 8,
                            decoration: BoxDecoration(
                              color: index <= progress.step
                                  ? colors.primary
                                  : colors.outlineVariant,
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            label,
                            textAlign: TextAlign.center,
                            style: text.labelSmall?.copyWith(
                              color: index == progress.step
                                  ? colors.primary
                                  : colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
