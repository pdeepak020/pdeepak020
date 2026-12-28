import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/providers.dart';
import '../core/texts.dart';
import '../widgets/common.dart';

class _Category {
  const _Category(this.value, this.english, this.hindi);

  final String value;
  final String english;
  final String hindi;
}

const _categories = [
  _Category('kirana', 'Grocery', 'किराना'),
  _Category('hardware', 'Hardware', 'हार्डवेयर'),
  _Category('pooja', 'Pooja', 'पूजा'),
  _Category('wholesale', 'Wholesale', 'थोक'),
  _Category('nursery', 'Plants', 'नर्सरी'),
  _Category('medical', 'Medical', 'दवा'),
  _Category(
    'stationery_electrical',
    'Stationery / Electrical',
    'स्टेशनरी / इलेक्ट्रिकल',
  ),
  _Category('bakery', 'Bakery', 'बेकरी'),
];

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _searchShops(String query) {
    final trimmed = query.trim();
    if (trimmed.isNotEmpty) {
      context.go('/shops?q=${Uri.encodeQueryComponent(trimmed)}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final useHindi = ref.watch(preferencesProvider).useHindi;
    final shops = ref.watch(shopsProvider((category: null, query: null)));
    final offers = ref.watch(offersProvider);
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.secondaryContainer,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(
                Icons.location_on_outlined,
                color: Theme.of(context).colorScheme.onSecondaryContainer,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    localizedText(
                      'DELIVERING TO',
                      'यहाँ डिलीवरी',
                      useHindi: useHindi,
                    ),
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                  Text(
                    'Delta 1, Greater Noida',
                    style: Theme.of(context).textTheme.titleSmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: localizedText(
              'Account and settings',
              'खाता और सेटिंग',
              useHindi: useHindi,
            ),
            onPressed: () => context.go('/account'),
            icon: const Icon(Icons.person_outline),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          TextField(
            controller: _search,
            textInputAction: TextInputAction.search,
            onSubmitted: _searchShops,
            decoration: InputDecoration(
              filled: true,
              fillColor: Theme.of(context).colorScheme.surfaceContainerLow,
              hintText: localizedText(
                'Find a shop or product',
                'दुकान या सामान खोजें',
                useHindi: useHindi,
              ),
              prefixIcon: const Icon(Icons.search),
              suffixIcon: IconButton(
                tooltip: localizedText('Search', 'खोजें', useHindi: useHindi),
                onPressed: () => _searchShops(_search.text),
                icon: const Icon(Icons.arrow_forward),
              ),
            ),
          ),
          const SizedBox(height: 14),
          _NeighborhoodBanner(useHindi: useHindi),
          _TodaysOffersShortcut(
            offerCount: offers.whenOrNull(data: (items) => items.length),
            useHindi: useHindi,
            onTap: () => context.go('/offers'),
          ),
          Text(
            localizedText(
              'Shop by category',
              'कैटेगरी से दुकान चुनें',
              useHindi: useHindi,
            ),
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 104,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _categories.length,
              separatorBuilder: (context, index) => const SizedBox(width: 10),
              itemBuilder: (context, index) {
                final category = _categories[index];
                final colors = Theme.of(context).colorScheme;
                return SizedBox(
                  width: 104,
                  child: Card(
                    color: colors.surface,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () =>
                          context.go('/shops?category=${category.value}'),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 8,
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            CategoryIcon(category: category.value, size: 52),
                            const SizedBox(height: 6),
                            Text(
                              localizedText(
                                category.english,
                                category.hindi,
                                useHindi: useHindi,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          SectionHeading(
            title: localizedText(
              'Make your shopping list',
              'खरीदारी की लिस्ट बनाएँ',
              useHindi: useHindi,
            ),
          ),
          _ListChoice(
            icon: Icons.photo_camera_outlined,
            title: localizedText(
              'Send a photo',
              'फ़ोटो भेजें',
              useHindi: useHindi,
            ),
            subtitle: localizedText(
              'Read a handwritten or printed list',
              'लिखी या छपी लिस्ट पढ़ें',
              useHindi: useHindi,
            ),
            onTap: () => context.go('/list-builder?mode=photo'),
            active: true,
          ),
          const SizedBox(height: 10),
          _ListChoice(
            icon: Icons.mic_none_outlined,
            title: localizedText(
              'Speak your list',
              'बोलकर लिस्ट बनाएँ',
              useHindi: useHindi,
            ),
            subtitle: localizedText(
              'Speak in Hindi or English',
              'हिंदी या English में बोलें',
              useHindi: useHindi,
            ),
            onTap: () => context.go('/list-builder?mode=voice'),
            active: true,
          ),
          const SizedBox(height: 10),
          _ListChoice(
            icon: Icons.edit_note_outlined,
            title: localizedText(
              'Type your list',
              'लिस्ट टाइप करें',
              useHindi: useHindi,
            ),
            subtitle: localizedText(
              'Type items, quantities and units',
              'सामान, मात्रा और इकाई लिखें',
              useHindi: useHindi,
            ),
            onTap: () => context.go('/list-builder?mode=type'),
            active: true,
          ),
          SectionHeading(
            title: localizedText(
              'Shops near you',
              'आपके पास की दुकानें',
              useHindi: useHindi,
            ),
            trailing: TextButton(
              onPressed: () => context.go('/shops'),
              child: Text(
                localizedText('See all', 'सभी देखें', useHindi: useHindi),
              ),
            ),
          ),
          shops.when(
            loading: () => const LoadingPanel(),
            error: (error, stack) => ErrorPanel(
              message: '$error',
              onRetry: () =>
                  ref.invalidate(shopsProvider((category: null, query: null))),
            ),
            data: (items) => items.isEmpty
                ? EmptyPanel(
                    title: localizedText(
                      'No shops yet',
                      'अभी दुकानें नहीं हैं',
                      useHindi: useHindi,
                    ),
                    message: localizedText(
                      'Please check again soon.',
                      'थोड़ी देर बाद फिर देखें।',
                      useHindi: useHindi,
                    ),
                  )
                : Column(
                    children: items
                        .take(3)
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
          const SizedBox(height: 10),
          SampleBadge(),
        ],
      ),
    );
  }
}

class _TodaysOffersShortcut extends StatelessWidget {
  const _TodaysOffersShortcut({
    required this.offerCount,
    required this.useHindi,
    required this.onTap,
  });

  final int? offerCount;
  final bool useHindi;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      color: colors.surface,
      margin: const EdgeInsets.only(bottom: 18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  color: colors.secondaryContainer,
                  borderRadius: BorderRadius.circular(17),
                ),
                child: Icon(
                  Icons.local_offer_rounded,
                  color: colors.onSecondaryContainer,
                  size: 28,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      localizedText(
                        "Today's offers",
                        'आज के ऑफ़र',
                        useHindi: useHindi,
                      ),
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      localizedText(
                        'Current prices below MRP',
                        'MRP से कम मौजूदा दाम',
                        useHindi: useHindi,
                      ),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              if (offerCount != null && offerCount! > 0) ...[
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.primaryContainer,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    child: Text(
                      '$offerCount',
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: colors.onPrimaryContainer,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
              ],
              Icon(Icons.chevron_right_rounded, color: colors.primary),
            ],
          ),
        ),
      ),
    );
  }
}

class _NeighborhoodBanner extends StatelessWidget {
  const _NeighborhoodBanner({required this.useHindi});

  final bool useHindi;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 18),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [colors.primary, colors.primary.withValues(alpha: 0.82)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.onPrimary.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    child: Text(
                      'DELTA 1  ·  GREATER NOIDA',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: colors.onPrimary,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  localizedText(
                    'Local essentials, close by',
                    'पास में रोज़मर्रा का सामान',
                    useHindi: useHindi,
                  ),
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: colors.onPrimary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  localizedText(
                    'Browse shops across Delta 1',
                    'डेल्टा 1 की दुकानें देखें',
                    useHindi: useHindi,
                  ),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colors.onPrimary.withValues(alpha: 0.88),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            width: 68,
            height: 68,
            decoration: BoxDecoration(
              color: colors.onPrimary.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.shopping_bag_rounded,
              size: 38,
              color: colors.onPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class _ListChoice extends StatelessWidget {
  const _ListChoice({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.onTap,
    this.active = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme;
    return Card(
      color: active ? color.primaryContainer : color.surfaceContainerLow,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: active
                      ? color.onPrimaryContainer.withValues(alpha: 0.1)
                      : color.secondaryContainer,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(
                  icon,
                  size: 28,
                  color: active
                      ? color.onPrimaryContainer
                      : color.onSecondaryContainer,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: Theme.of(context).textTheme.titleMedium),
                    Text(
                      subtitle,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              Icon(Icons.arrow_forward, color: color.onPrimaryContainer),
            ],
          ),
        ),
      ),
    );
  }
}
