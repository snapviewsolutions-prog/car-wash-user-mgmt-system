import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/di/providers.dart';
import '../../domain/entities/center_service_price.dart';
import '../../domain/entities/job.dart';
import '../../domain/utils/center_service_price_lookup.dart';
import '../screens/jobs/job_queue_screen.dart';
import 'add_vehicle_job_sheet.dart';
import 'job_payment_logic.dart';

export 'job_payment_logic.dart' show PaymentSheetMode, validatePaymentInput;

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

enum _PaymentMode { cash, upi, split }

extension on _PaymentMode {
  PaymentSheetMode get sheetMode => switch (this) {
        _PaymentMode.cash => PaymentSheetMode.cash,
        _PaymentMode.upi => PaymentSheetMode.upi,
        _PaymentMode.split => PaymentSheetMode.split,
      };
}

Future<JobPaymentResult?> showJobPaymentBottomSheet(
  BuildContext context, {
  required WidgetRef ref,
  required Job job,
  List<Job>? vehicleJobs,
}) {
  final jobs = vehicleJobs ?? [job];
  return showModalBottomSheet<JobPaymentResult>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Theme.of(context).colorScheme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (context) => Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.65,
        minChildSize: 0.4,
        maxChildSize: 0.9,
        builder: (context, scrollController) => JobPaymentBottomSheet(
          job: job,
          initialVehicleJobs: jobs,
          scrollController: scrollController,
        ),
      ),
    ),
  );
}

class JobPaymentBottomSheet extends ConsumerStatefulWidget {
  const JobPaymentBottomSheet({
    required this.job,
    required this.initialVehicleJobs,
    required this.scrollController,
    super.key,
  });

  final Job job;
  final List<Job> initialVehicleJobs;
  final ScrollController scrollController;

  @override
  ConsumerState<JobPaymentBottomSheet> createState() =>
      _JobPaymentBottomSheetState();
}

class _JobPaymentBottomSheetState extends ConsumerState<JobPaymentBottomSheet> {
  late final TextEditingController _amountController;
  late final TextEditingController _cashController;
  late final TextEditingController _upiController;
  late List<Job> _vehicleJobs;
  List<CenterServicePrice> _centerPrices = const [];
  _PaymentMode _mode = _PaymentMode.cash;
  String? _error;
  bool _addingService = false;
  bool _pricesLoading = true;

  @override
  void initState() {
    super.initState();
    _vehicleJobs = widget.initialVehicleJobs;
    _amountController = TextEditingController();
    _cashController = TextEditingController();
    _upiController = TextEditingController();
    _loadCenterPrices();
  }

  Future<void> _loadCenterPrices() async {
    try {
      final prices = await ref
          .read(dataStoreAdapterProvider)
          .listCenterServicePrices(widget.job.centerId);
      if (!mounted) {
        return;
      }
      setState(() {
        _centerPrices = prices;
        _pricesLoading = false;
        if (_amountController.text.trim().isEmpty) {
          _amountController.text = _defaultAmountText();
        }
      });
    } catch (_) {
      if (mounted) {
        setState(() => _pricesLoading = false);
      }
    }
  }

  num _linePrice(Job job) {
    final stored = job.price;
    if (stored != null) {
      return stored;
    }
    return lookupPriceForJob(_centerPrices, job);
  }

  String _defaultAmountText() {
    return suggestedTotalForJobPrices(_vehicleJobs, _centerPrices).toString();
  }

