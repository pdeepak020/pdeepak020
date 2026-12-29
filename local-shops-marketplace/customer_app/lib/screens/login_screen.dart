import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/providers.dart';
import '../core/texts.dart';
import '../widgets/register_forms.dart';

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
  String? _selectedRole;
  bool _isNew = false;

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
    if (_selectedRole == null) return;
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

  // The router opens the matching home page as soon as sign-in succeeds.
  Future<void> _signIn() async {
    final success = await ref
        .read(authControllerProvider)
        .submitOtp(_code.text.trim(), expectedRole: _selectedRole);
    if (!success && mounted) _code.clear();
  }

  void _chooseRole(String? role) {
    ref.read(authControllerProvider).clearChallenge();
    setState(() {
      _code.clear();
      _selectedRole = role;
      _isNew = false;
    });
  }

  String _roleName(String? role, bool useHindi) => switch (role) {
    'shopkeeper' => localizedText('Shopkeeper', 'दुकानदार', useHindi: useHindi),
    'rider' => localizedText('Rider', 'राइडर', useHindi: useHindi),
    'admin' => localizedText('Admin', 'एडमिन', useHindi: useHindi),
    _ => localizedText('Customer', 'ग्राहक', useHindi: useHindi),
  };

  String _mismatchMessage(String actualRole, bool useHindi) {
    final name = _roleName(actualRole, useHindi);
    return localizedText(
      'This number is registered as: $name. Go back and choose that account type.',
      'यह नंबर इस खाते के लिए दर्ज है: $name। वापस जाकर वही खाता चुनें।',
      useHindi: useHindi,
    );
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
                        _BrandHeader(
                          useHindi: choosingLanguage ? selectedHindi : useHindi,
                        ),
                        const SizedBox(height: 32),
                        if (choosingLanguage)
                          _buildLanguageStep(context, selectedHindi)
                        else if (_selectedRole == null)
                          _buildRoleStep(context, useHindi)
                        else if (auth.canRegister)
                          _buildRegisterStep(context, auth)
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

  Widget _buildLanguageStep(BuildContext context, bool selectedHindi) {
    // Show this page in the language being chosen, before it is saved.
    final useHindi = selectedHindi;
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

  Widget _buildRoleStep(BuildContext context, bool useHindi) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '2  ·  ${localizedText('Who is signing in?', 'कौन लॉगिन कर रहा है?', useHindi: useHindi)}',
          style: Theme.of(context).textTheme.headlineSmall
              ?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 20),
        _AccountTypeCard(
          title: _roleName('customer', useHindi),
          subtitle: localizedText(
            'Order from nearby shops',
            'पास की दुकानों से सामान लें',
            useHindi: useHindi,
          ),
          icon: Icons.shopping_bag_outlined,
          onTap: () => _chooseRole('customer'),
        ),
        const SizedBox(height: 12),
        _AccountTypeCard(
          title: _roleName('shopkeeper', useHindi),
          subtitle: localizedText(
            'Manage your shop',
            'अपनी दुकान चलाएँ',
            useHindi: useHindi,
          ),
          icon: Icons.storefront_outlined,
          onTap: () => _chooseRole('shopkeeper'),
        ),
        const SizedBox(height: 12),
        _AccountTypeCard(
          title: _roleName('rider', useHindi),
          subtitle: localizedText(
            'Deliver orders',
            'सामान पहुँचाएँ',
            useHindi: useHindi,
          ),
          icon: Icons.delivery_dining_outlined,
          onTap: () => _chooseRole('rider'),
        ),
        const SizedBox(height: 18),
        TextButton(
          onPressed: () => _chooseRole('admin'),
          child: Text(
            '${_roleName('admin', useHindi)} ${localizedText('sign-in', 'लॉगिन', useHindi: useHindi)}',
          ),
        ),
        TextButton.icon(
          onPressed: () => setState(() {
            _didChooseLanguage = false;
            _isChangingLanguage = true;
          }),
          icon: const Icon(Icons.arrow_back_rounded),
          label: Text(
            localizedText('Change language', 'भाषा बदलें', useHindi: useHindi),
          ),
        ),
      ],
    );
  }

  /// The phone is confirmed but new, so ask for the shop or rider details.
  Widget _buildRegisterStep(BuildContext context, AuthController auth) {
    final tr = ref.tr;
    final text = Theme.of(context).textTheme;
    final isRider = _selectedRole == 'rider';
    Future<void> register(Map<String, Object?> details) =>
        auth.register(_selectedRole!, details);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => _chooseRole(null),
            icon: const Icon(Icons.arrow_back_rounded),
            label: Text(tr('Change account type', 'खाता बदलें')),
          ),
        ),
        Text(
          isRider
              ? tr('Register as a rider', 'राइडर रजिस्टर करें')
              : tr('Register your shop', 'अपनी दुकान रजिस्टर करें'),
          style: text.headlineSmall,
        ),
        const SizedBox(height: 6),
        Text(
          isRider
              ? tr(
                  '+91 ${_phone.text} is confirmed. Enter your rider ID once. Next time, only your phone is needed.',
                  '+91 ${_phone.text} पक्का हो गया। राइडर ID एक बार लिखें। अगली बार सिर्फ़ फ़ोन से लॉगिन होगा।',
                )
              : tr(
                  '+91 ${_phone.text} is confirmed and has no shop yet. Fill this once. Next time, only your phone is needed.',
                  '+91 ${_phone.text} पक्का हो गया, इस पर अभी कोई दुकान नहीं है। यह एक बार भरें। अगली बार सिर्फ़ फ़ोन से लॉगिन होगा।',
                ),
          style: text.bodyLarge,
        ),
        const SizedBox(height: 18),
        if (isRider)
          RiderRegistrationForm(onSubmit: register)
        else
          ShopRegistrationForm(onSubmit: register),
        if (auth.error != null) ...[
          const SizedBox(height: 12),
          Text(
            auth.error!,
            textAlign: TextAlign.center,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ],
      ],
    );
  }

  /// What a new shopkeeper or rider should keep ready.
  String _newAccountHelp() => _selectedRole == 'rider'
      ? ref.tr(
          'Keep your rider ID ready. The admin gives it to you. First we confirm your phone.',
          'अपनी राइडर ID पास रखें, यह एडमिन देता है। पहले आपका फ़ोन पक्का करेंगे।',
        )
      : ref.tr(
          'Keep your shop address and GST number (or PAN) ready. First we confirm your phone.',
          'दुकान का पता और GST नंबर (या PAN) पास रखें। पहले आपका फ़ोन पक्का करेंगे।',
        );

  Widget _buildSignInStep(
    BuildContext context,
    AuthController auth,
    bool useHindi,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: auth.isBusy ? null : () => _chooseRole(null),
            icon: const Icon(Icons.arrow_back_rounded),
            label: Text(
              localizedText(
                'Change account type',
                'खाता बदलें',
                useHindi: useHindi,
              ),
            ),
          ),
        ),
        Text(
          '3  ·  ${_roleName(_selectedRole, useHindi)} ${localizedText('sign-in', 'लॉगिन', useHindi: useHindi)}',
          style: Theme.of(context).textTheme.headlineSmall
              ?.copyWith(fontWeight: FontWeight.w800),
        ),
        if (_selectedRole == 'shopkeeper' || _selectedRole == 'rider') ...[
          const SizedBox(height: 14),
          SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(
                value: false,
                label: Text(
                  localizedText('Login', 'लॉगिन', useHindi: useHindi),
                ),
              ),
              ButtonSegment(
                value: true,
                label: Text(
                  localizedText(
                    'New? Register',
                    'नए हैं? जुड़ें',
                    useHindi: useHindi,
                  ),
                ),
              ),
            ],
            selected: {_isNew},
            onSelectionChanged: (value) => setState(() => _isNew = value.first),
          ),
          const SizedBox(height: 6),
        ],
        const SizedBox(height: 8),
        Text(
          _isNew
              ? _newAccountHelp()
              : localizedText(
                  'We will send a one-time sign-in code to your number.',
                  'आपके नंबर पर एक बार इस्तेमाल होने वाला लॉगिन कोड भेजेंगे।',
                  useHindi: useHindi,
                ),
          style: Theme.of(context).textTheme.bodyLarge
              ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 18),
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
        if (auth.error != null || auth.mismatchedRole != null) ...[
          const SizedBox(height: 12),
          Text(
            auth.mismatchedRole != null
                ? _mismatchMessage(auth.mismatchedRole!, useHindi)
                : auth.error!,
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
          'MarketPlace',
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
            Flexible(
              child: Text(
                localizedText(
                  'Delta 1, Greater Noida',
                  'डेल्टा 1, ग्रेटर नोएडा',
                  useHindi: useHindi,
                ),
                style: Theme.of(context).textTheme.titleSmall
                    ?.copyWith(color: colors.onSurfaceVariant),
              ),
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

class _AccountTypeCard extends StatelessWidget {
  const _AccountTypeCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      child: ListTile(
        onTap: onTap,
        minVerticalPadding: 18,
        leading: Icon(icon, color: colors.primary, size: 32),
        title: Text(
          title,
          style: Theme.of(context).textTheme.titleLarge
              ?.copyWith(fontWeight: FontWeight.w800),
        ),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right_rounded),
      ),
    );
  }
}
