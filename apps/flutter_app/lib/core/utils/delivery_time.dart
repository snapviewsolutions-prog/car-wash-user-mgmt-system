import '../../domain/entities/job.dart';

/// Formats ISO-8601 timestamps for queue deadline display.
String formatDeliveryTime(String? isoTimestamp) {
  if (isoTimestamp == null || isoTimestamp.isEmpty) {
    return '';
  }
  final parsed = DateTime.parse(isoTimestamp).toLocal();
  final hour = parsed.hour.toString().padLeft(2, '0');
  final minute = parsed.minute.toString().padLeft(2, '0');
  return '$hour:$minute';
}

String deliveryLabel(Job job) {
  if (job.isImmediate == true || job.requestedDeliveryAt == null) {
    final expected = formatDeliveryTime(job.expectedDeliveryAt);
    return expected.isEmpty ? 'Immediate' : 'Expected by $expected';
  }
  return 'Due by ${formatDeliveryTime(job.requestedDeliveryAt)}';
}
