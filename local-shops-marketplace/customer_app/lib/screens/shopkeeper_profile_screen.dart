import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/api_client.dart';
import '../core/models.dart';
import '../core/providers.dart';
import '../core/texts.dart';
import '../widgets/account_actions.dart';
import '../widgets/common.dart';

class ShopkeeperProfileScreen extends ConsumerStatefulWidget {
  const ShopkeeperProfileScreen({super.key});

  @override
  ConsumerState<ShopkeeperProfileScreen> createState() =>
      _ShopkeeperProfileScreenState();
}

class _ShopkeeperProfileScreenState
    extends ConsumerState<ShopkeeperProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _description = TextEditingController();
  final _address = TextEditingController();
  final _opening = TextEditingController();
  final _closing = TextEditingController();
  final _radius = TextEditingController();
  final _gstin = TextEditingController();
  final _pan = TextEditingController();
  final _fssai = TextEditingController();
  final _ifsc = TextEditingController();
  final _accountHolder = TextEditingController();
  final _prep = TextEditingController();
  final _latitude = TextEditingController();
  final _longitude = TextEditingController();
  int? _loadedProfileId;
  bool _isSaving = false;

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _address.dispose();
    _opening.dispose();
    _closing.dispose();
    _radius.dispose();
    _gstin.dispose();
    _pan.dispose();
    _fssai.dispose();
    _ifsc.dispose();
    _accountHolder.dispose();
    _prep.dispose();
    _latitude.dispose();
    _longitude.dispose();
    super.dispose();
  }

  void _fillProfile(ShopProfile profile) {
    if (_loadedProfileId == profile.id) return;
    _loadedProfileId = profile.id;
    _name.text = profile.name;
    _description.text = profile.description;
    _address.text = profile.address;
    _opening.text = profile.openingTime;
    _closing.text = profile.closingTime;
    _radius.text = profile.deliveryRadiusKm.toString();
    _gstin.text = profile.gstin ?? '';
    _prep.text = '${profile.prepMinutes}';
    _latitude.text = profile.latitude?.toString() ?? '';
    _longitude.text = profile.longitude?.toString() ?? '';
    _pan.text = profile.pan ?? '';
    _fssai.text = profile.fssaiLicense ?? '';
    _ifsc.text = profile.bankIfsc ?? '';
    _accountHolder.text = profile.accountHolderName ?? '';
  }

  Future<void> _saveProfile(bool useHindi) async {
    if (!_formKey.currentState!.validate()) return;
    final radius = double.tryParse(_radius.text.trim());
    if (radius == null || !radius.isFinite) return;
    final prep = int.tryParse(_prep.text.trim());
    final latitude = double.tryParse(_latitude.text.trim());
    final longitude = double.tryParse(_longitude.text.trim());
    final hasLocation =
        _latitude.text.trim().isNotEmpty || _longitude.text.trim().isNotEmpty;
    if (prep == null || prep < 5 || prep > 240) {
      showMessage(
        context,
        ref.trNow(
          'Packing time must be 5 to 240 minutes.',
          'पैकिंग का समय 5 से 240 मिनट रखें।',
        ),
      );
      return;
    }
    if (hasLocation &&
        (latitude == null ||
            longitude == null ||
            latitude.abs() > 90 ||
            longitude.abs() > 180)) {
      showMessage(
        context,
        ref.trNow(
          'Check both map numbers, or leave both empty.',
          'नक्शे के दोनों नंबर जाँचें, या दोनों खाली छोड़ें।',
        ),
      );
      return;
    }
    setState(() => _isSaving = true);
    try {
      await ref
          .read(apiClientProvider)
          .patch(
            '/shop/profile',
            body: {
              'name': _name.text.trim(),
              'description': _description.text.trim(),
              'address': _address.text.trim(),
              'opening_time': _opening.text.trim(),
              'closing_time': _closing.text.trim(),
              'delivery_radius_km': radius,
              'prep_minutes': prep,
              'latitude': latitude,
              'longitude': longitude,
              'gstin': _gstin.text.trim().isEmpty ? null : _gstin.text.trim(),
              'pan': _pan.text.trim().isEmpty ? null : _pan.text.trim(),
              'fssai_license': _fssai.text.trim().isEmpty
                  ? null
                  : _fssai.text.trim(),
              'bank_ifsc': _ifsc.text.trim().isEmpty ? null : _ifsc.text.trim(),
              'account_holder_name': _accountHolder.text.trim().isEmpty
                  ? null
                  : _accountHolder.text.trim(),
            },
          );
      ref.invalidate(shopProfileProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              localizedText(
                'Shop profile saved.',
                'दुकान की जानकारी सहेज ली गई।',
                useHindi: useHindi,
              ),
            ),
          ),
        );
      }
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _addStaff(bool useHindi) async {
    final payload = await showDialog<Map<String, String>>(
      context: context,
      builder: (context) => _NewStaffDialog(useHindi: useHindi),
    );
    if (payload == null || !mounted) return;
    try {
      await ref.read(apiClientProvider).post('/shop/staff', body: payload);
      ref.invalidate(shopStaffProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              localizedText(
                'Team member added.',
                'टीम सदस्य जुड़ गया।',
                useHindi: useHindi,
              ),
            ),
          ),
        );
      }
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    }
  }

  Future<void> _removeStaff(ShopStaffMember staff, bool useHindi) async {
    try {
      await ref.read(apiClientProvider).delete('/shop/staff/${staff.id}');
      ref.invalidate(shopStaffProvider);
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final useHindi = ref.watch(preferencesProvider).useHindi;
    final profile = ref.watch(shopProfileProvider);
    final staff = ref.watch(shopStaffProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          localizedText('Shop profile', 'दुकान की जानकारी', useHindi: useHindi),
        ),
        actions: const [AccountActions()],
      ),
      body: profile.when(
        loading: () => const LoadingPanel(),
        error: (error, stack) => ErrorPanel(
          message: '$error',
          onRetry: () => ref.invalidate(shopProfileProvider),
        ),
        data: (value) {
          _fillProfile(value);
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 26,
                        child: Icon(
                          value.isApproved
                              ? Icons.storefront_rounded
                              : Icons.hourglass_top_rounded,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              value.name,
                              style: Theme.of(context).textTheme.titleLarge
                                  ?.copyWith(fontWeight: FontWeight.w800),
                            ),
                            Text(
                              value.isApproved
                                  ? localizedText(
                                      'Shop approved',
                                      'दुकान मंज़ूर है',
                                      useHindi: useHindi,
                                    )
                                  : localizedText(
                                      'Waiting for admin approval',
                                      'एडमिन की मंज़ूरी बाकी',
                                      useHindi: useHindi,
                                    ),
                            ),
                          ],
                        ),
                      ),
                      if (value.isSample) const SampleBadge(),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          localizedText(
                            'Store details',
                            'दुकान की जानकारी',
                            useHindi: useHindi,
                          ),
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 12),
                        _profileField(
                          _name,
                          localizedText(
                            'Shop name',
                            'दुकान का नाम',
                            useHindi: useHindi,
                          ),
                          required: true,
                        ),
                        _profileField(
                          _description,
                          localizedText(
                            'Description',
                            'जानकारी',
                            useHindi: useHindi,
                          ),
                          maxLines: 2,
                        ),
                        _profileField(
                          _address,
                          localizedText('Address', 'पता', useHindi: useHindi),
                          required: true,
                        ),
                        Row(
                          children: [
                            Expanded(
                              child: _profileField(
                                _opening,
                                localizedText(
                                  'Opens (HH:MM)',
                                  'खुलने का समय',
                                  useHindi: useHindi,
                                ),
                                required: true,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: _profileField(
                                _closing,
                                localizedText(
                                  'Closes (HH:MM)',
                                  'बंद होने का समय',
                                  useHindi: useHindi,
                                ),
                                required: true,
                              ),
                            ),
                          ],
                        ),
                        _profileField(
                          _radius,
                          localizedText(
                            'Delivery radius (km)',
                            'डिलीवरी दूरी (km)',
                            useHindi: useHindi,
                          ),
                          required: true,
                          number: true,
                        ),
                        _profileField(
                          _prep,
                          localizedText(
                            'Usual packing time (minutes)',
                            'पैक करने में लगने वाला समय (मिनट)',
                            useHindi: useHindi,
                          ),
                          required: true,
                          number: true,
                        ),
                        Text(
                          localizedText(
                            'Map location for rider times. In Google Maps, press and hold on your shop to see these numbers.',
                            'राइडर के समय के लिए नक्शे की जगह। Google Maps में अपनी दुकान पर दबाकर रखें, ये नंबर दिखेंगे।',
                            useHindi: useHindi,
                          ),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: _profileField(_latitude, 'Latitude'),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: _profileField(_longitude, 'Longitude'),
                            ),
                          ],
                        ),
                        const Divider(height: 28),
                        Text(
                          localizedText(
                            'Business documents',
                            'व्यापार के दस्तावेज़',
                            useHindi: useHindi,
                          ),
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 8),
                        _profileField(
                          _gstin,
                          'GSTIN',
                          capitalization: TextCapitalization.characters,
                        ),
                        _profileField(
                          _pan,
                          'PAN',
                          capitalization: TextCapitalization.characters,
                        ),
                        _profileField(
                          _fssai,
                          'FSSAI license',
                          capitalization: TextCapitalization.characters,
                        ),
                        _profileField(
                          _accountHolder,
                          localizedText(
                            'Bank account holder name',
                            'बैंक खाते का नाम',
                            useHindi: useHindi,
                          ),
                        ),
                        _profileField(
                          _ifsc,
                          'Bank IFSC',
                          capitalization: TextCapitalization.characters,
                        ),
                        Text(
                          localizedText(
                            'Demo security: this screen does not collect a bank account number. Payout setup needs a secure payment provider.',
                            'डेमो सुरक्षा: यहाँ बैंक खाता नंबर नहीं माँगा जाता। भुगतान के लिए सुरक्षित पेमेंट सेवा जोड़नी होगी।',
                            useHindi: useHindi,
                          ),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        const SizedBox(height: 14),
                        FilledButton(
                          onPressed: _isSaving
                              ? null
                              : () => _saveProfile(useHindi),
                          child: _isSaving
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : Text(
                                  localizedText(
                                    'Save shop details',
                                    'जानकारी सहेजें',
                                    useHindi: useHindi,
                                  ),
                                ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      localizedText(
                        'Shop team',
                        'दुकान की टीम',
                        useHindi: useHindi,
                      ),
                      style: Theme.of(context).textTheme.titleLarge
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                  ),
                  IconButton.filledTonal(
                    tooltip: localizedText(
                      'Add team member',
                      'टीम सदस्य जोड़ें',
                      useHindi: useHindi,
                    ),
                    onPressed: () => _addStaff(useHindi),
                    icon: const Icon(Icons.person_add_alt_1),
                  ),
                ],
              ),
              staff.when(
                loading: () => const LoadingPanel(),
                error: (error, stack) => ErrorPanel(
                  message: '$error',
                  onRetry: () => ref.invalidate(shopStaffProvider),
                ),
                data: (members) => members.isEmpty
                    ? Text(
                        localizedText(
                          'No staff have been added.',
                          'अभी कोई टीम सदस्य नहीं जोड़ा।',
                          useHindi: useHindi,
                        ),
                      )
                    : Column(
                        children: [
                          for (final member in members)
                            Card(
                              margin: const EdgeInsets.only(bottom: 8),
                              child: ListTile(
                                leading: const CircleAvatar(
                                  child: Icon(Icons.person_outline),
                                ),
                                title: Text(member.fullName),
                                subtitle: Text(
                                  '${member.designation} · ${member.phone}',
                                ),
                                trailing: IconButton(
                                  tooltip: localizedText(
                                    'Remove access',
                                    'पहुँच हटाएँ',
                                    useHindi: useHindi,
                                  ),
                                  onPressed: () =>
                                      _removeStaff(member, useHindi),
                                  icon: const Icon(Icons.remove_circle_outline),
                                ),
                              ),
                            ),
                        ],
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _profileField(
    TextEditingController controller,
    String label, {
    bool required = false,
    bool number = false,
    int maxLines = 1,
    TextCapitalization capitalization = TextCapitalization.none,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: TextFormField(
      controller: controller,
      textCapitalization: capitalization,
      keyboardType: number
          ? const TextInputType.numberWithOptions(decimal: true)
          : TextInputType.text,
      maxLines: maxLines,
      decoration: InputDecoration(labelText: label),
      validator: (value) {
        final text = value?.trim() ?? '';
        if (required && text.isEmpty) {
          return localizedText(
            'This field is needed.',
            'यह जानकारी ज़रूरी है।',
            useHindi: ref.read(preferencesProvider).useHindi,
          );
        }
        if (number &&
            text.isNotEmpty &&
            (double.tryParse(text) == null ||
                !double.parse(text).isFinite ||
                double.parse(text) <= 0)) {
          return localizedText(
            'Enter a positive number.',
            'शून्य से बड़ा नंबर लिखें।',
            useHindi: ref.read(preferencesProvider).useHindi,
          );
        }
        return null;
      },
    ),
  );
}

class _NewStaffDialog extends StatefulWidget {
  const _NewStaffDialog({required this.useHindi});

  final bool useHindi;

  @override
  State<_NewStaffDialog> createState() => _NewStaffDialogState();
}

class _NewStaffDialogState extends State<_NewStaffDialog> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _designation = TextEditingController(text: 'Staff');

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _designation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final useHindi = widget.useHindi;
    return AlertDialog(
      title: Text(
        localizedText(
          'Add team member',
          'टीम सदस्य जोड़ें',
          useHindi: useHindi,
        ),
      ),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _name,
              decoration: InputDecoration(
                labelText: localizedText(
                  'Full name',
                  'पूरा नाम',
                  useHindi: useHindi,
                ),
              ),
              validator: _requiredValidator(useHindi),
            ),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(
                labelText: localizedText(
                  'Mobile number',
                  'मोबाइल नंबर',
                  useHindi: useHindi,
                ),
                helperText: localizedText(
                  'Use +91 followed by 10 digits.',
                  '+91 के बाद 10 अंक लिखें।',
                  useHindi: useHindi,
                ),
              ),
              validator: (value) {
                final digits = (value ?? '').replaceAll(RegExp(r'\D'), '');
                return digits.length >= 10 && digits.length <= 15
                    ? null
                    : localizedText(
                        'Enter a valid phone number.',
                        'सही मोबाइल नंबर लिखें।',
                        useHindi: useHindi,
                      );
              },
            ),
            TextFormField(
              controller: _designation,
              decoration: InputDecoration(
                labelText: localizedText(
                  'Job title',
                  'काम की भूमिका',
                  useHindi: useHindi,
                ),
              ),
              validator: _requiredValidator(useHindi),
            ),
          ],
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
              'phone': _phone.text.trim(),
              'full_name': _name.text.trim(),
              'designation': _designation.text.trim(),
            });
          },
          child: Text(localizedText('Add', 'जोड़ें', useHindi: useHindi)),
        ),
      ],
    );
  }

  String? Function(String?) _requiredValidator(bool useHindi) =>
      (value) => value?.trim().isNotEmpty == true
      ? null
      : localizedText(
          'This field is needed.',
          'यह जानकारी ज़रूरी है।',
          useHindi: useHindi,
        );
}
