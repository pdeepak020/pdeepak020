import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/providers.dart';
import '../widgets/common.dart';
import '../widgets/register_forms.dart';

/// Lets a signed-in customer turn their account into a shop.
class RegisterShopScreen extends ConsumerWidget {
  const RegisterShopScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tr = ref.tr;
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Register your shop', 'अपनी दुकान जोड़ें')),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              tr(
                'This number will become a shopkeeper account.',
                'यह नंबर दुकानदार खाता बन जाएगा।',
              ),
            ),
            const SizedBox(height: 16),
            ShopRegistrationForm(
              ownerName: ref.read(authControllerProvider).user?.name ?? '',
              onSubmit: (details) => tryAction(context, () async {
                await ref
                    .read(apiClientProvider)
                    .post('/shops/register', body: details);
                // The router now opens the shopkeeper pages.
                await ref.read(authControllerProvider).refreshUser();
              }),
            ),
          ],
        ),
      ),
    );
  }
}
