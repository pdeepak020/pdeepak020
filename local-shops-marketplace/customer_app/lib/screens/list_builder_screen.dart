import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/api_client.dart';
import '../core/best_plan.dart';
import '../core/design.dart';
import '../core/models.dart';
import '../core/providers.dart';
import '../core/texts.dart';
import '../widgets/best_plan_card.dart';
import '../widgets/budget.dart';
import '../widgets/common.dart';
import '../widgets/deal_panel.dart';
import '../widgets/text_capture.dart';

class ListBuilderScreen extends ConsumerStatefulWidget {
  const ListBuilderScreen({this.initialMode, this.initialItems, super.key});

  final String? initialMode;
  final List<ParsedListItem>? initialItems;

  @override
  ConsumerState<ListBuilderScreen> createState() => _ListBuilderScreenState();
}

class _ListBuilderScreenState extends ConsumerState<ListBuilderScreen> {
  final _text = TextEditingController();
  List<ParsedListItem> _items = [];
  bool _isParsing = false;

  @override
  void initState() {
    super.initState();
    _items = List.of(widget.initialItems ?? const []);
    _text.text = _items.map((item) => _formatListLine(item)).join('\n');
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  String _formatListLine(ParsedListItem item) {
    final quantity = item.quantity == item.quantity.roundToDouble()
        ? item.quantity.toInt().toString()
        : item.quantity.toString();
    return '$quantity ${item.unit ?? ''} ${item.name}'.trim();
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _parseText() async {
    if (_text.text.trim().isEmpty) {
      _showMessage(
        localizedText(
          'Type or speak a few items first.',
          'पहले कुछ सामान लिखें या बोलें।',
          useHindi: ref.read(preferencesProvider).useHindi,
        ),
      );
      return;
    }
    setState(() => _isParsing = true);
    try {
      final response =
          await ref
                  .read(apiClientProvider)
                  .post('/lists/parse', body: {'text': _text.text})
              as Map<String, dynamic>;
      final rows = response['items'] as List<dynamic>;
      if (!mounted) return;
      setState(() {
        _items = rows
            .map((row) => ParsedListItem.fromJson(row as Map<String, dynamic>))
            .toList();
      });
    } on ApiException catch (error) {
      if (mounted) _showMessage(error.message);
    } finally {
      if (mounted) setState(() => _isParsing = false);
    }
  }

  void _updateItem(int index, ParsedListItem item) {
    setState(() => _items[index] = item);
  }

  Future<void> _addCustomItem() async {
    final useHindi = ref.read(preferencesProvider).useHindi;
    if (_items.length >= 50) {
      _showMessage(
        localizedText(
          'A list can have up to 50 items.',
          'एक लिस्ट में 50 सामान तक जोड़ें।',
          useHindi: useHindi,
        ),
      );
      return;
    }
    final name = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          localizedText('Add an item', 'सामान जोड़ें', useHindi: useHindi),
        ),
        content: TextField(
          controller: name,
          autofocus: true,
          maxLength: 140,
          decoration: InputDecoration(
            labelText: localizedText(
              'Item name',
              'सामान का नाम',
              useHindi: useHindi,
            ),
          ),
          onSubmitted: (value) => Navigator.pop(context, value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              localizedText('Cancel', 'रद्द करें', useHindi: useHindi),
            ),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, name.text),
            child: Text(localizedText('Add', 'जोड़ें', useHindi: useHindi)),
          ),
        ],
      ),
    );
    name.dispose();
    if (result == null || !mounted) return;
    if (result.trim().isEmpty) {
      _showMessage(
        localizedText(
          'Enter an item name.',
          'सामान का नाम लिखें।',
          useHindi: useHindi,
        ),
      );
      return;
    }
    setState(() {
      _items.add(
        ParsedListItem(
          name: result.trim(),
          normalizedName: result.trim().toLowerCase(),
          quantity: 1,
        ),
      );
    });
  }

  Future<void> _saveList() async {
    final useHindi = ref.read(preferencesProvider).useHindi;
    if (_items.isEmpty) {
      _showMessage(
        localizedText(
          'Add items before saving.',
          'सहेजने से पहले सामान जोड़ें।',
          useHindi: useHindi,
        ),
      );
      return;
    }
    if (_items.length > 50 ||
        _items.any(
          (item) =>
              item.name.trim().isEmpty ||
              item.name.trim().length > 140 ||
              item.quantity <= 0 ||
              item.quantity > 10000,
        )) {
      _showMessage(
        localizedText(
          'Check item names and quantities before saving.',
          'सहेजने से पहले सामान के नाम और मात्रा जाँचें।',
          useHindi: useHindi,
        ),
      );
      return;
    }
    final nameController = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          localizedText('Save this list', 'लिस्ट सहेजें', useHindi: useHindi),
        ),
        content: TextField(
          controller: nameController,
          autofocus: true,
          maxLength: 100,
          decoration: InputDecoration(
            labelText: localizedText(
              'List name',
              'लिस्ट का नाम',
              useHindi: useHindi,
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              localizedText('Cancel', 'रद्द करें', useHindi: useHindi),
            ),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, nameController.text.trim()),
            child: Text(localizedText('Save', 'सहेजें', useHindi: useHindi)),
          ),
        ],
      ),
    );
    nameController.dispose();
    if (name == null || !mounted) return;
    if (name.trim().isEmpty) {
      _showMessage(
        localizedText(
          'Enter a name for your list.',
          'अपनी लिस्ट का नाम लिखें।',
          useHindi: useHindi,
        ),
      );
      return;
    }
    try {
      await ref
          .read(apiClientProvider)
          .post(
            '/lists',
            body: {
              'name': name.trim(),
              'items': _items
                  .map(
                    (item) => {
                      'name': item.name.trim(),
                      'quantity': item.quantity,
                      'unit': item.unit ?? 'piece',
                      'brand_preference': item.brandPreference,
                      'allow_substitution': item.allowSubstitution,
                    },
                  )
                  .toList(),
            },
          );
      ref.invalidate(savedListsProvider);
      if (mounted) {
        _showMessage(
          localizedText('List saved.', 'लिस्ट सहेज ली गई।', useHindi: useHindi),
        );
      }
    } on ApiException catch (error) {
      if (mounted) _showMessage(error.message);
    }
  }

  void _findShops() {
    final useHindi = ref.read(preferencesProvider).useHindi;
    if (_items.isEmpty) {
      _showMessage(
        localizedText(
          'Add items to your list first.',
          'पहले अपनी लिस्ट में सामान जोड़ें।',
          useHindi: useHindi,
        ),
      );
      return;
    }
    if (_items.length > 50 ||
        _items.any(
          (item) =>
              item.name.trim().isEmpty ||
              item.name.trim().length > 140 ||
              item.quantity <= 0 ||
              item.quantity > 10000,
        )) {
      _showMessage(
        localizedText(
          'Check your list: use up to 50 items, with a name and quantity for each.',
          'लिस्ट जाँचें: 50 सामान तक रखें और हर सामान का नाम व मात्रा लिखें।',
          useHindi: useHindi,
        ),
      );
      return;
    }
    context.push('/matching', extra: List<ParsedListItem>.of(_items));
  }

  @override
  Widget build(BuildContext context) {
    final useHindi = ref.watch(preferencesProvider).useHindi;
    final input = [
      TextCapture(
        controller: _text,
        onDone: _parseText,
        startWith: widget.initialMode,
        label: localizedText(
          'Your items, one per line',
          'आपका सामान, हर लाइन में एक',
          useHindi: useHindi,
        ),
        hint: localizedText(
          '2 kg atta\n1 litre mustard oil\n5 packets salt',
          '2 किलो आटा\n1 लीटर सरसों तेल\n5 पैकेट नमक',
          useHindi: useHindi,
        ),
      ),
      const SizedBox(height: 10),
      FilledButton.icon(
        // Once the list is read, the green button below is the next step.
        style: _items.isEmpty
            ? null
            : FilledButton.styleFrom(
                backgroundColor: Theme.of(context)
                    .colorScheme
                    .secondaryContainer,
                foregroundColor: Theme.of(context)
                    .colorScheme
                    .onSecondaryContainer,
              ).merge(plainButtonStyle),
        onPressed: _isParsing ? null : _parseText,
        icon: _isParsing
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.playlist_add_check),
        label: Text(
          localizedText('Read my list', 'लिस्ट पढ़ें', useHindi: useHindi),
        ),
      ),
    ];
    final items = [
      Row(
        children: [
          Expanded(
            child: Text(
              localizedText(
                'Your list · ${_items.length}',
                'आपकी लिस्ट · ${_items.length}',
                useHindi: useHindi,
              ),
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
          ),
          IconButton(
            tooltip: localizedText(
              'Add an item',
              'सामान जोड़ें',
              useHindi: useHindi,
            ),
            onPressed: _addCustomItem,
            icon: const Icon(Icons.add_circle_outline),
          ),
        ],
      ),
      const SizedBox(height: 6),
      for (var index = 0; index < _items.length; index++)
        ParsedItemEditor(
          key: ValueKey('item-$index'),
          item: _items[index],
          useHindi: useHindi,
          onChanged: (item) => _updateItem(index, item),
          onRemove: () => setState(() => _items.removeAt(index)),
        ),
      const SizedBox(height: 2),
      const BudgetTile(),
    ];
    return Scaffold(
      appBar: AppBar(
        title: Text(
          localizedText(
            'Make a shopping list',
            'खरीदारी की लिस्ट',
            useHindi: useHindi,
          ),
        ),
        actions: [
          IconButton(
            tooltip: localizedText(
              'Save list',
              'लिस्ट सहेजें',
              useHindi: useHindi,
            ),
            onPressed: _saveList,
            icon: const Icon(Icons.bookmark_add_outlined),
          ),
        ],
      ),
      bottomNavigationBar: _items.isEmpty
          ? null
          : SafeArea(
              minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: FilledButton.icon(
                onPressed: _findShops,
                icon: const Icon(Icons.workspace_premium_outlined),
                label: Text(
                  localizedText(
                    'Find the best deal',
                    'सबसे अच्छा सौदा खोजें',
                    useHindi: useHindi,
                  ),
                ),
              ),
            ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          const OrderSteps(current: 1),
          ...input,
          if (_items.isNotEmpty) ...[const SizedBox(height: 22), ...items],
        ],
      ),
    );
  }
}

