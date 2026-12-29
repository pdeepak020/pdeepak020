import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/api_client.dart';
import '../core/models.dart';
import '../core/providers.dart';
import '../core/texts.dart';
import '../widgets/common.dart';
import '../widgets/product_card.dart';

class SavedListsScreen extends ConsumerStatefulWidget {
  const SavedListsScreen({this.createOnOpen = false, super.key});

  final bool createOnOpen;

  @override
  ConsumerState<SavedListsScreen> createState() => _SavedListsScreenState();
}

class _SavedListsScreenState extends ConsumerState<SavedListsScreen> {
  bool _dialogQueued = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _queueCreateDialog();
  }

  @override
  void didUpdateWidget(covariant SavedListsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.createOnOpen && !oldWidget.createOnOpen) _dialogQueued = false;
    _queueCreateDialog();
  }

  void _queueCreateDialog() {
    if (!widget.createOnOpen || _dialogQueued) return;
    _dialogQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _createList();
    });
  }

  Future<void> _createList() async {
    final useHindi = ref.read(preferencesProvider).useHindi;
    final name = await showDialog<String>(
      context: context,
      builder: (context) => _NameDialog(useHindi: useHindi),
    );
    if (name == null || name.trim().isEmpty || !mounted) return;
    try {
      final response =
          await ref
                  .read(apiClientProvider)
                  .post(
                    '/lists',
                    body: {
                      'name': name.trim(),
                      'items': <Map<String, dynamic>>[],
                    },
                  )
              as Map<String, dynamic>;
      ref.invalidate(savedListsProvider);
      if (mounted) context.push('/lists/${response['id']}');
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    }
  }

  Future<void> _joinList() async {
    final code = await showDialog<String>(
      context: context,
      builder: (context) => const _JoinDialog(),
    );
    if (code == null || !mounted) return;
    await tryAction(context, () async {
      final list =
          await ref
                  .read(apiClientProvider)
                  .post('/lists/join', body: {'code': code})
              as Map<String, dynamic>;
      ref.invalidate(savedListsProvider);
      if (mounted) context.push('/lists/${list['id']}');
    });
  }

  @override
  Widget build(BuildContext context) {
    final useHindi = ref.watch(preferencesProvider).useHindi;
    final lists = ref.watch(savedListsProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          localizedText('Saved lists', 'मेरी लिस्टें', useHindi: useHindi),
        ),
        actions: [
          TextButton.icon(
            onPressed: _joinList,
            icon: const Icon(Icons.group_add_outlined),
            label: Text(
              localizedText('Family code', 'परिवार कोड', useHindi: useHindi),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _createList,
        icon: const Icon(Icons.add),
        label: Text(localizedText('New list', 'नई लिस्ट', useHindi: useHindi)),
      ),
      body: lists.when(
        loading: () => const LoadingPanel(),
        error: (error, stack) => ErrorPanel(
          message: '$error',
          onRetry: () => ref.invalidate(savedListsProvider),
        ),
        data: (items) => items.isEmpty
            ? EmptyPanel(
                title: localizedText(
                  'No saved lists yet',
                  'अभी कोई लिस्ट नहीं है',
                  useHindi: useHindi,
                ),
                message: localizedText(
                  'Create a list for your weekly or monthly shopping.',
                  'हफ़्ते या महीने की खरीदारी के लिए लिस्ट बनाएँ।',
                  useHindi: useHindi,
                ),
                icon: Icons.list_alt_outlined,
              )
            : ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                itemCount: items.length,
                separatorBuilder: (context, index) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final list = items[index];
                  return Card(
                    child: ListTile(
                      minVerticalPadding: 16,
                      leading: CircleAvatar(
                        backgroundColor: Theme.of(context)
                            .colorScheme
                            .primaryContainer,
                        child: Icon(
                          savedListIconFor(list.name),
                          color: Theme.of(context)
                              .colorScheme
                              .onPrimaryContainer,
                        ),
                      ),
                      title: Text(
                        list.name,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      subtitle: Text(
                        [
                          localizedText(
                            '${list.items.length} items',
                            '${list.items.length} सामान',
                            useHindi: useHindi,
                          ),
                          if (!list.isOwner)
                            localizedText(
                              'from ${list.ownerName}',
                              '${list.ownerName} की लिस्ट',
                              useHindi: useHindi,
                            )
                          else if (list.shareCode != null)
                            localizedText(
                              'shared with family',
                              'परिवार के साथ',
                              useHindi: useHindi,
                            ),
                        ].join(' · '),
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => context.push('/lists/${list.id}'),
                    ),
                  );
                },
              ),
      ),
    );
  }
}

