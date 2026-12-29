import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/providers.dart';
import '../core/texts.dart';

/// Shows the spending limit and lets the customer change it.
class BudgetTile extends ConsumerWidget {
  const BudgetTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tr = ref.tr;
    final budget = ref.watch(preferencesProvider).budgetPaise;
    return Card(
      child: ListTile(
        leading: const Icon(Icons.savings_outlined),
        title: Text(
          budget == null
              ? tr('Set a budget', 'बजट तय करें')
              : '${tr('Budget', 'बजट')}: ${formatRupees(budget)}',
        ),
        subtitle: Text(
          tr(
            'We warn you when the total goes over it',
            'कुल दाम ज़्यादा होने पर हम बताएँगे',
          ),
        ),
        trailing: budget == null
            ? const Icon(Icons.chevron_right_rounded)
            : IconButton(
                tooltip: tr('Remove budget', 'बजट हटाएँ'),
                onPressed: () => ref.read(preferencesProvider).setBudget(null),
                icon: const Icon(Icons.close_rounded),
              ),
        onTap: () => showDialog<void>(
          context: context,
          builder: (context) => const _BudgetDialog(),
        ),
      ),
    );
  }
}

class _BudgetDialog extends ConsumerStatefulWidget {
  const _BudgetDialog();

  @override
  ConsumerState<_BudgetDialog> createState() => _BudgetDialogState();
}

class _BudgetDialogState extends ConsumerState<_BudgetDialog> {
  late final _amount = TextEditingController(
    text: switch (ref.read(preferencesProvider).budgetPaise) {
      final int paise => formatQuantity(paise / 100),
      null => '',
    },
  );
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  void _save() {
    final paise = parseRupees(_amount.text);
    if (paise == null || paise == 0) {
      setState(
        () => _error = ref.trNow(
          'Enter an amount in rupees.',
          'रुपये में रकम लिखें।',
        ),
      );
      return;
    }
    ref.read(preferencesProvider).setBudget(paise);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final tr = ref.tr;
    return AlertDialog(
      title: Text(tr('Your budget', 'आपका बजट')),
      content: TextField(
        controller: _amount,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(prefixText: 'Rs ', errorText: _error),
        onSubmitted: (_) => _save(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(tr('Cancel', 'रद्द करें')),
        ),
        FilledButton(onPressed: _save, child: Text(tr('Save', 'सहेजें'))),
      ],
    );
  }
}

/// Says whether a total fits the budget. Empty when no budget is set.
class BudgetNotice extends ConsumerWidget {
  const BudgetNotice({required this.totalPaise, super.key});

  final int totalPaise;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final budget = ref.watch(preferencesProvider).budgetPaise;
    if (budget == null) return const SizedBox.shrink();
    final tr = ref.tr;
    final colors = Theme.of(context).colorScheme;
    final difference = budget - totalPaise;
    final isOver = difference < 0;
    final amount = formatRupees(difference.abs());
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: isOver ? colors.errorContainer : colors.primaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(
            isOver ? Icons.warning_amber_rounded : Icons.check_circle_outline,
            color: isOver ? colors.onErrorContainer : colors.onPrimaryContainer,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              isOver
                  ? tr('$amount over your budget', 'बजट से $amount ज़्यादा')
                  : tr(
                      'Within budget, $amount left',
                      'बजट में है, $amount बचे',
                    ),
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: isOver
                    ? colors.onErrorContainer
                    : colors.onPrimaryContainer,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
