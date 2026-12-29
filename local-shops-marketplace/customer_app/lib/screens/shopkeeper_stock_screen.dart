import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/models.dart';
import '../core/providers.dart';
import '../widgets/barcode_button.dart';
import '../widgets/common.dart';
import '../widgets/text_capture.dart';

class _StockRow {
  _StockRow({required this.name, required int quantity, this.productId})
    : quantity = TextEditingController(text: '$quantity');

  final String name;
  final TextEditingController quantity;
  int? productId;
}

/// Adds received goods from a bill photo, voice, typing or a barcode.
class ShopkeeperStockScreen extends ConsumerStatefulWidget {
  const ShopkeeperStockScreen({super.key});

  @override
  ConsumerState<ShopkeeperStockScreen> createState() =>
      _ShopkeeperStockScreenState();
}

class _ShopkeeperStockScreenState extends ConsumerState<ShopkeeperStockScreen> {
  final _text = TextEditingController();
  final _barcode = TextEditingController();
  final List<_StockRow> _rows = [];
  bool _isBusy = false;

  @override
  void dispose() {
    _text.dispose();
    _barcode.dispose();
    for (final row in _rows) {
      row.quantity.dispose();
    }
    super.dispose();
  }

  Future<void> _read() async {
    if (_text.text.trim().isEmpty) {
      showMessage(
        context,
        ref.trNow('Add some items first.', 'पहले कुछ सामान लिखें या बोलें।'),
      );
      return;
    }
    setState(() => _isBusy = true);
    await tryAction(context, () async {
      final response =
          await ref
                  .read(apiClientProvider)
                  .post('/shop/stock/read', body: {'text': _text.text})
              as Map<String, dynamic>;
      if (!mounted) return;
      setState(() {
        for (final row
            in (response['rows'] as List<dynamic>)
                .cast<Map<String, dynamic>>()) {
          _rows.add(
            _StockRow(
              name: row['name'] as String,
              quantity: row['quantity'] as int,
              productId: row['product_id'] as int?,
            ),
          );
        }
        _text.clear();
      });
    });
    if (mounted) setState(() => _isBusy = false);
  }

  Future<void> _addBarcode(String value) async {
    final code = value.trim();
    if (code.isEmpty) return;
    final tr = ref.trNow;
    final List<ShopInventoryProduct> products;
    try {
      products = await ref.read(shopInventoryProvider.future);
    } catch (error) {
      if (mounted) showMessage(context, '$error');
      return;
    }
    if (!mounted) return;
    final match = products.where((row) => row.barcode == code).firstOrNull;
    if (match == null) {
      showMessage(
        context,
        tr(
          'No item has this barcode. Save it on the item in Stock first.',
          'यह बारकोड किसी सामान पर नहीं है। पहले स्टॉक में सामान पर सहेजें।',
        ),
      );
      return;
    }
    setState(() {
      final existing = _rows
          .where((row) => row.productId == match.product.id)
          .firstOrNull;
      if (existing == null) {
        _rows.add(
          _StockRow(
            name: match.product.name,
            quantity: 1,
            productId: match.product.id,
          ),
        );
      } else {
        // Scanning the same pack again counts one more.
        final count = int.tryParse(existing.quantity.text) ?? 0;
        existing.quantity.text = '${count + 1}';
      }
      _barcode.clear();
    });
  }

  Future<void> _save() async {
    final tr = ref.trNow;
    final items = <Map<String, int>>[];
    for (final row in _rows) {
      final quantity = int.tryParse(row.quantity.text);
      if (row.productId == null || quantity == null || quantity < 1) {
        showMessage(
          context,
          tr(
            'Choose the item and quantity in every row, or remove the row.',
            'हर लाइन में सामान और मात्रा चुनें, या लाइन हटाएँ।',
          ),
        );
        return;
      }
      items.add({'product_id': row.productId!, 'quantity': quantity});
    }
    setState(() => _isBusy = true);
    final saved = await tryAction(
      context,
      () => ref
          .read(apiClientProvider)
          .post('/shop/stock/add', body: {'items': items}),
    );
    if (!mounted) return;
    setState(() => _isBusy = false);
    if (!saved) return;
    ref.invalidate(shopInventoryProvider);
    ref.invalidate(shopDashboardProvider);
    ref.invalidate(shopInsightsProvider);
    showMessage(context, tr('Stock added.', 'स्टॉक जुड़ गया।'));
    context.go('/shop/inventory');
  }

  @override
  Widget build(BuildContext context) {
    final tr = ref.tr;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Add stock', 'माल जोड़ें'))),
      body: AsyncPanel(
        value: ref.watch(shopInventoryProvider),
        onRetry: () => ref.invalidate(shopInventoryProvider),
        builder: (products) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          children: [
            TextCapture(
              controller: _text,
              label: tr('Items received', 'आया हुआ माल'),
              hint: tr(
                '20 packets salt\n10 kg sugar',
                '20 पैकेट नमक आया\n10 किलो चीनी',
              ),
            ),
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: _isBusy ? null : _read,
              icon: const Icon(Icons.playlist_add_check_rounded),
              label: Text(tr('Read items', 'सामान पढ़ें')),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _barcode,
              textInputAction: TextInputAction.done,
              onSubmitted: _addBarcode,
              decoration: InputDecoration(
                labelText: tr('Barcode number', 'बारकोड नंबर'),
                suffixIcon: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    BarcodeButton(onCode: _addBarcode),
                    IconButton(
                      tooltip: tr('Add', 'जोड़ें'),
                      onPressed: () => _addBarcode(_barcode.text),
                      icon: const Icon(Icons.add_rounded),
                    ),
                  ],
                ),
              ),
            ),
            if (_rows.isNotEmpty) ...[
              SectionHeading(
                title: tr('Check before saving', 'सहेजने से पहले जाँचें'),
              ),
              for (final row in _rows)
                Card(
                  key: ObjectKey(row),
                  margin: const EdgeInsets.only(bottom: 8),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                row.productId == null
                                    ? '${row.name} · ${tr('choose the item', 'सामान चुनें')}'
                                    : row.name,
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: row.productId == null
                                      ? Theme.of(context).colorScheme.error
                                      : null,
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: tr('Remove', 'हटाएँ'),
                              onPressed: () => setState(() {
                                _rows.remove(row);
                              }),
                              icon: const Icon(Icons.close_rounded),
                            ),
                          ],
                        ),
                        Row(
                          children: [
                            Expanded(
                              flex: 3,
                              child: DropdownButtonFormField<int>(
                                initialValue: row.productId,
                                isExpanded: true,
                                decoration: InputDecoration(
                                  labelText: tr('Item', 'सामान'),
                                ),
                                items: [
                                  for (final item in products)
                                    DropdownMenuItem(
                                      value: item.product.id,
                                      child: Text(
                                        '${item.product.name} · ${item.product.unit}',
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                ],
                                onChanged: (value) =>
                                    setState(() => row.productId = value),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              flex: 2,
                              child: TextField(
                                controller: row.quantity,
                                keyboardType: TextInputType.number,
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,
                                ],
                                decoration: InputDecoration(
                                  labelText: tr('Quantity', 'मात्रा'),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 6),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(56),
                ),
                onPressed: _isBusy ? null : _save,
                icon: const Icon(Icons.check_rounded),
                label: Text(tr('Add to my stock', 'स्टॉक में जोड़ें')),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
