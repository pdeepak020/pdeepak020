import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/api_client.dart';
import '../core/catalogue_models.dart';
import '../core/models.dart';
import '../core/providers.dart';
import '../core/texts.dart';
import '../widgets/barcode_button.dart';
import '../widgets/common.dart';

class ShopkeeperInventoryScreen extends ConsumerStatefulWidget {
  const ShopkeeperInventoryScreen({super.key});

  @override
  ConsumerState<ShopkeeperInventoryScreen> createState() =>
      _ShopkeeperInventoryScreenState();
}

class _ShopkeeperInventoryScreenState
    extends ConsumerState<ShopkeeperInventoryScreen> {
  final Set<int> _busyProductIds = {};
  bool _isSaving = false;

  Future<void> _changeStock(
    ShopInventoryProduct row,
    int delta,
    bool useHindi,
  ) async {
    final product = row.product;
    setState(() => _busyProductIds.add(product.id));
    try {
      await ref
          .read(apiClientProvider)
          .post('/shop/products/${product.id}/stock', body: {'delta': delta});
      ref.invalidate(shopInventoryProvider);
      ref.invalidate(shopDashboardProvider);
      ref.invalidate(shopInsightsProvider);
    } on ApiException catch (error) {
      if (mounted) {
        _showMessage(
          localizedText(
            'Stock was not changed. ${error.message}',
            'स्टॉक नहीं बदला। ${error.message}',
            useHindi: useHindi,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busyProductIds.remove(product.id));
    }
  }

  Future<void> _editProduct({
    ShopInventoryProduct? existing,
    required bool useHindi,
  }) async {
    final payload = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) =>
          _InventoryProductEditor(existing: existing, useHindi: useHindi),
    );
    if (payload == null || !mounted) return;
    setState(() => _isSaving = true);
    try {
      final api = ref.read(apiClientProvider);
      if (existing == null) {
        await api.post('/shop/products', body: payload);
      } else {
        await api.put('/shop/products/${existing.product.id}', body: payload);
      }
      ref.invalidate(shopInventoryProvider);
      ref.invalidate(shopDashboardProvider);
      ref.invalidate(shopInsightsProvider);
      if (mounted) {
        _showMessage(
          localizedText(
            'Inventory saved.',
            'स्टॉक सहेज लिया गया।',
            useHindi: useHindi,
          ),
        );
      }
    } on ApiException catch (error) {
      if (mounted) {
        _showMessage(
          localizedText(
            'Could not save this item. ${error.message}',
            'यह सामान सहेजा नहीं गया। ${error.message}',
            useHindi: useHindi,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final useHindi = ref.watch(preferencesProvider).useHindi;
    final inventory = ref.watch(shopInventoryProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(localizedText('Inventory', 'स्टॉक', useHindi: useHindi)),
        actions: [
          TextButton.icon(
            onPressed: () => context.push('/shop/add-stock'),
            icon: const Icon(Icons.document_scanner_outlined),
            label: Text(
              localizedText('Add stock', 'माल जोड़ें', useHindi: useHindi),
            ),
          ),
          IconButton(
            tooltip: localizedText(
              'New item',
              'सामान जोड़ें',
              useHindi: useHindi,
            ),
            onPressed: _isSaving
                ? null
                : () => _editProduct(useHindi: useHindi),
            icon: const Icon(Icons.add_rounded),
          ),
        ],
      ),
      body: inventory.when(
        loading: () => const LoadingPanel(),
        error: (error, stack) => ErrorPanel(
          message: '$error',
          onRetry: () => ref.invalidate(shopInventoryProvider),
        ),
        data: (items) => items.isEmpty
            ? EmptyPanel(
                title: localizedText(
                  'Your inventory is empty',
                  'आपका स्टॉक खाली है',
                  useHindi: useHindi,
                ),
                message: localizedText(
                  'Add your first product to start accepting orders.',
                  'ऑर्डर लेने के लिए पहला सामान जोड़ें।',
                  useHindi: useHindi,
                ),
                icon: Icons.inventory_2_outlined,
              )
            : RefreshIndicator(
                onRefresh: () async => ref.invalidate(shopInventoryProvider),
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  itemCount: items.length,
                  separatorBuilder: (context, index) =>
                      const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final row = items[index];
                    final product = row.product;
                    final isBusy = _busyProductIds.contains(product.id);
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        product.name,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium
                                            ?.copyWith(
                                              fontWeight: FontWeight.w800,
                                            ),
                                      ),
                                      Text(
                                        '${product.brand} · ${formatRupees(product.pricePaise)} / ${product.unit}',
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  tooltip: localizedText(
                                    'Edit item',
                                    'सामान बदलें',
                                    useHindi: useHindi,
                                  ),
                                  onPressed: _isSaving
                                      ? null
                                      : () => _editProduct(
                                          existing: row,
                                          useHindi: useHindi,
                                        ),
                                  icon: const Icon(Icons.edit_outlined),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Chip(
                                  avatar: const Icon(
                                    Icons.inventory_2_outlined,
                                    size: 18,
                                  ),
                                  label: Text(
                                    '${product.stockQuantity} ${product.unit}',
                                  ),
                                ),
                                Chip(
                                  label: Text(
                                    product.isAvailable
                                        ? localizedText(
                                            'Available',
                                            'उपलब्ध',
                                            useHindi: useHindi,
                                          )
                                        : localizedText(
                                            'Hidden',
                                            'छिपा हुआ',
                                            useHindi: useHindi,
                                          ),
                                  ),
                                ),
                                if (row.bulkMinQuantity != null)
                                  Chip(
                                    label: Text(
                                      '${localizedText('Bulk', 'थोक', useHindi: useHindi)} · MOQ ${row.bulkMinQuantity}',
                                    ),
                                  ),
                              ],
                            ),
                            if (row.isBlocked)
                              Text(
                                '${localizedText('Hidden by admin', 'एडमिन ने छिपाया है', useHindi: useHindi)}: ${row.blockReason ?? ''}',
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.error,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            if (row.expiryDate != null)
                              Text(
                                '${localizedText('Expiry', 'आख़िरी तारीख़', useHindi: useHindi)}: ${row.expiryDate}',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '${localizedText('Low-stock alert at', 'कम स्टॉक चेतावनी', useHindi: useHindi)} ${row.lowStockThreshold}',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall,
                                  ),
                                ),
                                IconButton.filledTonal(
                                  tooltip: localizedText(
                                    'Remove one',
                                    'एक घटाएँ',
                                    useHindi: useHindi,
                                  ),
                                  onPressed:
                                      isBusy || product.stockQuantity == 0
                                      ? null
                                      : () => _changeStock(row, -1, useHindi),
                                  icon: const Icon(Icons.remove_rounded),
                                ),
                                const SizedBox(width: 8),
                                IconButton.filledTonal(
                                  tooltip: localizedText(
                                    'Add one',
                                    'एक जोड़ें',
                                    useHindi: useHindi,
                                  ),
                                  onPressed: isBusy
                                      ? null
                                      : () => _changeStock(row, 1, useHindi),
                                  icon: isBusy
                                      ? const SizedBox(
                                          width: 18,
                                          height: 18,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : const Icon(Icons.add_rounded),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
      ),
    );
  }
}

class _InventoryProductEditor extends StatefulWidget {
  const _InventoryProductEditor({
    required this.existing,
    required this.useHindi,
  });

  final ShopInventoryProduct? existing;
  final bool useHindi;

  @override
  State<_InventoryProductEditor> createState() =>
      _InventoryProductEditorState();
}

class _InventoryProductEditorState extends State<_InventoryProductEditor> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _brand;
  late final TextEditingController _unit;
  late final TextEditingController _packSize;
  late final Map<String, TextEditingController> _nutrition;
  late final TextEditingController _price;
  late final TextEditingController _mrp;
  late final TextEditingController _stock;
  late final TextEditingController _threshold;
  late final TextEditingController _expiry;
  late final TextEditingController _bulkMinimum;
  late final TextEditingController _bulkPrice;
  late final TextEditingController _imageUrl;
  late final TextEditingController _barcode;
  late int _gstPercent;
  late bool _available;

  bool get _useHindi => widget.useHindi;
  ShopInventoryProduct? get _existing => widget.existing;

  @override
  void initState() {
    super.initState();
    final product = _existing?.product;
    _name = TextEditingController(text: product?.name ?? '');
    _brand = TextEditingController(text: product?.brand ?? 'Local');
    _unit = TextEditingController(text: product?.unit ?? 'piece');
    _packSize = TextEditingController(text: product?.packSize ?? '');
    _nutrition = {
      for (final nutrient in const [
        'sugar_g',
        'saturated_fat_g',
        'salt_g',
        'fibre_g',
        'protein_g',
      ])
        nutrient: TextEditingController(
          text: switch (product?.nutrition[nutrient]) {
            final amount? => formatQuantity(amount),
            null => '',
          },
        ),
    };
    _price = TextEditingController(
      text: product == null
          ? ''
          : (product.pricePaise / 100).toStringAsFixed(2),
    );
    _mrp = TextEditingController(
      text: product == null ? '' : (product.mrpPaise / 100).toStringAsFixed(2),
    );
    _stock = TextEditingController(text: '${product?.stockQuantity ?? 0}');
    _threshold = TextEditingController(
      text: '${_existing?.lowStockThreshold ?? 5}',
    );
    _expiry = TextEditingController(text: _existing?.expiryDate ?? '');
    _bulkMinimum = TextEditingController(
      text: _existing?.bulkMinQuantity?.toString() ?? '',
    );
    _bulkPrice = TextEditingController(
      text: _existing?.bulkPricePaise == null
          ? ''
          : (_existing!.bulkPricePaise! / 100).toStringAsFixed(2),
    );
    _imageUrl = TextEditingController(text: product?.imageUrl ?? '');
    _available = product?.isAvailable ?? true;
    _barcode = TextEditingController(text: _existing?.barcode ?? '');
    _gstPercent = _existing?.gstPercent ?? 0;
  }

  @override
  void dispose() {
    _name.dispose();
    _brand.dispose();
    _unit.dispose();
    _packSize.dispose();
    for (final controller in _nutrition.values) {
      controller.dispose();
    }
    _price.dispose();
    _mrp.dispose();
    _stock.dispose();
    _threshold.dispose();
    _expiry.dispose();
    _bulkMinimum.dispose();
    _bulkPrice.dispose();
    _imageUrl.dispose();
    _barcode.dispose();
    super.dispose();
  }

  int? _paise(String value) {
    final amount = double.tryParse(value.trim());
    if (amount == null || !amount.isFinite || amount < 0) return null;
    return (amount * 100).round();
  }

  int? _wholeNumber(String value) => int.tryParse(value.trim());

  /// Null when the shop left every number empty.
  Map<String, double>? _packNumbers() {
    final known = {
      ...?_existing?.product.nutrition,
      for (final MapEntry(:key, :value) in _nutrition.entries)
        key: ?double.tryParse(value.text.trim()),
    };
    known.removeWhere(
      (key, value) => _nutrition[key]?.text.trim().isEmpty ?? false,
    );
    return known.isEmpty ? null : known;
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    final pricePaise = _paise(_price.text)!;
    final mrpPaise = _paise(_mrp.text)!;
    final bulkMinimum = _bulkMinimum.text.trim().isEmpty
        ? null
        : _wholeNumber(_bulkMinimum.text);
    final bulkPricePaise = _bulkPrice.text.trim().isEmpty
        ? null
        : _paise(_bulkPrice.text);
    if (mrpPaise < pricePaise) {
      _showError(
        localizedText(
          'MRP must not be lower than the selling price.',
          'MRP बिक्री के दाम से कम नहीं होना चाहिए।',
          useHindi: _useHindi,
        ),
      );
      return;
    }
    if ((bulkMinimum == null) != (bulkPricePaise == null)) {
      _showError(
        localizedText(
          'Enter both wholesale MOQ and bulk price, or leave both empty.',
          'थोक मात्रा और दाम दोनों भरें या दोनों खाली छोड़ें।',
          useHindi: _useHindi,
        ),
      );
      return;
    }
    if (bulkPricePaise != null && bulkPricePaise > pricePaise) {
      _showError(
        localizedText(
          'Bulk price must not be higher than the regular price.',
          'थोक का दाम सामान्य दाम से ज़्यादा नहीं होना चाहिए।',
          useHindi: _useHindi,
        ),
      );
      return;
    }
    final barcode = _barcode.text.trim();
    if (barcode.isNotEmpty &&
        !RegExp(r'^[0-9A-Za-z-]{4,32}$').hasMatch(barcode)) {
      _showError(
        localizedText(
          'A barcode has 4 to 32 letters or numbers.',
          'बारकोड में 4 से 32 अक्षर या अंक होते हैं।',
          useHindi: _useHindi,
        ),
      );
      return;
    }
    Navigator.of(context).pop({
      'name': _name.text.trim(),
      'brand': _brand.text.trim(),
      'unit': _unit.text.trim(),
      'pack_size': _packSize.text.trim(),
      'nutrition': _packNumbers(),
      'price_paise': pricePaise,
      'mrp_paise': mrpPaise,
      'stock_quantity': _wholeNumber(_stock.text)!,
      'low_stock_threshold': _wholeNumber(_threshold.text)!,
      'is_available': _available,
      'expiry_date': _expiry.text.trim().isEmpty ? null : _expiry.text.trim(),
      'bulk_min_quantity': bulkMinimum,
      'bulk_price_paise': bulkPricePaise,
      'barcode': barcode.isEmpty ? null : barcode,
      'gst_percent': _gstPercent,
      'image_url': _imageUrl.text.trim().isEmpty ? null : _imageUrl.text.trim(),
    });
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      _existing == null
          ? localizedText('Add product', 'सामान जोड़ें', useHindi: _useHindi)
          : localizedText('Edit product', 'सामान बदलें', useHindi: _useHindi),
    ),
    content: SizedBox(
      width: 440,
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _textField(
                _name,
                localizedText(
                  'Product name',
                  'सामान का नाम',
                  useHindi: _useHindi,
                ),
                required: true,
                maxLength: 140,
              ),
              _textField(
                _brand,
                localizedText('Brand', 'ब्रांड', useHindi: _useHindi),
                maxLength: 80,
              ),
              _textField(
                _unit,
                localizedText(
                  'Unit (kg, packet, piece)',
                  'इकाई (kg, packet, piece)',
                  useHindi: _useHindi,
                ),
                required: true,
                maxLength: 24,
              ),
              _textField(
                _packSize,
                localizedText(
                  'Pack size, such as 400 g (optional)',
                  'पैक साइज़, जैसे 400 g (ज़रूरी नहीं)',
                  useHindi: _useHindi,
                ),
                maxLength: 24,
              ),
              _textField(
                _price,
                localizedText(
                  'Selling price (Rs)',
                  'बिक्री दाम (Rs)',
                  useHindi: _useHindi,
                ),
                required: true,
                money: true,
              ),
              _textField(
                _mrp,
                localizedText('MRP (Rs)', 'MRP (Rs)', useHindi: _useHindi),
                required: true,
                money: true,
              ),
              _textField(
                _stock,
                localizedText(
                  'Available stock',
                  'उपलब्ध स्टॉक',
                  useHindi: _useHindi,
                ),
                required: true,
                number: true,
              ),
              _textField(
                _threshold,
                localizedText(
                  'Low-stock alert at',
                  'कम स्टॉक चेतावनी',
                  useHindi: _useHindi,
                ),
                required: true,
                number: true,
              ),
              TextFormField(
                controller: _barcode,
                decoration: InputDecoration(
                  labelText: localizedText(
                    'Barcode (optional)',
                    'बारकोड (ज़रूरी नहीं)',
                    useHindi: _useHindi,
                  ),
                  suffixIcon: BarcodeButton(
                    onCode: (code) => setState(() => _barcode.text = code),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<int>(
                initialValue: _gstPercent,
                decoration: InputDecoration(
                  labelText: localizedText(
                    'GST rate',
                    'GST दर',
                    useHindi: _useHindi,
                  ),
                ),
                items: [
                  for (final rate in {0, 5, 12, 18, 28, 40, _gstPercent})
                    DropdownMenuItem(value: rate, child: Text('$rate%')),
                ],
                onChanged: (value) => _gstPercent = value ?? _gstPercent,
              ),
              const SizedBox(height: 10),
              _textField(
                _expiry,
                localizedText(
                  'Expiry date (YYYY-MM-DD)',
                  'आख़िरी तारीख़ (YYYY-MM-DD)',
                  useHindi: _useHindi,
                ),
              ),
              _textField(
                _bulkMinimum,
                localizedText(
                  'Wholesale MOQ',
                  'थोक न्यूनतम मात्रा',
                  useHindi: _useHindi,
                ),
                number: true,
              ),
              _textField(
                _bulkPrice,
                localizedText(
                  'Wholesale price (Rs)',
                  'थोक दाम (Rs)',
                  useHindi: _useHindi,
                ),
                money: true,
              ),
              _textField(
                _imageUrl,
                localizedText(
                  'Product image URL (optional)',
                  'तस्वीर लिंक (वैकल्पिक)',
                  useHindi: _useHindi,
                ),
              ),
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                shape: const Border(),
                // Keeps the typed numbers when the section is closed.
                maintainState: true,
                title: Text(
                  localizedText(
                    'Health numbers on the pack (optional)',
                    'पैक पर लिखे सेहत के अंक (ज़रूरी नहीं)',
                    useHindi: _useHindi,
                  ),
                ),
                subtitle: Text(
                  localizedText(
                    'For 100 g or 100 ml. Customers see Healthy, Okay or Have less.',
                    '100 g या 100 ml के लिए। ग्राहक को सेहतमंद, ठीक-ठाक या कम खाएँ दिखेगा।',
                    useHindi: _useHindi,
                  ),
                ),
                children: [
                  for (final MapEntry(:key, :value) in _nutrition.entries)
                    _gramsField(key, value),
                ],
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  localizedText(
                    'Show as available',
                    'उपलब्ध दिखाएँ',
                    useHindi: _useHindi,
                  ),
                ),
                value: _available,
                onChanged: (value) => setState(() => _available = value),
              ),
            ],
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(localizedText('Cancel', 'रद्द करें', useHindi: _useHindi)),
      ),
      FilledButton(
        onPressed: _save,
        child: Text(localizedText('Save', 'सहेजें', useHindi: _useHindi)),
      ),
    ],
  );

  Widget _gramsField(String nutrient, TextEditingController controller) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextFormField(
          controller: controller,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: '${nutrientName(nutrient, trFor(_useHindi))} (g)',
          ),
          validator: (value) {
            final text = value?.trim() ?? '';
            final grams = double.tryParse(text);
            if (text.isEmpty || (grams != null && grams >= 0 && grams <= 100)) {
              return null;
            }
            return localizedText(
              'Enter 0 to 100 grams.',
              '0 से 100 ग्राम लिखें।',
              useHindi: _useHindi,
            );
          },
        ),
      );

  Widget _textField(
    TextEditingController controller,
    String label, {
    bool required = false,
    bool number = false,
    bool money = false,
    int? maxLength,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: TextFormField(
      controller: controller,
      keyboardType: number || money
          ? const TextInputType.numberWithOptions(decimal: true)
          : TextInputType.text,
      maxLength: maxLength,
      decoration: InputDecoration(labelText: label, counterText: ''),
      validator: (value) {
        final text = value?.trim() ?? '';
        if (required && text.isEmpty) {
          return localizedText(
            'This field is needed.',
            'यह जानकारी ज़रूरी है।',
            useHindi: _useHindi,
          );
        }
        if (number && text.isNotEmpty) {
          final parsed = _wholeNumber(text);
          if (parsed == null || parsed < 0) {
            return localizedText(
              'Enter a whole number above or equal to zero.',
              'शून्य या उससे बड़ी पूरी संख्या लिखें।',
              useHindi: _useHindi,
            );
          }
        }
        if (money && text.isNotEmpty) {
          final parsed = _paise(text);
          if (parsed == null) {
            return localizedText(
              'Enter a valid price.',
              'सही दाम लिखें।',
              useHindi: _useHindi,
            );
          }
        }
        return null;
      },
    ),
  );
}
