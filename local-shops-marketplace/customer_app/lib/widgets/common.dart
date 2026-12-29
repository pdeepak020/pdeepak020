import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/api_client.dart';
import '../core/design.dart';
import '../core/models.dart';
import '../core/providers.dart';
import '../core/texts.dart';

String categoryLabelFor(String category, {required bool useHindi}) {
  final value = category.toLowerCase();
  if (value.contains('kirana') || value.contains('grocery')) {
    return localizedText('Grocery', 'किराना', useHindi: useHindi);
  }
  if (value.contains('hardware')) {
    return localizedText('Hardware', 'हार्डवेयर', useHindi: useHindi);
  }
  if (value.contains('pooja')) {
    return localizedText('Pooja', 'पूजा', useHindi: useHindi);
  }
  if (value.contains('wholesale')) {
    return localizedText('Wholesale', 'थोक', useHindi: useHindi);
  }
  if (value.contains('nursery')) {
    return localizedText('Plants', 'नर्सरी', useHindi: useHindi);
  }
  if (value.contains('medical')) {
    return localizedText('Medical', 'दवा', useHindi: useHindi);
  }
  if (value.contains('stationery') || value.contains('electrical')) {
    return localizedText(
      'Stationery / Electrical',
      'स्टेशनरी / इलेक्ट्रिकल',
      useHindi: useHindi,
    );
  }
  if (value.contains('bakery')) {
    return localizedText('Bakery', 'बेकरी', useHindi: useHindi);
  }
  return category.replaceAll('_', ' ');
}

IconData savedListIconFor(String name) {
  final value = name.toLowerCase();
  if (value.contains('pooja') || value.contains('पूजा')) {
    return Icons.local_florist_rounded;
  }
  if (value.contains('hardware') || value.contains('औज़ार')) {
    return Icons.handyman_rounded;
  }
  if (value.contains('ration') || value.contains('राशन')) {
    return Icons.shopping_basket_rounded;
  }
  return Icons.checklist_rounded;
}

/// The picture and circle colour of a shop category.
(String, Color) _categoryArt(String category) => switch (category) {
  'kirana' => ('kirana', Brand.mint),
  'hardware' => ('hardware', Brand.sky),
  'pooja' => ('pooja', Brand.yellow),
  'wholesale' => ('wholesale', Brand.peach),
  'nursery' => ('nursery', Brand.mint),
  'medical' => ('medical', Brand.sky),
  'stationery_electrical' => ('stationery', Brand.yellow),
  'bakery' => ('bakery', Brand.peach),
  _ => ('shop', Brand.mint),
};

/// A colourful picture on a soft circle.
class PictureCircle extends StatelessWidget {
  const PictureCircle({
    required this.picture,
    required this.background,
    this.size = 58,
    super.key,
  });

  final String picture;
  final Color background;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    padding: EdgeInsets.all(size * 0.2),
    decoration: BoxDecoration(color: background, shape: BoxShape.circle),
    child: Image.asset('assets/icons/$picture.png', excludeFromSemantics: true),
  );
}

class CategoryIcon extends StatelessWidget {
  const CategoryIcon({required this.category, this.size = 58, super.key});

  final String category;
  final double size;

  @override
  Widget build(BuildContext context) {
    final (picture, background) = _categoryArt(category);
    return PictureCircle(picture: picture, background: background, size: size);
  }
}

const _unsplash = 'https://images.unsplash.com/photo-';
const _photoSize = '?auto=format&fit=crop&w=640&q=80';

/// Shows the goods a sample shop sells. Real shops are never given a photo
/// that isn't theirs, so they show the category picture.
const _samplePhotos = {
  'kirana': '${_unsplash}1586201375761-83865001e31c$_photoSize',
  'wholesale': '${_unsplash}1596040033229-a9821ebd058d$_photoSize',
  'hardware': '${_unsplash}1530124566582-a618bc2615dc$_photoSize',
  'nursery': '${_unsplash}1485955900006-10f4d324d411$_photoSize',
  'medical': '${_unsplash}1584308666744-24d5c474f2ae$_photoSize',
  'stationery_electrical': '${_unsplash}1455390582262-044cdead277a$_photoSize',
  'bakery': '${_unsplash}1509440159596-0249088772ff$_photoSize',
};

