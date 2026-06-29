import 'package:shared_preferences/shared_preferences.dart';

/// Tracks which jobs have had the WhatsApp handoff opened (device-local).
class WhatsAppSentStore {
  WhatsAppSentStore._();

  static String _completionKey(String jobId) => 'whatsapp_sent_$jobId';

  static String _startKey(String jobId) => 'whatsapp_start_sent_$jobId';

  static Future<bool> wasSent(String jobId) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_completionKey(jobId)) ?? false;
  }

  static Future<void> markSent(String jobId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_completionKey(jobId), true);
  }

  static Future<bool> wasStartSent(String jobId) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_startKey(jobId)) ?? false;
  }

  static Future<void> markStartSent(String jobId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_startKey(jobId), true);
  }

  static Future<void> clearStartSent(String jobId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_startKey(jobId));
  }
}