class SavedListDetailScreen extends ConsumerWidget {
  const SavedListDetailScreen({required this.listId, super.key});

  final int listId;

  Future<void> _saveItems(
    BuildContext context,
    WidgetRef ref,
    SavedList list,
    List<Map<String, dynamic>> items,
  ) async {
    try {
      await ref
          .read(apiClientProvider)
          .put('/lists/$listId', body: {'name': list.name, 'items': items});
      ref.invalidate(savedListProvider(listId));
      ref.invalidate(savedListsProvider);
    } on ApiException catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    }
  }

  Future<void> _deleteList(
    BuildContext context,
    WidgetRef ref,
    bool useHindi, {
    required bool isOwner,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          localizedText(
            isOwner ? 'Delete this list?' : 'Leave this family list?',
            isOwner ? 'यह लिस्ट मिटाएँ?' : 'परिवार की यह लिस्ट छोड़ें?',
            useHindi: useHindi,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(
              localizedText('Keep list', 'लिस्ट रहने दें', useHindi: useHindi),
            ),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              localizedText(
                isOwner ? 'Delete' : 'Leave',
                isOwner ? 'मिटाएँ' : 'छोड़ें',
                useHindi: useHindi,
              ),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref.read(apiClientProvider).delete('/lists/$listId');
      ref.invalidate(savedListsProvider);
      if (context.mounted) context.go('/lists');
    } on ApiException catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    }
  }

  Future<void> _addItem(
    BuildContext context,
    WidgetRef ref,
    SavedList list, {
    SavedListItem? existing,
  }) async {
    final useHindi = ref.read(preferencesProvider).useHindi;
    final item = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => _ItemDialog(useHindi: useHindi, existing: existing),
    );
    if (item == null || !context.mounted) return;
    final items = list.items.map((row) => row.toPayload()).toList();
    if (existing != null) {
      final index = list.items.indexWhere((row) => row.id == existing.id);
      if (index >= 0) items[index] = item;
    } else {
      items.add(item);
    }
    await _saveItems(context, ref, list, items);
  }

  Future<void> _removeItem(
    BuildContext context,
    WidgetRef ref,
    SavedList list,
    SavedListItem item,
  ) async {
    final items = list.items
        .where((row) => row.id != item.id)
        .map((row) => row.toPayload())
        .toList();
    await _saveItems(context, ref, list, items);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final useHindi = ref.watch(preferencesProvider).useHindi;
    final savedList = ref.watch(savedListProvider(listId));
    return Scaffold(
      appBar: AppBar(
        title: savedList.when(
          data: (list) => Text(list.name),
          loading: () => Text(
            localizedText(
              'Shopping list',
              'खरीदारी की लिस्ट',
              useHindi: useHindi,
            ),
          ),
          error: (error, stack) => Text(
            localizedText(
              'Shopping list',
              'खरीदारी की लिस्ट',
              useHindi: useHindi,
            ),
          ),
        ),
        actions: [
          IconButton(
            tooltip: localizedText(
              'Find matching shops',
              'मिलती दुकानें खोजें',
              useHindi: useHindi,
            ),
            onPressed: savedList.whenOrNull(
              data: (list) =>
                  () => context.push(
                    '/list-builder',
                    extra: list.items
                        .map(
                          (item) => ParsedListItem(
                            name: item.name,
                            normalizedName: item.name.toLowerCase(),
                            quantity: item.quantity,
                            unit: item.unit,
                            brandPreference: item.brandPreference,
                            allowSubstitution: item.allowSubstitution,
                          ),
                        )
                        .toList(),
                  ),
            ),
            icon: const Icon(Icons.storefront_outlined),
          ),
          if (savedList.valueOrNull case final list?) ...[
            if (list.isOwner)
              IconButton(
                tooltip: localizedText(
                  'Share with family',
                  'परिवार के साथ बाँटें',
                  useHindi: useHindi,
                ),
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (context) => _ShareDialog(listId: list.id),
                ),
                icon: const Icon(Icons.group_add_outlined),
              ),
            IconButton(
              tooltip: list.isOwner
                  ? localizedText(
                      'Delete list',
                      'लिस्ट मिटाएँ',
                      useHindi: useHindi,
                    )
                  : localizedText(
                      'Leave list',
                      'लिस्ट छोड़ें',
                      useHindi: useHindi,
                    ),
              onPressed: () =>
                  _deleteList(context, ref, useHindi, isOwner: list.isOwner),
              icon: Icon(
                list.isOwner ? Icons.delete_outline : Icons.logout_rounded,
              ),
            ),
          ],
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: savedList.whenOrNull(
          data: (list) =>
              () => _addItem(context, ref, list),
        ),
        icon: const Icon(Icons.add),
        label: Text(
          localizedText('Add item', 'सामान जोड़ें', useHindi: useHindi),
        ),
      ),
      body: savedList.when(
        loading: () => const LoadingPanel(),
        error: (error, stack) => ErrorPanel(
          message: '$error',
          onRetry: () => ref.invalidate(savedListProvider(listId)),
        ),
        data: (list) => list.items.isEmpty
            ? EmptyPanel(
                title: localizedText(
                  'This list is empty',
                  'इस लिस्ट में सामान नहीं है',
                  useHindi: useHindi,
                ),
                message: localizedText(
                  'Add the items you want to remember.',
                  'याद रखने वाला सामान जोड़ें।',
                  useHindi: useHindi,
                ),
                icon: Icons.playlist_add,
              )
            : ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                itemCount: list.items.length,
                separatorBuilder: (context, index) => const SizedBox(height: 6),
                itemBuilder: (context, index) {
                  final item = list.items[index];
                  final quantity =
                      item.quantity == item.quantity.roundToDouble()
                      ? item.quantity.toInt().toString()
                      : item.quantity.toString();
                  return Card(
                    child: ListTile(
                      title: Text(
                        item.name,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      subtitle: Text(
                        '$quantity ${item.unit}'
                        '${item.brandPreference == null ? '' : ' · ${item.brandPreference}'}',
                      ),
                      leading: ProductPicture(name: item.name, size: 44),
                      trailing: Wrap(
                        children: [
                          IconButton(
                            tooltip: localizedText(
                              'Edit item',
                              'सामान बदलें',
                              useHindi: useHindi,
                            ),
                            onPressed: () =>
                                _addItem(context, ref, list, existing: item),
                            icon: const Icon(Icons.edit_outlined),
                          ),
                          IconButton(
                            tooltip: localizedText(
                              'Remove item',
                              'सामान हटाएँ',
                              useHindi: useHindi,
                            ),
                            onPressed: () =>
                                _removeItem(context, ref, list, item),
                            icon: const Icon(Icons.close),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }
}

class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.useHindi});

  final bool useHindi;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      localizedText(
        'Name your list',
        'लिस्ट का नाम लिखें',
        useHindi: widget.useHindi,
      ),
    ),
    content: Form(
      key: _formKey,
      child: TextFormField(
        controller: _name,
        autofocus: true,
        maxLength: 100,
        decoration: InputDecoration(
          labelText: localizedText(
            'List name',
            'लिस्ट का नाम',
            useHindi: widget.useHindi,
          ),
        ),
        validator: (value) => value == null || value.trim().isEmpty
            ? localizedText(
                'Please enter a name.',
                'नाम लिखें।',
                useHindi: widget.useHindi,
              )
            : null,
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(
          localizedText('Cancel', 'रद्द करें', useHindi: widget.useHindi),
        ),
      ),
      FilledButton(
        onPressed: () {
          if (_formKey.currentState!.validate()) {
            Navigator.pop(context, _name.text);
          }
        },
        child: Text(
          localizedText('Create', 'बनाएँ', useHindi: widget.useHindi),
        ),
      ),
    ],
  );
}

class _ItemDialog extends StatefulWidget {
  const _ItemDialog({required this.useHindi, this.existing});

  final bool useHindi;
  final SavedListItem? existing;

  @override
  State<_ItemDialog> createState() => _ItemDialogState();
}

class _ItemDialogState extends State<_ItemDialog> {
  static const _units = ['kg', 'g', 'litre', 'ml', 'packet', 'piece', 'dozen'];
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.existing?.name ?? '');
  late final _quantity = TextEditingController(
    text: widget.existing?.quantity.toString() ?? '1',
  );
  late final _brand = TextEditingController(
    text: widget.existing?.brandPreference ?? '',
  );
  late String _unit = widget.existing?.unit ?? 'piece';
  late bool _allowSubstitution = widget.existing?.allowSubstitution ?? true;

  @override
  void dispose() {
    _name.dispose();
    _quantity.dispose();
    _brand.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final useHindi = widget.useHindi;
    return AlertDialog(
      title: Text(
        localizedText(
          widget.existing == null ? 'Add item' : 'Edit item',
          widget.existing == null ? 'सामान जोड़ें' : 'सामान बदलें',
          useHindi: useHindi,
        ),
      ),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _name,
                autofocus: true,
                maxLength: 140,
                decoration: InputDecoration(
                  labelText: localizedText(
                    'Item name',
                    'सामान का नाम',
                    useHindi: useHindi,
                  ),
                ),
                validator: (value) => value == null || value.trim().isEmpty
                    ? localizedText(
                        'Enter an item name.',
                        'सामान का नाम लिखें।',
                        useHindi: useHindi,
                      )
                    : null,
              ),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _quantity,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: localizedText(
                          'Quantity',
                          'मात्रा',
                          useHindi: useHindi,
                        ),
                      ),
                      validator: (value) {
                        final amount = double.tryParse(value ?? '');
                        return amount == null || amount <= 0
                            ? localizedText(
                                'Enter a quantity above 0.',
                                '0 से अधिक मात्रा लिखें।',
                                useHindi: useHindi,
                              )
                            : null;
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _unit,
                      decoration: InputDecoration(
                        labelText: localizedText(
                          'Unit',
                          'इकाई',
                          useHindi: useHindi,
                        ),
                      ),
                      // Keep units such as loaf or strip selectable.
                      items: {..._units, _unit}
                          .map(
                            (unit) => DropdownMenuItem(
                              value: unit,
                              child: Text(unit),
                            ),
                          )
                          .toList(),
                      onChanged: (value) =>
                          setState(() => _unit = value ?? _unit),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _brand,
                maxLength: 80,
                decoration: InputDecoration(
                  labelText: localizedText(
                    'Preferred brand (optional)',
                    'पसंदीदा ब्रांड (ज़रूरी नहीं)',
                    useHindi: useHindi,
                  ),
                ),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _allowSubstitution,
                onChanged: (value) =>
                    setState(() => _allowSubstitution = value ?? true),
                title: Text(
                  localizedText(
                    'Substitute is okay',
                    'दूसरा ब्रांड चलेगा',
                    useHindi: useHindi,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(localizedText('Cancel', 'रद्द करें', useHindi: useHindi)),
        ),
        FilledButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            Navigator.pop(context, {
              'name': _name.text.trim(),
              'quantity': double.parse(_quantity.text),
              'unit': _unit,
              'brand_preference': _brand.text.trim().isEmpty
                  ? null
                  : _brand.text.trim(),
              'allow_substitution': _allowSubstitution,
            });
          },
          child: Text(localizedText('Save', 'सहेजें', useHindi: useHindi)),
        ),
      ],
    );
  }
}

