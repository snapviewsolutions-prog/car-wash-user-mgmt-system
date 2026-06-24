import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/di/providers.dart';
import '../../../core/utils/plate_utils.dart';
import '../../../domain/entities/bootstrap.dart' as entities;
import '../../../domain/entities/car_conditions.dart';
import '../../../domain/entities/job_types.dart';
import '../../../domain/entities/vehicle.dart';
import '../../../domain/entities/vehicle_types.dart';
import '../../widgets/vehicle_history_photos_sheet.dart';
import 'job_queue_screen.dart';

class CreateJobScreen extends ConsumerStatefulWidget {
  const CreateJobScreen({super.key});

  @override
  ConsumerState<CreateJobScreen> createState() => _CreateJobScreenState();
}

class _CreateJobScreenState extends ConsumerState<CreateJobScreen> {
  final _plateController = TextEditingController();
  final _ownerNameController = TextEditingController();
  final _ownerPhoneController = TextEditingController();
  final _makeController = TextEditingController();
  final _modelController = TextEditingController();
  final _colorController = TextEditingController();
  final _vehicleTypeOtherController = TextEditingController();

  entities.WashCenter? _selectedCenter;
  String _selectedJobType = JobTypes.fullWash;
  String? _selectedVehicleType;
  final _deliveryTimeController = TextEditingController();
  final Set<String> _selectedConditions = {};
  String? _existingVehicleId;
  bool _loading = false;
  bool _lookupLoading = false;
  String? _lookupHint;
  String? _error;

  @override
  void dispose() {
    _plateController.dispose();
    _ownerNameController.dispose();
    _ownerPhoneController.dispose();
    _makeController.dispose();
    _modelController.dispose();
    _colorController.dispose();
    _vehicleTypeOtherController.dispose();
    _deliveryTimeController.dispose();
    super.dispose();
  }

  void _onPlateChanged(String value) {
    final formatted = formatPlateInput(value);
    if (formatted != value) {
      _plateController.value = TextEditingValue(
        text: formatted,
        selection: TextSelection.collapsed(offset: formatted.length),
      );
    }
    if (_lookupHint != null) {
      setState(() => _lookupHint = null);
    }
  }

  Future<void> _lookupPlate() async {
    final plate = _plateController.text.trim();
    if (!isCompletePlate(plate)) {
      return;
    }

    setState(() {
      _lookupLoading = true;
      _lookupHint = null;
    });

    try {
      final dataStore = ref.read(dataStoreAdapterProvider);
      final hit = await dataStore.lookupVehicleByRegistration(plate);

      if (!mounted) {
        return;
      }

      if (hit == null) {
        setState(() {
          _existingVehicleId = null;
          _lookupHint = 'No previous record for this plate.';
        });
        return;
      }

      final vehicle = hit.vehicle;
      setState(() {
        _existingVehicleId = vehicle.vehicleId;
        _ownerNameController.text = hit.customerName ?? vehicle.ownerName ?? '';
        _ownerPhoneController.text = hit.customerPhone ?? vehicle.ownerPhone ?? '';
        _makeController.text = vehicle.make ?? '';
        _modelController.text = vehicle.model ?? '';
        _colorController.text = vehicle.color ?? '';
        _selectedVehicleType = VehicleTypes.selectionForStored(vehicle.vehicleType);
        _vehicleTypeOtherController.text =
            VehicleTypes.customTextForStored(vehicle.vehicleType) ?? '';
        _lookupHint = 'Details loaded from previous visit.';
      });
    } catch (_) {
      if (mounted) {
        setState(() => _lookupHint = 'Could not look up plate.');
      }
    } finally {
      if (mounted) {
        setState(() => _lookupLoading = false);
      }
    }
  }

