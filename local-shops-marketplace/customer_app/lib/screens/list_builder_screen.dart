import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../core/api_client.dart';
import '../core/models.dart';
import '../core/providers.dart';
import '../core/texts.dart';
import '../services/list_ocr.dart';
import '../widgets/common.dart';

class ListBuilderScreen extends ConsumerStatefulWidget {
  const ListBuilderScreen({this.initialMode, this.initialItems, super.key});

  final String? initialMode;
  final List<ParsedListItem>? initialItems;

  @override
  ConsumerState<ListBuilderScreen> createState() => _ListBuilderScreenState();
}

class _ListBuilderScreenState extends ConsumerState<ListBuilderScreen> {
  final _text = TextEditingController();
  final _picker = ImagePicker();
  final _speech = SpeechToText();
  List<ParsedListItem> _items = [];
  Uint8List? _photoBytes;
  bool _isParsing = false;
  bool _isReadingPhoto = false;
  bool _speechReady = false;
  bool _isListening = false;
  String _mode = 'type';
  String _voicePrefix = '';

  @override
  void initState() {
    super.initState();
    _mode = switch (widget.initialMode) {
      'photo' => 'photo',
      'voice' => 'voice',
      _ => 'type',
    };
    _items = List.of(widget.initialItems ?? const []);
    _text.text = _items.map((item) => _formatListLine(item)).join('\n');
  }

  @override
  void dispose() {
    _text.dispose();
    unawaited(_speech.stop());
    super.dispose();
  }

