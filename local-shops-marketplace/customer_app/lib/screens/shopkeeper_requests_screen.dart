import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/providers.dart';
import '../core/service_models.dart';
import '../core/texts.dart';
import '../widgets/common.dart';

/// Customers asking for the price of items this shop doesn't list.
class ShopkeeperRequestsScreen extends ConsumerWidget {
  const ShopkeeperRequestsScreen({super.key});

  Future<void> _reply(
    BuildContext context,
    WidgetRef ref,
    PriceRequest request,
    Map<String, Object> body,
  ) async {
    final sent = await tryAction(
      context,
      () => ref
          .read(apiClientProvider)
          .post('/shop/quotes/${request.id}/reply', body: body),
    );
    ref.invalidate(shopQuotesProvider);
    ref.invalidate(shopInventoryProvider);
    if (sent && context.mounted) {
      showMessage(context, ref.trNow('Reply sent.', 'जवाब भेज दिया।'));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tr = ref.tr;
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Customers ask for prices', 'ग्राहक ने दाम पूछा')),
        actions: [
          IconButton(
            tooltip: tr('Refresh', 'ताज़ा करें'),
            onPressed: () => ref.invalidate(shopQuotesProvider),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: AsyncPanel(
        value: ref.watch(shopQuotesProvider),
        onRetry: () => ref.invalidate(shopQuotesProvider),
        builder: (requests) => requests.isEmpty
            ? EmptyPanel(
                title: tr('No price requests', 'कोई सवाल बाकी नहीं'),
                message: tr(
                  'Items customers want but you don’t list will show here.',
                  'जो सामान ग्राहक चाहते हैं और आपकी लिस्ट में नहीं है, यहाँ दिखेगा।',
                ),
                icon: Icons.help_outline_rounded,
              )
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  for (final request in requests)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                '${request.name} · ${request.quantity} ${request.unit ?? ''}',
                                style: Theme.of(context).textTheme.titleMedium
                                    ?.copyWith(fontWeight: FontWeight.w800),
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: OutlinedButton(
                                      onPressed: () => _reply(
                                        context,
                                        ref,
                                        request,
                                        {'decline': true},
                                      ),
                                      child: Text(
                                        tr('Don’t have it', 'नहीं है'),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: FilledButton(
                                      onPressed: () async {
                                        final body =
                                            await showDialog<
                                              Map<String, Object>
                                            >(
                                              context: context,
                                              builder: (context) =>
                                                  _PriceDialog(
                                                    request: request,
                                                  ),
                                            );
                                        if (body != null && context.mounted) {
                                          await _reply(
                                            context,
                                            ref,
                                            request,
                                            body,
                                          );
                                        }
                                      },
                                      child: Text(
                                        tr('Give price', 'दाम बताएँ'),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}

/// Returns a stocked product, or a price and unit for a new one.
class _PriceDialog extends ConsumerStatefulWidget {
  const _PriceDialog({required this.request});

  final PriceRequest request;

  @override
  ConsumerState<_PriceDialog> createState() => _PriceDialogState();
}

class _PriceDialogState extends ConsumerState<_PriceDialog> {
  final _price = TextEditingController();
  late final _unit = TextEditingController(
    text: widget.request.unit ?? 'piece',
  );
  int? _productId;
  String? _error;

  @override
  void dispose() {
    _price.dispose();
    _unit.dispose();
    super.dispose();
  }

  void _send() {
    if (_productId != null) {
      Navigator.pop(context, <String, Object>{'product_id': _productId!});
      return;
    }
    final paise = parseRupees(_price.text);
    if (paise == null || paise == 0 || _unit.text.trim().isEmpty) {
      setState(
        () =>
            _error = ref.trNow('Enter a price and unit.', 'दाम और इकाई लिखें।'),
      );
      return;
    }
    Navigator.pop(context, <String, Object>{
      'price_paise': paise,
      'unit': _unit.text.trim(),
    });
  }

  @override
  Widget build(BuildContext context) {
    final tr = ref.tr;
    final products = ref.watch(shopInventoryProvider).valueOrNull ?? const [];
    return AlertDialog(
      title: Text(widget.request.name),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_productId == null) ...[
              TextField(
                controller: _price,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: tr('Price for one', 'एक का दाम'),
                  prefixText: 'Rs ',
                  errorText: _error,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _unit,
                maxLength: 24,
                decoration: InputDecoration(
                  labelText: tr('Unit (kg, packet)', 'इकाई (kg, packet)'),
                ),
              ),
            ],
            DropdownButtonFormField<int?>(
              initialValue: _productId,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: tr('Already in my stock?', 'पहले से स्टॉक में है?'),
              ),
              items: [
                DropdownMenuItem(value: null, child: Text(tr('No', 'नहीं'))),
                for (final row in products)
                  DropdownMenuItem(
                    value: row.product.id,
                    child: Text(
                      '${row.product.name} · ${formatRupees(row.product.pricePaise)}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (value) => setState(() => _productId = value),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(tr('Cancel', 'रद्द करें')),
        ),
        FilledButton(onPressed: _send, child: Text(tr('Send', 'भेजें'))),
      ],
    );
  }
}
