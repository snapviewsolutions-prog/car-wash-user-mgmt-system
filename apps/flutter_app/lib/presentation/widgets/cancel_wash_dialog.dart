import 'package:flutter/material.dart';

class CancelWashMarker {
  const CancelWashMarker();
}

Future<bool> confirmCancelWash(
  BuildContext context, {
  required String plateLabel,
}) {
  return showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Cancel wash?'),
          content: Text(
            'Cancel the wash for $plateLabel? No payment will be charged.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Keep wash'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.error,
              ),
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Cancel wash'),
            ),
          ],
        ),
      ).then((value) => value ?? false);
}