class ParsedItemEditor extends StatefulWidget {
  const ParsedItemEditor({
    required this.item,
    required this.useHindi,
    required this.onChanged,
    required this.onRemove,
    super.key,
  });

  final ParsedListItem item;
  final bool useHindi;
  final ValueChanged<ParsedListItem> onChanged;
  final VoidCallback onRemove;

  @override
  State<ParsedItemEditor> createState() => _ParsedItemEditorState();
}

class _ParsedItemEditorState extends State<ParsedItemEditor> {
  static const _commonUnits = {
    null,
    'kg',
    'g',
    'litre',
    'ml',
    'packet',
    'piece',
    'dozen',
  };
  late final TextEditingController _name;
  late final TextEditingController _quantity;
  late final TextEditingController _brand;
  late final FocusNode _quantityFocus;
  bool _isOpen = false;
  bool _isOwnChange = false;

  void _change(ParsedListItem item) {
    _isOwnChange = true;
    widget.onChanged(item);
  }

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.item.name);
    _quantity = TextEditingController(
      text: _formatQuantity(widget.item.quantity),
    );
    _brand = TextEditingController(text: widget.item.brandPreference ?? '');
    _quantityFocus = FocusNode()..addListener(_syncQuantityAfterEditing);
  }

  @override
  void didUpdateWidget(covariant ParsedItemEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Rows are kept by position, so another item may have moved into this one.
    if (!identical(oldWidget.item, widget.item) && !_isOwnChange) {
      _isOpen = false;
    }
    _isOwnChange = false;
    final quantityText = _formatQuantity(widget.item.quantity);
    if (_name.text != widget.item.name) _name.text = widget.item.name;
    if (!_quantityFocus.hasFocus && _quantity.text != quantityText) {
      _quantity.text = quantityText;
    }
    if (_brand.text != (widget.item.brandPreference ?? '')) {
      _brand.text = widget.item.brandPreference ?? '';
    }
  }

  void _syncQuantityAfterEditing() {
    if (_quantityFocus.hasFocus) return;
    final quantity = double.tryParse(_quantity.text);
    if (quantity == null || quantity <= 0 || quantity > 10000) {
      _quantity.text = _formatQuantity(widget.item.quantity);
      return;
    }
    if (quantity != widget.item.quantity) {
      _change(widget.item.copyWith(quantity: quantity));
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _quantity.dispose();
    _brand.dispose();
    _quantityFocus
      ..removeListener(_syncQuantityAfterEditing)
      ..dispose();
    super.dispose();
  }

  String _formatQuantity(double value) =>
      value == value.roundToDouble() ? value.toInt().toString() : '$value';

  void _setQuantity(double value) {
    if (value <= 0 || value > 10000) return;
    _quantity.text = _formatQuantity(value);
    _change(widget.item.copyWith(quantity: value));
  }

  static Widget? _noCounter(
    BuildContext context, {
    required int currentLength,
    required int? maxLength,
    required bool isFocused,
  }) => null;

  /// One tap changes 500 g by 50 g, but 2 kg by 1 kg.
  double get _step => switch (widget.item.unit) {
    'g' || 'ml' => 50,
    _ => 1,
  };

  String get _amount {
    final unit = switch (widget.item.unit) {
      null => '',
      'litre' => widget.useHindi ? 'लीटर' : 'litre',
      'packet' => widget.useHindi ? 'पैकेट' : 'packet',
      'piece' => widget.useHindi ? 'पीस' : 'piece',
      'dozen' => widget.useHindi ? 'दर्जन' : 'dozen',
      final other => other,
    };
    return '${_formatQuantity(widget.item.quantity)} $unit'.trim();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final colors = Theme.of(context).colorScheme;
    final item = widget.item;
    final name = item.name.trim();
    final isLast = item.quantity - _step <= 0;
    final details = [
      if (item.brandPreference?.trim().isNotEmpty == true)
        item.brandPreference!.trim(),
      if (!item.allowSubstitution)
        localizedText('Only this', 'सिर्फ़ यही', useHindi: widget.useHindi),
    ].join(' · ');
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: () => setState(() => _isOpen = !_isOpen),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 56),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 8, 4, 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  name.isEmpty
                                      ? localizedText(
                                          'Type a name',
                                          'नाम लिखें',
                                          useHindi: widget.useHindi,
                                        )
                                      : name[0].toUpperCase() +
                                            name.substring(1),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: text.titleSmall?.copyWith(
                                    color: name.isEmpty ? colors.error : null,
                                  ),
                                ),
                                if (details.isNotEmpty)
                                  Text(
                                    details,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: text.bodySmall,
                                  ),
                              ],
                            ),
                          ),
                          Icon(
                            _isOpen ? Icons.expand_less : Icons.expand_more,
                            size: 20,
                            color: colors.onSurfaceVariant,
                            semanticLabel: localizedText(
                              'Change details',
                              'जानकारी बदलें',
                              useHindi: widget.useHindi,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: isLast
                    ? localizedText(
                        'Remove item',
                        'सामान हटाएँ',
                        useHindi: widget.useHindi,
                      )
                    : localizedText(
                        'Reduce quantity',
                        'मात्रा घटाएँ',
                        useHindi: widget.useHindi,
                      ),
                onPressed: isLast
                    ? widget.onRemove
                    : () => _setQuantity(item.quantity - _step),
                icon: Icon(isLast ? Icons.delete_outline : Icons.remove),
              ),
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 44, maxWidth: 76),
                child: Text(
                  _amount,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: text.titleSmall,
                ),
              ),
              IconButton(
                tooltip: localizedText(
                  'Increase quantity',
                  'मात्रा बढ़ाएँ',
                  useHindi: widget.useHindi,
                ),
                onPressed: () => _setQuantity(item.quantity + _step),
                icon: const Icon(Icons.add),
              ),
            ],
          ),
          if (_isOpen) _form(context),
        ],
      ),
    );
  }

  Widget _form(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
    child: Column(
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _name,
                maxLength: 140,
                buildCounter: _noCounter,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: localizedText(
                    'Item',
                    'सामान',
                    useHindi: widget.useHindi,
                  ),
                  isDense: true,
                ),
                onChanged: (value) =>
                    _change(widget.item.copyWith(name: value)),
              ),
            ),
            IconButton(
              tooltip: localizedText(
                'Remove item',
                'सामान हटाएँ',
                useHindi: widget.useHindi,
              ),
              onPressed: widget.onRemove,
              icon: const Icon(Icons.delete_outline),
            ),
          ],
        ),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (context, constraints) {
            final quantityControls = Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: localizedText(
                    'Reduce quantity',
                    'मात्रा घटाएँ',
                    useHindi: widget.useHindi,
                  ),
                  onPressed: () => _setQuantity(widget.item.quantity - 1),
                  icon: const Icon(Icons.remove_circle_outline),
                ),
                SizedBox(
                  width: 80,
                  child: TextField(
                    controller: _quantity,
                    focusNode: _quantityFocus,
                    textAlign: TextAlign.center,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText: localizedText(
                        'Qty',
                        'मात्रा',
                        useHindi: widget.useHindi,
                      ),
                      isDense: true,
                    ),
                    onChanged: (value) {
                      final quantity = double.tryParse(value);
                      _change(widget.item.copyWith(quantity: quantity ?? 0));
                    },
                  ),
                ),
                IconButton(
                  tooltip: localizedText(
                    'Increase quantity',
                    'मात्रा बढ़ाएँ',
                    useHindi: widget.useHindi,
                  ),
                  onPressed: () => _setQuantity(widget.item.quantity + 1),
                  icon: const Icon(Icons.add_circle_outline),
                ),
              ],
            );
            final unitPicker = DropdownButtonFormField<String?>(
              initialValue: widget.item.unit,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: localizedText(
                  'Unit',
                  'इकाई',
                  useHindi: widget.useHindi,
                ),
                isDense: true,
              ),
              items:
                  [
                        (
                          null,
                          localizedText(
                            'Any unit',
                            'कोई भी',
                            useHindi: widget.useHindi,
                          ),
                        ),
                        ('kg', 'kg'),
                        ('g', 'g'),
                        (
                          'litre',
                          localizedText(
                            'litre',
                            'लीटर',
                            useHindi: widget.useHindi,
                          ),
                        ),
                        ('ml', 'ml'),
                        (
                          'packet',
                          localizedText(
                            'packet',
                            'पैकेट',
                            useHindi: widget.useHindi,
                          ),
                        ),
                        (
                          'piece',
                          localizedText(
                            'piece',
                            'पीस',
                            useHindi: widget.useHindi,
                          ),
                        ),
                        (
                          'dozen',
                          localizedText(
                            'dozen',
                            'दर्जन',
                            useHindi: widget.useHindi,
                          ),
                        ),
                        // Keep units such as loaf or strip selectable.
                        if (!_commonUnits.contains(widget.item.unit))
                          (widget.item.unit, widget.item.unit!),
                      ]
                      .map(
                        (entry) => DropdownMenuItem<String?>(
                          value: entry.$1,
                          child: Text(entry.$2),
                        ),
                      )
                      .toList(),
              onChanged: (unit) => _change(
                widget.item.copyWith(unit: unit, clearUnit: unit == null),
              ),
            );
            if (constraints.maxWidth < 360) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: quantityControls,
                  ),
                  const SizedBox(height: 8),
                  unitPicker,
                ],
              );
            }
            return Row(
              children: [
                quantityControls,
                const SizedBox(width: 6),
                Expanded(child: unitPicker),
              ],
            );
          },
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _brand,
          maxLength: 80,
          buildCounter: _noCounter,
          decoration: InputDecoration(
            labelText: localizedText(
              'Brand preference (optional)',
              'पसंदीदा ब्रांड (ज़रूरी नहीं)',
              useHindi: widget.useHindi,
            ),
            isDense: true,
          ),
          onChanged: (value) => _change(
            widget.item.copyWith(
              brandPreference: value,
              clearBrandPreference: value.trim().isEmpty,
            ),
          ),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          title: Text(
            localizedText(
              'Allow a similar item',
              'मिलता-जुलता सामान चलेगा',
              useHindi: widget.useHindi,
            ),
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          value: widget.item.allowSubstitution,
          onChanged: (value) =>
              _change(widget.item.copyWith(allowSubstitution: value)),
        ),
      ],
    ),
  );
}

