import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/providers.dart';
import 'common.dart';

/// Puts an old order's items back in the cart at today's prices.
class ReorderButton extends ConsumerStatefulWidget {
  const ReorderButton({required this.checkoutId, super.key});

  final int checkoutId;

  @override
  ConsumerState<ReorderButton> createState() => _ReorderButtonState();
}

class _ReorderButtonState extends ConsumerState<ReorderButton> {
  bool _isBusy = false;

  Future<void> _reorder() async {
    final tr = ref.trNow;
    setState(() => _isBusy = true);
    await tryAction(context, () async {
      final result =
          await ref
                  .read(apiClientProvider)
                  .post('/checkouts/${widget.checkoutId}/reorder')
              as Map<String, dynamic>;
      ref.invalidate(cartProvider);
      if (!mounted) return;
      final skipped = (result['skipped_items'] as List<dynamic>).join(', ');
      showMessage(
        context,
        skipped.isEmpty
            ? tr('Added at today’s prices.', 'आज के दाम पर जोड़ दिया।')
            : tr('Not available now: $skipped', 'अभी नहीं है: $skipped'),
      );
      if ((result['added_items'] as int) > 0) context.go('/cart');
    });
    if (mounted) setState(() => _isBusy = false);
  }

  @override
  Widget build(BuildContext context) => FilledButton.icon(
    onPressed: _isBusy ? null : _reorder,
    icon: const Icon(Icons.replay_rounded),
    label: Text(ref.tr('Order this again', 'यही फिर से मँगाएँ')),
  );
}
