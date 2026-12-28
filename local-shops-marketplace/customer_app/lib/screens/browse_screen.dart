import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/providers.dart';
import '../core/texts.dart';
import '../widgets/common.dart';

class BrowseScreen extends ConsumerStatefulWidget {
  const BrowseScreen({this.category, this.query, super.key});

  final String? category;
  final String? query;

  @override
  ConsumerState<BrowseScreen> createState() => _BrowseScreenState();
}

class _BrowseScreenState extends ConsumerState<BrowseScreen> {
  late final TextEditingController _search = TextEditingController(
    text: widget.query ?? '',
  );

  @override
  void didUpdateWidget(covariant BrowseScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.query != widget.query) {
      _search.text = widget.query ?? '';
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _searchFor(String query) {
    final trimmed = query.trim();
    context.go(
      '/shops${trimmed.isEmpty ? '' : '?q=${Uri.encodeQueryComponent(trimmed)}'}',
    );
  }

  @override
  Widget build(BuildContext context) {
    final useHindi = ref.watch(preferencesProvider).useHindi;
    final filter = (category: widget.category, query: widget.query);
    final shops = ref.watch(shopsProvider(filter));
    final products = widget.query?.isNotEmpty == true
        ? ref.watch(productSearchProvider(widget.query!))
        : null;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          localizedText('Nearby shops', 'पास की दुकानें', useHindi: useHindi),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          TextField(
            controller: _search,
            textInputAction: TextInputAction.search,
            onSubmitted: _searchFor,
            decoration: InputDecoration(
              hintText: localizedText(
                'Search shops or products',
                'दुकान या सामान खोजें',
                useHindi: useHindi,
              ),
              prefixIcon: const Icon(Icons.search),
              suffixIcon: IconButton(
                tooltip: localizedText('Search', 'खोजें', useHindi: useHindi),
                onPressed: () => _searchFor(_search.text),
                icon: const Icon(Icons.arrow_forward),
              ),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                _CategoryChip(
                  label: localizedText('All', 'सभी', useHindi: useHindi),
                  icon: Icons.grid_view_rounded,
                  selected: widget.category == null,
                  onTap: () => _selectCategory(null),
                ),
                for (final entry in const [
                  ('kirana', 'किराना', 'Grocery'),
                  ('hardware', 'हार्डवेयर', 'Hardware'),
                  ('pooja', 'पूजा', 'Pooja'),
                  ('wholesale', 'थोक', 'Wholesale'),
                  ('nursery', 'नर्सरी', 'Plants'),
                  ('medical', 'दवा', 'Medical'),
                  (
                    'stationery_electrical',
                    'स्टेशनरी / इलेक्ट्रिकल',
                    'Stationery / Electrical',
                  ),
                  ('bakery', 'बेकरी', 'Bakery'),
                ])
                  _CategoryChip(
                    label: localizedText(
                      entry.$3,
                      entry.$2,
                      useHindi: useHindi,
                    ),
                    icon: categoryIconFor(entry.$1),
                    selected: widget.category == entry.$1,
                    onTap: () => _selectCategory(entry.$1),
                  ),
              ],
            ),
          ),
          if (widget.query?.isNotEmpty == true) ...[
            SectionHeading(
              title: localizedText(
                'Products matching “${widget.query}”',
                'मिलता-जुलता सामान',
                useHindi: useHindi,
              ),
            ),
            products!.when(
              loading: () => const LoadingPanel(),
              error: (error, stack) => ErrorPanel(
                message: '$error',
                onRetry: () =>
                    ref.invalidate(productSearchProvider(widget.query!)),
              ),
              data: (items) => items.isEmpty
                  ? Text(
                      localizedText(
                        'No matching products found.',
                        'यह सामान नहीं मिला।',
                        useHindi: useHindi,
                      ),
                    )
                  : Column(
                      children: items
                          .map(
                            (product) => Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: ProductTile(product: product),
                            ),
                          )
                          .toList(),
                    ),
            ),
          ],
          SectionHeading(
            title: widget.query?.isNotEmpty == true
                ? localizedText(
                    'Shops matching your search',
                    'आपकी खोज से मिलती दुकानें',
                    useHindi: useHindi,
                  )
                : localizedText(
                    'Shops around Delta 1',
                    'डेल्टा 1 के आस-पास की दुकानें',
                    useHindi: useHindi,
                  ),
          ),
          shops.when(
            loading: () => const LoadingPanel(),
            error: (error, stack) => ErrorPanel(
              message: '$error',
              onRetry: () => ref.invalidate(shopsProvider(filter)),
            ),
            data: (items) => items.isEmpty
                ? EmptyPanel(
                    title: localizedText(
                      'No matching shops',
                      'कोई मिलती दुकान नहीं मिली',
                      useHindi: useHindi,
                    ),
                    message: localizedText(
                      'Try another name or category.',
                      'दूसरा नाम या कैटेगरी खोजें।',
                      useHindi: useHindi,
                    ),
                    icon: Icons.storefront_outlined,
                  )
                : Column(
                    children: items
                        .map(
                          (shop) => Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: ShopCard(
                              shop: shop,
                              onTap: () => context.go('/shops/${shop.id}'),
                            ),
                          ),
                        )
                        .toList(),
                  ),
          ),
        ],
      ),
    );
  }

  void _selectCategory(String? value) {
    final query = widget.query;
    final parameters = <String, String>{};
    if (value != null) parameters['category'] = value;
    if (query != null && query.isNotEmpty) parameters['q'] = query;
    final uri = Uri(
      path: '/shops',
      queryParameters: parameters.isEmpty ? null : parameters,
    );
    context.go(uri.toString());
  }
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(right: 8),
    child: FilterChip(
      avatar: Icon(icon, size: 18),
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
      showCheckmark: false,
      side: BorderSide(
        color: selected
            ? Theme.of(context).colorScheme.primary
            : Theme.of(context).colorScheme.outlineVariant,
      ),
      labelStyle: TextStyle(
        color: selected
            ? Theme.of(context).colorScheme.onSecondaryContainer
            : Theme.of(context).colorScheme.onSurface,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}
