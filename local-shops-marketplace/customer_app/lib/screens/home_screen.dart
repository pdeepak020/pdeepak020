import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/best_plan.dart';
import '../core/catalogue_models.dart';
import '../core/design.dart';
import '../core/models.dart';
import '../core/product_pictures.dart';
import '../core/providers.dart';
import '../core/ready_lists.dart';
import '../core/texts.dart';
import '../widgets/account_actions.dart';
import '../widgets/active_order_card.dart';
import '../widgets/best_plan_card.dart';
import '../widgets/common.dart';
import '../widgets/input_bar.dart';
import '../widgets/product_card.dart';
import '../widgets/reorder_button.dart';

const _nearby = (category: null, query: null);

/// Aisles shown on Home; the Explore tab has all of them.
const _aislesOnHome = 8;

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tr = ref.tr;
    final useHindi = ref.watch(preferencesProvider).useHindi;
    final checkouts = ref.watch(checkoutsProvider).valueOrNull ?? const [];
    final activeOrder = checkouts.where(isActiveCheckout).firstOrNull;
    final lastOrder = checkouts
        .where((checkout) => checkout.status == 'delivered')
        .firstOrNull;
    final savedLists = (ref.watch(savedListsProvider).valueOrNull ?? const [])
        .where((list) => list.items.isNotEmpty)
        .take(2)
        .toList();
    final catalogue = ref.watch(catalogueHomeProvider);
    final home = catalogue.valueOrNull;
    List<Widget> rail(String key, String title, {VoidCallback? onTap}) {
      final items = home?.rails[key] ?? const [];
      return [
        if (items.isNotEmpty) ...[
          _Heading(
            title: title,
            action: onTap == null ? null : tr('See all', 'सभी देखें'),
            onTap: onTap,
          ),
          ProductRail(items: items),
        ],
      ];
    }

    final readyChips = [
      for (final list in readyLists)
        ActionChip(
          avatar: Image.asset('assets/icons/${list.picture}.png'),
          label: Text(tr(list.english, list.hindi)),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          onPressed: () => context.push(
            '/list-builder',
            extra: list.itemsFor(useHindi: useHindi),
          ),
        ),
    ];
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 74,
        titleSpacing: 16,
        title: _DeliveryHeader(home: home),
        actions: const [NotificationsButton(), _ProfileButton()],
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(62),
          child: _SearchButton(),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
        children: [
          if (activeOrder != null) ...[
            ActiveOrderCard(checkout: activeOrder),
            const SizedBox(height: 12),
          ],
          _Heading(
            title: tr('Shop by Category', 'कैटेगरी से चुनें'),
            action: tr('See all', 'सभी देखें'),
            onTap: () => context.go('/shops'),
          ),
          if (home != null)
            _AisleTiles(aisles: home.aisles.take(_aislesOnHome).toList())
          else if (catalogue.hasError)
            ErrorPanel(
              message: '${catalogue.error}',
              onRetry: () => ref.invalidate(catalogueHomeProvider),
            )
          else
            const LoadingPanel(),
          ...rail('daily', tr('Daily needs', 'रोज़ का सामान')),
          ...rail(
            'deals',
            tr("Today's offers", 'आज के ऑफ़र'),
            onTap: () => context.push('/offers'),
          ),
          ...rail('healthy', tr('Healthy choices', 'सेहतमंद सामान')),
          if (savedLists.isNotEmpty) ...[
            _Heading(
              title: tr('My Saved Lists', 'मेरी लिस्टें'),
              action: tr('View all', 'सभी देखें'),
              onTap: () => context.go('/lists'),
            ),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (index, list) in savedLists.indexed) ...[
                    if (index > 0) const SizedBox(width: 12),
                    Expanded(child: _SavedListCard(list: list)),
                  ],
                ],
              ),
            ),
          ],
          _Heading(title: tr('Ready lists', 'तैयार लिस्ट')),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            child: Row(spacing: 8, children: readyChips),
          ),
          if (lastOrder != null) ...[
            _Heading(title: tr('Order again', 'फिर से मँगाएँ')),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      lastOrder.orders
                          .expand((order) => order.items)
                          .map((item) => item.name)
                          .join(', '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 10),
                    ReorderButton(checkoutId: lastOrder.id),
                  ],
                ),
              ),
            ),
          ],
          _Heading(
            title: tr('Nearby Shops', 'पास की दुकानें'),
            action: tr('See all', 'सभी देखें'),
            onTap: () => context.go('/shops?view=shops'),
          ),
          AsyncPanel(
            value: ref.watch(shopsProvider(_nearby)),
            onRetry: () => ref.invalidate(shopsProvider(_nearby)),
            builder: (shops) => shops.isEmpty
                ? EmptyPanel(
                    title: tr('No shops yet', 'अभी दुकानें नहीं हैं'),
                    message: tr(
                      'Please check again soon.',
                      'थोड़ी देर बाद फिर देखें।',
                    ),
                    icon: Icons.storefront_outlined,
                  )
                : SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    clipBehavior: Clip.none,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final shop in shops.take(6))
                          Padding(
                            padding: const EdgeInsets.only(right: 12),
                            child: _NearbyShopCard(shop: shop),
                          ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

/// How soon something can arrive, and where.
class _DeliveryHeader extends ConsumerWidget {
  const _DeliveryHeader({required this.home});

  final CatalogueHome? home;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tr = ref.tr;
    final text = Theme.of(context).textTheme;
    final colors = Theme.of(context).colorScheme;
    final minutes = home?.fastestMinutes;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => context.push('/addresses'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'MarketPlace',
            style: text.labelSmall?.copyWith(
              color: colors.primary,
              fontWeight: FontWeight.w800,
              height: 1.2,
            ),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              home == null
                  ? tr('Shops near you', 'आपके पास की दुकानें')
                  : minutes == null
                  ? tr('Shops are closed now', 'अभी दुकानें बंद हैं')
                  : tr(
                      'Delivery from $minutes min',
                      '$minutes मिनट से डिलीवरी',
                    ),
              style: text.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
                height: 1.25,
              ),
            ),
          ),
          Row(
            children: [
              Icon(Icons.location_on_rounded, size: 16, color: colors.primary),
              const SizedBox(width: 3),
              Flexible(
                child: Text(
                  ref.watch(locationProvider),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.bodySmall?.copyWith(height: 1.3),
                ),
              ),
              const Icon(Icons.keyboard_arrow_down_rounded, size: 18),
            ],
          ),
        ],
      ),
    );
  }
}