  String _formatListLine(ParsedListItem item) {
    final quantity = item.quantity == item.quantity.roundToDouble()
        ? item.quantity.toInt().toString()
        : item.quantity.toString();
    return '$quantity ${item.unit ?? ''} ${item.name}'.trim();
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _parseText() async {
    if (_text.text.trim().isEmpty) {
      _showMessage(
        localizedText(
          'Type or speak a few items first.',
          'पहले कुछ सामान लिखें या बोलें।',
          useHindi: ref.read(preferencesProvider).useHindi,
        ),
      );
      return;
    }
    setState(() => _isParsing = true);
    try {
      final response =
          await ref
                  .read(apiClientProvider)
                  .post('/lists/parse', body: {'text': _text.text})
              as Map<String, dynamic>;
      final rows = response['items'] as List<dynamic>;
      if (!mounted) return;
      setState(() {
        _items = rows
            .map((row) => ParsedListItem.fromJson(row as Map<String, dynamic>))
            .toList();
      });
    } on ApiException catch (error) {
      if (mounted) _showMessage(error.message);
    } finally {
      if (mounted) setState(() => _isParsing = false);
    }
  }

  Future<void> _pickPhoto(ImageSource source) async {
    final useHindi = ref.read(preferencesProvider).useHindi;
    try {
      final image = await _picker.pickImage(
        source: source,
        imageQuality: 88,
        maxWidth: 1800,
      );
      if (image == null || !mounted) return;
      setState(() {
        _isReadingPhoto = true;
        _photoBytes = null;
      });
      final bytes = await image.readAsBytes();
      if (!mounted) return;
      setState(() => _photoBytes = bytes);
      final extractedText = await recognizeListText(image);
      if (!mounted) return;
      setState(() {
        _text.text = extractedText;
      });
      if (extractedText.trim().isEmpty) {
        _showMessage(
          localizedText(
            'No text found. You can type the items below.',
            'लिखा हुआ सामान नहीं मिला। नीचे खुद टाइप करें।',
            useHindi: useHindi,
          ),
        );
      }
    } on UnsupportedError {
      if (mounted) {
        _showMessage(
          localizedText(
            'Photo reading works in the Android and iPhone app.',
            'फ़ोटो पढ़ने की सुविधा Android और iPhone ऐप में है।',
            useHindi: useHindi,
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        _showMessage(
          localizedText(
            'We could not read this photo. Try another photo or type the items.',
            'फ़ोटो पढ़ नहीं पाए। दूसरी फ़ोटो चुनें या सामान टाइप करें।',
            useHindi: useHindi,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isReadingPhoto = false);
    }
  }

  Future<void> _toggleListening() async {
    final useHindi = ref.read(preferencesProvider).useHindi;
    if (_speech.isListening) {
      await _speech.stop();
      if (mounted) setState(() => _isListening = false);
      return;
    }

    try {
      if (!_speechReady) {
        _speechReady = await _speech.initialize(
          onStatus: (status) {
            if (!mounted) return;
            setState(() => _isListening = status == 'listening');
          },
          onError: (error) {
            if (mounted) {
              _showMessage(
                localizedText(
                  'Microphone not ready. Check permission and try again.',
                  'माइक तैयार नहीं है। अनुमति जाँचें और फिर कोशिश करें।',
                  useHindi: useHindi,
                ),
              );
            }
          },
        );
      }
      if (!_speechReady) {
        _showMessage(
          localizedText(
            'Speech input is not available on this device.',
            'इस डिवाइस पर बोलकर लिखना उपलब्ध नहीं है।',
            useHindi: useHindi,
          ),
        );
        return;
      }
      final locales = await _speech.locales();
      final languagePrefix = useHindi ? 'hi' : 'en';
      final localeId =
          locales
              .where(
                (locale) =>
                    locale.localeId.toLowerCase().startsWith(languagePrefix),
              )
              .firstOrNull
              ?.localeId ??
          (useHindi ? 'hi-IN' : 'en-IN');
      _voicePrefix = _text.text.trim();
      setState(() => _isListening = true);
      await _speech.listen(
        onResult: (result) {
          if (!mounted) return;
          final transcript = result.recognizedWords.trim();
          setState(() {
            _text.text = [
              if (_voicePrefix.isNotEmpty) _voicePrefix,
              if (transcript.isNotEmpty) transcript,
            ].join('\n');
            _text.selection = TextSelection.collapsed(
              offset: _text.text.length,
            );
          });
        },
        listenOptions: SpeechListenOptions(
          localeId: localeId,
          partialResults: true,
          listenMode: ListenMode.dictation,
        ),
      );
    } catch (error) {
      if (mounted) {
        _showMessage(
          localizedText(
            'Voice input did not start. Please try again.',
            'आवाज़ से लिखना शुरू नहीं हुआ। फिर कोशिश करें।',
            useHindi: useHindi,
          ),
        );
        setState(() => _isListening = false);
      }
    }
  }

  void _updateItem(int index, ParsedListItem item) {
    setState(() => _items[index] = item);
  }

  Future<void> _addCustomItem() async {
    final useHindi = ref.read(preferencesProvider).useHindi;
    if (_items.length >= 50) {
      _showMessage(
        localizedText(
          'A list can have up to 50 items.',
          'एक लिस्ट में 50 सामान तक जोड़ें।',
          useHindi: useHindi,
        ),
      );
      return;
    }
    final name = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          localizedText('Add an item', 'सामान जोड़ें', useHindi: useHindi),
        ),
        content: TextField(
          controller: name,
          autofocus: true,
          maxLength: 140,
          decoration: InputDecoration(
            labelText: localizedText(
              'Item name',
              'सामान का नाम',
              useHindi: useHindi,
            ),
          ),
          onSubmitted: (value) => Navigator.pop(context, value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              localizedText('Cancel', 'रद्द करें', useHindi: useHindi),
            ),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, name.text),
            child: Text(localizedText('Add', 'जोड़ें', useHindi: useHindi)),
          ),
        ],
      ),
    );
    name.dispose();
    if (result == null || !mounted) return;
    if (result.trim().isEmpty) {
      _showMessage(
        localizedText(
          'Enter an item name.',
          'सामान का नाम लिखें।',
          useHindi: useHindi,
        ),
      );
      return;
    }
    setState(() {
      _items.add(
        ParsedListItem(
          name: result.trim(),
          normalizedName: result.trim().toLowerCase(),
          quantity: 1,
        ),
      );
    });
  }

