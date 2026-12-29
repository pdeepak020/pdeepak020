import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/providers.dart';
import '../core/service_models.dart';
import '../core/texts.dart';
import 'common.dart';

/// Loads tracking and refreshes it every 30 seconds while the page is open.
class LiveTracking extends ConsumerStatefulWidget {
  const LiveTracking({required this.checkoutId, super.key});

  final int checkoutId;

  @override
  ConsumerState<LiveTracking> createState() => _LiveTrackingState();
}

class _LiveTrackingState extends ConsumerState<LiveTracking> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 30), (_) {
      final status = ref
          .read(trackingProvider(widget.checkoutId))
          .valueOrNull
          ?.status;
      if (status == 'delivered' || status == 'cancelled') return;
      ref.invalidate(trackingProvider(widget.checkoutId));
      ref.invalidate(checkoutProvider(widget.checkoutId));
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ref
      .watch(trackingProvider(widget.checkoutId))
      .when(
        skipLoadingOnRefresh: true,
        loading: () => const LoadingPanel(),
        error: (error, stack) => ErrorPanel(
          message: '$error',
          onRetry: () => ref.invalidate(trackingProvider(widget.checkoutId)),
        ),
        data: (tracking) => TrackingCard(tracking: tracking),
      );
}

/// Shop-by-shop times and the rider's way home.
class TrackingCard extends ConsumerWidget {
  const TrackingCard({
    required this.tracking,
    this.forRider = false,
    super.key,
  });

  final Tracking tracking;
  final bool forRider;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tr = ref.tr;
    if (tracking.status == 'cancelled') return const SizedBox.shrink();
    final colors = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final delivered = tracking.deliveredAt;
    final minutes = tracking.totalPickupMinutes;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (delivered != null)
              Text(
                '${tr('Delivered at', 'पहुँच गया')} ${clockTime(delivered)}',
                style: text.titleLarge?.copyWith(fontWeight: FontWeight.w900),
              )
            else ...[
              Text(
                tr(
                  'Collecting from all shops: $minutes min',
                  'सारी दुकानों से सामान: $minutes मिनट',
                ),
                style: text.titleLarge?.copyWith(fontWeight: FontWeight.w900),
              ),
              if (tracking.deliveryEta != null)
                Text(
                  '${tr('Reaches home about', 'घर पहुँचेगा लगभग')} ${clockTime(tracking.deliveryEta)}',
                  style: text.titleMedium?.copyWith(
                    color: colors.primary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              if (tracking.isWaitingForShops)
                Text(
                  tr(
                    'Estimate. It becomes firm when every shop accepts.',
                    'अनुमान है। सभी दुकानों के हाँ करने पर पक्का होगा।',
                  ),
                  style: text.bodySmall,
                ),
            ],
            if (tracking.isDelayed)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(top: 10),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: colors.errorContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  tr(
                    'A shop is running late. The time above is updated.',
                    'एक दुकान को देर हो रही है। ऊपर का समय बदल दिया गया है।',
                  ),
                  style: TextStyle(
                    color: colors.onErrorContainer,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            const SizedBox(height: 14),
            for (final (index, stop) in tracking.stops.indexed)
              _Step(
                icon: stop.pickedUpAt != null
                    ? Icons.check_rounded
                    : Icons.storefront_rounded,
                isDone: stop.pickedUpAt != null,
                title: '${index + 1}. ${stop.shopName}',
                lines: [
                  if (forRider) stop.shopAddress,
                  if (stop.legKm != null)
                    '${stop.legKm!.toStringAsFixed(1)} km · ${stop.legMinutes} ${tr('min ride', 'मिनट का रास्ता')}',
                  if (stop.confirmedAt != null && !forRider)
                    '${tr('Accepted', 'दुकान ने हाँ कहा')} ${clockTime(stop.confirmedAt)}',
                  if (stop.readyAt != null)
                    '${tr('Packed', 'पैक हो गया')} ${clockTime(stop.readyAt)}'
                  else if (stop.readyEstimate != null)
                    '${tr('Packed by about', 'पैक होगा लगभग')} ${clockTime(stop.readyEstimate)}',
                  if (stop.pickedUpAt != null)
                    '${tr('Picked up', 'राइडर ने लिया')} ${clockTime(stop.pickedUpAt)}'
                  else ...[
                    if (stop.riderArrivesAt != null)
                      '${tr('Rider arrives', 'राइडर पहुँचेगा')} ${clockTime(stop.riderArrivesAt)}'
                          '${stop.waitMinutes > 0 ? tr(', waits ${stop.waitMinutes} min', ', ${stop.waitMinutes} मिनट रुकेगा') : ''}',
                    if (stop.pickupEstimate != null)
                      '${tr('Picks up', 'सामान लेगा')} ${clockTime(stop.pickupEstimate)}',
                  ],
                ],
                warning: stop.isLate && stop.pickedUpAt == null
                    ? tr('Running late', 'देर हो रही है')
                    : null,
              ),
            _Step(
              icon: Icons.home_rounded,
              isDone: delivered != null,
              isLast: true,
              title: forRider ? tr('Customer', 'ग्राहक') : tr('Home', 'घर'),
              lines: [
                '${tracking.homeLegKm.toStringAsFixed(1)} km · ${tracking.homeLegMinutes} ${tr('min ride', 'मिनट का रास्ता')}',
                delivered != null
                    ? clockTime(delivered)
                    : '${tr('About', 'लगभग')} ${clockTime(tracking.deliveryEta)}',
              ],
            ),
            Text(
              '${tr('Whole route', 'पूरा रास्ता')}: ${tracking.totalKm.toStringAsFixed(1)} km',
              style: text.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({
    required this.icon,
    required this.isDone,
    required this.title,
    required this.lines,
    this.warning,
    this.isLast = false,
  });

  final IconData icon;
  final bool isDone;
  final String title;
  final List<String> lines;
  final String? warning;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Column(
            children: [
              CircleAvatar(
                radius: 17,
                backgroundColor: isDone
                    ? colors.primary
                    : colors.primaryContainer,
                child: Icon(
                  icon,
                  size: 20,
                  color: isDone ? colors.onPrimary : colors.onPrimaryContainer,
                ),
              ),
              if (!isLast)
                Expanded(
                  child: Container(width: 3, color: colors.outlineVariant),
                ),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 16, top: 5),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: Theme.of(context).textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  for (final line in lines) Text(line),
                  if (warning != null)
                    Text(
                      warning!,
                      style: TextStyle(
                        color: colors.error,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
