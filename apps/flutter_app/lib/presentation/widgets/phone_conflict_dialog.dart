import 'package:flutter/material.dart';

Future<bool> showPhoneConflictDialog(
  BuildContext context, {
  required String message,
  String? displayName,
  String? maskedPrimaryPhone,
}) {
  return showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      return AlertDialog(
        title: const Text('Phone already linked'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(message),
            if (displayName != null) ...[
              const SizedBox(height: 12),
              Text('Account: $displayName'),
            ],
            if (maskedPrimaryPhone != null) ...[
              const SizedBox(height: 4),
              Text('Primary: $maskedPrimaryPhone'),
            ],
            const SizedBox(height: 12),
            const Text(
              'Remove this number from the secondary list on the existing account, '
              'or add the vehicle to that customer instead.',
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Go back'),
          ),
        ],
      );
    },
  ).then((value) => value ?? false);
}
