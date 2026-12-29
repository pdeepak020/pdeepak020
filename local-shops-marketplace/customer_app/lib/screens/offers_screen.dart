import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/providers.dart';
import '../widgets/common.dart';
import '../widgets/product_card.dart';

class OffersScreen extends ConsumerWidget {
  const OffersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tr = ref.tr;
    return Scaffold(
      appBar: AppBar(title: Text(tr("Today's offers", 'आज के ऑफ़र'))),
      body: AsyncPanel(
        value: ref.watch(catalogueHomeProvider),
        onRetry: () => ref.invalidate(catalogueHomeProvider),
        builder: (home) {
          final deals = home.rails['deals'] ?? const [];
          if (deals.isEmpty) {
            return EmptyPanel(
              title: tr('No offers right now', 'अभी कोई ऑफ़र नहीं है'),
              message: tr(
                'Check back later for prices below MRP.',
                'MRP से कम दाम के लिए बाद में देखें।',
              ),
              icon: Icons.local_offer_outlined,
            );
          }
          return CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                sliver: ProductGrid(items: deals),
              ),
            ],
          );
        },
      ),
    );
  }
}
