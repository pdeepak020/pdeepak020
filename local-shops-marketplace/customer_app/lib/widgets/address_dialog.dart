import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/models.dart';
import '../core/providers.dart';

/// Returns label, line and area, or null when closed.
class AddressDialog extends ConsumerStatefulWidget {
  const AddressDialog({this.existing, super.key});

  final DeliveryAddress? existing;

  @override
  ConsumerState<AddressDialog> createState() => _AddressDialogState();
}

class _AddressDialogState extends ConsumerState<AddressDialog> {
  final _form = GlobalKey<FormState>();
  late final _label = TextEditingController(
    text: widget.existing?.label ?? ref.trNow('Home', 'घर'),
  );
  late final _line = TextEditingController(text: widget.existing?.line ?? '');
  late final _area = TextEditingController(
    text: widget.existing?.area ?? defaultLocation,
  );

  @override
  void dispose() {
    _label.dispose();
    _line.dispose();
    _area.dispose();
    super.dispose();
  }

  Widget _field(
    TextEditingController controller,
    String label,
    int minimum,
    int maximum,
  ) => TextFormField(
    controller: controller,
    maxLength: maximum,
    textCapitalization: TextCapitalization.words,
    decoration: InputDecoration(labelText: label),
    validator: (value) => (value ?? '').trim().length < minimum
        ? ref.trNow('Please fill this in.', 'यह जानकारी लिखें।')
        : null,
  );

  @override
  Widget build(BuildContext context) {
    final tr = ref.tr;
    return AlertDialog(
      title: Text(
        widget.existing == null
            ? tr('Add delivery address', 'डिलीवरी का पता जोड़ें')
            : tr('Change address', 'पता बदलें'),
      ),
      content: SingleChildScrollView(
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _field(_label, tr('Label (Home, Work)', 'नाम (घर, काम)'), 1, 40),
              _field(
                _line,
                tr('House, street or landmark', 'मकान, सड़क या पहचान की जगह'),
                4,
                240,
              ),
              _field(_area, tr('Location (area)', 'लोकेशन (इलाका)'), 2, 120),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(tr('Not now', 'अभी नहीं')),
        ),
        FilledButton(
          onPressed: () {
            if (!_form.currentState!.validate()) return;
            Navigator.pop(context, {
              'label': _label.text.trim(),
              'line': _line.text.trim(),
              'area': _area.text.trim(),
            });
          },
          child: Text(tr('Save address', 'पता सहेजें')),
        ),
      ],
    );
  }
}
