import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/texts.dart';
import 'common.dart';

/// Opens WhatsApp with a message ready. The person still has to press send.
Future<void> openWhatsApp(
  BuildContext context,
  Tr tr, {
  required String phone,
  required String message,
}) async {
  var opened = false;
  try {
    opened = await launchUrl(
      Uri.https('wa.me', '/${phone.replaceAll(RegExp(r'\D'), '')}', {
        'text': message,
      }),
      mode: LaunchMode.externalApplication,
    );
  } catch (_) {
    // Reported below, like any other failure to open.
  }
  if (!opened && context.mounted) {
    showMessage(
      context,
      tr('WhatsApp could not be opened.', 'WhatsApp नहीं खुल सका।'),
    );
  }
}
