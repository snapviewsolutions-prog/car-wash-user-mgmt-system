import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/di/session_controller.dart';

class ScanDeviceQrScreen extends ConsumerStatefulWidget {
  const ScanDeviceQrScreen({super.key});

  @override
  ConsumerState<ScanDeviceQrScreen> createState() => _ScanDeviceQrScreenState();
}

class _ScanDeviceQrScreenState extends ConsumerState<ScanDeviceQrScreen> {
  bool _processing = false;

  Future<void> _onDetect(BarcodeCapture capture) async {
    if (_processing) {
      return;
    }
    final value = capture.barcodes.firstOrNull?.rawValue;
    if (value == null || value.trim().isEmpty) {
      return;
    }

    setState(() => _processing = true);
    await ref.read(sessionControllerProvider.notifier).completeQrEnrollment(value);
    if (!mounted) {
      return;
    }

    final error = ref.read(sessionControllerProvider).errorMessage;
    if (error == null) {
      Navigator.of(context).pop();
      return;
    }

    setState(() => _processing = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(error)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Scan owner QR')),
      body: Stack(
        children: [
          MobileScanner(
            onDetect: _onDetect,
          ),
          if (_processing)
            const ColoredBox(
              color: Color(0x88000000),
              child: Center(child: CircularProgressIndicator()),
            ),
          const Positioned(
            left: 16,
            right: 16,
            bottom: 24,
            child: Text(
              'Point the camera at the Connect Device QR shown in owner Settings.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }
}