  Future<void> _saveList() async {
    final useHindi = ref.read(preferencesProvider).useHindi;
    if (_items.isEmpty) {
      _showMessage(
        localizedText(
          'Add items before saving.',
          'सेव करने से पहले सामान जोड़ें।',
          useHindi: useHindi,
        ),
      );
      return;
    }
    if (_items.length > 50 ||
        _items.any(
          (item) =>
              item.name.trim().isEmpty ||
              item.name.trim().length > 140 ||
              item.quantity <= 0 ||
              item.quantity > 10000,
        )) {
      _showMessage(
        localizedText(
          'Check item names and quantities before saving.',
          'सेव करने से पहले सामान के नाम और मात्रा जाँचें।',
          useHindi: useHindi,
        ),
      );
      return;
    }
    final nameController = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          localizedText('Save this list', 'लिस्ट सेव करें', useHindi: useHindi),
        ),
        content: TextField(
          controller: nameController,
          autofocus: true,
          maxLength: 100,
          decoration: InputDecoration(
            labelText: localizedText(
              'List name',
              'लिस्ट का नाम',
              useHindi: useHindi,
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              localizedText('Cancel', 'रद्द करें', useHindi: useHindi),
            ),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, nameController.text.trim()),
            child: Text(localizedText('Save', 'सेव करें', useHindi: useHindi)),
          ),
        ],
      ),
    );
    nameController.dispose();
    if (name == null || !mounted) return;
    if (name.trim().isEmpty) {
      _showMessage(
        localizedText(
          'Enter a name for your list.',
          'अपनी लिस्ट का नाम लिखें।',
          useHindi: useHindi,
        ),
      );
      return;
    }
    try {
      await ref
          .read(apiClientProvider)
          .post(
            '/lists',
            body: {
              'name': name.trim(),
              'items': _items
                  .map(
                    (item) => {
                      'name': item.name.trim(),
                      'quantity': item.quantity,
                      'unit': item.unit ?? 'piece',
                      'brand_preference': item.brandPreference,
                      'allow_substitution': item.allowSubstitution,
                    },
                  )
                  .toList(),
            },
          );
      ref.invalidate(savedListsProvider);
      if (mounted) {
        _showMessage(
          localizedText('List saved.', 'लिस्ट सेव हो गई।', useHindi: useHindi),
        );
      }
    } on ApiException catch (error) {
      if (mounted) _showMessage(error.message);
    }
  }

  void _findShops() {
    final useHindi = ref.read(preferencesProvider).useHindi;
    if (_items.isEmpty) {
      _showMessage(
        localizedText(
          'Add items to your list first.',
          'पहले अपनी लिस्ट में सामान जोड़ें।',
          useHindi: useHindi,
        ),
      );
      return;
    }
    if (_items.length > 50 ||
        _items.any(
          (item) =>
              item.name.trim().isEmpty ||
              item.name.trim().length > 140 ||
              item.quantity <= 0 ||
              item.quantity > 10000,
        )) {
      _showMessage(
        localizedText(
          'Check your list: use up to 50 items, with a name and quantity for each.',
          'लिस्ट जाँचें: 50 सामान तक रखें और हर सामान का नाम व मात्रा लिखें।',
          useHindi: useHindi,
        ),
      );
      return;
    }
    context.push('/matching', extra: List<ParsedListItem>.of(_items));
  }

  @override
  Widget build(BuildContext context) {
    final useHindi = ref.watch(preferencesProvider).useHindi;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          localizedText(
            'Make a shopping list',
            'खरीदारी की लिस्ट',
            useHindi: useHindi,
          ),
        ),
        actions: [
          IconButton(
            tooltip: localizedText(
              'Save list',
              'लिस्ट सेव करें',
              useHindi: useHindi,
            ),
            onPressed: _saveList,
            icon: const Icon(Icons.bookmark_add_outlined),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Text(
            localizedText(
              'Choose how to add items',
              'सामान जोड़ने का तरीका चुनें',
              useHindi: useHindi,
            ),
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 12),
          SegmentedButton<String>(
            segments: [
              ButtonSegment(
                value: 'photo',
                icon: const Icon(Icons.photo_camera_outlined),
                label: Text(
                  localizedText('Photo', 'फ़ोटो', useHindi: useHindi),
                ),
              ),
              ButtonSegment(
                value: 'voice',
                icon: const Icon(Icons.mic_none),
                label: Text(
                  localizedText('Voice', 'आवाज़', useHindi: useHindi),
                ),
              ),
              ButtonSegment(
                value: 'type',
                icon: const Icon(Icons.edit_note),
                label: Text(localizedText('Type', 'टाइप', useHindi: useHindi)),
              ),
            ],
            selected: {_mode},
            onSelectionChanged: (value) => setState(() => _mode = value.first),
          ),
          const SizedBox(height: 12),
          if (_mode == 'photo') ...[
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _isReadingPhoto
                        ? null
                        : () => _pickPhoto(ImageSource.camera),
                    icon: const Icon(Icons.camera_alt_outlined),
                    label: Text(
                      localizedText(
                        'Take photo',
                        'फ़ोटो लें',
                        useHindi: useHindi,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _isReadingPhoto
                        ? null
                        : () => _pickPhoto(ImageSource.gallery),
                    icon: const Icon(Icons.photo_library_outlined),
                    label: Text(
                      localizedText(
                        'Choose photo',
                        'फ़ोटो चुनें',
                        useHindi: useHindi,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            if (_isReadingPhoto)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator()),
              ),
            if (_photoBytes case final bytes?)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Image.memory(bytes, height: 190, fit: BoxFit.cover),
                ),
              ),
          ],
          if (_mode == 'voice')
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Icon(
                      _isListening ? Icons.graphic_eq : Icons.mic_none,
                      color: Theme.of(context).colorScheme.primary,
                      size: 30,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        _isListening
                            ? localizedText(
                                'Listening… speak now',
                                'सुन रहे हैं… बोलें',
                                useHindi: useHindi,
                              )
                            : localizedText(
                                'Speak in Hindi or English',
                                'हिंदी या English में बोलें',
                                useHindi: useHindi,
                              ),
                      ),
                    ),
                    FilledButton.tonal(
                      onPressed: _toggleListening,
                      child: Text(
                        _isListening
                            ? localizedText('Stop', 'रोकें', useHindi: useHindi)
                            : localizedText(
                                'Speak',
                                'बोलें',
                                useHindi: useHindi,
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 8),
          TextField(
            controller: _text,
            minLines: 4,
            maxLines: 8,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: localizedText(
                'Your items (one per line or separated by commas)',
                'आपका सामान (हर लाइन में एक या कॉमा से अलग)',
                useHindi: useHindi,
              ),
              hintText: localizedText(
                '2 kg atta, one litre sarso tel\\n5 packets namak',
                '2 kg आटा, एक लीटर सरसों तेल\\n5 पैकेट नमक',
                useHindi: useHindi,
              ),
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: _isParsing ? null : _parseText,
            icon: _isParsing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.playlist_add_check),
            label: Text(
              localizedText('Read my list', 'लिस्ट पढ़ें', useHindi: useHindi),
            ),
          ),
          if (_items.isNotEmpty) ...[
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(
                  child: Text(
                    localizedText(
                      'Check and edit items',
                      'सामान जाँचें और बदलें',
                      useHindi: useHindi,
                    ),
                    style: Theme.of(context).textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
                IconButton(
                  tooltip: localizedText(
                    'Add an item',
                    'सामान जोड़ें',
                    useHindi: useHindi,
                  ),
                  onPressed: _addCustomItem,
                  icon: const Icon(Icons.add_circle_outline),
                ),
              ],
            ),
            const SizedBox(height: 6),
            for (var index = 0; index < _items.length; index++)
              ParsedItemEditor(
                key: ValueKey('item-$index'),
                item: _items[index],
                useHindi: useHindi,
                onChanged: (item) => _updateItem(index, item),
                onRemove: () => setState(() => _items.removeAt(index)),
              ),
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: _findShops,
              icon: const Icon(Icons.storefront_outlined),
              label: Text(
                localizedText(
                  'Find the best shops',
                  'सबसे अच्छी दुकानें खोजें',
                  useHindi: useHindi,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class ParsedItemEditor extends StatefulWidget {
  const ParsedItemEditor({
    required this.item,
    required this.useHindi,
    required this.onChanged,
    required this.onRemove,
    super.key,
  });

  final ParsedListItem item;
  final bool useHindi;
  final ValueChanged<ParsedListItem> onChanged;
  final VoidCallback onRemove;

  @override
  State<ParsedItemEditor> createState() => _ParsedItemEditorState();
}

class _ParsedItemEditorState extends State<ParsedItemEditor> {
  late final TextEditingController _name;
  late final TextEditingController _quantity;
  late final TextEditingController _brand;
  late final FocusNode _quantityFocus;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.item.name);
    _quantity = TextEditingController(
      text: _formatQuantity(widget.item.quantity),
    );
    _brand = TextEditingController(text: widget.item.brandPreference ?? '');
    _quantityFocus = FocusNode()..addListener(_syncQuantityAfterEditing);
  }

  @override
  void didUpdateWidget(covariant ParsedItemEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    final quantityText = _formatQuantity(widget.item.quantity);
    if (_name.text != widget.item.name) _name.text = widget.item.name;
    if (!_quantityFocus.hasFocus && _quantity.text != quantityText) {
      _quantity.text = quantityText;
    }
    if (_brand.text != (widget.item.brandPreference ?? '')) {
      _brand.text = widget.item.brandPreference ?? '';
    }
  }

  void _syncQuantityAfterEditing() {
    if (_quantityFocus.hasFocus) return;
    final quantity = double.tryParse(_quantity.text);
    if (quantity == null || quantity <= 0 || quantity > 10000) {
      _quantity.text = _formatQuantity(widget.item.quantity);
      return;
    }
    if (quantity != widget.item.quantity) {
      widget.onChanged(widget.item.copyWith(quantity: quantity));
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _quantity.dispose();
    _brand.dispose();
    _quantityFocus
      ..removeListener(_syncQuantityAfterEditing)
      ..dispose();
    super.dispose();
  }

  String _formatQuantity(double value) =>
      value == value.roundToDouble() ? value.toInt().toString() : '$value';

  void _setQuantity(double value) {
    if (value <= 0 || value > 10000) return;
    _quantity.text = _formatQuantity(value);
    widget.onChanged(widget.item.copyWith(quantity: value));
  }

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: 8),
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _name,
                  maxLength: 140,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    labelText: localizedText(
                      'Item',
                      'सामान',
                      useHindi: widget.useHindi,
                    ),
                    isDense: true,
                  ),
                  onChanged: (value) =>
                      widget.onChanged(widget.item.copyWith(name: value)),
                ),
              ),
              IconButton(
                tooltip: localizedText(
                  'Remove item',
                  'सामान हटाएँ',
                  useHindi: widget.useHindi,
                ),
                onPressed: widget.onRemove,
                icon: const Icon(Icons.delete_outline),
              ),
            ],
          ),
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (context, constraints) {
              final quantityControls = Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: localizedText(
                      'Reduce quantity',
                      'मात्रा घटाएँ',
                      useHindi: widget.useHindi,
                    ),
                    onPressed: () => _setQuantity(widget.item.quantity - 1),
                    icon: const Icon(Icons.remove_circle_outline),
                  ),
                  SizedBox(
                    width: 80,
                    child: TextField(
                      controller: _quantity,
                      focusNode: _quantityFocus,
                      textAlign: TextAlign.center,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: localizedText(
                          'Qty',
                          'मात्रा',
                          useHindi: widget.useHindi,
                        ),
                        isDense: true,
                      ),
                      onChanged: (value) {
                        final quantity = double.tryParse(value);
                        widget.onChanged(
                          widget.item.copyWith(quantity: quantity ?? 0),
                        );
                      },
                    ),
                  ),
                  IconButton(
                    tooltip: localizedText(
                      'Increase quantity',
                      'मात्रा बढ़ाएँ',
                      useHindi: widget.useHindi,
                    ),
                    onPressed: () => _setQuantity(widget.item.quantity + 1),
                    icon: const Icon(Icons.add_circle_outline),
                  ),
                ],
              );
              final unitPicker = DropdownButtonFormField<String?>(
                initialValue: widget.item.unit,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: localizedText(
                    'Unit',
                    'इकाई',
                    useHindi: widget.useHindi,
                  ),
                  isDense: true,
                ),
                items:
                    [
                          (
                            null,
                            localizedText(
                              'Any unit',
                              'कोई भी',
                              useHindi: widget.useHindi,
                            ),
                          ),
                          ('kg', 'kg'),
                          ('g', 'g'),
                          (
                            'litre',
                            localizedText(
                              'litre',
                              'लीटर',
                              useHindi: widget.useHindi,
                            ),
                          ),
                          ('ml', 'ml'),
                          (
                            'packet',
                            localizedText(
                              'packet',
                              'पैकेट',
                              useHindi: widget.useHindi,
                            ),
                          ),
                          (
                            'piece',
                            localizedText(
                              'piece',
                              'पीस',
                              useHindi: widget.useHindi,
                            ),
                          ),
                          (
                            'dozen',
                            localizedText(
                              'dozen',
                              'दर्जन',
                              useHindi: widget.useHindi,
                            ),
                          ),
                        ]
                        .map(
                          (entry) => DropdownMenuItem<String?>(
                            value: entry.$1,
                            child: Text(entry.$2),
                          ),
                        )
                        .toList(),
                onChanged: (unit) => widget.onChanged(
                  widget.item.copyWith(unit: unit, clearUnit: unit == null),
                ),
              );
              if (constraints.maxWidth < 360) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: quantityControls,
                    ),
                    const SizedBox(height: 8),
                    unitPicker,
                  ],
                );
              }
              return Row(
                children: [
                  quantityControls,
                  const SizedBox(width: 6),
                  Expanded(child: unitPicker),
                ],
              );
            },
          ),
          TextField(
            controller: _brand,
            maxLength: 80,
            decoration: InputDecoration(
              labelText: localizedText(
                'Brand preference (optional)',
                'पसंदीदा ब्रांड (ज़रूरी नहीं)',
                useHindi: widget.useHindi,
              ),
              isDense: true,
            ),
            onChanged: (value) => widget.onChanged(
              widget.item.copyWith(
                brandPreference: value,
                clearBrandPreference: value.trim().isEmpty,
              ),
            ),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: Text(
              localizedText(
                'Allow a similar item',
                'मिलता-जुलता सामान चलेगा',
                useHindi: widget.useHindi,
              ),
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            value: widget.item.allowSubstitution,
            onChanged: (value) => widget.onChanged(
              widget.item.copyWith(allowSubstitution: value),
            ),
          ),
        ],
      ),
    ),
  );
}