class _ProfileButton extends ConsumerWidget {
  const _ProfileButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).colorScheme;
    final name = ref.watch(authControllerProvider).user?.name ?? '';
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: IconButton(
        tooltip: ref.tr('Profile', 'प्रोफ़ाइल'),
        onPressed: () => context.go('/account'),
        icon: CircleAvatar(
          radius: 18,
          backgroundColor: colors.primaryContainer,
          child: name.isEmpty
              ? Icon(Icons.person_rounded, color: colors.primary)
              : Text(
                  name.characters.first.toUpperCase(),
                  style: TextStyle(
                    color: colors.primary,
                    fontWeight: FontWeight.w800,
                    fontSize: 17,
                  ),
                ),
        ),
      ),
    );
  }
}

/// One bar for everything: tap it to search, or use a button on the right to
/// send a whole list by photo, speech or typing.
class _SearchButton extends ConsumerWidget {
  const _SearchButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tr = ref.tr;
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Material(
        color: colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(25),
          side: BorderSide(color: colors.outlineVariant),
        ),
        clipBehavior: Clip.antiAlias,
        child: SizedBox(
          height: 50,
          child: Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: () => context.go('/shops?search=1'),
                  child: Row(
                    children: [
                      const SizedBox(width: 14),
                      Icon(Icons.search_rounded, color: colors.primary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          tr('Search or send a list', 'खोजें या लिस्ट भेजें'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(color: colors.onSurfaceVariant),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              for (final (icon, label, color, mode) in [
                (
                  Icons.photo_camera_rounded,
                  tr('Photo of your list', 'लिस्ट की फ़ोटो लें'),
                  InputWay.photoColor,
                  'photo',
                ),
                (
                  Icons.mic_rounded,
                  tr('Speak your list', 'लिस्ट बोलें'),
                  InputWay.speakColor,
                  'voice',
                ),
                (
                  Icons.keyboard_rounded,
                  tr('Type your list', 'लिस्ट लिखें'),
                  InputWay.typeColor,
                  'type',
                ),
              ])
                Tooltip(
                  message: label,
                  child: InkResponse(
                    radius: 24,
                    onTap: () => context.push('/list-builder?mode=$mode'),
                    child: SizedBox(
                      width: 42,
                      height: 50,
                      child: Center(
                        child: CircleAvatar(
                          radius: 17,
                          backgroundColor: color,
                          child: Icon(
                            icon,
                            size: 20,
                            color: Colors.white,
                            semanticLabel: label,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              const SizedBox(width: 6),
            ],
          ),
        ),
      ),
    );
  }
}

class _AisleTiles extends ConsumerWidget {
  const _AisleTiles({required this.aisles});

  final List<Aisle> aisles;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tr = ref.tr;
    final colors = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final perRow = constraints.maxWidth > 640 ? 8 : 4;
        const gap = 10.0;
        final width = (constraints.maxWidth - gap * (perRow - 1)) / perRow;
        return Wrap(
          spacing: gap,
          runSpacing: 12,
          children: [
            for (final aisle in aisles)
              SizedBox(
                width: width,
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () => context.go('/shops?aisle=${aisle.key}'),
                  child: Column(
                    children: [
                      Container(
                        height: 72,
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: colors.primaryContainer,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Image.asset(
                          'assets/icons/${pictureForAisle(aisle.key)}.png',
                          excludeFromSemantics: true,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        tr(aisle.english, aisle.hindi),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.labelSmall
                            ?.copyWith(fontSize: 12.5, height: 1.2),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading({required this.title, this.action, this.onTap});

  final String title;
  final String? action;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 8),
    child: Row(
      children: [
        Expanded(
          child: ConstrainedBox(
            // As tall as the button, so every heading takes the same space.
            constraints: const BoxConstraints(minHeight: 40),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                title,
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(fontSize: 19, fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ),
        if (action != null) TextButton(onPressed: onTap, child: Text(action!)),
      ],
    ),
  );
}

/// Shows how much of the list nearby shops have right now, and the price.
class _SavedListCard extends ConsumerWidget {
  const _SavedListCard({required this.list});

  final SavedList list;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tr = ref.tr;
    final colors = Theme.of(context).colorScheme;
    final isPooja = savedListIconFor(list.name) == Icons.local_florist_rounded;
    final comparison = ref
        .watch(
          shopComparisonProvider(
            jsonEncode(list.items.map((item) => item.toPayload()).toList()),
          ),
        )
        .valueOrNull;
    final plan = comparison == null ? null : rankPlans(comparison).firstOrNull;
    final count = list.items.length;
    final status = comparison == null
        ? null
        : plan == null
        ? tr('No shop has these now', 'अभी किसी दुकान पर नहीं')
        : '${foundLabel(plan, tr)}\n${formatRupees(plan.totalPaise)}';
    return Card(
      child: InkWell(
        onTap: () => context.push('/lists/${list.id}'),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: PictureCircle(
                  picture: isPooja ? 'pooja' : 'kirana',
                  background: isPooja ? Brand.yellow : Brand.mint,
                  size: 60,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                list.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              Text(
                tr('${list.items.length} items', '${list.items.length} सामान'),
              ),
              const Spacer(),
              const SizedBox(height: 10),
              if (status != null) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: (plan?.foundCount ?? 0) / count,
                    minHeight: 9,
                    color: isPooja ? Brand.orange : Brand.brightGreen,
                    backgroundColor: colors.outlineVariant,
                  ),
                ),
                const SizedBox(height: 5),
                Text(status, style: Theme.of(context).textTheme.labelSmall),
              ],
              const SizedBox(height: 10),
              FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                onPressed: () =>
                    context.push('/matching', extra: _itemsOf(list)),
                child: Text(tr('Order now', 'ऑर्डर करें')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

List<ParsedListItem> _itemsOf(SavedList list) => [
  for (final item in list.items)
    ParsedListItem(
      name: item.name,
      normalizedName: item.name.toLowerCase(),
      quantity: item.quantity,
      unit: item.unit,
      brandPreference: item.brandPreference,
      allowSubstitution: item.allowSubstitution,
    ),
];

class _NearbyShopCard extends ConsumerWidget {
  const _NearbyShopCard({required this.shop});

  final Shop shop;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tr = ref.tr;
    final useHindi = ref.watch(preferencesProvider).useHindi;
    final colors = Theme.of(context).colorScheme;
    final isOpen = isOpenAt(shop.openingTime, shop.closingTime, DateTime.now());
    return SizedBox(
      width: 218,
      child: Card(
        child: InkWell(
          onTap: () => context.push('/shops/${shop.id}'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                children: [
                  ShopPhoto(shop: shop, height: 92),
                  Positioned(
                    top: 8,
                    right: 8,
                    child: Material(
                      color: colors.surface,
                      shape: const CircleBorder(),
                      child: FavouriteButton(shopId: shop.id),
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            shop.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                        if (shop.isApproved) ...[
                          const SizedBox(width: 5),
                          Icon(
                            Icons.verified_rounded,
                            size: 19,
                            color: colors.primary,
                            semanticLabel: tr('Approved shop', 'मंज़ूर दुकान'),
                          ),
                        ],
                      ],
                    ),
                    Text(
                      [
                        categoryLabelFor(shop.category, useHindi: useHindi),
                        if (shop.isSample) tr('Sample', 'नमूना'),
                      ].join(' · '),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        InfoPill(
                          icon: Icons.star_rounded,
                          label: ratingLabel(shop.rating, useHindi: useHindi),
                        ),
                        InfoPill(
                          icon: Icons.near_me_rounded,
                          label: '${shop.distanceKm.toStringAsFixed(1)} km',
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      isOpen
                          ? tr(
                              'Open now · Till ${friendlyTime(shop.closingTime)}',
                              'अभी खुली है · ${friendlyTime(shop.closingTime)} तक',
                            )
                          : tr(
                              'Closed · Opens ${friendlyTime(shop.openingTime)}',
                              'बंद है · ${friendlyTime(shop.openingTime)} पर खुलेगी',
                            ),
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: isOpen ? colors.primary : colors.error,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
