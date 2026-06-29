import 'package:url_launcher/url_launcher.dart';

import '../notification_adapter.dart';

class WhatsAppNotificationAdapter implements NotificationAdapter {
  @override
  Future<void> sendWhatsApp({required String message, String? phone}) async {
    final digits = phone?.replaceAll(RegExp(r'\D'), '') ?? '';
    final normalized = digits.length > 10 ? digits.substring(digits.length - 10) : digits;
    final base = normalized.length == 10 ? 'https://wa.me/91$normalized' : 'https://wa.me/';
    final uri = Uri.parse('$base?text=${Uri.encodeComponent(message)}');
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched) {
      throw Exception('Could not open WhatsApp');
    }
  }
}