class _JoinDialog extends ConsumerStatefulWidget {
  const _JoinDialog();

  @override
  ConsumerState<_JoinDialog> createState() => _JoinDialogState();
}

class _JoinDialogState extends ConsumerState<_JoinDialog> {
  final _code = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  void _join() {
    if (_code.text.trim().length < 6) {
      setState(
        () => _error = ref.trNow('Enter the full code.', 'पूरा कोड लिखें।'),
      );
      return;
    }
    Navigator.pop(context, _code.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final tr = ref.tr;
    return AlertDialog(
      title: Text(tr('Join a family list', 'परिवार की लिस्ट से जुड़ें')),
      content: TextField(
        controller: _code,
        autofocus: true,
        maxLength: 12,
        textCapitalization: TextCapitalization.characters,
        decoration: InputDecoration(
          labelText: tr('Family code', 'परिवार कोड'),
          errorText: _error,
        ),
        onSubmitted: (_) => _join(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(tr('Cancel', 'रद्द करें')),
        ),
        FilledButton(onPressed: _join, child: Text(tr('Join', 'जुड़ें'))),
      ],
    );
  }
}

class _ShareDialog extends ConsumerStatefulWidget {
  const _ShareDialog({required this.listId});

  final int listId;

  @override
  ConsumerState<_ShareDialog> createState() => _ShareDialogState();
}

class _ShareDialogState extends ConsumerState<_ShareDialog> {
  bool _isBusy = false;

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _isBusy = true);
    await tryAction(context, action);
    if (!mounted) return;
    ref.invalidate(savedListProvider(widget.listId));
    ref.invalidate(savedListsProvider);
    setState(() => _isBusy = false);
  }

  @override
  Widget build(BuildContext context) {
    final tr = ref.tr;
    final api = ref.read(apiClientProvider);
    final list = ref.watch(savedListProvider(widget.listId)).valueOrNull;
    final code = list?.shareCode;
    return AlertDialog(
      title: Text(tr('Share with family', 'परिवार के साथ बाँटें')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            code == null
                ? tr(
                    'Make a code. Anyone with it can see and change this list.',
                    'कोड बनाएँ। जिसके पास कोड होगा वह लिस्ट देख और बदल सकेगा।',
                  )
                : tr(
                    'In their app: Lists → Family code',
                    'उनके ऐप में: लिस्ट → परिवार कोड',
                  ),
          ),
          if (code != null) ...[
            const SizedBox(height: 12),
            SelectableText(
              code,
              style: Theme.of(context).textTheme.headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w900, letterSpacing: 3),
            ),
            Text('${tr('People joined', 'जुड़े लोग')}: ${list!.memberCount}'),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(tr('Close', 'बंद करें')),
        ),
        if (code == null)
          FilledButton(
            onPressed: _isBusy || list == null
                ? null
                : () => _run(() => api.post('/lists/${widget.listId}/share')),
            child: Text(tr('Make code', 'कोड बनाएँ')),
          )
        else ...[
          TextButton(
            onPressed: _isBusy
                ? null
                : () => _run(() => api.delete('/lists/${widget.listId}/share')),
            child: Text(tr('Stop sharing', 'बाँटना बंद करें')),
          ),
          FilledButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: code));
              if (context.mounted) {
                showMessage(context, tr('Code copied.', 'कोड कॉपी हो गया।'));
              }
            },
            child: Text(tr('Copy', 'कॉपी करें')),
          ),
        ],
      ],
    );
  }
}
