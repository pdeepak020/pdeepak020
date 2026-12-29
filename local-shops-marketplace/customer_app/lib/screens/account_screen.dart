import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/providers.dart';
import '../core/texts.dart';
import '../widgets/common.dart';

class AccountScreen extends ConsumerWidget {
  const AccountScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final useHindi = ref.watch(preferencesProvider).useHindi;
    final preferences = ref.watch(preferencesProvider);
    final auth = ref.watch(authControllerProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          localizedText(
            'Account and settings',
            'खाता और सेटिंग',
            useHindi: useHindi,
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Card(
            color: Theme.of(context).colorScheme.primary,
            child: ListTile(
              minVerticalPadding: 18,
              leading: CircleAvatar(
                radius: 28,
                backgroundColor: Theme.of(context).colorScheme.onPrimary,
                foregroundColor: Theme.of(context).colorScheme.primary,
                child: Text(
                  (auth.user?.name.isNotEmpty == true
                      ? auth.user!.name[0]
                      : useHindi
                      ? 'न'
                      : 'C'),
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              title: Text(
                auth.user?.name.isNotEmpty == true
                    ? auth.user!.name
                    : localizedText('Customer', 'ग्राहक', useHindi: useHindi),
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onPrimary,
                  fontWeight: FontWeight.w800,
                ),
              ),
              subtitle: Text(
                auth.user?.phone ?? '',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onPrimary
                      .withValues(alpha: 0.8),
                ),
              ),
              trailing: IconButton(
                tooltip: localizedText(
                  'Edit name and GST details',
                  'नाम और GST बदलें',
                  useHindi: useHindi,
                ),
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (context) => const _NameDialog(),
                ),
                icon: const Icon(Icons.edit_outlined),
                color: Theme.of(context).colorScheme.onPrimary,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Column(
              children: [
                for (final (index, (icon, english, hindi, path)) in const [
                  (
                    Icons.receipt_long_outlined,
                    'My orders',
                    'मेरे ऑर्डर',
                    '/orders',
                  ),
                  (
                    Icons.notifications_outlined,
                    'Notifications',
                    'सूचनाएँ',
                    '/notifications',
                  ),
                  (
                    Icons.favorite_border_rounded,
                    'Favourite shops',
                    'पसंदीदा दुकानें',
                    '/favourites',
                  ),
                  (
                    Icons.location_on_outlined,
                    'My addresses',
                    'मेरे पते',
                    '/addresses',
                  ),
                  (
                    Icons.help_outline_rounded,
                    'Prices I asked for',
                    'पूछे हुए दाम',
                    '/price-requests',
                  ),
                  (
                    Icons.card_giftcard_rounded,
                    'Invite friends',
                    'दोस्तों को बुलाएँ',
                    '/referral',
                  ),
                  (Icons.support_agent_rounded, 'Help', 'मदद', '/support'),
                  (
                    Icons.add_business_outlined,
                    'Register your shop',
                    'अपनी दुकान जोड़ें',
                    '/register-shop',
                  ),
                ].indexed) ...[
                  if (index > 0) const Divider(height: 1, indent: 64),
                  ListTile(
                    leading: Icon(icon),
                    title: Text(
                      localizedText(english, hindi, useHindi: useHindi),
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => context.push(path),
                  ),
                ],
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
            child: Text(
              localizedText(
                'App preferences',
                'ऐप की पसंद',
                useHindi: useHindi,
              ),
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
          ),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  secondary: const Icon(Icons.text_fields_rounded),
                  title: Text(
                    localizedText(
                      'Larger text',
                      'बड़ा अक्षर',
                      useHindi: useHindi,
                    ),
                  ),
                  subtitle: Text(
                    localizedText(
                      'Make words easier to read',
                      'पढ़ने के लिए अक्षर बड़े करें',
                      useHindi: useHindi,
                    ),
                  ),
                  value: preferences.largeText,
                  onChanged: (_) =>
                      ref.read(preferencesProvider).toggleLargeText(),
                ),
                const Divider(height: 1, indent: 64),
                SwitchListTile(
                  secondary: Icon(
                    preferences.themeMode == ThemeMode.dark
                        ? Icons.dark_mode_rounded
                        : Icons.light_mode_rounded,
                  ),
                  title: Text(
                    localizedText(
                      'Dark appearance',
                      'डार्क मोड',
                      useHindi: useHindi,
                    ),
                  ),
                  value: preferences.themeMode == ThemeMode.dark,
                  onChanged: (_) => ref.read(preferencesProvider).toggleTheme(),
                ),
                const Divider(height: 1, indent: 64),
                ListTile(
                  leading: const Icon(Icons.translate_rounded),
                  title: Text(
                    localizedText(
                      'App language',
                      'ऐप की भाषा',
                      useHindi: useHindi,
                    ),
                  ),
                  subtitle: Text(
                    localizedText(
                      'Choose English or Hindi',
                      'अंग्रेज़ी या हिंदी चुनें',
                      useHindi: useHindi,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<bool>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment<bool>(
                          value: false,
                          icon: Icon(Icons.language_rounded),
                          label: Text('English'),
                        ),
                        ButtonSegment<bool>(
                          value: true,
                          icon: Icon(Icons.translate_rounded),
                          label: Text('हिन्दी'),
                        ),
                      ],
                      selected: {preferences.useHindi},
                      onSelectionChanged: (selected) {
                        ref
                            .read(preferencesProvider)
                            .setLanguage(selected.single);
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const SampleDataCard(),
          const SizedBox(height: 20),
          OutlinedButton.icon(
            onPressed: () async {
              await ref.read(authControllerProvider).signOut();
              if (context.mounted) context.go('/login');
            },
            icon: const Icon(Icons.logout_rounded),
            label: Text(
              localizedText('Sign out', 'लॉग आउट', useHindi: useHindi),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'MarketPlace',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

class _NameDialog extends ConsumerStatefulWidget {
  const _NameDialog();

  @override
  ConsumerState<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends ConsumerState<_NameDialog> {
  late final _user = ref.read(authControllerProvider).user;
  late final _name = TextEditingController(text: _user?.name ?? '');
  late final _business = TextEditingController(text: _user?.businessName ?? '');
  late final _gstin = TextEditingController(text: _user?.gstin ?? '');
  String? _nameError;
  String? _gstinError;
  bool _isBusy = false;

  @override
  void dispose() {
    _name.dispose();
    _business.dispose();
    _gstin.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final tr = ref.trNow;
    final business = _business.text.trim();
    final gstin = _gstin.text.trim().toUpperCase();
    setState(() {
      _nameError = _name.text.trim().length < 2
          ? tr('Enter your name.', 'अपना नाम लिखें।')
          : null;
      _gstinError =
          gstin.isNotEmpty && !RegExp(r'^[0-9A-Z]{15}$').hasMatch(gstin)
          ? tr(
              'GSTIN has 15 letters and numbers.',
              'GSTIN में 15 अक्षर होते हैं।',
            )
          : null;
    });
    if (_nameError != null || _gstinError != null) return;
    setState(() => _isBusy = true);
    final saved = await tryAction(context, () async {
      await ref
          .read(apiClientProvider)
          .patch(
            '/auth/me',
            body: {
              'full_name': _name.text.trim(),
              'business_name': business.isEmpty ? null : business,
              'gstin': gstin.isEmpty ? null : gstin,
            },
          );
      await ref.read(authControllerProvider).refreshUser();
    });
    if (!mounted) return;
    setState(() => _isBusy = false);
    if (saved) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final tr = ref.tr;
    return AlertDialog(
      title: Text(tr('Your details', 'आपकी जानकारी')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _name,
              maxLength: 120,
              decoration: InputDecoration(
                labelText: tr('Name', 'नाम'),
                errorText: _nameError,
              ),
            ),
            Text(
              tr(
                'Fill these only if you need a GST bill for your business.',
                'केवल तब भरें जब व्यापार के लिए GST बिल चाहिए।',
              ),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _business,
              maxLength: 140,
              decoration: InputDecoration(
                labelText: tr('Business name', 'व्यापार का नाम'),
              ),
            ),
            TextField(
              controller: _gstin,
              maxLength: 15,
              textCapitalization: TextCapitalization.characters,
              decoration: InputDecoration(
                labelText: 'GSTIN',
                errorText: _gstinError,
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
          onPressed: _isBusy ? null : _save,
          child: Text(tr('Save', 'सहेजें')),
        ),
      ],
    );
  }
}

/// Explains sample data and lets a sample account restore it.
class SampleDataCard extends ConsumerStatefulWidget {
  const SampleDataCard({super.key});

  @override
  ConsumerState<SampleDataCard> createState() => _SampleDataCardState();
}

class _SampleDataCardState extends ConsumerState<SampleDataCard> {
  bool _isBusy = false;

  Future<void> _reset() async {
    final tr = ref.trNow;
    final confirmed = await confirmAction(
      context,
      title: tr('Reset sample data?', 'नमूना डेटा फिर से शुरू करें?'),
      message: tr(
        'Sample shops, stock and accounts start fresh. Every order placed at a sample shop is deleted. You will need to sign in again.',
        'नमूना दुकानें, स्टॉक और खाते नए सिरे से बनेंगे। नमूना दुकानों के सभी ऑर्डर मिट जाएँगे। आपको फिर से लॉग इन करना होगा।',
      ),
      yes: tr('Reset', 'फिर से शुरू करें'),
      no: tr('Keep as is', 'रहने दें'),
    );
    if (!confirmed || !mounted) return;
    setState(() => _isBusy = true);
    final auth = ref.read(authControllerProvider);
    final done = await tryAction(
      context,
      () => ref.read(apiClientProvider).post('/sample-data/reset'),
    );
    if (done) {
      await auth.signOut();
    } else if (mounted) {
      setState(() => _isBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final config = ref.watch(appConfigProvider).valueOrNull;
    if (config == null || !config.isDevelopment) return const SizedBox.shrink();
    final tr = ref.tr;
    final user = ref.watch(authControllerProvider).user;
    final canReset = user != null && (user.isSample || user.role == 'admin');
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListTile(
              leading: Icon(
                Icons.science_rounded,
                color: Theme.of(context).colorScheme.primary,
              ),
              title: Text(tr('Sample data', 'नमूना डेटा')),
              subtitle: Text(
                tr(
                  'Shops and prices marked “Sample” are for trying the app.',
                  '“नमूना” लिखी दुकानें और दाम ऐप आज़माने के लिए हैं।',
                ),
              ),
            ),
            if (canReset)
              TextButton.icon(
                onPressed: _isBusy ? null : _reset,
                icon: const Icon(Icons.restart_alt_rounded),
                label: Text(
                  tr('Reset sample data', 'नमूना डेटा फिर से शुरू करें'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
