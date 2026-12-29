import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/api_client.dart';
import '../core/delivery_models.dart';
import '../core/providers.dart';
import '../core/service_models.dart';
import '../core/texts.dart';
import '../widgets/account_actions.dart';
import '../widgets/common.dart';
import 'account_screen.dart';
import 'orders_screen.dart';
import 'support_screen.dart';

class AdminScreen extends ConsumerStatefulWidget {
  const AdminScreen({super.key});

  @override
  ConsumerState<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends ConsumerState<AdminScreen> {
  bool _busy = false;
  String _productQuery = '';

  void _refresh() {
    ref.invalidate(adminOverviewProvider);
    ref.invalidate(adminShopsProvider);
    ref.invalidate(adminRidersProvider);
    ref.invalidate(riderInvitesProvider);
    ref.invalidate(adminOrdersProvider);
    ref.invalidate(adminProductsProvider);
    ref.invalidate(adminTicketsProvider);
  }

  Future<void> _run(Future<dynamic> Function(ApiClient api) action) async {
    setState(() => _busy = true);
    try {
      await action(ref.read(apiClientProvider));
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        _refresh();
      }
    }
  }

  Future<void> _addRider() async {
    final rider = await showDialog<Map<String, String>>(
      context: context,
      builder: (context) => const _AddRiderDialog(),
    );
    if (rider != null && mounted) {
      await _run((api) async {
        final invite = RiderInvite.fromJson(
          await api.post('/admin/rider-invites', body: rider)
              as Map<String, dynamic>,
        );
        if (!mounted) return;
        await showDialog<void>(
          context: context,
          builder: (context) => _RiderIdDialog(invite: invite),
        );
      });
    }
  }

