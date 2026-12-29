import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/providers.dart';
import '../core/texts.dart';
import '../screens/orders_screen.dart';

/// Opens notices on top of any workspace.
class NotificationsButton extends ConsumerWidget {
  const NotificationsButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread =
        ref
            .watch(notificationsProvider)
            .valueOrNull
            ?.where((notice) => !notice.isRead)
            .length ??
        0;
    return IconButton(
      tooltip: ref.tr('Notifications', 'सूचनाएँ'),
      onPressed: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (context) => const NotificationsScreen(),
        ),
      ),
      icon: Badge(
        isLabelVisible: unread > 0,
        label: Text('$unread'),
        child: const Icon(Icons.notifications_outlined),
      ),
    );
  }
}

/// Language switch and sign-out for workspaces without an account page.
class AccountActions extends ConsumerWidget {
  const AccountActions({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final preferences = ref.watch(preferencesProvider);
    final useHindi = preferences.useHindi;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const NotificationsButton(),
        TextButton(
          onPressed: () => ref.read(preferencesProvider).setLanguage(!useHindi),
          child: Text(useHindi ? 'English' : 'हिन्दी'),
        ),
        IconButton(
          tooltip: localizedText('Sign out', 'लॉग आउट', useHindi: useHindi),
          // The router returns to the login page once the session is gone.
          onPressed: () => ref.read(authControllerProvider).signOut(),
          icon: const Icon(Icons.logout_rounded),
        ),
      ],
    );
  }
}
