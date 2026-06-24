import 'dart:convert';
import 'dart:io';

import 'package:disk_space_2/disk_space_2.dart';
import 'package:path_provider/path_provider.dart';

/// Enforces install-time storage requirements from the implementation plan.
abstract final class StorageEnforcer {
  static const minFreeSpaceGb = 30;
  static const reserveSpaceGb = 25;
  static const reservationMarkerName = '.image_storage_reservation.json';

  static bool get skipChecks =>
      const bool.fromEnvironment('INTEGRATION_TEST') ||
      const bool.fromEnvironment('SKIP_STORAGE_CHECK');

  static int get minFreeSpaceMb => minFreeSpaceGb * 1024;
  static int get reserveSpaceMb => reserveSpaceGb * 1024;

  /// Returns free space in megabytes, or null when the platform cannot report it.
  static Future<int?> freeSpaceMb() async {
    if (skipChecks) {
      return minFreeSpaceMb;
    }
    final freeMb = await DiskSpace.getFreeDiskSpace;
    return freeMb?.round();
  }

  static Future<StorageCheckResult> checkFreeSpace() async {
    if (skipChecks) {
      return StorageCheckResult(
        passed: true,
        freeMb: minFreeSpaceMb,
        requiredMb: minFreeSpaceMb,
      );
    }

    final freeMb = await freeSpaceMb();
    if (freeMb == null) {
      return StorageCheckResult(
        passed: false,
        freeMb: null,
        requiredMb: minFreeSpaceMb,
        message: 'Could not read device storage. Free at least $minFreeSpaceGb GB to continue.',
      );
    }

    final passed = freeMb >= minFreeSpaceMb;
    return StorageCheckResult(
      passed: passed,
      freeMb: freeMb,
      requiredMb: minFreeSpaceMb,
      message: passed
          ? null
          : 'Only ${_formatGb(freeMb)} GB free. At least $minFreeSpaceGb GB is required.',
    );
  }

  /// Records a 25 GB reservation marker when local image storage is selected.
  ///
  /// We do not write 25 GB of filler data — that would be slow, wasteful, and
  /// risky on mobile devices. The marker documents intent; uploads should
  /// enforce the cap separately.
  static Future<ReservationResult> reserveSpace() async {
    if (skipChecks) {
      return ReservationResult(success: true, reservedMb: reserveSpaceMb);
    }

    final check = await checkFreeSpace();
    if (!check.passed) {
      return ReservationResult(
        success: false,
        reservedMb: 0,
        message: check.message ?? 'Insufficient free space for reservation.',
      );
    }

    final freeMb = check.freeMb ?? 0;
    if (freeMb < minFreeSpaceMb) {
      return ReservationResult(
        success: false,
        reservedMb: 0,
        message: 'Need at least $minFreeSpaceGb GB free before reserving $reserveSpaceGb GB.',
      );
    }

    try {
      final dir = await getApplicationDocumentsDirectory();
      final marker = File('${dir.path}/$reservationMarkerName');
      await marker.writeAsString(
        jsonEncode({
          'reservedMb': reserveSpaceMb,
          'createdAt': DateTime.now().toUtc().toIso8601String(),
          'strategy': 'marker',
        }),
      );
      return ReservationResult(success: true, reservedMb: reserveSpaceMb);
    } catch (error) {
      return ReservationResult(
        success: false,
        reservedMb: 0,
        message: 'Failed to reserve local storage: $error',
      );
    }
  }

  static Future<bool> hasActiveReservation() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/$reservationMarkerName').exists();
  }

  static String _formatGb(int mb) => (mb / 1024).toStringAsFixed(1);
}

class StorageCheckResult {
  const StorageCheckResult({
    required this.passed,
    required this.freeMb,
    required this.requiredMb,
    this.message,
  });

  final bool passed;
  final int? freeMb;
  final int requiredMb;
  final String? message;
}

class ReservationResult {
  const ReservationResult({
    required this.success,
    required this.reservedMb,
    this.message,
  });

  final bool success;
  final int reservedMb;
  final String? message;
}
