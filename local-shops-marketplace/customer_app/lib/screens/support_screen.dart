import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/providers.dart';
import '../core/service_models.dart';
import '../core/texts.dart';
import '../widgets/common.dart';

String ticketKindLabel(String kind, Tr tr) => switch (kind) {
  'missing_item' => tr('Item missing', 'सामान कम आया'),
  'damaged_item' => tr('Item damaged', 'सामान ख़राब निकला'),
  'late_delivery' => tr('Late delivery', 'डिलीवरी में देर'),
  'payment' => tr('Payment', 'भुगतान'),
  _ => tr('Something else', 'कुछ और'),
};

const _kinds = [
  'missing_item',
  'damaged_item',
  'late_delivery',
  'payment',
  'other',
];

class SupportScreen extends ConsumerWidget {
  const SupportScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tr = ref.tr;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Help', 'मदद'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showDialog<void>(
          context: context,
          builder: (context) => const HelpDialog(),
        ),
        icon: const Icon(Icons.support_agent_rounded),
        label: Text(tr('Ask for help', 'मदद माँगें')),
      ),
      body: AsyncPanel(
        value: ref.watch(ticketsProvider),
        onRetry: () => ref.invalidate(ticketsProvider),
        builder: (tickets) => tickets.isEmpty
            ? EmptyPanel(
                title: tr('No help requests', 'कोई शिकायत नहीं'),
                message: tr(
                  'Tell us if an item was missing, damaged or late.',
                  'सामान कम, ख़राब या देर से आया हो तो हमें बताएँ।',
                ),
                icon: Icons.support_agent_rounded,
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                children: [
                  for (final ticket in tickets)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: _TicketCard(ticket: ticket),
                    ),
                ],
              ),
      ),
    );
  }
}

class _TicketCard extends ConsumerWidget {
  const _TicketCard({required this.ticket});

  final HelpTicket ticket;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tr = ref.tr;
    final status = switch (ticket.status) {
      'open' => tr('Waiting for a reply', 'जवाब बाकी'),
      'resolved' => tr('Solved', 'हल हो गया'),
      _ => tr('Closed', 'बंद'),
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${ticketKindLabel(ticket.kind, tr)} · $status',
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            if (ticket.checkoutId != null)
              Text('${tr('Order', 'ऑर्डर')} #${ticket.checkoutId}'),
            const SizedBox(height: 6),
            Text(ticket.message),
            if (ticket.reply.isNotEmpty) ...[
              const Divider(height: 20),
              Text('${tr('Reply', 'जवाब')}: ${ticket.reply}'),
            ],
            if (ticket.refundPaise > 0)
              Text(
                '${tr('Refund', 'रिफंड')}: ${formatRupees(ticket.refundPaise)}',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
          ],
        ),
      ),
    );
  }
}

/// Sends a help request, optionally about one order.
class HelpDialog extends ConsumerStatefulWidget {
  const HelpDialog({this.checkoutId, super.key});

  final int? checkoutId;

  @override
  ConsumerState<HelpDialog> createState() => _HelpDialogState();
}

class _HelpDialogState extends ConsumerState<HelpDialog> {
  final _message = TextEditingController();
  late String _kind = widget.checkoutId == null ? 'other' : 'missing_item';
  String? _error;
  bool _isBusy = false;

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final tr = ref.trNow;
    if (_message.text.trim().length < 5) {
      setState(
        () => _error = tr('Tell us what happened.', 'क्या हुआ, थोड़ा लिखें।'),
      );
      return;
    }
    setState(() => _isBusy = true);
    final sent = await tryAction(
      context,
      () => ref
          .read(apiClientProvider)
          .post(
            '/support/tickets',
            body: {
              'kind': _kind,
              'message': _message.text.trim(),
              'checkout_id': widget.checkoutId,
            },
          ),
    );
    if (!mounted) return;
    setState(() => _isBusy = false);
    if (!sent) return;
    ref.invalidate(ticketsProvider);
    showMessage(
      context,
      tr(
        'Sent. The reply will come under Account → Help.',
        'भेज दिया। जवाब “खाता → मदद” में आएगा।',
      ),
    );
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final tr = ref.tr;
    return AlertDialog(
      title: Text(tr('How can we help?', 'क्या मदद चाहिए?')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              initialValue: _kind,
              isExpanded: true,
              items: [
                for (final kind in _kinds)
                  DropdownMenuItem(
                    value: kind,
                    child: Text(ticketKindLabel(kind, tr)),
                  ),
              ],
              onChanged: (value) => setState(() => _kind = value ?? _kind),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _message,
              minLines: 3,
              maxLines: 6,
              maxLength: 2000,
              decoration: InputDecoration(
                labelText: tr('What happened?', 'क्या हुआ?'),
                errorText: _error,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(tr('Cancel', 'रद्द करें')),
        ),
        FilledButton(
          onPressed: _isBusy ? null : _send,
          child: Text(tr('Send', 'भेजें')),
        ),
      ],
    );
  }
}
