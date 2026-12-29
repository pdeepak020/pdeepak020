import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/models.dart';
import '../core/providers.dart';
import '../core/service_models.dart';
import '../core/texts.dart';
import '../widgets/address_dialog.dart';
import '../widgets/common.dart';

class FavouritesScreen extends ConsumerWidget {
  const FavouritesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tr = ref.tr;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Favourite shops', 'पसंदीदा दुकानें'))),
      body: AsyncPanel(
        value: ref.watch(favouritesProvider),
        onRetry: () => ref.invalidate(favouritesProvider),
        builder: (shops) => shops.isEmpty
            ? EmptyPanel(
                title: tr('No favourites yet', 'अभी कोई पसंदीदा दुकान नहीं'),
                message: tr(
                  'Open a shop and tap the heart.',
                  'दुकान खोलें और दिल का निशान दबाएँ।',
                ),
                icon: Icons.favorite_border_rounded,
              )
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  for (final shop in shops)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: ShopCard(
                        shop: shop,
                        onTap: () => context.push('/shops/${shop.id}'),
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}

class AddressesScreen extends ConsumerWidget {
  const AddressesScreen({super.key});

  Future<void> _edit(
    BuildContext context,
    WidgetRef ref, {
    DeliveryAddress? existing,
    bool isFirst = false,
  }) async {
    final values = await showDialog<Map<String, String>>(
      context: context,
      builder: (context) => AddressDialog(existing: existing),
    );
    if (values == null || !context.mounted) return;
    final api = ref.read(apiClientProvider);
    await tryAction(
      context,
      () => existing == null
          ? api.post('/addresses', body: {...values, 'is_default': isFirst})
          : api.put('/addresses/${existing.id}', body: values),
    );
    ref.invalidate(addressesProvider);
  }

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    DeliveryAddress address,
  ) async {
    final tr = ref.trNow;
    final confirmed = await confirmAction(
      context,
      title: tr('Remove this address?', 'यह पता हटाएँ?'),
      message: address.line,
      yes: tr('Remove', 'हटाएँ'),
      no: tr('Keep', 'रहने दें'),
    );
    if (!confirmed || !context.mounted) return;
    await tryAction(
      context,
      () => ref.read(apiClientProvider).delete('/addresses/${address.id}'),
    );
    ref.invalidate(addressesProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tr = ref.tr;
    final addresses = ref.watch(addressesProvider);
    return Scaffold(
      appBar: AppBar(title: Text(tr('My addresses', 'मेरे पते'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(
          context,
          ref,
          isFirst: addresses.valueOrNull?.isEmpty ?? false,
        ),
        icon: const Icon(Icons.add_location_alt_outlined),
        label: Text(tr('Add address', 'पता जोड़ें')),
      ),
      body: AsyncPanel(
        value: addresses,
        onRetry: () => ref.invalidate(addressesProvider),
        builder: (items) => items.isEmpty
            ? EmptyPanel(
                title: tr('No address saved', 'अभी कोई पता नहीं है'),
                message: tr(
                  'Add where your orders should come.',
                  'ऑर्डर कहाँ आए, वह पता जोड़ें।',
                ),
                icon: Icons.location_on_outlined,
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                children: [
                  for (final address in items)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Card(
                        child: Column(
                          children: [
                            ListTile(
                              leading: Icon(
                                address.isDefault
                                    ? Icons.home_rounded
                                    : Icons.location_on_outlined,
                              ),
                              title: Text(
                                address.isDefault
                                    ? '${address.label} · ${tr('used first', 'पहला पता')}'
                                    : address.label,
                              ),
                              subtitle: Text(
                                '${address.line}\n${address.area}',
                              ),
                            ),
                            OverflowBar(
                              alignment: MainAxisAlignment.end,
                              children: [
                                if (!address.isDefault)
                                  TextButton(
                                    onPressed: () async {
                                      await tryAction(
                                        context,
                                        () => ref
                                            .read(apiClientProvider)
                                            .put(
                                              '/addresses/${address.id}',
                                              body: {
                                                'label': address.label,
                                                'line': address.line,
                                                'area': address.area,
                                                'is_default': true,
                                              },
                                            ),
                                      );
                                      ref.invalidate(addressesProvider);
                                    },
                                    child: Text(
                                      tr('Use first', 'पहला पता बनाएँ'),
                                    ),
                                  ),
                                TextButton(
                                  onPressed: () =>
                                      _edit(context, ref, existing: address),
                                  child: Text(tr('Change', 'बदलें')),
                                ),
                                TextButton(
                                  onPressed: () =>
                                      _delete(context, ref, address),
                                  child: Text(tr('Remove', 'हटाएँ')),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}

class ReferralScreen extends ConsumerStatefulWidget {
  const ReferralScreen({super.key});

  @override
  ConsumerState<ReferralScreen> createState() => _ReferralScreenState();
}

class _ReferralScreenState extends ConsumerState<ReferralScreen> {
  final _code = TextEditingController();
  bool _isBusy = false;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _copy(String code) async {
    await Clipboard.setData(ClipboardData(text: code));
    if (mounted) {
      showMessage(context, ref.trNow('Code copied.', 'कोड कॉपी हो गया।'));
    }
  }

  Future<void> _apply() async {
    final tr = ref.trNow;
    if (_code.text.trim().length < 4) {
      showMessage(
        context,
        tr('Enter your friend’s code.', 'दोस्त का कोड लिखें।'),
      );
      return;
    }
    setState(() => _isBusy = true);
    final applied = await tryAction(
      context,
      () => ref
          .read(apiClientProvider)
          .post('/referral/apply', body: {'code': _code.text.trim()}),
    );
    if (!mounted) return;
    setState(() => _isBusy = false);
    if (applied) {
      showMessage(context, tr('You got a coupon!', 'आपको कूपन मिल गया!'));
      ref.invalidate(referralProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tr = ref.tr;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Invite friends', 'दोस्तों को बुलाएँ'))),
      body: AsyncPanel(
        value: ref.watch(referralProvider),
        onRetry: () => ref.invalidate(referralProvider),
        builder: (referral) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              color: Theme.of(context).colorScheme.primaryContainer,
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    Text(tr('Your code', 'आपका कोड')),
                    const SizedBox(height: 4),
                    SelectableText(
                      referral.code,
                      style: Theme.of(context).textTheme.headlineMedium
                          ?.copyWith(
                            fontWeight: FontWeight.w900,
                            letterSpacing: 3,
                          ),
                    ),
                    const SizedBox(height: 10),
                    FilledButton.icon(
                      onPressed: () => _copy(referral.code),
                      icon: const Icon(Icons.copy_rounded),
                      label: Text(tr('Copy code', 'कोड कॉपी करें')),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      tr(
                        'You both get a coupon. Yours comes after your friend’s first delivery.',
                        'दोनों को कूपन मिलेगा। आपका कूपन दोस्त की पहली डिलीवरी के बाद आएगा।',
                      ),
                      textAlign: TextAlign.center,
                    ),
                    if (referral.invitedCount > 0)
                      Text(
                        '${tr('Friends joined', 'दोस्त जुड़े')}: ${referral.invitedCount}',
                      ),
                  ],
                ),
              ),
            ),
            if (!referral.hasUsedCode) ...[
              SectionHeading(
                title: tr('Have a friend’s code?', 'दोस्त का कोड है?'),
              ),
              TextField(
                controller: _code,
                maxLength: 12,
                textCapitalization: TextCapitalization.characters,
                decoration: InputDecoration(
                  labelText: tr('Friend’s code', 'दोस्त का कोड'),
                ),
              ),
              FilledButton(
                onPressed: _isBusy ? null : _apply,
                child: Text(tr('Use code', 'कोड लगाएँ')),
              ),
            ],
            if (referral.coupons.isNotEmpty)
              SectionHeading(title: tr('My coupons', 'मेरे कूपन')),
            for (final coupon in referral.coupons)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _CouponCard(
                  coupon: coupon,
                  onCopy: () => _copy(coupon.code),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _CouponCard extends ConsumerWidget {
  const _CouponCard({required this.coupon, required this.onCopy});

  final ReferralCoupon coupon;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tr = ref.tr;
    final most = formatRupees(coupon.maxDiscountPaise);
    final minimum = formatRupees(coupon.minimumSubtotalPaise);
    return Card(
      child: ListTile(
        leading: const Icon(Icons.local_activity_outlined),
        title: Text(coupon.code),
        subtitle: Text(
          tr(
            '${coupon.discountPercent}% off, up to $most, on orders of $minimum or more',
            '$minimum या ज़्यादा के ऑर्डर पर ${coupon.discountPercent}% छूट, $most तक',
          ),
        ),
        trailing: coupon.isUsed
            ? Text(tr('Used', 'लग चुका'))
            : IconButton(
                tooltip: tr('Copy code', 'कोड कॉपी करें'),
                onPressed: onCopy,
                icon: const Icon(Icons.copy_rounded),
              ),
      ),
    );
  }
}

class PriceRequestsScreen extends ConsumerWidget {
  const PriceRequestsScreen({super.key});

  Future<void> _add(
    BuildContext context,
    WidgetRef ref,
    PriceRequest request,
  ) async {
    final product = request.product!;
    // Never ask for more than the shop has.
    final quantity = request.quantity.clamp(1, product.stockQuantity);
    final added = await tryAction(
      context,
      () => ref
          .read(apiClientProvider)
          .post(
            '/cart/items',
            body: {'product_id': product.id, 'quantity': quantity},
          ),
    );
    if (!added || !context.mounted) return;
    ref.invalidate(cartProvider);
    showMessage(
      context,
      ref.trNow('Added to your cart', 'कार्ट में जोड़ दिया'),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tr = ref.tr;
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Prices I asked for', 'पूछे हुए दाम')),
        actions: [
          IconButton(
            tooltip: tr('Refresh', 'ताज़ा करें'),
            onPressed: () => ref.invalidate(quotesProvider),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: AsyncPanel(
        value: ref.watch(quotesProvider),
        onRetry: () => ref.invalidate(quotesProvider),
        builder: (requests) => requests.isEmpty
            ? EmptyPanel(
                title: tr('Nothing asked yet', 'अभी कुछ नहीं पूछा'),
                message: tr(
                  'When a shop doesn’t list an item, you can ask for its price.',
                  'दुकान में सामान न दिखे तो आप उसका दाम पूछ सकते हैं।',
                ),
                icon: Icons.help_outline_rounded,
              )
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  for (final request in requests)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                '${request.name} · ${request.quantity} ${request.unit ?? ''}',
                                style: Theme.of(context).textTheme.titleMedium
                                    ?.copyWith(fontWeight: FontWeight.w800),
                              ),
                              Text(request.shopName),
                              const SizedBox(height: 6),
                              if (request.status == 'open')
                                Text(
                                  tr(
                                    'Waiting for the shop',
                                    'दुकान का जवाब बाकी',
                                  ),
                                )
                              else if (request.product == null)
                                Text(
                                  tr(
                                    'The shop doesn’t have this',
                                    'दुकान के पास यह नहीं है',
                                  ),
                                )
                              else ...[
                                Text(
                                  '${request.product!.name} · ${formatRupees(request.product!.pricePaise)} / ${request.product!.unit}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                FilledButton(
                                  onPressed:
                                      request.product!.stockQuantity < 1 ||
                                          !request.product!.isAvailable
                                      ? null
                                      : () => _add(context, ref, request),
                                  child: Text(
                                    request.product!.stockQuantity < 1
                                        ? tr('Out of stock', 'स्टॉक ख़त्म')
                                        : tr('Add to cart', 'कार्ट में जोड़ें'),
                                  ),
                                ),
                              ],
                            ],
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