  String? _optionalText(String value) {
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  void _showError(String message) {
    setState(() => _error = message);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _submit() async {
    final plate = _plateController.text.trim();
    final center = _selectedCenter;
    if (plate.isEmpty || center == null) {
      _showError('Plate and center are required.');
      return;
    }

    final vehicleType = VehicleTypes.resolveForStorage(
      selected: _selectedVehicleType,
      customOther: _vehicleTypeOtherController.text,
    );
    if (_selectedVehicleType == VehicleTypes.others &&
        (vehicleType == null || vehicleType.isEmpty)) {
      _showError('Enter the vehicle type for Others.');
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final dataStore = ref.read(dataStoreAdapterProvider);
      final ownerName = _optionalText(_ownerNameController.text);
      final ownerPhone = _optionalText(_ownerPhoneController.text);
      final make = _optionalText(_makeController.text);
      final model = _optionalText(_modelController.text);
      final color = _optionalText(_colorController.text);

      Vehicle vehicle;
      if (_existingVehicleId != null) {
        vehicle = await dataStore.updateVehicle(
          _existingVehicleId!,
          centerId: center.centerId,
          make: make,
          model: model,
          color: color,
          vehicleType: vehicleType,
          ownerName: ownerName,
          ownerPhone: ownerPhone,
        );
      } else {
        final existing = await dataStore.listVehicles(registrationNumber: plate);
        if (existing.isNotEmpty) {
          vehicle = await dataStore.updateVehicle(
            existing.first.vehicleId,
            centerId: center.centerId,
            make: make,
            model: model,
            color: color,
            vehicleType: vehicleType,
            ownerName: ownerName,
            ownerPhone: ownerPhone,
          );
        } else {
          vehicle = await dataStore.createVehicle(
            registrationNumber: plate,
            centerId: center.centerId,
            make: make,
            model: model,
            color: color,
            vehicleType: vehicleType,
            ownerName: ownerName,
            ownerPhone: ownerPhone,
          );
        }
      }

      final deliveryTime = _optionalText(_deliveryTimeController.text);

      final job = await dataStore.createJob(
        vehicleId: vehicle.vehicleId,
        centerId: center.centerId,
        make: make,
        model: model,
        color: color,
        vehicleType: vehicleType,
        jobType: _selectedJobType,
        deliveryDeadlineTime: deliveryTime,
      );

      ref.invalidate(liveQueueProvider);
      ref.invalidate(jobListProvider);

      if (!mounted) {
        return;
      }
      context.go(
        '/jobs/${Uri.encodeComponent(job.jobId)}?capture=1',
      );
    } catch (error) {
      _showError(error.toString());
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  void _toggleCondition(String id, bool selected) {
    setState(() {
      if (selected) {
        _selectedConditions.add(id);
      } else {
        _selectedConditions.remove(id);
      }
    });
  }

  void _applyRecommendation(CarCondition condition) {
    setState(() => _selectedJobType = condition.recommendedJobType);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Job type set to ${condition.recommendedJobType}')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bootstrapData = ref.watch(bootstrapProvider).value;
    final centers = bootstrapData?.centers ?? [];

    ref.listen(bootstrapProvider, (previous, next) {
      final loaded = next.value?.centers ?? [];
      if (_selectedCenter == null && loaded.length == 1 && mounted) {
        setState(() => _selectedCenter = loaded.first);
      }
    });

    if (_selectedCenter == null && centers.length == 1) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _selectedCenter == null) {
          setState(() => _selectedCenter = centers.first);
        }
      });
    }

    return Scaffold(
      appBar: AppBar(title: const Text('New Entry')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      key: const Key('create_job_plate'),
                      controller: _plateController,
                      decoration: InputDecoration(
                        labelText: 'License plate',
                        hintText: 'KA-01-AB-1234',
                        border: const OutlineInputBorder(),
                        suffixIcon: _lookupLoading
                            ? const Padding(
                                padding: EdgeInsets.all(12),
                                child: SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                ),
                              )
                            : null,
                      ),
                      textCapitalization: TextCapitalization.characters,
                      onChanged: _onPlateChanged,
                      onEditingComplete: _lookupPlate,
                    ),
                    if (_lookupHint != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        _lookupHint!,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                    if (_existingVehicleId != null) ...[
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: _lookupLoading
                            ? null
                            : () => showVehicleHistoryPhotos(
                                  context,
                                  ref,
                                  vehicleId: _existingVehicleId!,
                                  plateLabel: _plateController.text.trim(),
                                ),
                        icon: const Icon(Icons.photo_library_outlined),
                        label: const Text('View previous photos'),
                      ),
                    ],
                    const SizedBox(height: 16),
                    TextField(
                      controller: _ownerNameController,
                      decoration: const InputDecoration(
                        labelText: 'Customer name',
                        border: OutlineInputBorder(),
                      ),
                      textCapitalization: TextCapitalization.words,
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _ownerPhoneController,
                      decoration: const InputDecoration(
                        labelText: 'Customer phone',
                        border: OutlineInputBorder(),
                      ),
                      keyboardType: TextInputType.phone,
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _makeController,
                            decoration: const InputDecoration(
                              labelText: 'Make',
                              border: OutlineInputBorder(),
                            ),
                            textCapitalization: TextCapitalization.words,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: _modelController,
                            decoration: const InputDecoration(
                              labelText: 'Model',
                              border: OutlineInputBorder(),
                            ),
                            textCapitalization: TextCapitalization.words,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _colorController,
                      decoration: const InputDecoration(
                        labelText: 'Color',
                        border: OutlineInputBorder(),
                      ),
                      textCapitalization: TextCapitalization.words,
                    ),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<String>(
                      initialValue: _selectedVehicleType,
                      decoration: const InputDecoration(
                        labelText: 'Vehicle type',
                        border: OutlineInputBorder(),
                      ),
                      items: VehicleTypes.dropdownOptions
                          .map(
                            (type) => DropdownMenuItem(
                              value: type,
                              child: Text(type),
                            ),
                          )
                          .toList(),
                      onChanged: (value) => setState(() => _selectedVehicleType = value),
                    ),
                    if (_selectedVehicleType == VehicleTypes.others) ...[
                      const SizedBox(height: 16),
                      TextField(
                        controller: _vehicleTypeOtherController,
                        decoration: const InputDecoration(
                          labelText: 'Specify vehicle type',
                          hintText: 'e.g. Pickup truck, Van',
                          border: OutlineInputBorder(),
                        ),
                        textCapitalization: TextCapitalization.words,
                      ),
                    ],
                    const SizedBox(height: 16),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'Car condition assessment',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Select issues spotted on the vehicle. Tap a suggestion to update the job type.',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            const SizedBox(height: 12),
                            ...CarConditions.all.map((condition) {
                              return CheckboxListTile(
                                contentPadding: EdgeInsets.zero,
                                value: _selectedConditions.contains(condition.id),
                                onChanged: (checked) =>
                                    _toggleCondition(condition.id, checked ?? false),
                                title: Text(condition.label),
                                subtitle: Text(condition.description),
                                controlAffinity: ListTileControlAffinity.leading,
                              );
                            }),
                            if (_selectedConditions.isNotEmpty) ...[
                              const Divider(),
                              Text(
                                'Suggested upgrades',
                                style: Theme.of(context).textTheme.titleSmall,
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: CarConditions.recommendationsFor(_selectedConditions)
                                    .map(
                                      (condition) => ActionChip(
                                        label: Text(condition.upgradeLabel),
                                        avatar: Icon(
                                          _selectedJobType == condition.recommendedJobType
                                              ? Icons.check_circle
                                              : Icons.auto_awesome,
                                          size: 18,
                                        ),
                                        onPressed: () => _applyRecommendation(condition),
                                      ),
                                    )
                                    .toList(),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<String>(
                      initialValue: _selectedJobType,
                      decoration: const InputDecoration(
                        labelText: 'Job type',
                        border: OutlineInputBorder(),
                      ),
                      items: JobTypes.all
                          .map(
                            (type) => DropdownMenuItem(
                              value: type,
                              child: Text(type),
                            ),
                          )
                          .toList(),
                      onChanged: (type) {
                        if (type != null) {
                          setState(() => _selectedJobType = type);
                        }
                      },
                    ),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<entities.WashCenter>(
                      initialValue: _selectedCenter,
                      decoration: const InputDecoration(
                        labelText: 'Center',
                        border: OutlineInputBorder(),
                      ),
                      items: centers
                          .map(
                            (center) => DropdownMenuItem(
                              value: center,
                              child: Text(center.name),
                            ),
                          )
                          .toList(),
                      onChanged: (center) => setState(() {
                        _selectedCenter = center;
                      }),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _deliveryTimeController,
                      decoration: const InputDecoration(
                        labelText: 'Delivery by (optional)',
                        hintText: 'HH:mm — leave empty for immediate',
                        border: OutlineInputBorder(),
                      ),
                      keyboardType: TextInputType.datetime,
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        _error!,
                        style: TextStyle(color: Theme.of(context).colorScheme.error),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton(
              key: const Key('create_job_submit'),
              onPressed: _loading ? null : _submit,
              child: _loading
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Add to Queue'),
            ),
          ],
        ),
      ),
    );
  }
}
