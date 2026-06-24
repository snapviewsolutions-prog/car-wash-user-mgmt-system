import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'cancel_wash_dialog.dart';
import '../../domain/entities/job.dart';
import '../../domain/entities/payment_method.dart';

class JobPaymentResult {
  const JobPaymentResult({
    required this.paymentMethod,
    required this.amountPaid,
    this.cashAmount,
    this.upiAmount,
  });

  final String paymentMethod;
  final num amountPaid;
  final num? cashAmount;
  final num? upiAmount;
}

Future<Object?> showJobPaymentDialog(
  BuildContext context, {
  required Job job,
}) {
  return showDialog<Object>(
    context: context,
    builder: (context) => JobPaymentDialog(job: job),
  );
}

class JobPaymentDialog extends StatefulWidget {
  const JobPaymentDialog({required this.job, super.key});

  final Job job;

  @override
  State<JobPaymentDialog> createState() => _JobPaymentDialogState();
}

class _JobPaymentDialogState extends State<JobPaymentDialog> {
  late final TextEditingController _amountController;
  late final TextEditingController _cashController;
  late final TextEditingController _upiController;
  bool _showMixedSplit = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final defaultAmount = widget.job.price?.toString() ?? '';
    _amountController = TextEditingController(text: defaultAmount);
    _cashController = TextEditingController();
    _upiController = TextEditingController();
  }

  @override
  void dispose() {
    _amountController.dispose();
    _cashController.dispose();
    _upiController.dispose();
    super.dispose();
  }

  num? _parseAmount(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      return null;
    }
    return num.tryParse(trimmed);
  }

  void _submit(String paymentMethod) {
    final amount = _parseAmount(_amountController.text);
    if (amount == null || amount <= 0) {
      setState(() => _error = 'Enter a valid amount to pay.');
      return;
    }

    num? cashAmount;
    num? upiAmount;

    if (paymentMethod == PaymentMethod.upiCash) {
      cashAmount = _parseAmount(_cashController.text);
      upiAmount = _parseAmount(_upiController.text);
      if (cashAmount == null ||
          upiAmount == null ||
          cashAmount <= 0 ||
          upiAmount <= 0) {
        setState(() => _error = 'Enter both cash and UPI amounts.');
        return;
      }
      if ((cashAmount + upiAmount - amount).abs() >= 0.01) {
        setState(
          () => _error =
              'Cash and UPI amounts must add up to ₹${amount.toString()}.',
        );
        return;
      }
    }

    Navigator.of(context).pop(
      JobPaymentResult(
        paymentMethod: paymentMethod,
        amountPaid: amount,
        cashAmount: cashAmount,
        upiAmount: upiAmount,
      ),
    );
  }

  void _selectMixedPayment() {
    setState(() {
      _showMixedSplit = true;
      _error = null;
    });
  }

  Future<void> _cancelEntry() async {
    final confirmed = await confirmCancelWash(
      context,
      plateLabel: widget.job.displayPlate,
    );
    if (!confirmed || !mounted) {
      return;
    }
    Navigator.of(context).pop(const CancelWashMarker());
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return AlertDialog(
      title: const Text('Complete Payment'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.job.displayPlate,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            if (widget.job.jobType != null) ...[
              const SizedBox(height: 4),
              Text(
                widget.job.jobType!,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
              ),
            ],
            const SizedBox(height: 16),
            TextField(
              controller: _amountController,
              decoration: const InputDecoration(
                labelText: 'Amount to Pay (₹)',
                border: OutlineInputBorder(),
              ),
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
              ],
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: colorScheme.primary,
              ),
              onChanged: (_) {
                if (_error != null) {
                  setState(() => _error = null);
                }
              },
            ),
            if (_showMixedSplit) ...[
              const SizedBox(height: 16),
              TextField(
                controller: _cashController,
                decoration: const InputDecoration(
                  labelText: 'Cash amount (₹)',
                  border: OutlineInputBorder(),
                ),
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
                ],
                onChanged: (_) {
                  if (_error != null) {
                    setState(() => _error = null);
                  }
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _upiController,
                decoration: const InputDecoration(
                  labelText: 'UPI amount (₹)',
                  border: OutlineInputBorder(),
                ),
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
                ],
                onChanged: (_) {
                  if (_error != null) {
                    setState(() => _error = null);
                  }
                },
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: TextStyle(color: colorScheme.error),
              ),
            ],
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: FilledButton(
                    onPressed: () => _submit(PaymentMethod.cash),
                    child: const Text('Paid Cash'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF8B5CF6),
                    ),
                    onPressed: () => _submit(PaymentMethod.upi),
                    child: const Text('Paid UPI'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (_showMixedSplit)
              FilledButton.tonal(
                onPressed: () => _submit(PaymentMethod.upiCash),
                child: const Text('Confirm UPI + Cash'),
              )
            else
              OutlinedButton(
                onPressed: _selectMixedPayment,
                child: const Text('UPI + Cash'),
              ),
            const SizedBox(height: 16),
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: colorScheme.error,
                side: BorderSide(color: colorScheme.error),
              ),
              onPressed: _cancelEntry,
              child: const Text('Cancel Entry'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
    );
  }
}
