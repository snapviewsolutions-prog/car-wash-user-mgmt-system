import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/di/providers.dart';
import '../../../domain/entities/center_service_price.dart';
import '../../../domain/entities/job_types.dart';
import '../../../domain/entities/vehicle_types.dart';

final centerServicePricesProvider = FutureProvider.autoDispose
    .family<List<CenterServicePrice>, String>((ref, centerId) async {
  final dataStore = ref.watch(dataStoreAdapterProvider);
  return dataStore.listCenterServicePrices(centerId);
});

class CenterServicePricesScreen extends ConsumerStatefulWidget {
  const CenterServicePricesScreen({
    required this.centerId,
    required this.centerName,
    super.key,
  });

  final String centerId;
  final String centerName;

  @override
  ConsumerState<CenterServicePricesScreen> createState() =>
      _CenterServicePricesScreenState();
}

class _CenterServicePricesScreenState
    extends ConsumerState<CenterServicePricesScreen> {
  final _controllers = <String, TextEditingController>{};
  bool _saving = false;
  String? _error;

  String _key(String vehicleType, String jobType) => '$vehicleType|$jobType';

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  TextEditingController _controllerFor(String vehicleType, String jobType) {
    final key = _key(vehicleType, jobType);
    return _controllers.putIfAbsent(key, TextEditingController.new);
  }

  void _seedControllers(List<CenterServicePrice> prices) {
    for (final vehicleType in VehicleTypes.dropdownOptions) {
      for (final jobType in JobTypes.all) {
        final match = prices.where(
          (entry) =>
              entry.vehicleType == vehicleType && entry.jobType == jobType,
        );
        final value = match.isEmpty ? null : match.first.price;
        final controller = _controllerFor(vehicleType, jobType);
        if (controller.text.isEmpty) {
          controller.text = value == null ? '' : value.toString();
        }
      }
    }
  }

  num? _parsePrice(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      return null;
    }
    return num.tryParse(trimmed);
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });

    final prices = <CenterServicePrice>[];
    for (final vehicleType in VehicleTypes.dropdownOptions) {
      for (final jobType in JobTypes.all) {
        final parsed = _parsePrice(_controllerFor(vehicleType, jobType).text);
        if (parsed != null) {
          if (parsed < 0) {
            setState(() {
              _saving = false;
              _error = 'Prices cannot be negative.';
            });
            return;
          }
          prices.add(
            CenterServicePrice(
              vehicleType: vehicleType,
              jobType: jobType,
              price: parsed,
            ),
          );
        }
      }
    }

    try {
      await ref.read(dataStoreAdapterProvider).replaceCenterServicePrices(
            centerId: widget.centerId,
            prices: prices,
          );
      ref.invalidate(centerServicePricesProvider(widget.centerId));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Service prices saved.')),
        );
        context.pop();
      }
    } catch (error) {
      if (mounted) {
        setState(() => _error = error.toString());
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final pricesAsync = ref.watch(centerServicePricesProvider(widget.centerId));
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Text('Prices — ${widget.centerName}'),
      ),
      body: pricesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(child: Text('Failed to load prices: $error')),
        data: (prices) {
          _seedControllers(prices);
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Text(
                  'Set the default charge for each vehicle and service type. '
                  'Leave blank to prefill ₹0 at payment. Staff can still edit the total.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: DataTable(
                      headingRowHeight: 56,
                      columns: [
                        const DataColumn(label: Text('Vehicle')),
                        for (final jobType in JobTypes.all)
                          DataColumn(label: Text(jobType)),
                      ],
                      rows: [
                        for (final vehicleType in VehicleTypes.dropdownOptions)
                          DataRow(
                            cells: [
                              DataCell(Text(vehicleType)),
                              for (final jobType in JobTypes.all)
                                DataCell(
                                  SizedBox(
                                    width: 88,
                                    child: TextField(
                                      controller: _controllerFor(
                                        vehicleType,
                                        jobType,
                                      ),
                                      decoration: const InputDecoration(
                                        prefixText: '₹ ',
                                        isDense: true,
                                        border: OutlineInputBorder(),
                                      ),
                                      keyboardType:
                                          const TextInputType.numberWithOptions(
                                        decimal: true,
                                      ),
                                      inputFormatters: [
                                        FilteringTextInputFormatter.allow(
                                          RegExp(r'^\d*\.?\d{0,2}'),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    _error!,
                    style: TextStyle(color: colorScheme.error),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: FilledButton(
                  onPressed: _saving ? null : _save,
                  child: _saving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Save prices'),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
