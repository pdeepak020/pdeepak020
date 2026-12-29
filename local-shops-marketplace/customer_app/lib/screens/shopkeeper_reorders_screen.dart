import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/api_client.dart';
import '../core/models.dart';
import '../core/providers.dart';
import '../core/texts.dart';
import '../widgets/common.dart';

class ShopkeeperReordersScreen extends ConsumerStatefulWidget {
  const ShopkeeperReordersScreen({super.key});

  @override
  ConsumerState<ShopkeeperReordersScreen> createState() =>
      _ShopkeeperReordersScreenState();
}

class _ShopkeeperReordersScreenState
    extends ConsumerState<ShopkeeperReordersScreen> {
  final _formKey = GlobalKey<FormState>();
  final _quantity = TextEditingController();
  final _unitCost = TextEditingController();
  int? _supplierId;
  int? _productId;
  bool _isSaving = false;
  final Set<int> _receivingOrders = {};

  @override
  void dispose() {
    _quantity.dispose();
    _unitCost.dispose();
    super.dispose();
  }

  int? _parsePaise() {
    final rupees = double.tryParse(_unitCost.text.trim());
    if (rupees == null || !rupees.isFinite || rupees < 0) return null;
    return (rupees * 100).round();
  }

  Future<void> _createOrder(bool useHindi) async {
    if (!_formKey.currentState!.validate()) return;
    final supplierId = _supplierId;
    final productId = _productId;
    final quantity = int.tryParse(_quantity.text.trim());
    final unitCostPaise = _parsePaise();
    if (supplierId == null ||
        productId == null ||
        quantity == null ||
        unitCostPaise == null) {
      return;
    }
    setState(() => _isSaving = true);
    try {
      await ref
          .read(apiClientProvider)
          .post(
            '/shop/purchase-orders',
            body: {
              'supplier_id': supplierId,
              'items': [
                {
                  'product_id': productId,
                  'quantity': quantity,
                  'unit_cost_paise': unitCostPaise,
                },
              ],
            },
          );
      _quantity.clear();
      ref.invalidate(shopPurchaseOrdersProvider);
      if (mounted) {
        _showMessage(
          localizedText(
            'Purchase order created.',
            'सप्लायर ऑर्डर बन गया।',
            useHindi: useHindi,
          ),
        );
      }
    } on ApiException catch (error) {
      if (mounted) _showMessage(error.message);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _receiveOrder(ShopPurchaseOrder order, bool useHindi) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          localizedText(
            'Receive this delivery?',
            'क्या सामान मिल गया?',
            useHindi: useHindi,
          ),
        ),
        content: Text(
          localizedText(
            'Received quantities will be added to your inventory now.',
            'मिली हुई मात्रा अभी आपके स्टॉक में जुड़ जाएगी।',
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
              localizedText('Receive stock', 'स्टॉक लें', useHindi: useHindi),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _receivingOrders.add(order.id));
    try {
      await ref
          .read(apiClientProvider)
          .post('/shop/purchase-orders/${order.id}/receive');
      ref.invalidate(shopPurchaseOrdersProvider);
      ref.invalidate(shopInventoryProvider);
      ref.invalidate(shopDashboardProvider);
      ref.invalidate(shopInsightsProvider);
      if (mounted) {
        _showMessage(
          localizedText(
            'Stock received and inventory updated.',
            'माल मिल गया और स्टॉक में जुड़ गया।',
            useHindi: useHindi,
          ),
        );
      }
    } on ApiException catch (error) {
      if (mounted) _showMessage(error.message);
    } finally {
      if (mounted) setState(() => _receivingOrders.remove(order.id));
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  void _selectSuggestion(ShopInventoryProduct product) {
    setState(() {
      _productId = product.product.id;
      _quantity.text =
          '${(product.lowStockThreshold - product.product.stockQuantity).clamp(1, 100000)}';
      _unitCost.text = (product.product.pricePaise / 100).toStringAsFixed(2);
    });
  }

  @override
  Widget build(BuildContext context) {
    final useHindi = ref.watch(preferencesProvider).useHindi;
    final suppliers = ref.watch(shopSuppliersProvider);
    final inventory = ref.watch(shopInventoryProvider);
    final orders = ref.watch(shopPurchaseOrdersProvider);
    final dashboard = ref.watch(shopDashboardProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          localizedText(
            'Supplier reorders',
            'सप्लायर ऑर्डर',
            useHindi: useHindi,
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Text(
            localizedText(
              'Restock your shelves',
              'दुकान के लिए नया स्टॉक मँगाएँ',
              useHindi: useHindi,
            ),
            style: Theme.of(context).textTheme.headlineSmall
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 12),
          dashboard.when(
            loading: () => const LinearProgressIndicator(),
            error: (error, stack) => Text('$error'),
            data: (value) {
              final suggestions = [...value.outOfStock, ...value.lowStock];
              if (suggestions.isEmpty) return const SizedBox.shrink();
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        localizedText(
                          'Suggested restock',
                          'स्टॉक मँगाने के सुझाव',
                          useHindi: useHindi,
                        ),
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      for (final item in suggestions.take(6))
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(item.product.name),
                          subtitle: Text(
                            '${item.product.stockQuantity} ${item.product.unit} · ${localizedText('alert at', 'चेतावनी', useHindi: useHindi)} ${item.lowStockThreshold}',
                          ),
                          trailing: const Icon(Icons.add_circle_outline),
                          onTap: () => _selectSuggestion(item),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 12),
          suppliers.when(
            loading: () => const LoadingPanel(),
            error: (error, stack) => ErrorPanel(
              message: '$error',
              onRetry: () => ref.invalidate(shopSuppliersProvider),
            ),
            data: (supplierRows) => inventory.when(
              loading: () => const LoadingPanel(),
              error: (error, stack) => ErrorPanel(
                message: '$error',
                onRetry: () => ref.invalidate(shopInventoryProvider),
              ),
              data: (inventoryRows) =>
                  supplierRows.isEmpty || inventoryRows.isEmpty
                  ? EmptyPanel(
                      title: localizedText(
                        'Supplier or inventory is missing',
                        'सप्लायर या स्टॉक की जानकारी नहीं',
                        useHindi: useHindi,
                      ),
                      message: localizedText(
                        'Add a supplier and inventory before making a purchase order.',
                        'सप्लायर ऑर्डर से पहले सप्लायर और सामान जोड़ें।',
                        useHindi: useHindi,
                      ),
                      icon: Icons.local_shipping_outlined,
                    )
                  : Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Form(
                          key: _formKey,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                localizedText(
                                  'New purchase order',
                                  'नया सप्लायर ऑर्डर',
                                  useHindi: useHindi,
                                ),
                                style: Theme.of(context).textTheme.titleLarge
                                    ?.copyWith(fontWeight: FontWeight.w800),
                              ),
                              const SizedBox(height: 12),
                              DropdownButtonFormField<int>(
                                initialValue:
                                    supplierRows.any(
                                      (row) => row.id == _supplierId,
                                    )
                                    ? _supplierId
                                    : null,
                                isExpanded: true,
                                decoration: InputDecoration(
                                  labelText: localizedText(
                                    'Supplier',
                                    'सप्लायर',
                                    useHindi: useHindi,
                                  ),
                                ),
                                items: supplierRows
                                    .map(
                                      (row) => DropdownMenuItem(
                                        value: row.id,
                                        child: Text(
                                          '${row.name} · ${row.area}',
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    )
                                    .toList(),
                                onChanged: _isSaving
                                    ? null
                                    : (value) =>
                                          setState(() => _supplierId = value),
                                validator: (value) => value == null
                                    ? localizedText(
                                        'Choose a supplier.',
                                        'सप्लायर चुनें।',
                                        useHindi: useHindi,
                                      )
                                    : null,
                              ),
                              const SizedBox(height: 10),
                              DropdownButtonFormField<int>(
                                initialValue:
                                    inventoryRows.any(
                                      (row) => row.product.id == _productId,
                                    )
                                    ? _productId
                                    : null,
                                isExpanded: true,
                                decoration: InputDecoration(
                                  labelText: localizedText(
                                    'Inventory item',
                                    'सामान',
                                    useHindi: useHindi,
                                  ),
                                ),
                                items: inventoryRows
                                    .map(
                                      (row) => DropdownMenuItem(
                                        value: row.product.id,
                                        child: Text(
                                          '${row.product.name} · ${row.product.unit}',
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    )
                                    .toList(),
                                onChanged: _isSaving
                                    ? null
                                    : (value) =>
                                          setState(() => _productId = value),
                                validator: (value) => value == null
                                    ? localizedText(
                                        'Choose an inventory item.',
                                        'सामान चुनें।',
                                        useHindi: useHindi,
                                      )
                                    : null,
                              ),
                              const SizedBox(height: 10),
                              TextFormField(
                                controller: _quantity,
                                keyboardType: TextInputType.number,
                                decoration: InputDecoration(
                                  labelText: localizedText(
                                    'Quantity to order',
                                    'मँगाने की मात्रा',
                                    useHindi: useHindi,
                                  ),
                                ),
                                validator: (value) {
                                  final parsed = int.tryParse(
                                    value?.trim() ?? '',
                                  );
                                  if (parsed == null || parsed <= 0) {
                                    return localizedText(
                                      'Enter a whole quantity above zero.',
                                      'शून्य से बड़ी पूरी मात्रा लिखें।',
                                      useHindi: useHindi,
                                    );
                                  }
                                  return null;
                                },
                              ),
                              const SizedBox(height: 10),
                              TextFormField(
                                controller: _unitCost,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                decoration: InputDecoration(
                                  labelText: localizedText(
                                    'Supplier cost per unit (Rs)',
                                    'एक इकाई का सप्लायर दाम (Rs)',
                                    useHindi: useHindi,
                                  ),
                                ),
                                validator: (value) => _parsePaise() == null
                                    ? localizedText(
                                        'Enter a valid non-negative price.',
                                        'शून्य या उससे बड़ा सही दाम लिखें।',
                                        useHindi: useHindi,
                                      )
                                    : null,
                              ),
                              const SizedBox(height: 14),
                              FilledButton.icon(
                                onPressed: _isSaving
                                    ? null
                                    : () => _createOrder(useHindi),
                                icon: _isSaving
                                    ? const SizedBox(
                                        height: 18,
                                        width: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : const Icon(Icons.send_outlined),
                                label: Text(
                                  localizedText(
                                    'Create purchase order',
                                    'सप्लायर ऑर्डर बनाएँ',
                                    useHindi: useHindi,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            localizedText(
              'Purchase order history',
              'सप्लायर ऑर्डर इतिहास',
              useHindi: useHindi,
            ),
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          orders.when(
            loading: () => const LoadingPanel(),
            error: (error, stack) => ErrorPanel(
              message: '$error',
              onRetry: () => ref.invalidate(shopPurchaseOrdersProvider),
            ),
            data: (rows) => rows.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      localizedText(
                        'Your created orders will be saved here.',
                        'आपके सप्लायर ऑर्डर यहाँ दिखेंगे।',
                        useHindi: useHindi,
                      ),
                    ),
                  )
                : Column(
                    children: [
                      for (final order in rows)
                        Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        '${order.supplierName} · #${order.id}',
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium
                                            ?.copyWith(
                                              fontWeight: FontWeight.w800,
                                            ),
                                      ),
                                    ),
                                    Text(formatRupees(order.totalPaise)),
                                  ],
                                ),
                                Text(
                                  order.items
                                      .map(
                                        (item) =>
                                            '${item.productName}: ${item.quantity} ${item.unit}',
                                      )
                                      .join(' · '),
                                ),
                                const SizedBox(height: 6),
                                Chip(
                                  label: Text(
                                    order.status == 'received'
                                        ? localizedText(
                                            'Received',
                                            'मिल गया',
                                            useHindi: useHindi,
                                          )
                                        : localizedText(
                                            'Waiting for delivery',
                                            'डिलीवरी बाकी',
                                            useHindi: useHindi,
                                          ),
                                  ),
                                ),
                                if (order.status == 'pending')
                                  SizedBox(
                                    width: double.infinity,
                                    child: OutlinedButton.icon(
                                      onPressed:
                                          _receivingOrders.contains(order.id)
                                          ? null
                                          : () =>
                                                _receiveOrder(order, useHindi),
                                      icon: _receivingOrders.contains(order.id)
                                          ? const SizedBox(
                                              width: 18,
                                              height: 18,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                              ),
                                            )
                                          : const Icon(Icons.inventory_rounded),
                                      label: Text(
                                        localizedText(
                                          'Receive stock',
                                          'स्टॉक लें',
                                          useHindi: useHindi,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
