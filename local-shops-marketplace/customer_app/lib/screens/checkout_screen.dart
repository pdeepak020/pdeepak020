import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/api_client.dart';
import '../core/models.dart';
import '../core/providers.dart';
import '../core/texts.dart';
import '../widgets/common.dart';

class CheckoutScreen extends ConsumerStatefulWidget {
  const CheckoutScreen({super.key});

  @override
  ConsumerState<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends ConsumerState<CheckoutScreen> {
  final _couponController = TextEditingController();
  int? _addressId;
  String _deliverySlot = 'asap';
  String _paymentMethod = 'cod';
  int _couponDiscountPaise = 0;
  bool _isBusy = false;
  bool _couponChecked = false;

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(() async {
      try {
        final addresses = await ref.read(addressesProvider.future);
        if (!mounted || addresses.isEmpty) return;
        setState(() {
          _addressId = addresses
              .firstWhere(
                (address) => address.isDefault,
                orElse: () => addresses.first,
              )
              .id;
        });
      } on ApiException {
        // The provider exposes the load error and retry action in the screen.
      }
    });
  }

  @override
  void dispose() {
    _couponController.dispose();
    super.dispose();
  }

  Future<void> _addAddress(List<DeliveryAddress> existing) async {
    final values = await showDialog<Map<String, String>>(
      context: context,
      builder: (context) =>
          _AddressEntryDialog(useHindi: ref.read(preferencesProvider).useHindi),
    );
    if (values == null) return;
    setState(() => _isBusy = true);
    try {
      final response =
          await ref
                  .read(apiClientProvider)
                  .post(
                    '/addresses',
                    body: {
                      'label': values['label'],
                      'line': values['line'],
                      'area': values['area'],
                      'is_default': existing.isEmpty,
                    },
                  )
              as Map<String, dynamic>;
      final address = DeliveryAddress.fromJson(response);
      ref.invalidate(addressesProvider);
      if (mounted) setState(() => _addressId = address.id);
    } on ApiException catch (error) {
      if (mounted) _showMessage(error.message);
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _checkCoupon(int subtotalPaise) async {
    final code = _couponController.text.trim();
    if (code.isEmpty) {
      _showMessage(
        localizedText(
          'Enter a coupon code first.',
          'पहले कूपन कोड लिखें।',
          useHindi: ref.read(preferencesProvider).useHindi,
        ),
      );
      return;
    }
    setState(() => _isBusy = true);
    try {
      final response =
          await ref
                  .read(apiClientProvider)
                  .post(
                    '/coupons/quote',
                    body: {'code': code, 'subtotal_paise': subtotalPaise},
                  )
              as Map<String, dynamic>;
      if (!mounted) return;
      setState(() {
        _couponDiscountPaise = response['discount_paise'] as int;
        _couponChecked = true;
      });
      _showMessage(response['message'] as String);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _couponDiscountPaise = 0;
        _couponChecked = false;
      });
      _showMessage(error.message);
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _placeOrder() async {
    final addressId = _addressId;
    if (addressId == null) {
      _showMessage(
        localizedText(
          'Choose or add a delivery address.',
          'डिलीवरी का पता चुनें या जोड़ें।',
          useHindi: ref.read(preferencesProvider).useHindi,
        ),
      );
      return;
    }
    setState(() => _isBusy = true);
    try {
      final response =
          await ref
                  .read(apiClientProvider)
                  .post(
                    '/checkouts',
                    body: {
                      'address_id': addressId,
                      'delivery_slot': _deliverySlot,
                      'payment_method': _paymentMethod,
                      if (_couponChecked &&
                          _couponController.text.trim().isNotEmpty)
                        'coupon_code': _couponController.text.trim(),
                    },
                  )
              as Map<String, dynamic>;
      final checkout = CheckoutRecord.fromJson(response);
      ref.invalidate(cartProvider);
      ref.invalidate(checkoutsProvider);
      ref.invalidate(notificationsProvider);
      if (mounted) context.go('/orders/${checkout.id}');
    } on ApiException catch (error) {
      if (mounted) _showMessage(error.message);
      ref.invalidate(cartProvider);
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final useHindi = ref.watch(preferencesProvider).useHindi;
    final addresses = ref.watch(addressesProvider);
    final cart = ref.watch(cartProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          localizedText('Checkout', 'ऑर्डर करें', useHindi: useHindi),
        ),
      ),
      body: cart.when(
        loading: () => const LoadingPanel(),
        error: (error, stack) => ErrorPanel(
          message: '$error',
          onRetry: () => ref.invalidate(cartProvider),
        ),
        data: (shoppingCart) {
          if (shoppingCart.items.isEmpty) {
            return EmptyPanel(
              title: localizedText(
                'Your cart is empty',
                'आपका कार्ट खाली है',
                useHindi: useHindi,
              ),
              message: localizedText(
                'Add items before placing an order.',
                'ऑर्डर करने से पहले सामान जोड़ें।',
                useHindi: useHindi,
              ),
              icon: Icons.shopping_bag_outlined,
            );
          }
          final shopCount = shoppingCart.items
              .map((item) => item.shopId)
              .toSet()
              .length;
          const customerFeePerShopPaise = 1000;
          const shopSharePerShopPaise = 500;
          final deliveryFee = shopCount * customerFeePerShopPaise;
          final totalPaise =
              shoppingCart.subtotalPaise - _couponDiscountPaise + deliveryFee;
          final hasUnavailableItems = shoppingCart.items.any(
            (item) => !item.isAvailable,
          );
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
            children: [
              _SectionCard(
                title: localizedText(
                  'Deliver to',
                  'डिलीवरी का पता',
                  useHindi: useHindi,
                ),
                icon: Icons.location_on_outlined,
                child: addresses.when(
                  loading: () => const LinearProgressIndicator(),
                  error: (error, stack) => ErrorPanel(
                    message: '$error',
                    onRetry: () => ref.invalidate(addressesProvider),
                  ),
                  data: (items) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (items.isEmpty)
                        Text(
                          localizedText(
                            'Add an address to continue.',
                            'आगे बढ़ने के लिए पता जोड़ें।',
                            useHindi: useHindi,
                          ),
                        )
                      else
                        DropdownButtonFormField<int>(
                          initialValue:
                              items.any((address) => address.id == _addressId)
                              ? _addressId
                              : items.first.id,
                          decoration: InputDecoration(
                            labelText: localizedText(
                              'Saved address',
                              'सहेजा पता',
                              useHindi: useHindi,
                            ),
                            border: const OutlineInputBorder(),
                          ),
                          isExpanded: true,
                          items: items
                              .map(
                                (address) => DropdownMenuItem<int>(
                                  value: address.id,
                                  child: Text(
                                    '${address.label} · ${address.line}',
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: (id) => setState(() => _addressId = id),
                        ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: _isBusy ? null : () => _addAddress(items),
                        icon: const Icon(Icons.add_location_alt_outlined),
                        label: Text(
                          localizedText(
                            'Add address',
                            'पता जोड़ें',
                            useHindi: useHindi,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              _SectionCard(
                title: localizedText(
                  'Delivery time',
                  'डिलीवरी का समय',
                  useHindi: useHindi,
                ),
                icon: Icons.schedule_rounded,
                child: DropdownButtonFormField<String>(
                  initialValue: _deliverySlot,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: localizedText(
                      'Choose a time',
                      'समय चुनें',
                      useHindi: useHindi,
                    ),
                    border: const OutlineInputBorder(),
                  ),
                  items: [
                    DropdownMenuItem(
                      value: 'asap',
                      child: Text(
                        localizedText(
                          'As soon as shops confirm',
                          'दुकान की पुष्टि के बाद',
                          useHindi: useHindi,
                        ),
                      ),
                    ),
                    const DropdownMenuItem(
                      value: '10:00-12:00',
                      child: Text('10:00–12:00'),
                    ),
                    const DropdownMenuItem(
                      value: '12:00-14:00',
                      child: Text('12:00–14:00'),
                    ),
                    const DropdownMenuItem(
                      value: '16:00-18:00',
                      child: Text('16:00–18:00'),
                    ),
                    const DropdownMenuItem(
                      value: '18:00-20:00',
                      child: Text('18:00–20:00'),
                    ),
                  ],
                  onChanged: (value) {
                    if (value != null) setState(() => _deliverySlot = value);
                  },
                ),
              ),
              const SizedBox(height: 12),
              _SectionCard(
                title: localizedText(
                  'How would you like to pay?',
                  'भुगतान कैसे करेंगे?',
                  useHindi: useHindi,
                ),
                icon: Icons.payments_outlined,
                child: Column(
                  children: [
                    RadioGroup<String>(
                      groupValue: _paymentMethod,
                      onChanged: (value) {
                        if (value != null) {
                          setState(() => _paymentMethod = value);
                        }
                      },
                      child: Column(
                        children: [
                          _PaymentChoice(
                            value: 'cod',
                            title: localizedText(
                              'Cash on delivery',
                              'डिलीवरी पर नकद',
                              useHindi: useHindi,
                            ),
                            icon: Icons.money_rounded,
                          ),
                          _PaymentChoice(
                            value: 'upi',
                            title: 'UPI',
                            icon: Icons.account_balance_wallet_outlined,
                          ),
                          _PaymentChoice(
                            value: 'card',
                            title: localizedText(
                              'Card',
                              'कार्ड',
                              useHindi: useHindi,
                            ),
                            icon: Icons.credit_card_outlined,
                          ),
                        ],
                      ),
                    ),
                    if (_paymentMethod != 'cod')
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          localizedText(
                            'Development mode: no real payment is charged. Payment is available only after every shop confirms.',
                            'डेवलपमेंट मोड: असली भुगतान नहीं होगा। सभी दुकानों की पुष्टि के बाद ही भुगतान दर्ज होगा।',
                            useHindi: useHindi,
                          ),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              _SectionCard(
                title: localizedText(
                  'Coupon code',
                  'कूपन कोड',
                  useHindi: useHindi,
                ),
                icon: Icons.local_activity_outlined,
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _couponController,
                        textCapitalization: TextCapitalization.characters,
                        textInputAction: TextInputAction.done,
                        onChanged: (_) => setState(() {
                          _couponChecked = false;
                          _couponDiscountPaise = 0;
                        }),
                        decoration: const InputDecoration(
                          hintText: 'DELTA10',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: _isBusy
                          ? null
                          : () => _checkCoupon(shoppingCart.subtotalPaise),
                      child: Text(
                        localizedText('Apply', 'लगाएँ', useHindi: useHindi),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              _SectionCard(
                title: localizedText(
                  'Bill details',
                  'बिल का हिसाब',
                  useHindi: useHindi,
                ),
                icon: Icons.receipt_long_outlined,
                child: Column(
                  children: [
                    _BillRow(
                      label: localizedText(
                        'Items',
                        'सामान',
                        useHindi: useHindi,
                      ),
                      value: formatRupees(shoppingCart.subtotalPaise),
                    ),
                    if (_couponDiscountPaise > 0)
                      _BillRow(
                        label: localizedText(
                          'Coupon savings',
                          'कूपन की बचत',
                          useHindi: useHindi,
                        ),
                        value: '-${formatRupees(_couponDiscountPaise)}',
                      ),
                    _BillRow(
                      label: localizedText(
                        'Delivery',
                        'डिलीवरी',
                        useHindi: useHindi,
                      ),
                      value: formatRupees(deliveryFee),
                    ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text(
                          localizedText(
                            '₹10 customer fee per shop · shops contribute ₹5 each',
                            'हर दुकान पर ग्राहक शुल्क ₹10 · दुकान का हिस्सा ₹5',
                            useHindi: useHindi,
                          ),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    ),
                    _BillRow(
                      label: localizedText(
                        'Shop contribution',
                        'दुकान का हिस्सा',
                        useHindi: useHindi,
                      ),
                      value: formatRupees(shopCount * shopSharePerShopPaise),
                    ),
                    const Divider(height: 20),
                    _BillRow(
                      label: localizedText('Total', 'कुल', useHindi: useHindi),
                      value: formatRupees(totalPaise),
                      emphasize: true,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              if (hasUnavailableItems)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    localizedText(
                      'Some items have changed stock. Update your cart before checkout.',
                      'कुछ सामान का स्टॉक बदल गया है। ऑर्डर से पहले कार्ट सुधारें।',
                      useHindi: useHindi,
                    ),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              FilledButton.icon(
                onPressed: _isBusy || hasUnavailableItems || _addressId == null
                    ? null
                    : _placeOrder,
                icon: _isBusy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.send_rounded),
                label: Text(
                  localizedText(
                    'Send order request',
                    'ऑर्डर अनुरोध भेजें',
                    useHindi: useHindi,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                localizedText(
                  'Shops confirm stock before online payment. Your cart is rechecked at checkout.',
                  'ऑनलाइन भुगतान से पहले दुकानें स्टॉक की पुष्टि करेंगी। ऑर्डर करते समय कार्ट दोबारा जाँचा जाएगा।',
                  useHindi: useHindi,
                ),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          );
        },
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.icon,
    required this.child,
  });

  final String title;
  final IconData icon;
  final Widget child;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, color: Theme.of(context).colorScheme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    ),
  );
}

class _PaymentChoice extends StatelessWidget {
  const _PaymentChoice({
    required this.value,
    required this.title,
    required this.icon,
  });

  final String value;
  final String title;
  final IconData icon;

  @override
  Widget build(BuildContext context) => RadioListTile<String>(
    contentPadding: EdgeInsets.zero,
    value: value,
    title: Text(title),
    secondary: Icon(icon),
  );
}

class _BillRow extends StatelessWidget {
  const _BillRow({
    required this.label,
    required this.value,
    this.emphasize = false,
  });

  final String label;
  final String value;
  final bool emphasize;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: emphasize
                ? Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w800)
                : null,
          ),
        ),
        Text(
          value,
          style: emphasize
              ? Theme.of(context).textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w900)
              : null,
        ),
      ],
    ),
  );
}

class _AddressEntryDialog extends StatefulWidget {
  const _AddressEntryDialog({required this.useHindi});

  final bool useHindi;

  @override
  State<_AddressEntryDialog> createState() => _AddressEntryDialogState();
}

class _AddressEntryDialogState extends State<_AddressEntryDialog> {
  final _label = TextEditingController(text: 'Home');
  final _line = TextEditingController();
  final _area = TextEditingController(text: 'Delta 1, Greater Noida');

  @override
  void dispose() {
    _label.dispose();
    _line.dispose();
    _area.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      localizedText(
        'Add delivery address',
        'डिलीवरी का पता जोड़ें',
        useHindi: widget.useHindi,
      ),
    ),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _label,
            decoration: InputDecoration(
              labelText: localizedText(
                'Label (Home, Work)',
                'नाम (घर, काम)',
                useHindi: widget.useHindi,
              ),
            ),
            textCapitalization: TextCapitalization.words,
          ),
          TextField(
            controller: _line,
            decoration: InputDecoration(
              labelText: localizedText(
                'House, street or landmark',
                'मकान, सड़क या पहचान की जगह',
                useHindi: widget.useHindi,
              ),
            ),
            textCapitalization: TextCapitalization.sentences,
            maxLength: 240,
          ),
          TextField(
            controller: _area,
            decoration: InputDecoration(
              labelText: localizedText(
                'Area',
                'इलाका',
                useHindi: widget.useHindi,
              ),
            ),
            textCapitalization: TextCapitalization.words,
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(
          localizedText('Not now', 'अभी नहीं', useHindi: widget.useHindi),
        ),
      ),
      FilledButton(
        onPressed: () {
          if (_label.text.trim().isEmpty ||
              _line.text.trim().length < 4 ||
              _area.text.trim().length < 2) {
            return;
          }
          Navigator.pop(context, {
            'label': _label.text.trim(),
            'line': _line.text.trim(),
            'area': _area.text.trim(),
          });
        },
        child: Text(
          localizedText(
            'Save address',
            'पता सहेजें',
            useHindi: widget.useHindi,
          ),
        ),
      ),
    ],
  );
}
