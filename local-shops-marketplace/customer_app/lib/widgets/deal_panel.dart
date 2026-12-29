import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/design.dart';
import '../core/providers.dart';
import '../core/texts.dart';

/// One way to buy everything, as a tab shows it.
class DealChoice {
  const DealChoice({
    required this.tag,
    required this.totalPaise,
    required this.etaMinutes,
    required this.isSelected,
    required this.onTap,
    this.hasNote = false,
  });

  /// One of best, cheapest, fastest and one_shop.
  final String tag;
  final int totalPaise;

  /// Null when it isn't known.
  final int? etaMinutes;
  final bool isSelected;

  /// Null while a choice is being saved.
  final VoidCallback? onTap;

  /// Something to know before choosing, such as a missing item.
  final bool hasNote;
}

/// Names each choice by its first tag that no earlier choice has.
List<String> dealNames(Iterable<List<String>> tags) {
  final names = <String>[];
  for (final row in tags) {
    names.add(
      row.firstWhere((tag) => !names.contains(tag), orElse: () => 'one_shop'),
    );
  }
  return names;
}

(String, IconData) dealLabel(String tag, Tr tr) => switch (tag) {
  'best' => (tr('Best', 'सबसे अच्छा'), Icons.workspace_premium_rounded),
  'cheapest' => (tr('Cheapest', 'सबसे सस्ता'), Icons.savings_rounded),
  'fastest' => (tr('Fastest', 'सबसे जल्दी'), Icons.bolt_rounded),
  _ => (tr('One shop', 'एक दुकान'), Icons.storefront_rounded),
};

/// Shows the best deal and the other ways to buy, one tap apart.
class DealPanel extends StatelessWidget {
  const DealPanel({
    required this.title,
    required this.subtitle,
    this.choices = const [],
    this.notes = const [],
    this.isBusy = false,
    super.key,
  });

  final String title;
  final String subtitle;
  final List<DealChoice> choices;

  /// What the customer should know about the selected choice.
  final List<String> notes;
  final bool isBusy;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DealHeader(title: title, subtitle: subtitle, isBusy: isBusy),
          if (choices.length > 1) DealTabs(choices: choices),
          if (notes.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
              child: DealNotes(notes),
            ),
        ],
      ),
    );
  }
}

/// Every way to buy, side by side, each with its price and time.
class DealTabs extends StatelessWidget {
  const DealTabs({required this.choices, super.key});

  final List<DealChoice> choices;

  static const _gap = 8.0;
  static const _smallest = 92.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, size) {
      const sides = 14.0;
      final free = size.maxWidth - 2 * sides - _gap * (choices.length - 1);
      final width = max(_smallest, free / choices.length);
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(sides, 11, sides, 10),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: _gap,
            children: [
              for (final choice in choices)
                SizedBox(
                  width: width,
                  child: _Tab(choice: choice),
                ),
            ],
          ),
        ),
      );
    },
  );
}

class _Tab extends ConsumerWidget {
  const _Tab({required this.choice});