class ShopMatchingScreen extends ConsumerStatefulWidget {
  const ShopMatchingScreen({required this.items, super.key});

  final List<ParsedListItem> items;

  @override
  ConsumerState<ShopMatchingScreen> createState() => _ShopMatchingScreenState();
}

class _ShopMatchingScreenState extends ConsumerState<ShopMatchingScreen> {
  bool _isAddingToCart = false;

  @override
  Widget build(BuildContext context) {
    final useHindi = ref.watch(preferencesProvider).useHindi;
    final encoded = jsonEncode(
      widget.items.map((item) => item.toMatchPayload()).toList(),
    );
    final result = ref.watch(shopComparisonProvider(encoded));
    return Scaffold(
      appBar: AppBar(
        title: Text(
          localizedText(
            'Best shops for your list',
            'आपकी लिस्ट की अच्छी दुकानें',
            useHindi: useHindi,
          ),
        ),
      ),
      body: result.when(
        loading: () => const LoadingPanel(),
        error: (error, stack) => ErrorPanel(
          message: '$error',
          onRetry: () => ref.invalidate(shopComparisonProvider(encoded)),
        ),
        data: (comparison) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          children: [
            Text(
              localizedText(
                'Based on current shop stock and prices',
                'दुकानों के मौजूदा स्टॉक और दाम के अनुसार',
                useHindi: useHindi,
              ),
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 12),
            if (comparison.bestShop != null)
              _RecommendationCard(
                title: localizedText(
                  'Best complete shop',
                  'सबसे अच्छी पूरी दुकान',
                  useHindi: useHindi,
                ),
                subtitle: localizedText(
                  'Most items first, then price and distance',
                  'पहले ज़्यादा सामान, फिर दाम और दूरी',
                  useHindi: useHindi,
                ),
                match: comparison.bestShop!,
                useHindi: useHindi,
                icon: Icons.stars_rounded,
                isAddingToCart: _isAddingToCart,
                onAddToCart: () =>
                    _addToCart(context, comparison.bestShop!.lines, useHindi),
              ),
            if (comparison.cheapestSplit != null)
              _SplitRecommendationCard(
                result: comparison.cheapestSplit!,
                useHindi: useHindi,
                isAddingToCart: _isAddingToCart,
                onAddToCart: () => _addToCart(
                  context,
                  comparison.cheapestSplit!.shops
                      .expand((shop) => shop.lines)
                      .toList(),
                  useHindi,
                ),
              ),
            if (comparison.fastestNearby != null)
              _RecommendationCard(
                title: localizedText(
                  'Nearest shop',
                  'सबसे पास की दुकान',
                  useHindi: useHindi,
                ),
                subtitle: localizedText(
                  'Closest shop with matching items',
                  'मिलने वाले सामान के साथ पास की दुकान',
                  useHindi: useHindi,
                ),
                match: comparison.fastestNearby!,
                useHindi: useHindi,
                icon: Icons.near_me_outlined,
                isAddingToCart: _isAddingToCart,
                onAddToCart: () => _addToCart(
                  context,
                  comparison.fastestNearby!.lines,
                  useHindi,
                ),
              ),
            if (comparison.bestShop == null)
              EmptyPanel(
                title: localizedText(
                  'No matching shop yet',
                  'अभी कोई मिलती दुकान नहीं',
                  useHindi: useHindi,
                ),
                message: localizedText(
                  'Try changing an item name or check again later.',
                  'सामान का नाम बदलकर या बाद में फिर देखें।',
                  useHindi: useHindi,
                ),
                icon: Icons.storefront_outlined,
              ),
            const SizedBox(height: 12),
            Text(
              comparison.estimateNote,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _addToCart(
    BuildContext context,
    List<MatchedLine> lines,
    bool useHindi,
  ) async {
    if (_isAddingToCart) return;
    final quantitiesByProduct = <int, int>{};
    var skippedCount = 0;
    for (final line in lines) {
      final product = line.product;
      final quantity = line.productQuantity;
      if (product == null ||
          !product.isAvailable ||
          quantity == null ||
          !quantity.isFinite ||
          quantity <= 0 ||
          quantity != quantity.roundToDouble()) {
        skippedCount++;
        continue;
      }
      quantitiesByProduct.update(
        product.id,
        (existing) => existing + quantity.toInt(),
        ifAbsent: () => quantity.toInt(),
      );
    }

    if (quantitiesByProduct.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            localizedText(
              'No available whole-unit items can be added. Edit the list or choose another shop.',
              'पूरी मात्रा वाला उपलब्ध सामान नहीं मिला। लिस्ट बदलें या दूसरी दुकान चुनें।',
              useHindi: useHindi,
            ),
          ),
        ),
      );
      return;
    }

    setState(() => _isAddingToCart = true);
    try {
      await ref.read(apiClientProvider).post(
        '/cart/items/batch',
        body: {
          'items': quantitiesByProduct.entries
              .map((entry) => {
                    'product_id': entry.key,
                    'quantity': entry.value,
                  })
              .toList(),
        },
      );
      ref.invalidate(cartProvider);
      if (!context.mounted) return;
      final message = skippedCount == 0
          ? localizedText(
              'List items added to your cart. Review them and continue to checkout.',
              'लिस्ट का सामान कार्ट में जुड़ गया। देखें और ऑर्डर आगे बढ़ाएँ।',
              useHindi: useHindi,
            )
          : localizedText(
              'Available items added. $skippedCount custom, unavailable, or fractional item(s) still need attention.',
              'उपलब्ध सामान जोड़ दिया। $skippedCount कस्टम, अनुपलब्ध या आधी मात्रा वाले सामान पर ध्यान दें।',
              useHindi: useHindi,
            );
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
      context.go('/cart');
    } on ApiException catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            localizedText(
              'Could not add the list. ${error.message}',
              'लिस्ट नहीं जुड़ सकी। ${error.message}',
              useHindi: useHindi,
            ),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _isAddingToCart = false);
    }
  }
}

