import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/catalogue_models.dart';
import '../core/product_pictures.dart';
import '../core/providers.dart';
import '../widgets/common.dart';
import '../widgets/product_card.dart';

enum _Sort { usual, cheapest, discount }

const _shopCategories = [
  'kirana',
  'hardware',
  'pooja',
  'wholesale',
  'nursery',
  'medical',
  'stationery_electrical',
  'bakery',
];

/// Products by category with brand and health filters, or the list of shops.
class BrowseScreen extends ConsumerStatefulWidget {
  const BrowseScreen({
    this.aisle,
    this.category,
    this.query,
    this.showShops = false,
    this.startSearch = false,
    super.key,
  });

  final String? aisle;

  /// A kind of shop, such as kirana. Shows shops, not products.
  final String? category;
  final String? query;
  final bool showShops;
  final bool startSearch;

  @override
  ConsumerState<BrowseScreen> createState() => _BrowseScreenState();
}

class _BrowseScreenState extends ConsumerState<BrowseScreen> {
  late final _search = TextEditingController(text: widget.query ?? '');
  final _searchFocus = FocusNode();
  Timer? _typing;
  late String _query = _search.text.trim();
  late String? _aisle = widget.aisle;
  late String? _category = widget.category;
  late bool _showShops = widget.showShops || widget.category != null;
  bool _healthyOnly = false;
  Set<String> _brands = {};
  _Sort _sort = _Sort.usual;

  @override
  void initState() {
    super.initState();
    if (widget.startSearch) _focusSearch();
  }

  @override
  void didUpdateWidget(covariant BrowseScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Home can open this tab again with another category or a search.
    if (oldWidget.aisle != widget.aisle ||
        oldWidget.category != widget.category ||
        oldWidget.query != widget.query ||
        oldWidget.showShops != widget.showShops) {
      _search.text = widget.query ?? '';
      _query = _search.text.trim();
      _aisle = widget.aisle ?? _aisle;
      _category = widget.category;
      _showShops = widget.showShops || widget.category != null;
      _clearFilters();
    }
    if (widget.startSearch && !oldWidget.startSearch) _focusSearch();
  }

