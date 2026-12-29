import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/api_client.dart';
import '../core/models.dart';
import '../core/providers.dart';
import '../core/texts.dart';

class ReviewDialog extends ConsumerStatefulWidget {
  const ReviewDialog({
    required this.shopId,
    required this.shopName,
    this.items = const [],
    super.key,
  });

  final int shopId;
  final String shopName;

  /// Delivered items whose brand can be rated too.
  final List<OrderProductLine> items;

  @override
  ConsumerState<ReviewDialog> createState() => _ReviewDialogState();
}

class _ReviewDialogState extends ConsumerState<ReviewDialog> {
  final _comment = TextEditingController();
  int _rating = 0;

  /// Stars by product id.
  final _brandRatings = <int, int>{};
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final api = ref.read(apiClientProvider);
      for (final MapEntry(key: id, value: stars) in _brandRatings.entries) {
        await api.put('/products/$id/rating', body: {'rating': stars});
      }
      if (_rating > 0) {
        await api.put(
          '/shops/${widget.shopId}/reviews/mine',
          body: {'rating': _rating, 'comment': _comment.text.trim()},
        );
      }
      ref.invalidate(shopComparisonProvider);
      ref.invalidate(shopReviewsProvider(widget.shopId));
      ref.invalidate(shopProvider(widget.shopId));
      ref.invalidate(shopsProvider);
      if (mounted) Navigator.pop(context);
    } on ApiException catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = error.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final useHindi = ref.watch(preferencesProvider).useHindi;
    final items = {
      for (final item in widget.items)
        if (item.canRateBrand) item.productId!: item.name,
    };
    return AlertDialog(
      title: Text(widget.shopName),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _Stars(
              rating: _rating,
              onRated: (star) => setState(() => _rating = star),
            ),
            TextField(
              controller: _comment,
              maxLength: 1000,
              maxLines: 3,
              decoration: InputDecoration(
                labelText: localizedText(
                  'Comment (optional)',
                  'टिप्पणी (वैकल्पिक)',
                  useHindi: useHindi,
                ),
              ),
            ),
            if (items.isNotEmpty) ...[
              Text(
                localizedText(
                  'Were these brands good? Your stars help choose the best brand.',
                  'ये ब्रांड कैसे लगे? आपके स्टार से सबसे अच्छा ब्रांड चुना जाता है।',
                  useHindi: useHindi,
                ),
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              for (final MapEntry(key: id, value: name) in items.entries) ...[
                const SizedBox(height: 10),
                Text(name, style: Theme.of(context).textTheme.titleSmall),
                _Stars(
                  rating: _brandRatings[id] ?? 0,
                  label: name,
                  onRated: (star) => setState(() => _brandRatings[id] = star),
                ),
              ],
            ],
            if (_error != null)
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: Text(localizedText('Cancel', 'रद्द करें', useHindi: useHindi)),
        ),
        FilledButton(
          onPressed: _busy || (_rating == 0 && _brandRatings.isEmpty)
              ? null
              : _save,
          child: Text(
            localizedText('Save rating', 'रेटिंग दें', useHindi: useHindi),
          ),
        ),
      ],
    );
  }
}

class _Stars extends StatelessWidget {
  const _Stars({required this.rating, required this.onRated, this.label});

  final int rating;
  final ValueChanged<int> onRated;

  /// What is being rated, for screen readers.
  final String? label;

  @override
  Widget build(BuildContext context) => Wrap(
    children: [
      for (var star = 1; star <= 5; star++)
        IconButton(
          tooltip: label == null ? '$star / 5' : '$label: $star / 5',
          onPressed: () => onRated(star),
          icon: Icon(
            star <= rating ? Icons.star_rounded : Icons.star_outline_rounded,
            color: Theme.of(context).colorScheme.tertiary,
          ),
        ),
    ],
  );
}