class ShopMatchingScreen extends ConsumerStatefulWidget {
  const ShopMatchingScreen({required this.items, super.key});

  final List<ParsedListItem> items;

  @override
  ConsumerState<ShopMatchingScreen> createState() => _ShopMatchingScreenState();
}

class _ShopMatchingScreenState extends ConsumerState<ShopMatchingScreen> {
  bool _isAddingToCart = false;
  ShoppingPlan? _chosen;

  @override
  Widget build(BuildContext context) {
    final useHindi = ref.watch(preferencesProvider).useHindi;
    final encoded = jsonEncode(
      widget.items.map((item) => item.toMatchPayload()).toList(),
    );
    if (widget.items.isEmpty) return const _NoListPage();
    final result = ref.watch(shopComparisonProvider(encoded));
    final tr = ref.tr;
    final text = Theme.of(context).textTheme;
    final comparison = result.valueOrNull;
    final plans = comparison == null
        ? const <ShoppingPlan>[]
        : rankPlans(comparison);
    final plan = _chosen ?? plans.firstOrNull;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Best deal', 'सबसे अच्छा सौदा'))),
      bottomNavigationBar: plan == null
          ? null
          : SafeArea(
              minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(58),
                ),
                onPressed: _isAddingToCart
                    ? null
                    : () => _addToCart(context, [
                        for (final stop in plan.stops) ...stop.lines,
                        // Counted so the customer is told they're missing.
                        for (final index in plan.notFound)
                          comparison!.comparisons.first.lines[index],
                      ], useHindi),
                icon: _isAddingToCart
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.shopping_cart_checkout_rounded),
                label: Text(
                  '${tr('Add to cart', 'कार्ट में डालें')} · ${formatRupees(plan.totalPaise)}',
                ),
              ),
            ),
      body: result.when(
        loading: () => const LoadingPanel(),
        error: (error, stack) => ErrorPanel(
          message: '$error',
          onRetry: () => ref.invalidate(shopComparisonProvider(encoded)),
        ),
        data: (comparison) {
          if (plan == null) {
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
              children: [
                const OrderSteps(current: 2),
                EmptyPanel(
                  title: tr('No matching shop yet', 'अभी कोई मिलती दुकान नहीं'),
                  message: tr(
                    'Try changing an item name or check again later.',
                    'सामान का नाम बदलकर या बाद में फिर देखें।',
                  ),
                  icon: Icons.storefront_outlined,
                ),
              ],
            );
          }
          final choices = planChoices(comparison);
          final names = dealNames([for (final (tags, _) in choices) tags]);
          final compared = comparison.comparisons.length;
          List<String> notesFor(ShoppingPlan option) => [
            if (option.foundCount < plans.first.foundCount)
              foundLabel(option, tr),
            if (option.otherBrandCount > plans.first.otherBrandCount)
              tr(
                'Another brand for ${option.otherBrandCount} '
                    '${option.otherBrandCount == 1 ? 'item' : 'items'}',
                '${option.otherBrandCount} सामान में दूसरा ब्रांड',
              ),
          ];
          final deals = DealPanel(
            title: tr(
              'We found your best deal!',
              'आपका सबसे अच्छा सौदा मिल गया!',
            ),
            subtitle: compared == 1
                ? tr('1 shop has these items', 'यह सामान 1 दुकान पर है')
                : tr(
                    '$compared shops checked for price and time',
                    '$compared दुकानों के दाम और समय देखे',
                  ),
            notes: notesFor(plan),
            choices: [
              for (final (position, (_, option)) in choices.indexed)
                DealChoice(
                  tag: names[position],
                  totalPaise: option.totalPaise,
                  etaMinutes: option.etaMinutes,
                  isSelected: option.isSameAs(plan),
                  hasNote: notesFor(option).isNotEmpty,
                  onTap: () => setState(() => _chosen = option),
                ),
            ],
          );
          final card = BestPlanCard(
            plan: plan,
            isOneShopOnly: _chosen != null && plan.stops.length == 1,
            reason: _reasonFor(plan, plans, tr),
            notFoundHelp: plan.notFound.isEmpty
                ? null
                : _NotFoundHelp(plan: plan, items: widget.items),
          );
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
            children: [
              const OrderSteps(current: 2),
              deals,
              const SizedBox(height: 14),
              card,
              const SizedBox(height: 12),
              Text(
                tr(
                  'Prices and stock are from now. The shop confirms your order.',
                  'दाम और स्टॉक अभी के हैं। दुकान आपका ऑर्डर पक्का करेगी।',
                ),
                style: text.bodySmall,
              ),
            ],
          );
        },
      ),
    );
  }

  /// One plain sentence on why this plan is the answer.
  String _reasonFor(
    ShoppingPlan plan,
    List<ShoppingPlan> plans,
    String Function(String english, String hindi) tr,
  ) {
    final count = plan.stops.length;
    if (count == 1 && _chosen != null) {
      return tr('Only from this shop.', 'सिर्फ़ इसी दुकान से।');
    }
    if (count == 1) {
      return tr('One shop has it all.', 'एक ही दुकान से सब मिल जाएगा।');
    }
    final oneShop = plans
        .where(
          (row) => row.stops.length == 1 && row.foundCount >= plan.foundCount,
        )
        .firstOrNull;
    final saved = oneShop == null ? 0 : oneShop.totalPaise - plan.totalPaise;
    if (oneShop == null) {
      return tr(
        'No single shop has it all, so one rider collects from $count shops.',
        'एक दुकान पर सब नहीं है, इसलिए एक राइडर $count दुकानों से लाएगा।',
      );
    }
    return saved > 0
        ? tr(
            'You save ${formatRupees(saved)}. One rider collects from $count shops.',
            '${formatRupees(saved)} की बचत। एक राइडर $count दुकानों से लाएगा।',
          )
        : tr(
            'One rider collects from $count shops.',
            'एक राइडर $count दुकानों से लाएगा।',
          );
  }

  Future<void> _addToCart(
    BuildContext context,
    List<MatchedLine> lines,
    bool useHindi,
  ) async {
    if (_isAddingToCart) return;
    final quantitiesByProduct = <int, int>{};
    var skippedCount = 0;
    for (final line in lines) {
      final product = line.product;
      final quantity = line.productQuantity;
      if (product == null ||
          !product.isAvailable ||
          quantity == null ||
          !quantity.isFinite ||
          quantity <= 0 ||
          quantity != quantity.roundToDouble()) {
        skippedCount++;
        continue;
      }
      quantitiesByProduct.update(
        product.id,
        (existing) => existing + quantity.toInt(),
        ifAbsent: () => quantity.toInt(),
      );
    }

    if (quantitiesByProduct.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            localizedText(
              'No available whole-unit items can be added. Edit the list or choose another shop.',
              'पूरी मात्रा वाला उपलब्ध सामान नहीं मिला। लिस्ट बदलें या दूसरी दुकान चुनें।',
              useHindi: useHindi,
            ),
          ),
        ),
      );
      return;
    }

    setState(() => _isAddingToCart = true);
    try {
      await ref
          .read(apiClientProvider)
          .post(
            '/cart/items/batch',
            body: {
              'items': quantitiesByProduct.entries
                  .map(
                    (entry) => {
                      'product_id': entry.key,
                      'quantity': entry.value,
                    },
                  )
                  .toList(),
            },
          );
      ref.invalidate(cartProvider);
      if (!context.mounted) return;
      final message = skippedCount == 0
          ? localizedText(
              'List items added to your cart. Review them and continue to checkout.',
              'लिस्ट का सामान कार्ट में जुड़ गया। देखें और ऑर्डर आगे बढ़ाएँ।',
              useHindi: useHindi,
            )
          : localizedText(
              'Available items added. $skippedCount custom, unavailable, or fractional item(s) still need attention.',
              'उपलब्ध सामान जोड़ दिया। $skippedCount कस्टम, अनुपलब्ध या आधी मात्रा वाले सामान पर ध्यान दें।',
              useHindi: useHindi,
            );
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
      context.go('/cart');
    } on ApiException catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            localizedText(
              'Could not add the list. ${error.message}',
              'लिस्ट नहीं जुड़ सकी। ${error.message}',
              useHindi: useHindi,
            ),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _isAddingToCart = false);
    }
  }
}

