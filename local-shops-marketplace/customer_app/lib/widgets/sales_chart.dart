import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/growth_models.dart';
import '../core/providers.dart';
import '../core/texts.dart';

const _days = [
  ('Mon', 'सोम'),
  ('Tue', 'मंगल'),
  ('Wed', 'बुध'),
  ('Thu', 'गुरु'),
  ('Fri', 'शुक्र'),
  ('Sat', 'शनि'),
  ('Sun', 'रवि'),
];

/// Sales of the last seven days. Tap a day to see its amount.
class SalesChart extends ConsumerStatefulWidget {
  const SalesChart({required this.sales, super.key});

  final List<SalesDay> sales;

  @override
  ConsumerState<SalesChart> createState() => _SalesChartState();
}

class _SalesChartState extends ConsumerState<SalesChart> {
  int? _selected;

  @override
  Widget build(BuildContext context) {
    final tr = ref.tr;
    final colors = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final sales = widget.sales;
    if (sales.isEmpty) return const SizedBox.shrink();
    final last = sales.length - 1;
    final selected = min(_selected ?? last, last);
    final highest = sales.map((day) => day.salesPaise).reduce(max);
    String dayName(int index) {
      if (index == last) return tr('Today', 'आज');
      final (english, hindi) = _days[sales[index].date.weekday - 1];
      return tr(english, hindi);
    }

    String details(int index) {
      final day = sales[index];
      final orders = day.orderCount;
      return '${dayName(index)} · ${formatRupees(day.salesPaise)} · '
          '${tr(orders == 1 ? '1 order' : '$orders orders', '$orders ऑर्डर')}';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(details(selected), style: text.labelLarge),
        const SizedBox(height: 8),
        SizedBox(
          height: 104,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (index, day) in sales.indexed)
                Expanded(
                  child: Semantics(
                    label: details(index),
                    button: true,
                    selected: index == selected,
                    excludeSemantics: true,
                    onTap: () => setState(() => _selected = index),
                    child: MouseRegion(
                      cursor: SystemMouseCursors.click,
                      onEnter: (_) => setState(() => _selected = index),
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => setState(() => _selected = index),
                        child: Column(
                          children: [
                            Expanded(
                              child: Align(
                                alignment: Alignment.bottomCenter,
                                child: FractionallySizedBox(
                                  heightFactor: highest == 0
                                      ? 0
                                      : day.salesPaise / highest,
                                  child: Container(
                                    width: 22,
                                    decoration: BoxDecoration(
                                      color: index == selected
                                          ? colors.primary
                                          : colors.primary.withValues(
                                              alpha: 0.35,
                                            ),
                                      borderRadius: const BorderRadius.vertical(
                                        top: Radius.circular(4),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            Container(height: 1, color: colors.outlineVariant),
                            const SizedBox(height: 4),
                            FittedBox(
                              child: Text(
                                dayName(index),
                                style: text.bodySmall?.copyWith(fontSize: 12),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