  @override
  void dispose() {
    _typing?.cancel();
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _focusSearch() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) _searchFocus.requestFocus();
  });

  void _clearFilters() {
    _healthyOnly = false;
    _brands = {};
    _sort = _Sort.usual;
  }

  void _searchFor(String text) {
    _typing?.cancel();
    final query = text.trim();
    if (query == _query) return;
    setState(() {
      _query = query;
      _clearFilters();
    });
  }

  void _openAisle(String key) => setState(() {
    _aisle = key;
    _clearFilters();
  });

  @override
  Widget build(BuildContext context) {
    final tr = ref.tr;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 12,
        toolbarHeight: 66,
        title: TextField(
          controller: _search,
          focusNode: _searchFocus,
          textInputAction: TextInputAction.search,
          onSubmitted: _searchFor,
          onChanged: (text) {
            _typing?.cancel();
            _typing = Timer(
              const Duration(milliseconds: 400),
              () => _searchFor(text),
            );
          },
          decoration: InputDecoration(
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(vertical: 13),
            hintText: tr(
              'Search item, brand, shop',
              'सामान, ब्रांड, दुकान खोजें',
            ),
            prefixIcon: const Icon(Icons.search_rounded),
            suffixIcon: _query.isEmpty
                ? null
                : IconButton(
                    tooltip: tr('Clear search', 'खोज हटाएँ'),
                    onPressed: () {
                      _search.clear();
                      _searchFor('');
                    },
                    icon: const Icon(Icons.close_rounded),
                  ),
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(52),
          child: Row(
            children: [
              for (final (isShops, label) in [
                (false, tr('Products', 'सामान')),
                (true, tr('Shops', 'दुकानें')),
              ])
                Expanded(
                  child: _TopTab(
                    label: label,
                    isSelected: _showShops == isShops,
                    onTap: () => setState(() => _showShops = isShops),
                  ),
                ),
            ],
          ),
        ),
      ),
      body: _showShops
          ? _shops()
          : _query.isNotEmpty
          ? _products((aisle: null, query: _query, shopId: null))
          : AsyncPanel(
              value: ref.watch(catalogueHomeProvider),
              onRetry: () => ref.invalidate(catalogueHomeProvider),
              builder: (home) {
                if (home.aisles.isEmpty) return _nothingHere();
                final selected = home.aisles.any((row) => row.key == _aisle)
                    ? _aisle!
                    : home.aisles.first.key;
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _AisleBar(
                      aisles: home.aisles,
                      selected: selected,
                      onSelect: _openAisle,
                    ),
                    Expanded(
                      child: _products((
                        aisle: selected,
                        query: null,
                        shopId: null,
                      )),
                    ),
                  ],
                );
              },
            ),
    );
  }

  Widget _nothingHere() {
    final tr = ref.tr;
    return EmptyPanel(
      title: tr('Nothing found', 'कुछ नहीं मिला'),
      message: tr(
        'Try another name, or give us your list.',
        'दूसरा नाम लिखें, या अपनी लिस्ट दें।',
      ),
      icon: Icons.search_off_rounded,
    );
  }

  Widget _products(CatalogueFilter filter) => AsyncPanel(
    value: ref.watch(catalogueProvider(filter)),
    onRetry: () => ref.invalidate(catalogueProvider(filter)),
    builder: (all) {
      if (all.isEmpty) return _nothingHere();
      final brands = {for (final item in all) item.product.brand}.toList()
        ..sort();
      final hasHealth = all.any((item) => item.health != null);
      var shown = [
        for (final item in all)
          if (_brands.isEmpty || _brands.contains(item.product.brand)) item,
      ];
      var onlyOkay = false;
      if (_healthyOnly) {
        // Biscuits may have no healthy item, so show the better ones instead.
        final good = shown.where((item) => item.health?.level == 'good');
        onlyOkay = good.isEmpty;
        shown = onlyOkay
            ? shown.where((item) => item.health?.level == 'okay').toList()
            : good.toList();
      }
      switch (_sort) {
        case _Sort.usual:
          break;
        case _Sort.cheapest:
          shown.sort(
            (a, b) => a.product.pricePaise.compareTo(b.product.pricePaise),
          );
        case _Sort.discount:
          shown.sort(
            (a, b) =>
                b.product.discountPercent.compareTo(a.product.discountPercent),
          );
      }
      return CustomScrollView(
        key: PageStorageKey('${filter.aisle}/${filter.query}'),
        slivers: [
          SliverToBoxAdapter(
            child: _filters(brands: brands, hasHealth: hasHealth),
          ),
          if (shown.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    Text(
                      ref.tr(
                        'No item matches these filters.',
                        'इन फ़िल्टर में कोई सामान नहीं।',
                      ),
                      textAlign: TextAlign.center,
                    ),
                    TextButton(
                      onPressed: () => setState(_clearFilters),
                      child: Text(ref.tr('Clear filters', 'फ़िल्टर हटाएँ')),
                    ),
                  ],
                ),
              ),
            ),
          if (onlyOkay && shown.isNotEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                child: Text(
                  ref.tr(
                    'No healthy item here. These are better than the rest.',
                    'यहाँ सेहतमंद सामान नहीं है। ये बाकी से बेहतर हैं।',
                  ),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
            sliver: ProductGrid(items: shown),
          ),
        ],
      );
    },
  );

  Widget _filters({required List<String> brands, required bool hasHealth}) {
    final tr = ref.tr;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
      child: Row(
        spacing: 8,
        children: [
          if (hasHealth)
            FilterChip(
              avatar: const Icon(Icons.eco_rounded, size: 18),
              showCheckmark: false,
              label: Text(tr('Healthy', 'सेहतमंद')),
              selected: _healthyOnly,
              onSelected: (value) => setState(() => _healthyOnly = value),
            ),
          if (brands.length > 1)
            FilterChip(
              avatar: const Icon(Icons.sell_outlined, size: 18),
              showCheckmark: false,
              label: Text(
                _brands.isEmpty
                    ? tr('Brand', 'ब्रांड')
                    : '${tr('Brand', 'ब्रांड')} (${_brands.length})',
              ),
              selected: _brands.isNotEmpty,
              onSelected: (_) => _chooseBrands(brands),
            ),
          for (final (sort, label) in [
            (_Sort.cheapest, tr('Low price', 'कम दाम')),
            (_Sort.discount, tr('Big discount', 'ज़्यादा छूट')),
          ])
            FilterChip(
              showCheckmark: false,
              label: Text(label),
              selected: _sort == sort,
              onSelected: (value) =>
                  setState(() => _sort = value ? sort : _Sort.usual),
            ),
        ],
      ),
    );
  }

  Future<void> _chooseBrands(List<String> brands) async {
    final tr = ref.trNow;
    final chosen = {..._brands};
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheet) => ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.7,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                tr('Choose brands', 'ब्रांड चुनें'),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final brand in brands)
                      CheckboxListTile(
                        title: Text(brandLabel(brand, tr)),
                        value: chosen.contains(brand),
                        onChanged: (value) => setSheet(
                          () => value == true
                              ? chosen.add(brand)
                              : chosen.remove(brand),
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                  ),
                  onPressed: () => Navigator.pop(context),
                  child: Text(tr('Show items', 'सामान दिखाएँ')),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (mounted) setState(() => _brands = chosen);
  }

  Widget _shops() {
    final tr = ref.tr;
    final useHindi = ref.watch(preferencesProvider).useHindi;
    final filter = (category: _category, query: _query.isEmpty ? null : _query);
    return Column(
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
          child: Row(
            spacing: 8,
            children: [
              for (final category in [null, ..._shopCategories])
                ChoiceChip(
                  showCheckmark: false,
                  label: Text(
                    category == null
                        ? tr('All', 'सभी')
                        : categoryLabelFor(category, useHindi: useHindi),
                  ),
                  selected: _category == category,
                  onSelected: (_) => setState(() => _category = category),
                ),
            ],
          ),
        ),
        Expanded(
          child: AsyncPanel(
            value: ref.watch(shopsProvider(filter)),
            onRetry: () => ref.invalidate(shopsProvider(filter)),
            builder: (shops) => shops.isEmpty
                ? _nothingHere()
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 20),
                    itemCount: shops.length,
                    separatorBuilder: (context, index) =>
                        const SizedBox(height: 10),
                    itemBuilder: (context, index) => ShopCard(
                      shop: shops[index],
                      onTap: () => context.push('/shops/${shops[index].id}'),
                    ),
                  ),
          ),
        ),
      ],
    );
  }
}