class _NoListPage extends ConsumerWidget {
  const _NoListPage();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tr = ref.tr;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Best shops', 'अच्छी दुकानें'))),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            EmptyPanel(
              title: tr('Make a list first', 'पहले लिस्ट बनाएँ'),
              message: tr(
                'We compare shops using the items in your list.',
                'आपकी लिस्ट के सामान से दुकानों की तुलना होती है।',
              ),
              icon: Icons.list_alt_rounded,
            ),
            FilledButton(
              onPressed: () => context.push('/list-builder'),
              child: Text(tr('Make a list', 'लिस्ट बनाएँ')),
            ),
          ],
        ),
      ),
    );
  }
}

/// Names the items nobody has and lets the customer act on them.
class _NotFoundHelp extends ConsumerWidget {
  const _NotFoundHelp({required this.plan, required this.items});

  final ShoppingPlan plan;
  final List<ParsedListItem> items;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tr = ref.tr;
    final missing = [for (final index in plan.notFound) items[index]];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(missing.map((item) => item.name).join(', ')),
        Wrap(
          children: [
            _AskPriceButton(shop: plan.stops.first.shop, items: missing),
            TextButton.icon(
              onPressed: () => context.push('/list-builder', extra: items),
              icon: const Icon(Icons.edit_rounded),
              label: Text(tr('Change item name', 'सामान का नाम बदलें')),
            ),
          ],
        ),
      ],
    );
  }
}