  final DealChoice choice;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tr = ref.tr;
    final colors = Theme.of(context).colorScheme;
    final (label, icon) = dealLabel(choice.tag, tr);
    final isSelected = choice.isSelected;
    final eta = choice.etaMinutes;
    final small = smallPrint(context);
    return Semantics(
      button: true,
      selected: isSelected,
      child: Material(
        color: isSelected ? colors.primaryContainer : colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            width: isSelected ? 2 : 1,
            color: isSelected ? colors.primary : colors.outlineVariant,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: isSelected ? null : choice.onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(6, 7, 6, 7),
            child: Column(
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    spacing: 3,
                    children: [
                      Icon(icon, size: 15, color: colors.primary),
                      Text(
                        label,
                        style: small?.copyWith(
                          color: isSelected ? colors.primary : null,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    formatRupees(choice.totalPaise),
                    style: Theme.of(context).textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  spacing: 3,
                  children: [
                    if (eta != null)
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            tr('$eta min', '$eta मिनट'),
                            style: small,
                          ),
                        ),
                      ),
                    if (choice.hasNote)
                      Icon(
                        Icons.info_outline_rounded,
                        size: 14,
                        color: colors.onSurfaceVariant,
                        semanticLabel: tr('Has a note', 'ध्यान दें'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Things to know before choosing, such as another brand.
class DealNotes extends StatelessWidget {
  const DealNotes(this.notes, {super.key});

  final List<String> notes;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 7, 10, 7),
      decoration: BoxDecoration(
        color: colors.tertiaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          Icon(
            Icons.info_outline_rounded,
            size: 18,
            color: colors.onTertiaryContainer,
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final note in notes)
                  Text(
                    note,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      fontSize: 13,
                      color: colors.onTertiaryContainer,
                      fontWeight: FontWeight.w600,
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

/// Where a price stands between the lowest and the highest one.
class PriceRange extends ConsumerWidget {
  const PriceRange({
    required this.paise,
    required this.lowestPaise,
    required this.highestPaise,
    required this.label,
    super.key,
  });

  final int paise;
  final int lowestPaise;
  final int highestPaise;
  final String label;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tr = ref.tr;
    final small = smallPrint(context);
    final place = ((paise - lowestPaise) / max(1, highestPaise - lowestPaise))
        .clamp(0.0, 1.0);
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(label, style: small),
          const SizedBox(height: 5),
          SizedBox(
            height: 16,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  height: 7,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(4),
                    gradient: const LinearGradient(
                      colors: [
                        Brand.brightGreen,
                        Color(0xFFFACC15),
                        Brand.orange,
                      ],
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment(2 * place - 1, 0),
                  child: Container(
                    width: 16,
                    height: 16,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white,
                      border: Border.all(color: Brand.green, width: 4),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 2),
          Row(
            spacing: 12,
            children: [
              Expanded(
                child: Text(
                  tr(
                    'Low ${formatRupees(lowestPaise)}',
                    'कम ${formatRupees(lowestPaise)}',
                  ),
                  style: small,
                ),
              ),
              Expanded(
                child: Text(
                  tr(
                    'High ${formatRupees(highestPaise)}',
                    'ज़्यादा ${formatRupees(highestPaise)}',
                  ),
                  textAlign: TextAlign.end,
                  style: small,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// "0.8 km · 4.5 ★ · Open till 10 PM", in small print.
String shopFacts(
  double distanceKm,
  double rating,
  String openUntil,
  Tr tr, {
  bool isOpen = true,
}) => [
  '${distanceKm.toStringAsFixed(1)} km',
  if (rating > 0) '${rating.toStringAsFixed(1)} ★' else tr('New', 'नई'),
  if (!isOpen)
    tr('Closed now', 'अभी बंद है')
  else if (openUntil.isNotEmpty)
    tr(
      'Open till ${friendlyTime(openUntil)}',
      '${friendlyTime(openUntil)} तक खुली',
    ),
].join(' · ');

/// The green top of a deal card.
class DealHeader extends StatelessWidget {
  const DealHeader({
    required this.title,
    required this.subtitle,
    this.isBusy = false,
    super.key,
  });

  final String title;
  final String subtitle;
  final bool isBusy;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DecoratedBox(
          decoration: const BoxDecoration(gradient: Brand.greenGradient),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Row(
              children: [
                const CircleAvatar(
                  radius: 21,
                  backgroundColor: Brand.yellow,
                  child: Icon(
                    Icons.workspace_premium_rounded,
                    color: Brand.green,
                    size: 26,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: text.titleMedium?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          height: 1.25,
                        ),
                      ),
                      Text(
                        subtitle,
                        style: text.bodySmall?.copyWith(color: Colors.white),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        // Always takes its space, so the rows never jump.
        SizedBox(
          height: 3,
          child: isBusy ? const LinearProgressIndicator() : null,
        ),
      ],
    );
  }
}