class _RecommendationCard extends StatelessWidget {
  const _RecommendationCard({
    required this.title,
    required this.subtitle,
    required this.match,
    required this.useHindi,
    required this.icon,
    required this.isAddingToCart,
    required this.onAddToCart,
  });

  final String title;
  final String subtitle;
  final ShopMatch match;
  final bool useHindi;
  final IconData icon;
  final bool isAddingToCart;
  final VoidCallback onAddToCart;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(top: 10),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: colors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
                Text(
                  formatRupees(match.subtotalPaise),
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 12),
            Text(
              match.shop.name,
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            Text(
              '${match.shop.distanceKm.toStringAsFixed(1)} km · ${match.shop.rating.toStringAsFixed(1)} ★',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: match.completenessPercent / 100,
                minHeight: 8,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              '${match.matchedItems}/${match.itemCount} ${localizedText('items available', 'सामान उपलब्ध', useHindi: useHindi)}',
              style: Theme.of(context).textTheme.labelMedium,
            ),
            const Divider(height: 22),
            for (final line in match.lines)
              _MatchedLineRow(line: line, useHindi: useHindi),
            if (match.missingItems.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  '${localizedText('Not available', 'नहीं मिला', useHindi: useHindi)}: ${match.missingItems.join(', ')}',
                  style: TextStyle(color: colors.error),
                ),
              ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: isAddingToCart ? null : onAddToCart,
                icon: isAddingToCart
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.shopping_cart_outlined),
                label: Text(
                  localizedText(
                    'Add available items to cart',
                    'मिले सामान को कार्ट में जोड़ें',
                    useHindi: useHindi,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SplitRecommendationCard extends StatelessWidget {
  const _SplitRecommendationCard({
    required this.result,
    required this.useHindi,
    required this.isAddingToCart,
    required this.onAddToCart,
  });

  final SplitShopMatchResult result;
  final bool useHindi;
  final bool isAddingToCart;
  final VoidCallback onAddToCart;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(top: 10),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.call_split_rounded, color: colors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    localizedText(
                      'Cheapest split',
                      'सबसे सस्ता बँटा ऑर्डर',
                      useHindi: useHindi,
                    ),
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
                Text(
                  formatRupees(result.subtotalPaise),
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
              ],
            ),
            if (result.savedPaiseVsBestSingle != null &&
                result.savedPaiseVsBestSingle! > 0)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  '${localizedText('Save', 'बचत', useHindi: useHindi)} ${formatRupees(result.savedPaiseVsBestSingle!)} ${localizedText('compared with one shop', 'एक दुकान के मुकाबले', useHindi: useHindi)}',
                  style: TextStyle(
                    color: colors.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            const SizedBox(height: 8),
            Text(
              '${result.shops.length} ${localizedText('shops', 'दुकानें', useHindi: useHindi)} · ${result.completenessPercent}% ${localizedText('available', 'उपलब्ध', useHindi: useHindi)}',
            ),
            for (final shop in result.shops) ...[
              const Divider(height: 20),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      shop.shop.name,
                      style: Theme.of(context).textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                  ),
                  Text(formatRupees(shop.subtotalPaise)),
                ],
              ),
              for (final line in shop.lines)
                _MatchedLineRow(line: line, useHindi: useHindi),
            ],
            if (result.missingItems.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  '${localizedText('Still missing', 'अभी भी नहीं मिला', useHindi: useHindi)}: ${result.missingItems.join(', ')}',
                  style: TextStyle(color: colors.error),
                ),
              ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: isAddingToCart ? null : onAddToCart,
                icon: isAddingToCart
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.shopping_cart_outlined),
                label: Text(
                  localizedText(
                    'Add split items to cart',
                    'बँटा सामान कार्ट में जोड़ें',
                    useHindi: useHindi,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MatchedLineRow extends StatelessWidget {
  const _MatchedLineRow({required this.line, required this.useHindi});

  final MatchedLine line;
  final bool useHindi;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        Expanded(
          child: Text(
            line.product?.name ??
                '${line.requestedName} · ${localizedText('not available', 'नहीं मिला', useHindi: useHindi)}',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (line.lineTotalPaise != null)
          Text(formatRupees(line.lineTotalPaise!))
        else
          const Icon(Icons.remove_circle_outline, size: 18),
      ],
    ),
  );
}
