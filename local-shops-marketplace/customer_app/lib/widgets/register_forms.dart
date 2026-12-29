import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/providers.dart';
import '../core/texts.dart';
import 'common.dart';

const _categories = [
  'kirana',
  'hardware',
  'pooja',
  'wholesale',
  'nursery',
  'medical',
  'stationery_electrical',
  'bakery',
];

/// Shops that sell food need an FSSAI number.
const _foodCategories = {'kirana', 'wholesale', 'bakery'};

final _gstinFormat = RegExp(
  r'^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z][1-9A-Z]Z[0-9A-Z]$',
);
final _panFormat = RegExp(r'^[A-Z]{5}[0-9]{4}[A-Z]$');

class _UpperCase extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) => newValue.copyWith(text: newValue.text.toUpperCase());
}

/// The details needed to open a shop. [onSubmit] sends them to the server.
class ShopRegistrationForm extends ConsumerStatefulWidget {
  const ShopRegistrationForm({
    required this.onSubmit,
    this.ownerName = '',
    super.key,
  });

  final Future<void> Function(Map<String, Object?> details) onSubmit;
  final String ownerName;

  @override
  ConsumerState<ShopRegistrationForm> createState() =>
      _ShopRegistrationFormState();
}

class _ShopRegistrationFormState extends ConsumerState<ShopRegistrationForm> {
  final _form = GlobalKey<FormState>();
  late final _owner = TextEditingController(text: widget.ownerName);
  final _name = TextEditingController();
  final _address = TextEditingController();
  final _gstin = TextEditingController();
  final _pan = TextEditingController();
  final _fssai = TextEditingController();
  String _category = _categories.first;
  String _opens = '09:00';
  String _closes = '21:00';
  bool _hasGst = true;
  bool _isBusy = false;

  @override
  void dispose() {
    for (final field in [_owner, _name, _address, _gstin, _pan, _fssai]) {
      field.dispose();
    }
    super.dispose();
  }

