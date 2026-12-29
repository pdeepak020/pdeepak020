import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/growth_models.dart';
import '../core/providers.dart';
import '../core/texts.dart';
import '../widgets/common.dart';
import '../widgets/whatsapp.dart';

/// Who owes the shop money, in place of a paper notebook.
class ShopkeeperCreditScreen extends ConsumerWidget {
  const ShopkeeperCreditScreen({super.key});

  Future<void> _save(
    BuildContext context,
    WidgetRef ref,
    String path,
    Map<String, Object> Function(_Entry entry) body,
    _EntryDialog dialog,
  ) async {
    final entry = await showDialog<_Entry>(
      context: context,
      builder: (context) => dialog,
    );
    if (entry == null || !context.mounted) return;
    final tr = ref.trNow;
    final saved = await tryAction(
      context,
      () => ref.read(apiClientProvider).post(path, body: body(entry)),
    );
    if (!saved || !context.mounted) return;
    ref
      ..invalidate(creditBookProvider)
      ..invalidate(shopInsightsProvider);
    showMessage(context, tr('Saved.', 'सहेज लिया गया।'));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tr = ref.tr;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Credit book', 'उधार खाता'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _save(
          context,
          ref,
          '/shop/credit',
          (entry) => {
            'name': entry.name,
            'phone': '+91${entry.phone}',
            'amount_paise': entry.paise,
            'note': entry.note,
          },
          _EntryDialog(
            title: tr('New credit customer', 'नया उधार ग्राहक'),
            askWho: true,
          ),
        ),
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: Text(tr('Add customer', 'ग्राहक जोड़ें')),
      ),
      body: AsyncPanel(
        value: ref.watch(creditBookProvider),
        onRetry: () => ref.invalidate(creditBookProvider),
        builder: (book) => book.accounts.isEmpty
            ? EmptyPanel(
                icon: Icons.menu_book_rounded,
                title: tr('Your credit book is empty', 'उधार खाता खाली है'),
                message: tr(
                  'Write credit here and send reminders on WhatsApp.',
                  'उधार यहाँ लिखें और WhatsApp पर याद दिलाएँ।',
                ),
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                children: [
                  Text(
                    tr('Total to collect', 'कुल लेना है'),
                    style: text.bodyMedium,
                  ),
                  Text(
                    formatRupees(book.totalDuePaise),
                    style: text.headlineMedium,
                  ),
                  const SizedBox(height: 12),
                  for (final account in book.accounts) ...[
                    _AccountCard(
                      account: account,
                      shopName: book.shopName,
                      onAdd: (kind) => _save(
                        context,
                        ref,
                        '/shop/credit/${account.id}/entries',
                        (entry) => {
                          'kind': kind,
                          'amount_paise': entry.paise,
                          'note': entry.note,
                        },
                        _EntryDialog(
                          title: kind == 'given'
                              ? tr(
                                  'Credit given to ${account.name}',
                                  '${account.name} को उधार दिया',
                                )
                              : tr(
                                  'Money received from ${account.name}',
                                  '${account.name} से पैसे मिले',
                                ),
                          maxPaise: kind == 'given' ? null : account.duePaise,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                ],
              ),
      ),
    );
  }
}

class _AccountCard extends ConsumerWidget {
  const _AccountCard({
    required this.account,
    required this.shopName,
    required this.onAdd,
  });

  final CreditAccount account;
  final String shopName;
  final void Function(String kind) onAdd;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tr = ref.tr;
    final text = Theme.of(context).textTheme;
    final colors = Theme.of(context).colorScheme;
    final due = formatRupees(account.duePaise);
    final hasDue = account.duePaise > 0;
    return Card(
      child: ExpansionTile(
        shape: const Border(),
        title: Text(account.name, style: text.titleSmall),
        subtitle: Text(account.phone, style: text.bodySmall),
        trailing: Text(
          hasDue ? due : tr('Paid', 'चुकता'),
          style: text.titleMedium?.copyWith(
            color: hasDue ? colors.error : colors.primary,
          ),
        ),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final entry in account.entries.take(10))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      [
                        DateFormat('d/M').format(entry.createdAt.toLocal()),
                        entry.amountPaise > 0
                            ? tr('Credit', 'उधार')
                            : tr('Received', 'मिले'),
                        if (entry.note.isNotEmpty) entry.note,
                      ].join(' · '),
                      style: text.bodyMedium,
                    ),
                  ),
                  Text(
                    formatRupees(entry.amountPaise.abs()),
                    style: text.labelLarge?.copyWith(
                      color: entry.amountPaise > 0
                          ? colors.error
                          : colors.primary,
                    ),
                  ),
                ],
              ),
            ),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            children: [
              TextButton.icon(
                onPressed: () => onAdd('given'),
                icon: const Icon(Icons.add_rounded),
                label: Text(tr('Give credit', 'उधार दें')),
              ),
              if (hasDue) ...[
                TextButton.icon(
                  onPressed: () => onAdd('received'),
                  icon: const Icon(Icons.check_rounded),
                  label: Text(tr('Got money', 'पैसे मिले')),
                ),
                TextButton.icon(
                  onPressed: () => openWhatsApp(
                    context,
                    ref.trNow,
                    phone: account.phone,
                    message: tr(
                      'Hello ${account.name}, $due is due at $shopName. Please pay when you can. Thank you!',
                      'नमस्ते ${account.name}, $shopName पर आपके $due बाकी हैं। सुविधा से दे दीजिए। धन्यवाद!',
                    ),
                  ),
                  icon: const Icon(Icons.chat_rounded),
                  label: Text(tr('Remind', 'याद दिलाएँ')),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

typedef _Entry = ({String name, String phone, int paise, String note});

/// Asks for the amount and, for a new customer, the name and phone.
class _EntryDialog extends ConsumerStatefulWidget {
  const _EntryDialog({required this.title, this.askWho = false, this.maxPaise});

  final String title;
  final bool askWho;
  final int? maxPaise;

  @override
  ConsumerState<_EntryDialog> createState() => _EntryDialogState();
}

class _EntryDialogState extends ConsumerState<_EntryDialog> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _amount = TextEditingController();
  final _note = TextEditingController();

  @override
  void dispose() {
    for (final field in [_name, _phone, _amount, _note]) {
      field.dispose();
    }
    super.dispose();
  }

  void _submit() {
    if (!_form.currentState!.validate()) return;
    Navigator.pop<_Entry>(context, (
      name: _name.text.trim(),
      phone: _phone.text.trim(),
      paise: parseRupees(_amount.text)!,
      note: _note.text.trim(),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final tr = ref.tr;
    final maxPaise = widget.maxPaise;
    return AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 12,
            children: [
              if (widget.askWho) ...[
                TextFormField(
                  controller: _name,
                  autofocus: true,
                  textCapitalization: TextCapitalization.words,
                  inputFormatters: [LengthLimitingTextInputFormatter(120)],
                  decoration: InputDecoration(labelText: tr('Name', 'नाम')),
                  validator: (value) => value!.trim().isEmpty
                      ? tr('Enter a name.', 'नाम लिखें।')
                      : null,
                ),
                TextFormField(
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(10),
                  ],
                  decoration: InputDecoration(
                    labelText: tr('Phone number', 'फ़ोन नंबर'),
                    prefixText: '+91 ',
                  ),
                  validator: (value) => RegExp(r'^[6-9]\d{9}$').hasMatch(value!)
                      ? null
                      : tr(
                          'Enter a 10-digit mobile number.',
                          '10 अंकों का मोबाइल नंबर लिखें।',
                        ),
                ),
              ],
              TextFormField(
                controller: _amount,
                autofocus: !widget.askWho,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: tr('Amount', 'रकम'),
                  prefixText: 'Rs ',
                ),
                validator: (value) {
                  final paise = parseRupees(value!);
                  if (paise == null || paise <= 0 || paise > 100000000) {
                    return tr('Enter a correct amount.', 'सही रकम लिखें।');
                  }
                  if (maxPaise != null && paise > maxPaise) {
                    return tr(
                      'Only ${formatRupees(maxPaise)} is due.',
                      'सिर्फ़ ${formatRupees(maxPaise)} बाकी है।',
                    );
                  }
                  return null;
                },
              ),
              TextFormField(
                controller: _note,
                inputFormatters: [LengthLimitingTextInputFormatter(140)],
                decoration: InputDecoration(
                  labelText: tr(
                    'For what? (optional)',
                    'किसलिए? (ज़रूरी नहीं)',
                  ),
                ),
                onFieldSubmitted: (_) => _submit(),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(tr('Cancel', 'रद्द करें')),
        ),
        FilledButton(onPressed: _submit, child: Text(tr('Save', 'सहेजें'))),
      ],
    );
  }
}
