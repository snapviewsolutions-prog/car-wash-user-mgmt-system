import 'package:url_launcher/url_launcher.dart';

import '../notification_adapter.dart';

class WhatsAppNotificationAdapter implements NotificationAdapter {
  @override
  Future<void> sendWhatsApp({required String message}) async {
    final uri = Uri.parse('https://wa.me/?text=${Uri.encodeComponent(message)}');
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched) {
      throw Exception('Could not open WhatsApp');
    }
  }
}