/// Asks the shop for the price of items it doesn't list.
class _AskPriceButton extends ConsumerStatefulWidget {
  const _AskPriceButton({required this.shop, required this.items});

  final Shop shop;
  final List<ParsedListItem> items;

  @override
  ConsumerState<_AskPriceButton> createState() => _AskPriceButtonState();
}

class _AskPriceButtonState extends ConsumerState<_AskPriceButton> {
  bool _isBusy = false;
  bool _isSent = false;

  Future<void> _send() async {
    setState(() => _isBusy = true);
    final sent = await tryAction(context, () async {
      await ref
          .read(apiClientProvider)
          .post(
            '/quotes',
            body: {
              'shop_id': widget.shop.id,
              'items': [
                for (final item in widget.items)
                  {
                    'name': item.name.trim(),
                    'quantity': item.quantity.ceil(),
                    'unit': item.unit,
                  },
              ],
            },
          );
    });
    if (!mounted) return;
    ref.invalidate(quotesProvider);
    setState(() {
      _isBusy = false;
      _isSent = sent;
    });
  }

  @override
  Widget build(BuildContext context) {
    final tr = ref.tr;
    if (_isSent) {
      return TextButton.icon(
        onPressed: () => context.push('/price-requests'),
        icon: const Icon(Icons.check_circle_outline),
        label: Text(tr('Asked. See replies', 'पूछ लिया। जवाब देखें')),
      );
    }
    return TextButton.icon(
      onPressed: _isBusy ? null : _send,
      icon: const Icon(Icons.help_outline_rounded),
      label: Text(
        tr('Ask ${widget.shop.name}', '${widget.shop.name} से पूछें'),
      ),
    );
  }
}
