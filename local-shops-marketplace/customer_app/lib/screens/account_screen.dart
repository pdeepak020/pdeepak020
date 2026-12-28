import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/providers.dart';
import '../core/texts.dart';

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
              trailing: Icon(
                Icons.verified_user_rounded,
                color: Theme.of(context).colorScheme.onPrimary,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.receipt_long_outlined),
                  title: Text(
                    localizedText(
                      'My orders',
                      'मेरे ऑर्डर',
                      useHindi: useHindi,
                    ),
                  ),
                  subtitle: Text(
                    localizedText(
                      'Track shop confirmations and order updates',
                      'दुकान की पुष्टि और ऑर्डर की जानकारी देखें',
                      useHindi: useHindi,
                    ),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => context.go('/orders'),
                ),
                const Divider(height: 1, indent: 64),
                ListTile(
                  leading: const Icon(Icons.notifications_outlined),
                  title: Text(
                    localizedText(
                      'Notifications',
                      'सूचनाएँ',
                      useHindi: useHindi,
                    ),
                  ),
                  subtitle: Text(
                    localizedText(
                      'Messages about your orders',
                      'आपके ऑर्डर की सूचनाएँ',
                      useHindi: useHindi,
                    ),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => context.go('/notifications'),
                ),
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
          Card(
            child: ListTile(
              leading: Icon(
                Icons.science_rounded,
                color: Theme.of(context).colorScheme.primary,
              ),
              title: Text(
                localizedText(
                  'Sample marketplace data',
                  'नमूना मार्केटप्लेस डेटा',
                  useHindi: useHindi,
                ),
              ),
              subtitle: Text(
                localizedText(
                  'Shops and prices shown are sample data.',
                  'दिखाई गई दुकानें और दाम नमूने के लिए हैं।',
                  useHindi: useHindi,
                ),
              ),
            ),
          ),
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
            'Local Shops Marketplace · Delta 1',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
