import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/api_client.dart';
import '../core/design.dart';
import '../core/providers.dart';

/// ADD, then − quantity +. The number changes at once and the cart follows.
class QuantityStepper extends ConsumerStatefulWidget {
  QuantityStepper({
    required this.productId,
    required this.productName,
    required this.stock,
  }) : super(key: ValueKey(productId));

  final int productId;
  final String productName;
  final int stock;

  static const width = 112.0;
  static const height = 48.0;

  @override
  ConsumerState<QuantityStepper> createState() => _QuantityStepperState();
}

class _QuantityStepperState extends ConsumerState<QuantityStepper> {
  /// What the customer asked for while the server is still catching up.
  int? _wanted;
  bool _isSaving = false;

  int _inCart() =>
      ref
          .read(cartProvider)
          .valueOrNull
          ?.items
          .where((line) => line.productId == widget.productId)
          .firstOrNull
          ?.quantity ??
      0;

  Future<void> _change(int quantity) async {
    setState(() => _wanted = quantity);
    if (_isSaving) return;
    _isSaving = true;
    final productId = widget.productId;
    final api = ref.read(apiClientProvider);
    // Kept because the card can scroll away before the cart is saved.
    final container = ProviderScope.containerOf(context, listen: false);
    final messenger = ScaffoldMessenger.of(context);
    var saved = _inCart();
    // A tap while the cart reloads starts another round.
    while (_wanted != null && _wanted != saved) {
      final next = _wanted!;
      try {
        await switch ((saved, next)) {
          (_, 0) => api.delete('/cart/items/$productId'),
          (0, _) => api.post(
            '/cart/items',
            body: {'product_id': productId, 'quantity': next},
          ),
          _ => api.patch('/cart/items/$productId', body: {'quantity': next}),
        };
        saved = next;
      } on ApiException catch (error) {
        _wanted = saved;
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(error.message)));
      }
      if (_wanted != saved) continue;
      container.invalidate(cartProvider);
      try {
        await container.read(cartProvider.future);
      } on Object {
        // The cart page shows its own error and a way to try again.
      }
    }
    _isSaving = false;
    if (mounted) setState(() => _wanted = null);
  }

  void _showLimit(int stock) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(ref.trNow('Only $stock left', 'सिर्फ़ $stock बचे हैं')),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final tr = ref.tr;
    final colors = Theme.of(context).colorScheme;
    ref.watch(cartProvider);
    final quantity = _wanted ?? _inCart();
    if (quantity == 0) {
      final isSoldOut = widget.stock < 1;
      return SizedBox(
        width: QuantityStepper.width,
        height: QuantityStepper.height,
        child: Align(
          alignment: Alignment.centerRight,
          child: Semantics(
            label: '${tr('Add', 'जोड़ें')} ${widget.productName}',
            button: true,
            excludeSemantics: true,
            onTap: isSoldOut ? null : () => _change(1),
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(74, 38),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                tapTargetSize: MaterialTapTargetSize.padded,
                visualDensity: VisualDensity.standard,
                backgroundColor: colors.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                textStyle: Theme.of(context).textTheme.labelLarge
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              onPressed: isSoldOut ? null : () => _change(1),
              child: Text(
                isSoldOut ? tr('Sold out', 'ख़त्म') : tr('ADD', 'जोड़ें'),
              ),
            ),
          ),
        ),
      );
    }
    Widget button(IconData icon, String label, VoidCallback onTap) => Expanded(
      child: Semantics(
        label: '$label ${widget.productName}',
        button: true,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: double.infinity,
            child: Icon(icon, size: 21, color: Colors.white),
          ),
        ),
      ),
    );
    return Container(
      width: QuantityStepper.width,
      height: QuantityStepper.height,
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Material(
        color: Brand.buttonGreen,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: Row(
          children: [
            button(
              Icons.remove_rounded,
              tr('Less', 'कम'),
              () => _change(quantity - 1),
            ),
            SizedBox(
              width: 28,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '$quantity',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
            button(
              Icons.add_rounded,
              tr('More', 'और'),
              quantity >= widget.stock
                  ? () => _showLimit(quantity)
                  : () => _change(quantity + 1),
            ),
          ],
        ),
      ),
    );
  }
}