class _TopTab extends StatelessWidget {
  const _TopTab({
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: isSelected,
      child: InkWell(
        onTap: onTap,
        child: Container(
          height: 50,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                width: isSelected ? 3 : 1,
                color: isSelected ? colors.primary : colors.outlineVariant,
              ),
            ),
          ),
          child: Text(
            label,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              color: isSelected ? colors.primary : colors.onSurfaceVariant,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

/// The strip of categories on the left.
class _AisleBar extends ConsumerWidget {
  const _AisleBar({
    required this.aisles,
    required this.selected,
    required this.onSelect,
  });

  final List<Aisle> aisles;
  final String selected;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tr = ref.tr;
    final colors = Theme.of(context).colorScheme;
    return SizedBox(
      // Small phones need the room for two cards.
      width: MediaQuery.sizeOf(context).width < 360 ? 70 : 82,
      child: ColoredBox(
        color: colors.surface,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 16),
          children: [
            for (final aisle in aisles)
              Semantics(
                button: true,
                selected: aisle.key == selected,
                child: InkWell(
                  onTap: () => onSelect(aisle.key),
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(5, 10, 5, 10),
                    decoration: BoxDecoration(
                      color: aisle.key == selected
                          ? colors.primaryContainer
                          : null,
                      border: Border(
                        left: BorderSide(
                          width: 4,
                          color: aisle.key == selected
                              ? colors.primary
                              : Colors.transparent,
                        ),
                      ),
                    ),
                    child: Column(
                      children: [
                        Image.asset(
                          'assets/icons/${pictureForAisle(aisle.key)}.png',
                          width: 34,
                          excludeFromSemantics: true,
                        ),
                        const SizedBox(height: 5),
                        Text(
                          tr(aisle.english, aisle.hindi),
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(fontSize: 12, height: 1.2),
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
