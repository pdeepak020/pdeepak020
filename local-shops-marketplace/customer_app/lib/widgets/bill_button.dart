import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/providers.dart';
import 'common.dart';

/// Opens the printable bill of one delivered shop order.
class BillButton extends ConsumerWidget {
  const BillButton({required this.orderId, super.key});

  final int orderId;

  Future<void> _open(BuildContext context, WidgetRef ref) =>
      tryAction(context, () async {
        final tr = ref.trNow;
        final api = ref.read(apiClientProvider);
        final link = await api.post(
          '/shop-orders/$orderId/bill-link',
        ) as Map<String, dynamic>;
        var opened = false;
        try {
          opened = await launchUrl(
            Uri.parse('${api.baseUrl}${link['path']}'),
            mode: LaunchMode.externalApplication,
          );
        } catch (_) {
          // Reported below, like any other failure to open.
        }
        if (!opened && context.mounted) {
          showMessage(
            context,
            tr('The bill could not be opened.', 'बिल नहीं खुल सका।'),
          );
        }
      });

  @override
  Widget build(BuildContext context, WidgetRef ref) => TextButton.icon(
    onPressed: () => _open(context, ref),
    icon: const Icon(Icons.receipt_long_outlined),
    label: Text(ref.tr('See bill', 'बिल देखें')),
  );
}
