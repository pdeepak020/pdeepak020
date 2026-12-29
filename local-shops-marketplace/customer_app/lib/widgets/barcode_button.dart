import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../core/providers.dart';
import '../services/barcode.dart';
import 'common.dart';

/// Takes a photo of a pack and returns its barcode. Hidden on the web, where
/// the code is typed instead.
class BarcodeButton extends ConsumerWidget {
  const BarcodeButton({required this.onCode, super.key});

  final ValueChanged<String> onCode;

  Future<void> _scan(BuildContext context, WidgetRef ref) async {
    final tr = ref.trNow;
    String? code;
    try {
      final image = await ImagePicker().pickImage(source: ImageSource.camera);
      if (image == null) return;
      code = await readBarcode(image);
    } catch (_) {
      // Handled like a photo without a barcode.
    }
    if (!context.mounted) return;
    if (code == null) {
      showMessage(
        context,
        tr(
          'No barcode found. Hold the pack closer or type the number.',
          'बारकोड नहीं मिला। पैकेट पास लाएँ या नंबर लिखें।',
        ),
      );
    } else {
      onCode(code);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => kIsWeb
      ? const SizedBox.shrink()
      : IconButton(
          tooltip: ref.tr('Scan barcode', 'बारकोड स्कैन करें'),
          onPressed: () => _scan(context, ref),
          icon: const Icon(Icons.qr_code_scanner_rounded),
        );
}
