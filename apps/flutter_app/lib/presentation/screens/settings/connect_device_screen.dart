import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../core/di/providers.dart';

final deviceEnrollmentProvider =
    FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
  final dataStore = ref.watch(dataStoreAdapterProvider);
  return dataStore.createDeviceEnrollment();
});

class ConnectDeviceScreen extends ConsumerWidget {
  const ConnectDeviceScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enrollmentAsync = ref.watch(deviceEnrollmentProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Connect device')),
      body: enrollmentAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text('Failed to create QR: $error'),
          ),
        ),
        data: (enrollment) {
          final qrPayload = enrollment['qrPayload'] as String;
          final expiresAt = enrollment['expiresAt'] as String?;
          return SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 360),
                child: Column(
                  children: [
                    Text(
                      'Scan on a new tablet or phone',
                      style: Theme.of(context).textTheme.titleLarge,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Staff can scan this code to connect without SnapView. '
                      'Codes expire in 24 hours.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 24),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: QrImageView(
                          data: qrPayload,
                          version: QrVersions.auto,
                          size: 240,
                        ),
                      ),
                    ),
                    if (expiresAt != null) ...[
                      const SizedBox(height: 16),
                      Text(
                        'Expires: $expiresAt',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                    const SizedBox(height: 16),
                    TextButton(
                      onPressed: () => ref.invalidate(deviceEnrollmentProvider),
                      child: const Text('Generate new QR'),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