class ShopPhoto extends StatelessWidget {
  const ShopPhoto({required this.shop, required this.height, super.key});

  final Shop shop;
  final double height;

  @override
  Widget build(BuildContext context) {
    final (picture, background) = _categoryArt(shop.category);
    final fallback = ColoredBox(
      color: background,
      child: Center(
        child: Image.asset(
          'assets/icons/$picture.png',
          height: height * 0.6,
          excludeFromSemantics: true,
        ),
      ),
    );
    final url = shop.isSample ? _samplePhotos[shop.category] : null;
    return SizedBox(
      height: height,
      width: double.infinity,
      child: url == null
          ? fallback
          : Image.network(
              url,
              fit: BoxFit.cover,
              excludeFromSemantics: true,
              frameBuilder: (context, child, frame, wasInstant) =>
                  frame == null && !wasInstant ? fallback : child,
              errorBuilder: (context, error, stack) => fallback,
            ),
    );
  }
}

/// Adds or removes a shop from the customer's favourites.
class FavouriteButton extends ConsumerWidget {
  const FavouriteButton({required this.shopId, super.key});

  final int shopId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tr = ref.tr;
    final favourites = ref.watch(favouritesProvider).valueOrNull;
    final isFavourite =
        favourites?.any((favourite) => favourite.id == shopId) ?? false;
    return IconButton(
      tooltip: isFavourite
          ? tr('Remove from favourites', 'पसंदीदा से हटाएँ')
          : tr('Add to favourites', 'पसंदीदा में जोड़ें'),
      onPressed: favourites == null
          ? null
          : () async {
              final api = ref.read(apiClientProvider);
              await tryAction(
                context,
                () => isFavourite
                    ? api.delete('/favourites/$shopId')
                    : api.put('/favourites/$shopId'),
              );
              ref.invalidate(favouritesProvider);
            },
      icon: Icon(
        isFavourite ? Icons.favorite_rounded : Icons.favorite_border_rounded,
        color: isFavourite ? Theme.of(context).colorScheme.error : null,
      ),
    );
  }
}

class InfoPill extends StatelessWidget {
  const InfoPill({required this.icon, required this.label, super.key});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: colors.primary),
          const SizedBox(width: 4),
          Flexible(
            child: Text(label, style: Theme.of(context).textTheme.labelSmall),
          ),
        ],
      ),
    );
  }
}

class ErrorPanel extends StatelessWidget {
  const ErrorPanel({required this.message, required this.onRetry, super.key});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final useHindi = ProviderScope.containerOf(context)
        .read(preferencesProvider)
        .useHindi;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.cloud_off_rounded,
              size: 48,
              color: Theme.of(context).colorScheme.error,
            ),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: Text(
                localizedText(
                  'Try again',
                  'फिर कोशिश करें',
                  useHindi: useHindi,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class LoadingPanel extends StatelessWidget {
  const LoadingPanel({super.key});

  @override
  Widget build(BuildContext context) => const Center(
    child: Padding(
      padding: EdgeInsets.all(32),
      child: CircularProgressIndicator(),
    ),
  );
}

class EmptyPanel extends StatelessWidget {
  const EmptyPanel({
    required this.title,
    required this.message,
    this.icon = Icons.inbox_outlined,
    super.key,
  });

  final String title;
  final String message;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 54, color: Theme.of(context).colorScheme.primary),
          const SizedBox(height: 12),
          Text(
            title,
            style: Theme.of(context).textTheme.titleLarge,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(message, textAlign: TextAlign.center),
        ],
      ),
    ),
  );
}