  void _syncAmountFromJobs() {
    _amountController.text = _defaultAmountText();
    if (_mode == _PaymentMode.split) {
      _applySplitDefaults();
    }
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

  void _clearError() {
    if (_error != null) {
      setState(() => _error = null);
    }
  }

  void _onModeChanged(Set<_PaymentMode> selection) {
    if (selection.isEmpty) {
      return;
    }
    final mode = selection.first;
    setState(() {
      _mode = mode;
      _error = null;
      if (mode == _PaymentMode.split) {
        _applySplitDefaults();
      }
    });
  }

  num? _totalAmount() {
    final fromField = _parseAmount(_amountController.text);
    if (fromField != null) {
      return fromField;
    }
    return suggestedTotalForJobPrices(_vehicleJobs, _centerPrices);
  }

  num _roundMoney(num value) => (value * 100).round() / 100;

  String _formatSplitAmount(num value) {
    final rounded = _roundMoney(value);
    return rounded == rounded.truncateToDouble()
        ? rounded.toInt().toString()
        : rounded.toStringAsFixed(2);
  }

  void _applySplitDefaults() {
    final total = _totalAmount();
    if (total == null || total <= 0) {
      return;
    }
    final half = total / 2;
    final rounded = _roundMoney(half);
    final remainder = _roundMoney(total - rounded);
    _cashController.text = _formatSplitAmount(rounded);
    _upiController.text = _formatSplitAmount(remainder);
  }

  void _syncSplitCompanion({required bool fromCash, required String value}) {
    final total = _totalAmount();
    if (total == null || total <= 0) {
      return;
    }
    final entered = _parseAmount(value);
    if (entered == null) {
      return;
    }
    final companion = _roundMoney(total - entered);
    final text = _formatSplitAmount(companion);
    if (fromCash) {
      _upiController.text = text;
    } else {
      _cashController.text = text;
    }
  }

  Future<void> _refreshVehicleJobs() async {
    final dataStore = ref.read(dataStoreAdapterProvider);
    final all = await dataStore.listJobs(vehicleId: widget.job.vehicleId);
    final active = all.where((entry) => entry.isActive).toList()
      ..sort((a, b) => (a.createdAt ?? '').compareTo(b.createdAt ?? ''));

    if (!mounted) {
      return;
    }
    setState(() {
      _vehicleJobs = active.isEmpty ? [widget.job] : active;
      _syncAmountFromJobs();
    });
  }

  Future<void> _addService() async {
    setState(() => _addingService = true);
    try {
      await showAddVehicleJobSheet(
        context,
        ref: ref,
        anchorJob: widget.job,
        onAdded: () => ref.invalidate(liveQueueProvider),
      );
      await _refreshVehicleJobs();
    } finally {
      if (mounted) {
        setState(() => _addingService = false);
      }
    }
  }

  void _confirmPayment() {
    final result = validatePaymentInput(
      mode: _mode.sheetMode,
      amountText: _amountController.text,
      cashText: _cashController.text,
      upiText: _upiController.text,
    );

    if (!result.isSuccess) {
      setState(() => _error = result.error);
      return;
    }

    Navigator.of(context).pop(
      JobPaymentResult(
        paymentMethod: result.paymentMethod!,
        amountPaid: result.amountPaid!,
        cashAmount: result.cashAmount,
        upiAmount: result.upiAmount,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final jobs = _vehicleJobs;

    return Column(
      children: [
        const SizedBox(height: 8),
        Container(
          width: 40,
          height: 4,
          decoration: BoxDecoration(
            color: colorScheme.outline,
            borderRadius: BorderRadius.circular(999),
          ),
        ),
        Expanded(
          child: ListView(
            controller: widget.scrollController,
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Complete Payment',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).pop(),
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                widget.job.displayPlate,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
              ),
              const SizedBox(height: 16),
              Text(
                'Services for this vehicle',
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
              ),
              const SizedBox(height: 8),
              ...jobs.map((entry) {
                final type = entry.jobType ?? 'Wash';
                final linePrice = _linePrice(entry);
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      Expanded(child: Text(type)),
                      Text(
                        '₹ $linePrice',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                    ],
                  ),
                );
              }),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _addingService ? null : _addService,
                  icon: _addingService
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.add, size: 18),
                  label: const Text('Add service'),
                ),
              ),
              const SizedBox(height: 12),
              Divider(color: colorScheme.outline),
              const SizedBox(height: 16),
              Text(
                'Payment method',
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
              ),
              const SizedBox(height: 8),
              SegmentedButton<_PaymentMode>(
                segments: const [
                  ButtonSegment(
                    value: _PaymentMode.cash,
                    label: Text('Cash'),
                  ),
                  ButtonSegment(
                    value: _PaymentMode.upi,
                    label: Text('UPI'),
                  ),
                  ButtonSegment(
                    value: _PaymentMode.split,
                    label: Text('Split'),
                  ),
                ],
                selected: {_mode},
                onSelectionChanged: _onModeChanged,
              ),
              const SizedBox(height: 20),
              Text(
                'Total amount',
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _amountController,
                decoration: InputDecoration(
                  prefixText: '₹ ',
                  hintText: '0',
                  suffixIcon: _pricesLoading
                      ? const Padding(
                          padding: EdgeInsets.all(12),
                          child: SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        )
                      : null,
                ),
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
                ],
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: colorScheme.primary,
                ),
                onChanged: (_) {
                  _clearError();
                  if (_mode == _PaymentMode.split) {
                    _applySplitDefaults();
                  }
                },
              ),
              AnimatedSize(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeInOut,
                child: _mode == _PaymentMode.split
                    ? Padding(
                        padding: const EdgeInsets.only(top: 16),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _cashController,
                                decoration: const InputDecoration(
                                  labelText: 'Cash (₹)',
                                ),
                                keyboardType: const TextInputType.numberWithOptions(
                                  decimal: true,
                                ),
                                inputFormatters: [
                                  FilteringTextInputFormatter.allow(
                                    RegExp(r'^\d*\.?\d{0,2}'),
                                  ),
                                ],
                                onChanged: (value) {
                                  _clearError();
                                  _syncSplitCompanion(fromCash: true, value: value);
                                },
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: TextField(
                                controller: _upiController,
                                decoration: const InputDecoration(
                                  labelText: 'UPI (₹)',
                                ),
                                keyboardType: const TextInputType.numberWithOptions(
                                  decimal: true,
                                ),
                                inputFormatters: [
                                  FilteringTextInputFormatter.allow(
                                    RegExp(r'^\d*\.?\d{0,2}'),
                                  ),
                                ],
                                onChanged: (value) {
                                  _clearError();
                                  _syncSplitCompanion(fromCash: false, value: value);
                                },
                              ),
                            ),
                          ],
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  style: TextStyle(color: colorScheme.error),
                ),
              ],
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
          child: FilledButton(
            onPressed: _confirmPayment,
            child: const Text('CONFIRM PAYMENT'),
          ),
        ),
      ],
    );
  }
}