  Widget _overview(bool useHindi) => ref
      .watch(adminOverviewProvider)
      .when(
        loading: () => const LoadingPanel(),
        error: (error, stack) =>
            ErrorPanel(message: '$error', onRetry: _refresh),
        data: (value) {
          int count(String status) => value.ordersByStatus[status] ?? 0;
          String text(String english, String hindi) =>
              localizedText(english, hindi, useHindi: useHindi);
          final rows = [
            (
              text('Shops waiting for approval', 'मंज़ूरी बाकी दुकानें'),
              '${value.pendingShops}',
            ),
            (
              text('Approved shops', 'मंज़ूर दुकानें'),
              '${value.approvedShops}',
            ),
            (
              text('Active shops / customers', 'सक्रिय दुकानें / ग्राहक'),
              '${value.activeShops} / ${value.activeCustomers}',
            ),
            (
              text('Open help requests', 'बाकी शिकायतें'),
              '${value.openTickets}',
            ),
            (text('Customers', 'ग्राहक'), '${value.customers}'),
            (text('Active riders', 'सक्रिय राइडर'), '${value.activeRiders}'),
            (
              text('Orders waiting for shops', 'दुकान की पुष्टि बाकी'),
              '${count('pending')}',
            ),
            (
              text('Orders being prepared', 'तैयार हो रहे ऑर्डर'),
              '${count('confirmed') + count('packing')}',
            ),
            (
              text('Ready for pickup', 'पिकअप के लिए तैयार'),
              '${count('ready')}',
            ),
            (text('Out for delivery', 'डिलीवरी पर'), '${count('picked_up')}'),
            (
              text('Delivered orders', 'डिलीवर हुए ऑर्डर'),
              '${count('delivered')}',
            ),
            (
              text('Delivered sales', 'डिलीवर बिक्री'),
              formatRupees(value.deliveredSalesPaise),
            ),
            (
              text('Commission earned', 'कमीशन'),
              formatRupees(value.commissionPaise),
            ),
          ];
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Column(
                  children: [
                    for (final (label, amount) in rows)
                      ListTile(
                        title: Text(label),
                        trailing: Text(
                          amount,
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              const SampleDataCard(),
            ],
          );
        },
      );

  Widget _shops(bool useHindi) => ref
      .watch(adminShopsProvider)
      .when(
        loading: () => const LoadingPanel(),
        error: (error, stack) =>
            ErrorPanel(message: '$error', onRetry: _refresh),
        data: (shops) {
          final sorted = [
            ...shops.where((row) => !row.shop.isApproved),
            ...shops.where((row) => row.shop.isApproved),
          ];
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: sorted.length,
            separatorBuilder: (context, index) => const SizedBox(height: 6),
            itemBuilder: (context, index) {
              final row = sorted[index];
              final shop = row.shop;
              final papers = [
                if (row.gstin != null) 'GST: ${row.gstin}',
                if (row.pan != null) 'PAN: ${row.pan}',
                if (row.fssaiLicense != null) 'FSSAI: ${row.fssaiLicense}',
              ];
              return Card(
                child: SwitchListTile(
                  title: Text(shop.name),
                  subtitle: Text(
                    '${categoryLabelFor(shop.category, useHindi: useHindi)} · ${shop.address}\n'
                    '${row.ownerName} · ${row.ownerPhone}\n'
                    '${papers.isEmpty ? localizedText('No GST or PAN given', 'GST या PAN नहीं दिया', useHindi: useHindi) : papers.join('\n')}\n'
                    '${shop.isApproved ? localizedText('Visible to customers', 'ग्राहकों को दिखती है', useHindi: useHindi) : localizedText('Waiting for approval', 'मंज़ूरी बाकी', useHindi: useHindi)}',
                  ),
                  value: shop.isApproved,
                  onChanged: _busy
                      ? null
                      : (approved) => _run(
                          (api) => api.patch(
                            '/admin/shops/${shop.id}/approval',
                            body: {'approved': approved},
                          ),
                        ),
                ),
              );
            },
          );
        },
      );

  Widget _riders(bool useHindi) => ref
      .watch(adminRidersProvider)
      .when(
        loading: () => const LoadingPanel(),
        error: (error, stack) =>
            ErrorPanel(message: '$error', onRetry: _refresh),
        data: (riders) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            FilledButton.icon(
              onPressed: _busy ? null : _addRider,
              icon: const Icon(Icons.person_add_alt_rounded),
              label: Text(
                localizedText(
                  'Give a rider ID',
                  'राइडर ID दें',
                  useHindi: useHindi,
                ),
              ),
            ),
            for (final invite
                in ref.watch(riderInvitesProvider).valueOrNull ??
                    const <RiderInvite>[])
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Card(
                  child: ListTile(
                    title: Text('${invite.name} · ${invite.riderId}'),
                    subtitle: Text(
                      '${invite.phone}\n${localizedText('Not registered yet', 'अभी रजिस्टर नहीं किया', useHindi: useHindi)}',
                    ),
                    trailing: IconButton(
                      tooltip: localizedText(
                        'Cancel this ID',
                        'यह ID रद्द करें',
                        useHindi: useHindi,
                      ),
                      onPressed: _busy
                          ? null
                          : () => _run(
                              (api) => api.delete(
                                '/admin/rider-invites/${invite.id}',
                              ),
                            ),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ),
                ),
              ),
            for (final rider in riders)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Card(
                  child: SwitchListTile(
                    title: Text(rider.name),
                    subtitle: Text(
                      '${rider.phone}${rider.riderId == null ? '' : ' · ${rider.riderId}'}\n'
                      '${localizedText('In progress', 'जारी', useHindi: useHindi)}: ${rider.activeDeliveries} · '
                      '${localizedText('Delivered', 'डिलीवर', useHindi: useHindi)}: ${rider.completedDeliveries}',
                    ),
                    value: rider.isActive,
                    onChanged: _busy
                        ? null
                        : (active) => _run(
                            (api) => api.patch(
                              '/admin/riders/${rider.id}',
                              body: {'is_active': active},
                            ),
                          ),
                  ),
                ),
              ),
          ],
        ),
      );

  Future<void> _assignRider(AdminOrder order) async {
    final tr = ref.trNow;
    final riders = ref.read(adminRidersProvider).valueOrNull ?? const [];
    final active = riders.where((rider) => rider.isActive).toList();
    if (active.isEmpty) {
      showMessage(
        context,
        tr('Add an active rider first.', 'पहले एक सक्रिय राइडर जोड़ें।'),
      );
      return;
    }
    final riderId = await showDialog<int>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(tr('Choose a rider', 'राइडर चुनें')),
        children: [
          for (final rider in active)
            ListTile(
              title: Text(rider.name),
              subtitle: Text(
                '${tr('In progress', 'जारी')}: ${rider.activeDeliveries}',
              ),
              selected: rider.id == order.riderId,
              onTap: () => Navigator.pop(context, rider.id),
            ),
        ],
      ),
    );
    if (riderId == null || !mounted) return;
    await _run(
      (api) => api.post(
        '/admin/orders/${order.checkoutId}/rider',
        body: {'rider_id': riderId},
      ),
    );
  }

  Widget _orders() {
    final tr = ref.tr;
    final useHindi = ref.watch(preferencesProvider).useHindi;
    // Loaded here so the rider list is ready when it is needed.
    ref.watch(adminRidersProvider);
    return AsyncPanel(
      value: ref.watch(adminOrdersProvider),
      onRetry: _refresh,
      builder: (orders) => orders.isEmpty
          ? EmptyPanel(
              title: tr('No orders yet', 'अभी कोई ऑर्डर नहीं'),
              message: tr(
                'Customer orders will show here.',
                'ग्राहकों के ऑर्डर यहाँ दिखेंगे।',
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                for (final order in orders)
                  Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '#${order.checkoutId} · ${orderStatusLabel(order.status, useHindi)}',
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                          if (order.isLate)
                            Text(
                              tr('Running late', 'देर हो रही है'),
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.error,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          Text(order.shops.join(' · ')),
                          Text(
                            '${order.area} · ${formatRupees(order.totalPaise)}',
                          ),
                          Text(
                            '${tr('Rider', 'राइडर')}: ${order.riderName ?? tr('none', 'कोई नहीं')}',
                          ),
                          if (order.canAssign)
                            TextButton.icon(
                              onPressed: _busy
                                  ? null
                                  : () => _assignRider(order),
                              icon: const Icon(Icons.delivery_dining_rounded),
                              label: Text(
                                order.riderId == null
                                    ? tr('Give to a rider', 'राइडर को दें')
                                    : tr('Change rider', 'राइडर बदलें'),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
    );
  }

  Widget _tickets() {
    final tr = ref.tr;
    return AsyncPanel(
      value: ref.watch(adminTicketsProvider),
      onRetry: _refresh,
      builder: (tickets) => tickets.isEmpty
          ? EmptyPanel(
              title: tr('No open requests', 'कोई शिकायत बाकी नहीं'),
              message: tr(
                'Customer problems and refunds will show here.',
                'ग्राहकों की शिकायतें और रिफंड यहाँ दिखेंगे।',
              ),
              icon: Icons.support_agent_rounded,
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                for (final ticket in tickets)
                  Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            ticketKindLabel(ticket.kind, tr),
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                          Text(
                            '${ticket.customerName} · ${ticket.customerPhone}',
                          ),
                          if (ticket.checkoutId != null)
                            Text(
                              '${tr('Order', 'ऑर्डर')} #${ticket.checkoutId}',
                            ),
                          const SizedBox(height: 8),
                          Text(ticket.message),
                          const SizedBox(height: 10),
                          FilledButton(
                            onPressed: _busy
                                ? null
                                : () async {
                                    final body =
                                        await showDialog<Map<String, Object>>(
                                          context: context,
                                          builder: (context) =>
                                              _TicketDialog(ticket: ticket),
                                        );
                                    if (body == null || !mounted) return;
                                    await _run(
                                      (api) => api.post(
                                        '/admin/tickets/${ticket.id}/decision',
                                        body: body,
                                      ),
                                    );
                                  },
                            child: Text(tr('Answer', 'जवाब दें')),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
    );
  }

  Future<void> _moderate(AdminProduct product) async {
    final tr = ref.trNow;
    var reason = '';
    if (!product.isBlocked) {
      final typed = await showDialog<String>(
        context: context,
        builder: (context) => _ReasonDialog(name: product.name),
      );
      if (typed == null || !mounted) return;
      reason = typed;
    } else if (!await confirmAction(
      context,
      title: tr('Show ${product.name} again?', '${product.name} फिर दिखाएँ?'),
      yes: tr('Show', 'दिखाएँ'),
      no: tr('Keep hidden', 'छिपा रहने दें'),
    )) {
      return;
    }
    await _run(
      (api) => api.patch(
        '/admin/products/${product.id}',
        body: {'is_blocked': !product.isBlocked, 'reason': reason},
      ),
    );
  }

  Widget _products() {
    final tr = ref.tr;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
          child: TextField(
            textInputAction: TextInputAction.search,
            onSubmitted: (value) =>
                setState(() => _productQuery = value.trim()),
            decoration: InputDecoration(
              hintText: tr('Search a product', 'सामान खोजें'),
              prefixIcon: const Icon(Icons.search_rounded),
            ),
          ),
        ),
        Expanded(
          child: AsyncPanel(
            value: ref.watch(adminProductsProvider(_productQuery)),
            onRetry: _refresh,
            builder: (products) => products.isEmpty
                ? EmptyPanel(
                    title: tr('Nothing found', 'कुछ नहीं मिला'),
                    message: tr('Try another name.', 'दूसरा नाम खोजें।'),
                  )
                : ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      for (final product in products)
                        Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          child: ListTile(
                            title: Text('${product.name} · ${product.brand}'),
                            subtitle: Text(
                              '${product.shopName}\n${formatRupees(product.pricePaise)} / ${product.unit}'
                              '${product.isBlocked ? '\n${tr('Hidden', 'छिपा है')}: ${product.blockReason ?? ''}' : ''}',
                            ),
                            trailing: TextButton(
                              onPressed: _busy
                                  ? null
                                  : () => _moderate(product),
                              child: Text(
                                product.isBlocked
                                    ? tr('Show', 'दिखाएँ')
                                    : tr('Hide', 'छिपाएँ'),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final useHindi = ref.watch(preferencesProvider).useHindi;
    return DefaultTabController(
      length: 6,
      child: Scaffold(
        appBar: AppBar(
          title: Text(localizedText('Admin', 'एडमिन', useHindi: useHindi)),
          actions: [
            IconButton(
              tooltip: localizedText(
                'Refresh',
                'ताज़ा करें',
                useHindi: useHindi,
              ),
              onPressed: _refresh,
              icon: const Icon(Icons.refresh_rounded),
            ),
            const AccountActions(),
          ],
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(
                text: localizedText('Overview', 'सारांश', useHindi: useHindi),
              ),
              Tab(text: localizedText('Orders', 'ऑर्डर', useHindi: useHindi)),
              Tab(text: localizedText('Help', 'शिकायतें', useHindi: useHindi)),
              Tab(text: localizedText('Shops', 'दुकानें', useHindi: useHindi)),
              Tab(text: localizedText('Products', 'सामान', useHindi: useHindi)),
              Tab(text: localizedText('Riders', 'राइडर', useHindi: useHindi)),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _overview(useHindi),
            _orders(),
            _tickets(),
            _shops(useHindi),
            _products(),
            _riders(useHindi),
          ],
        ),
      ),
    );
  }
}

/// Shows a new rider ID so the admin can pass it on.
class _RiderIdDialog extends ConsumerWidget {
  const _RiderIdDialog({required this.invite});

  final RiderInvite invite;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tr = ref.tr;
    return AlertDialog(
      title: Text(tr('Rider ID ready', 'राइडर ID तैयार है')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SelectableText(
            invite.riderId,
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 10),
          Text(
            tr(
              'Give this ID to ${invite.name}. It works only with ${invite.phone}.',
              'यह ID ${invite.name} को दें। यह सिर्फ़ ${invite.phone} पर चलेगी।',
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () =>
              Clipboard.setData(ClipboardData(text: invite.riderId)),
          child: Text(tr('Copy ID', 'ID कॉपी करें')),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: Text(tr('Done', 'हो गया')),
        ),
      ],
    );
  }
}

class _AddRiderDialog extends ConsumerStatefulWidget {
  const _AddRiderDialog();

  @override
  ConsumerState<_AddRiderDialog> createState() => _AddRiderDialogState();
}

class _AddRiderDialogState extends ConsumerState<_AddRiderDialog> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final useHindi = ref.watch(preferencesProvider).useHindi;
    return AlertDialog(
      title: Text(
        localizedText('Add rider', 'राइडर जोड़ें', useHindi: useHindi),
      ),
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _name,
              maxLength: 120,
              decoration: InputDecoration(
                labelText: localizedText('Name', 'नाम', useHindi: useHindi),
              ),
              validator: (value) => (value ?? '').trim().length < 2
                  ? localizedText(
                      'Enter a name.',
                      'नाम लिखें।',
                      useHindi: useHindi,
                    )
                  : null,
            ),
            TextFormField(
              controller: _phone,
              maxLength: 10,
              keyboardType: TextInputType.phone,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                labelText: localizedText(
                  'Mobile number',
                  'मोबाइल नंबर',
                  useHindi: useHindi,
                ),
                prefixText: '+91  ',
              ),
              validator: (value) => (value ?? '').length != 10
                  ? localizedText(
                      'Enter a 10-digit number.',
                      '10 अंकों का नंबर लिखें।',
                      useHindi: useHindi,
                    )
                  : null,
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
            if (!_form.currentState!.validate()) return;
            Navigator.pop(context, {
              'full_name': _name.text.trim(),
              'phone': '+91${_phone.text}',
            });
          },
          child: Text(localizedText('Add', 'जोड़ें', useHindi: useHindi)),
        ),
      ],
    );
  }
}

class _ReasonDialog extends ConsumerStatefulWidget {
  const _ReasonDialog({required this.name});

  final String name;

  @override
  ConsumerState<_ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends ConsumerState<_ReasonDialog> {
  final _reason = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tr = ref.tr;
    return AlertDialog(
      title: Text(tr('Hide ${widget.name}?', '${widget.name} छिपाएँ?')),
      content: TextField(
        controller: _reason,
        maxLength: 240,
        decoration: InputDecoration(
          labelText: tr('Reason for the shop', 'दुकान के लिए कारण'),
          errorText: _error,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(tr('Cancel', 'रद्द करें')),
        ),
        FilledButton(
          onPressed: () {
            if (_reason.text.trim().length < 3) {
              setState(() => _error = tr('Write a reason.', 'कारण लिखें।'));
              return;
            }
            Navigator.pop(context, _reason.text.trim());
          },
          child: Text(tr('Hide', 'छिपाएँ')),
        ),
      ],
    );
  }
}

/// Reply to a help request, with an optional refund.
class _TicketDialog extends ConsumerStatefulWidget {
  const _TicketDialog({required this.ticket});

  final HelpTicket ticket;

  @override
  ConsumerState<_TicketDialog> createState() => _TicketDialogState();
}

class _TicketDialogState extends ConsumerState<_TicketDialog> {
  final _reply = TextEditingController();
  final _refund = TextEditingController();
  String? _replyError;
  String? _refundError;

  @override
  void dispose() {
    _reply.dispose();
    _refund.dispose();
    super.dispose();
  }

  void _send(String decision) {
    final tr = ref.trNow;
    final refund = decision == 'reject' || _refund.text.trim().isEmpty
        ? 0
        : parseRupees(_refund.text);
    setState(() {
      _replyError = _reply.text.trim().length < 2
          ? tr('Write a reply.', 'जवाब लिखें।')
          : null;
      _refundError = refund == null || refund > widget.ticket.refundablePaise
          ? tr('Check the amount.', 'रकम जाँचें।')
          : null;
    });
    if (_replyError != null || _refundError != null) return;
    Navigator.pop(context, <String, Object>{
      'decision': decision,
      'reply': _reply.text.trim(),
      'refund_paise': refund!,
    });
  }

  @override
  Widget build(BuildContext context) {
    final tr = ref.tr;
    final most = widget.ticket.refundablePaise;
    return AlertDialog(
      title: Text(tr('Answer customer', 'ग्राहक को जवाब दें')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(widget.ticket.message),
            const SizedBox(height: 12),
            TextField(
              controller: _reply,
              minLines: 2,
              maxLines: 5,
              maxLength: 2000,
              decoration: InputDecoration(
                labelText: tr('Your reply', 'आपका जवाब'),
                errorText: _replyError,
              ),
            ),
            if (most > 0)
              TextField(
                controller: _refund,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: tr('Refund (optional)', 'रिफंड (ज़रूरी नहीं)'),
                  helperText:
                      '${tr('Up to', 'ज़्यादा से ज़्यादा')} ${formatRupees(most)}',
                  errorText: _refundError,
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => _send('reject'),
          child: Text(tr('Reject', 'मना करें')),
        ),
        FilledButton(
          onPressed: () => _send('resolve'),
          child: Text(tr('Solve', 'हल करें')),
        ),
      ],
    );
  }
}