  bool get _sellsFood => _foodCategories.contains(_category);

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _isBusy = true);
    await widget.onSubmit({
      'owner_name': _owner.text.trim(),
      'name': _name.text.trim(),
      'category': _category,
      'address': _address.text.trim(),
      'opening_time': _opens,
      'closing_time': _closes,
      if (_hasGst) 'gstin': _gstin.text.trim() else 'pan': _pan.text.trim(),
      if (_sellsFood && _fssai.text.isNotEmpty) 'fssai_license': _fssai.text,
    });
    if (mounted) setState(() => _isBusy = false);
  }

  Future<void> _pickTime(String current, ValueChanged<String> onPicked) async {
    final [hour, minute] = current.split(':').map(int.parse).toList();
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: hour, minute: minute),
    );
    if (picked == null || !mounted) return;
    setState(
      () => onPicked(
        '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tr = ref.tr;
    final useHindi = ref.watch(preferencesProvider).useHindi;
    Widget field(
      TextEditingController controller,
      String label, {
      required String? Function(String value) check,
      int maximum = 140,
      String? help,
      bool isCode = false,
      bool isNumber = false,
    }) => Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: TextFormField(
        controller: controller,
        maxLength: maximum,
        keyboardType: isNumber ? TextInputType.number : null,
        textCapitalization: isCode
            ? TextCapitalization.characters
            : TextCapitalization.words,
        inputFormatters: [
          if (isCode) _UpperCase(),
          if (isNumber) FilteringTextInputFormatter.digitsOnly,
        ],
        decoration: InputDecoration(
          labelText: label,
          helperText: help,
          helperMaxLines: 3,
          errorMaxLines: 3,
          counterText: '',
        ),
        validator: (value) => check((value ?? '').trim()),
      ),
    );
    String? Function(String) atLeast(int length) =>
        (value) => value.length < length
        ? tr('Please fill this in.', 'इसे भरें।')
        : null;
    Widget time(String label, String value, ValueChanged<String> onPicked) =>
        Expanded(
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(68),
            ),
            onPressed: () => _pickTime(value, onPicked),
            child: FittedBox(
              child: Text(
                '$label\n${friendlyTime(value)}',
                textAlign: TextAlign.center,
              ),
            ),
          ),
        );
    return Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          field(_owner, tr('Your name', 'आपका नाम'), check: atLeast(2)),
          field(_name, tr('Shop name', 'दुकान का नाम'), check: atLeast(2)),
          DropdownButtonFormField<String>(
            initialValue: _category,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: tr('Shop type', 'दुकान का प्रकार'),
            ),
            items: [
              for (final category in _categories)
                DropdownMenuItem(
                  value: category,
                  child: Text(categoryLabelFor(category, useHindi: useHindi)),
                ),
            ],
            onChanged: (value) =>
                setState(() => _category = value ?? _category),
          ),
          const SizedBox(height: 14),
          field(
            _address,
            tr('Shop address', 'दुकान का पता'),
            maximum: 240,
            check: atLeast(4),
          ),
          Row(
            children: [
              time(tr('Opens', 'खुलती है'), _opens, (value) => _opens = value),
              const SizedBox(width: 10),
              time(
                tr('Closes', 'बंद होती है'),
                _closes,
                (value) => _closes = value,
              ),
            ],
          ),
          const SizedBox(height: 6),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              tr('I have a GST number', 'मेरे पास GST नंबर है'),
              style: Theme.of(context).textTheme.titleSmall,
            ),
            value: _hasGst,
            onChanged: (value) => setState(() => _hasGst = value),
          ),
          if (_hasGst)
            field(
              _gstin,
              tr('GST number', 'GST नंबर'),
              maximum: 15,
              isCode: true,
              help: tr(
                '15 letters and numbers, on your GST certificate',
                '15 अक्षर और अंक, GST सर्टिफ़िकेट पर लिखा है',
              ),
              check: (value) => _gstinFormat.hasMatch(value)
                  ? null
                  : tr(
                      'Check the GST number. Example: 09ABCDE1234F1Z5',
                      'GST नंबर जाँचें। जैसे: 09ABCDE1234F1Z5',
                    ),
            )
          else
            field(
              _pan,
              tr('PAN number', 'PAN नंबर'),
              maximum: 10,
              isCode: true,
              help: tr(
                'Needed when you have no GST number',
                'GST नंबर न हो तो PAN ज़रूरी है',
              ),
              check: (value) => _panFormat.hasMatch(value)
                  ? null
                  : tr(
                      'Check the PAN. Example: ABCDE1234F',
                      'PAN जाँचें। जैसे: ABCDE1234F',
                    ),
            ),
          if (_sellsFood)
            field(
              _fssai,
              tr('FSSAI number (optional)', 'FSSAI नंबर (ज़रूरी नहीं)'),
              maximum: 14,
              isNumber: true,
              help: tr(
                '14 digits, for food shops. You can add it later.',
                '14 अंक, खाने के सामान की दुकान के लिए। बाद में भी जोड़ सकते हैं।',
              ),
              check: (value) => value.isEmpty || value.length == 14
                  ? null
                  : tr('This has 14 digits.', 'इसमें 14 अंक होते हैं।'),
            ),
          const SizedBox(height: 4),
          FilledButton(
            onPressed: _isBusy ? null : _submit,
            child: _isBusy
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(tr('Register my shop', 'मेरी दुकान जोड़ें')),
          ),
          const SizedBox(height: 10),
          Text(
            tr(
              'An admin checks your details. Then customers can see your shop.',
              'एडमिन जानकारी जाँचेगा। फिर ग्राहकों को दुकान दिखेगी।',
            ),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

/// The rider ID an admin gave to this phone number.
class RiderRegistrationForm extends ConsumerStatefulWidget {
  const RiderRegistrationForm({required this.onSubmit, super.key});

  final Future<void> Function(Map<String, Object?> details) onSubmit;

  @override
  ConsumerState<RiderRegistrationForm> createState() =>
      _RiderRegistrationFormState();
}

class _RiderRegistrationFormState extends ConsumerState<RiderRegistrationForm> {
  final _code = TextEditingController();
  String? _error;
  bool _isBusy = false;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final code = _code.text.trim();
    if (code.length < 4) {
      setState(
        () =>
            _error = ref.trNow('Enter your rider ID.', 'अपनी राइडर ID लिखें।'),
      );
      return;
    }
    setState(() {
      _error = null;
      _isBusy = true;
    });
    await widget.onSubmit({'rider_id': code});
    if (mounted) setState(() => _isBusy = false);
  }

  @override
  Widget build(BuildContext context) {
    final tr = ref.tr;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _code,
          maxLength: 16,
          textCapitalization: TextCapitalization.characters,
          inputFormatters: [_UpperCase()],
          onSubmitted: (_) => _submit(),
          decoration: InputDecoration(
            labelText: tr('Rider ID', 'राइडर ID'),
            hintText: 'RD-7K4M2P',
            helperText: tr(
              'The admin gives you this ID for your phone number.',
              'यह ID एडमिन आपके फ़ोन नंबर के लिए देता है।',
            ),
            helperMaxLines: 3,
            errorText: _error,
            prefixIcon: const Icon(Icons.badge_outlined),
            counterText: '',
          ),
        ),
        const SizedBox(height: 14),
        FilledButton(
          onPressed: _isBusy ? null : _submit,
          child: _isBusy
              ? const SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(tr('Register as rider', 'राइडर के रूप में जुड़ो')),
        ),
      ],
    );
  }
}
