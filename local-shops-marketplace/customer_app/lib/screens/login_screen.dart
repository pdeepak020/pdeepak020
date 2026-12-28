import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/providers.dart';
import '../core/texts.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _phone = TextEditingController();
  final _code = TextEditingController();
  final _codeFocus = FocusNode();
  bool _selectedHindi = true;
  bool _didChooseLanguage = false;
  bool _hasConfirmedLanguage = false;
  bool _isChangingLanguage = false;

  @override
  void dispose() {
    _phone.dispose();
    _code.dispose();
    _codeFocus.dispose();
    super.dispose();
  }

  Future<void> _continueWithLanguage() async {
    final preferences = ref.read(preferencesProvider);
    final selectedHindi = _didChooseLanguage
        ? _selectedHindi
        : preferences.useHindi;
    await preferences.setLanguage(selectedHindi);
    if (mounted) {
      setState(() {
        _selectedHindi = selectedHindi;
        _didChooseLanguage = false;
        _hasConfirmedLanguage = true;
        _isChangingLanguage = false;
      });
    }
  }

  Future<void> _requestCode() async {
    final mobile = _phone.text.trim();
    final useHindi = ref.read(preferencesProvider).useHindi;
    if (!RegExp(r'^[0-9]{10}$').hasMatch(mobile)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            localizedText(
              'Enter a valid 10-digit mobile number.',
              'सही 10 अंकों का मोबाइल नंबर लिखें।',
              useHindi: useHindi,
            ),
          ),
        ),
      );
      return;
    }
    final sent = await ref
        .read(authControllerProvider)
        .requestOtp('+91$mobile');
    if (sent && mounted) _codeFocus.requestFocus();
  }

  Future<void> _signIn() async {
    final success = await ref
        .read(authControllerProvider)
        .submitOtp(_code.text.trim());
    if (success && mounted) context.go('/home');
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final preferences = ref.watch(preferencesProvider);
    final useHindi = preferences.useHindi;
    final choosingLanguage = !_hasConfirmedLanguage || _isChangingLanguage;
    final selectedHindi = _didChooseLanguage ? _selectedHindi : useHindi;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: preferences.isLoaded
              ? SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _BrandHeader(useHindi: useHindi),
                        const SizedBox(height: 32),
                        if (choosingLanguage)
                          _buildLanguageStep(context, useHindi, selectedHindi)
                        else
                          _buildSignInStep(context, auth, useHindi),
                      ],
                    ),
                  ),
                )
              : const CircularProgressIndicator(),
        ),
      ),
    );
  }

  Widget _buildLanguageStep(
    BuildContext context,
    bool useHindi,
    bool selectedHindi,
  ) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '1  ·  ${localizedText('Choose your language', 'अपनी भाषा चुनें', useHindi: useHindi)}',
          style: Theme.of(context).textTheme.headlineSmall
              ?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        Text(
          localizedText(
            'You can change this anytime in your account.',
            'आप इसे अपने खाते में कभी भी बदल सकते हैं।',
            useHindi: useHindi,
          ),
          style: Theme.of(context).textTheme.bodyLarge
              ?.copyWith(color: colors.onSurfaceVariant),
        ),
        const SizedBox(height: 20),
        _LanguageChoiceCard(
          title: 'English',
          subtitle: 'Continue in English',
          selected: !selectedHindi,
          onTap: () => setState(() {
            _selectedHindi = false;
            _didChooseLanguage = true;
          }),
        ),
        const SizedBox(height: 12),
        _LanguageChoiceCard(
          title: 'हिन्दी',
          subtitle: 'हिंदी में आगे बढ़ें',
          selected: selectedHindi,
          onTap: () => setState(() {
            _selectedHindi = true;
            _didChooseLanguage = true;
          }),
        ),
        const SizedBox(height: 22),
        FilledButton.icon(
          onPressed: _continueWithLanguage,
          icon: const Icon(Icons.arrow_forward_rounded),
          label: Text(
            localizedText('Continue', 'आगे बढ़ें', useHindi: useHindi),
          ),
        ),
      ],
    );
  }

  Widget _buildSignInStep(
    BuildContext context,
    AuthController auth,
    bool useHindi,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '2  ·  ${localizedText('Sign in with your mobile', 'मोबाइल से लॉगिन करें', useHindi: useHindi)}',
                style: Theme.of(context).textTheme.headlineSmall
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
            TextButton(
              onPressed: () => setState(() {
                _didChooseLanguage = false;
                _isChangingLanguage = true;
              }),
              child: Text(
                localizedText('Language', 'भाषा', useHindi: useHindi),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          localizedText(
            'We will send a one-time sign-in code to your number.',
            'आपके नंबर पर एक बार इस्तेमाल होने वाला लॉगिन कोड भेजेंगे।',
            useHindi: useHindi,
          ),
          style: Theme.of(context).textTheme.bodyLarge
              ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 20),
        TextField(
          controller: _phone,
          keyboardType: TextInputType.phone,
          textInputAction: auth.challengeId == null
              ? TextInputAction.done
              : TextInputAction.next,
          maxLength: 10,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(
            labelText: localizedText(
              'Mobile number',
              'मोबाइल नंबर',
              useHindi: useHindi,
            ),
            prefixIcon: const Icon(Icons.phone_outlined),
            prefixText: '+91  ',
            hintText: '98765 43210',
            helperText: localizedText(
              'Enter your 10-digit Indian mobile number',
              'अपना 10 अंकों का भारतीय मोबाइल नंबर लिखें',
              useHindi: useHindi,
            ),
            counterText: '',
          ),
        ),
        const SizedBox(height: 14),
        if (auth.challengeId == null)
          FilledButton.icon(
            onPressed: auth.isBusy ? null : _requestCode,
            icon: auth.isBusy
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.sms_outlined),
            label: Text(
              localizedText(
                'Send sign-in code',
                'लॉगिन कोड भेजें',
                useHindi: useHindi,
              ),
            ),
          )
        else ...[
          TextField(
            controller: _code,
            focusNode: _codeFocus,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            maxLength: 6,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(
              labelText: localizedText(
                '6-digit code',
                '6 अंकों का कोड',
                useHindi: useHindi,
              ),
              prefixIcon: const Icon(Icons.lock_outline),
              counterText: '',
            ),
            onSubmitted: (_) => _signIn(),
          ),
          if (auth.developmentCode != null) ...[
            const SizedBox(height: 10),
            Card(
              color: Theme.of(context).colorScheme.tertiaryContainer,
              child: ListTile(
                leading: const Icon(Icons.science_outlined),
                title: Text(
                  localizedText(
                    'Development demo code',
                    'डेवलपमेंट डेमो कोड',
                    useHindi: useHindi,
                  ),
                ),
                subtitle: Text(
                  auth.developmentCode!,
                  style: Theme.of(context).textTheme.titleLarge
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                trailing: IconButton(
                  tooltip: localizedText(
                    'Copy code',
                    'कोड कॉपी करें',
                    useHindi: useHindi,
                  ),
                  onPressed: () async {
                    await Clipboard.setData(
                      ClipboardData(text: auth.developmentCode!),
                    );
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            localizedText(
                              'Code copied.',
                              'कोड कॉपी हो गया।',
                              useHindi: useHindi,
                            ),
                          ),
                        ),
                      );
                    }
                  },
                  icon: const Icon(Icons.copy),
                ),
              ),
            ),
          ],
          const SizedBox(height: 14),
          FilledButton(
            onPressed: auth.isBusy ? null : _signIn,
            child: auth.isBusy
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(
                    localizedText('Continue', 'आगे बढ़ें', useHindi: useHindi),
                  ),
          ),
          TextButton(
            onPressed: auth.isBusy ? null : _requestCode,
            child: Text(
              localizedText(
                'Send a new code',
                'नया कोड भेजें',
                useHindi: useHindi,
              ),
            ),
          ),
        ],
        if (auth.error != null) ...[
          const SizedBox(height: 12),
          Text(
            auth.error!,
            textAlign: TextAlign.center,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ],
        const SizedBox(height: 22),
        Text(
          localizedText(
            'Development mode displays a demo OTP here. No SMS is sent.',
            'डेवलपमेंट में डेमो OTP यहीं दिखेगा। SMS नहीं भेजा जाता।',
            useHindi: useHindi,
          ),
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}

class _BrandHeader extends StatelessWidget {
  const _BrandHeader({required this.useHindi});

  final bool useHindi;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      children: [
        Container(
          width: 84,
          height: 84,
          decoration: BoxDecoration(
            color: colors.primaryContainer,
            borderRadius: BorderRadius.circular(26),
          ),
          child: Icon(
            Icons.storefront_rounded,
            size: 46,
            color: colors.primary,
          ),
        ),
        const SizedBox(height: 16),
        Text(
          localizedText(
            'Local Shops Marketplace',
            'आपके पास की दुकानें',
            useHindi: useHindi,
          ),
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineSmall
              ?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.location_on_outlined, size: 18, color: colors.primary),
            const SizedBox(width: 4),
            Text(
              localizedText(
                'Delta 1, Greater Noida',
                'डेल्टा 1, ग्रेटर नोएडा',
                useHindi: useHindi,
              ),
              style: Theme.of(context).textTheme.titleSmall
                  ?.copyWith(color: colors.onSurfaceVariant),
            ),
          ],
        ),
      ],
    );
  }
}

class _LanguageChoiceCard extends StatelessWidget {
  const _LanguageChoiceCard({
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      color: selected ? colors.primaryContainer : null,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          child: Row(
            children: [
              Icon(
                selected
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
                color: selected ? colors.primary : colors.onSurfaceVariant,
                size: 26,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: Theme.of(context).textTheme.titleLarge
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