class SampleBadge extends ConsumerWidget {
  const SampleBadge({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final useHindi = ref.watch(preferencesProvider).useHindi;
    return Chip(
      avatar: const Icon(Icons.info_outline, size: 18),
      label: Text(localizedText('Sample', 'नमूना', useHindi: useHindi)),
      visualDensity: VisualDensity.compact,
      side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
    );
  }
}

class ShopCard extends StatelessWidget {
  const ShopCard({required this.shop, required this.onTap, super.key});

  final Shop shop;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final useHindi = ProviderScope.containerOf(context)
        .read(preferencesProvider)
        .useHindi;
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              CategoryIcon(category: shop.category, size: 64),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      shop.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      shop.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        InfoPill(
                          icon: Icons.star_rounded,
                          label: ratingLabel(shop.rating, useHindi: useHindi),
                        ),
                        InfoPill(
                          icon: Icons.near_me_outlined,
                          label: '${shop.distanceKm.toStringAsFixed(1)} km',
                        ),
                        InfoPill(
                          icon: Icons.schedule_rounded,
                          label: '${shop.openingTime}–${shop.closingTime}',
                        ),
                      ],
                    ),
                    if (shop.isSample) ...[
                      const SizedBox(height: 6),
                      Text(
                        localizedText(
                          'Sample shop',
                          'नमूना दुकान',
                          useHindi: useHindi,
                        ),
                        style: Theme.of(context).textTheme.labelSmall
                            ?.copyWith(color: colorScheme.primary),
                      ),
                    ],
                  ],
                ),
              ),
              const Icon(Icons.chevron_right),
            ],
          ),
        ),
      ),
    );
  }
}

class SectionHeading extends StatelessWidget {
  const SectionHeading({required this.title, this.trailing, super.key});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 10),
    child: Row(
      children: [
        Expanded(
          child: Text(title, style: Theme.of(context).textTheme.titleLarge),
        ),
        ?trailing,
      ],
    ),
  );
}

/// Runs a server action and shows its error. Returns true when it worked.
Future<bool> tryAction(
  BuildContext context,
  Future<void> Function() action,
) async {
  try {
    await action();
    return true;
  } on ApiException catch (error) {
    if (context.mounted) showMessage(context, error.message);
    return false;
  }
}

void showMessage(BuildContext context, String message) =>
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));

/// Asks a yes/no question. Closing the dialog counts as "no".
Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  required String yes,
  required String no,
  String? message,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: message == null ? null : Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(no),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(yes),
          ),
        ],
      ),
    ) ??
    false;

/// Loading, error with retry, or the loaded value.
class AsyncPanel<T> extends StatelessWidget {
  const AsyncPanel({
    required this.value,
    required this.onRetry,
    required this.builder,
    super.key,
  });

  final AsyncValue<T> value;
  final VoidCallback onRetry;
  final Widget Function(T data) builder;

  @override
  Widget build(BuildContext context) => value.when(
    // Keeps the page in place while it loads again in the background.
    skipLoadingOnReload: true,
    loading: () => const LoadingPanel(),
    error: (error, stack) => ErrorPanel(message: '$error', onRetry: onRetry),
    data: builder,
  );
}

/// Where the customer is: 1 list, 2 best shop, 3 order.
class OrderSteps extends ConsumerWidget {
  const OrderSteps({required this.current, super.key});

  final int current;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tr = ref.tr;
    final colors = Theme.of(context).colorScheme;
    final labels = [
      tr('List', 'लिस्ट'),
      tr('Best deal', 'अच्छा सौदा'),
      tr('Order', 'ऑर्डर'),
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        children: [
          for (final (index, label) in labels.indexed) ...[
            if (index > 0) const SizedBox(width: 6),
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: index + 1 == current
                      ? colors.primary
                      : index + 1 < current
                      ? colors.primaryContainer
                      : colors.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '${index + 1} $label',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: index + 1 == current
                        ? colors.onPrimary
                        : index + 1 < current
                        ? colors.onPrimaryContainer
                        : colors.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
