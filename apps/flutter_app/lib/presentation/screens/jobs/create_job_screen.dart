import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/di/providers.dart';
import '../../../core/utils/indian_phone_input.dart';
import '../../../core/utils/operational_field_input.dart';
import '../../../core/utils/plate_utils.dart';
import '../../../domain/entities/bootstrap.dart' as entities;
import '../../../domain/entities/car_conditions.dart';
import '../../../domain/entities/job.dart';
import '../../../domain/entities/job_types.dart';
import '../../../domain/entities/vehicle.dart';
import '../../../domain/entities/vehicle_types.dart';
import '../../widgets/vehicle_history_photos_sheet.dart';
import '../../widgets/loyalty_tier_badge.dart';
import '../../widgets/phone_conflict_dialog.dart';
import '../../../data/adapters/rest/dio_client.dart';
import 'job_queue_screen.dart';

class CreateJobScreen extends ConsumerStatefulWidget {
  const CreateJobScreen({
    this.insertAfterJobId,
    super.key,
  });

  final String? insertAfterJobId;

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
  final List<String> _selectedJobTypes = [JobTypes.fullWash];
  String? _selectedVehicleType;
  final _deliveryTimeController = TextEditingController();
  final List<String> _selectedConditions = [];
  String? _assessmentPickerValue;
  String? _existingVehicleId;
  bool _loading = false;
  bool _lookupLoading = false;
  String? _lookupHint;
  String? _error;
  String? _resolvedLoyaltyTier;
  bool _phoneLookupLoading = false;
  String? _phoneLookupHint;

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
    if (isCompletePlate(formatted)) {
      _lookupPlate();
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
        _ownerPhoneController.text =
            normalizePhoneDigits(hit.customerPhone ?? vehicle.ownerPhone ?? '');
        _makeController.text = vehicle.make ?? '';
        _modelController.text = vehicle.model ?? '';
        _colorController.text = vehicle.color ?? '';
        _selectedVehicleType = VehicleTypes.selectionForStored(vehicle.vehicleType);
        _vehicleTypeOtherController.text =
            VehicleTypes.customTextForStored(vehicle.vehicleType) ?? '';
        _lookupHint = 'Details loaded from previous visit.';
        _resolvedLoyaltyTier = hit.loyaltyTier ?? vehicle.loyaltyTier;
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

  Future<void> _lookupPhone() async {
    final phone = normalizePhoneDigits(_ownerPhoneController.text.trim());
    if (!isCompletePhone(phone)) {
      _showError('Enter a valid 10-digit Indian mobile number.');
      return;
    }

    setState(() {
      _phoneLookupLoading = true;
      _phoneLookupHint = null;
      _resolvedLoyaltyTier = null;
    });

    try {
      final dataStore = ref.read(dataStoreAdapterProvider);
      final result = await dataStore.resolvePhone(phone);

      if (!mounted) {
        return;
      }

      if (result.conflict) {
        await showPhoneConflictDialog(
          context,
          message: result.message ??
              'This number belongs to another customer account.',
          displayName: result.displayName,
          maskedPrimaryPhone: result.maskedPrimaryPhone,
        );
        setState(() {
          _phoneLookupHint = 'Phone is registered as a secondary number.';
        });
        return;
      }

      if (result.patron != null) {
        final patron = result.patron!;
        setState(() {
          _resolvedLoyaltyTier = patron.tier;
          _phoneLookupHint = 'Loyalty tier: ${patron.tier}';
          if ((patron.displayName ?? '').isNotEmpty &&
              _ownerNameController.text.trim().isEmpty) {
            _ownerNameController.text = patron.displayName!;
          }
        });
        await _fillVehicleFromPhone(phone);
      } else {
        setState(() => _phoneLookupHint = 'New customer — tier starts at Bronze.');
      }
    } catch (_) {
      if (mounted) {
        setState(() => _phoneLookupHint = 'Could not look up phone.');
      }
    } finally {
      if (mounted) {
        setState(() => _phoneLookupLoading = false);
      }
    }
  }

  Future<void> _fillVehicleFromPhone(String phone) async {
    try {
      final dataStore = ref.read(dataStoreAdapterProvider);
      final vehicles = await dataStore.listVehicles();
      final normalized = normalizePhoneDigits(phone);
      Vehicle? match;
      for (final vehicle in vehicles) {
        final ownerPhone = vehicle.ownerPhone;
        if (ownerPhone != null &&
            normalizePhoneDigits(ownerPhone) == normalized) {
          match = vehicle;
          break;
        }
      }
      if (!mounted || match == null) {
        return;
      }
      if (_plateController.text.trim().isNotEmpty) {
        return;
      }
      setState(() {
        _existingVehicleId = match!.vehicleId;
        _plateController.text = formatPlateDisplay(match.registrationNumber);
        _makeController.text = match.make ?? '';
        _modelController.text = match.model ?? '';
        _colorController.text = match.color ?? '';
        _selectedVehicleType = VehicleTypes.selectionForStored(match.vehicleType);
        _vehicleTypeOtherController.text =
            VehicleTypes.customTextForStored(match.vehicleType) ?? '';
        _lookupHint = 'Vehicle details loaded from customer record.';
        _resolvedLoyaltyTier = match.loyaltyTier ?? _resolvedLoyaltyTier;
      });
    } catch (_) {
      // Optional enrichment only.
    }
  }

  void _onPhoneChanged(String value) {
    syncPhoneDigitsController(_ownerPhoneController, value);
    if (_phoneLookupHint != null) {
      setState(() => _phoneLookupHint = null);
    }
    if (isCompletePhone(_ownerPhoneController.text)) {
      _lookupPhone();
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

    final ownerPhoneRaw = _ownerPhoneController.text.trim();
    if (ownerPhoneRaw.isNotEmpty && !isCompletePhone(ownerPhoneRaw)) {
      _showError('Customer phone must be a valid 10-digit Indian mobile number.');
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final dataStore = ref.read(dataStoreAdapterProvider);
      final ownerName = _optionalText(_ownerNameController.text);
      final ownerPhone = phoneDigitsForApi(_ownerPhoneController.text);
      final make = _optionalText(_makeController.text);
      final model = _optionalText(_modelController.text);
      final color = _optionalText(_colorController.text);

      final existing = await dataStore.listVehicles(registrationNumber: plate);
      final Vehicle vehicle;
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

      final deliveryTime = _optionalText(_deliveryTimeController.text);

      Job? firstJob;
      String? previousJobId = widget.insertAfterJobId;
      for (final jobType in _selectedJobTypes) {
        final created = await dataStore.createJob(
          vehicleId: vehicle.vehicleId,
          centerId: center.centerId,
          make: make,
          model: model,
          color: color,
          vehicleType: vehicleType,
          jobType: jobType,
          deliveryDeadlineTime: deliveryTime,
          insertAfterJobId: previousJobId,
        );
        firstJob ??= created;
        previousJobId = created.jobId;
      }

      ref.invalidate(liveQueueProvider);
      ref.invalidate(jobListProvider);

      if (!mounted || firstJob == null) {
        return;
      }
      context.go(
        '/jobs/${Uri.encodeComponent(firstJob.jobId)}?capture=1',
      );
    } on ApiException catch (error) {
      if (error.statusCode == 409 && mounted) {
        await showPhoneConflictDialog(context, message: error.message);
      } else {
        _showError(error.message);
      }
    } catch (error) {
      _showError(error.toString());
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  void _addAssessment() {
    final picked = _assessmentPickerValue;
    if (picked == null) {
      return;
    }
    setState(() {
      _selectedConditions.add(picked);
      _assessmentPickerValue = null;
    });
  }

  void _removeAssessment(int index) {
    setState(() => _selectedConditions.removeAt(index));
  }

  void _applyRecommendation(CarCondition condition) {
    setState(() {
      if (!_selectedJobTypes.contains(condition.recommendedJobType)) {
        _selectedJobTypes.add(condition.recommendedJobType);
      }
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Added ${condition.recommendedJobType}')),
    );
  }

  void _addJobType() {
    setState(() {
      final available = JobTypes.all
          .where((type) => !_selectedJobTypes.contains(type))
          .toList();
      if (available.isEmpty) {
        return;
      }
      _selectedJobTypes.add(available.first);
    });
  }

  void _removeJobType(int index) {
    if (_selectedJobTypes.length <= 1) {
      return;
    }
    setState(() => _selectedJobTypes.removeAt(index));
  }

  void _updateJobType(int index, String value) {
    setState(() {
      final others = [..._selectedJobTypes]..removeAt(index);
      if (others.contains(value)) {
        return;
      }
      _selectedJobTypes[index] = value;
    });
  }

  List<String> _jobTypeOptionsForIndex(int index) {
    final current = _selectedJobTypes[index];
    final taken = _selectedJobTypes
        .asMap()
        .entries
        .where((entry) => entry.key != index)
        .map((entry) => entry.value)
        .toSet();
    return JobTypes.all
        .where((type) => type == current || !taken.contains(type))
        .toList();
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
      appBar: AppBar(
        title: Text(widget.insertAfterJobId == null ? 'New Entry' : 'Insert in Queue'),
      ),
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
                      autofillHints: operationalAutofillHints,
                      autocorrect: false,
                      enableSuggestions: false,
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
                            : IconButton(
                                tooltip: 'Look up plate',
                                onPressed: _lookupPlate,
                                icon: const Icon(Icons.search),
                              ),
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
                    if (_existingVehicleId != null &&
                        ref.watch(currentUserProvider)?.role.canLoadVehiclePhotos ==
                            true) ...[
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: _lookupLoading
                            ? null
                            : () => confirmAndShowVehicleHistoryPhotos(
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
                      autofillHints: operationalAutofillHints,
                      enableSuggestions: false,
                      decoration: const InputDecoration(
                        labelText: 'Customer name',
                        border: OutlineInputBorder(),
                      ),
                      textCapitalization: TextCapitalization.words,
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _ownerPhoneController,
                      autofillHints: operationalAutofillHints,
                      autocorrect: false,
                      enableSuggestions: false,
                      decoration: indianPhoneDecoration(
                        context: context,
                        labelText: 'Customer phone',
                        suffixIcon: _phoneLookupLoading
                            ? const Padding(
                                padding: EdgeInsets.all(12),
                                child: SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                ),
                              )
                            : IconButton(
                                tooltip: 'Look up phone',
                                onPressed: _lookupPhone,
                                icon: const Icon(Icons.search),
                              ),
                      ),
                      keyboardType: TextInputType.phone,
                     
                      inputFormatters: indianPhoneInputFormatters,
                      onChanged: _onPhoneChanged,
                      onEditingComplete: _lookupPhone,
                    ),
                    if (_phoneLookupHint != null) ...[
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              _phoneLookupHint!,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                          if (_resolvedLoyaltyTier != null)
                            LoyaltyTierBadge(tier: _resolvedLoyaltyTier!),
                        ],
                      ),
                    ],
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _makeController,
                            autofillHints: operationalAutofillHints,
                            enableSuggestions: false,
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
                            autofillHints: operationalAutofillHints,
                            enableSuggestions: false,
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
                      autofillHints: operationalAutofillHints,
                      enableSuggestions: false,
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
                        autofillHints: operationalAutofillHints,
                        enableSuggestions: false,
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
                              'Select issues spotted on the vehicle. Add multiple assessments and tap a suggestion to add services.',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: DropdownButtonFormField<String>(
                                    value: _assessmentPickerValue,
                                    decoration: const InputDecoration(
                                      labelText: 'Assessment',
                                      border: OutlineInputBorder(),
                                    ),
                                    items: CarConditions.all
                                        .map(
                                          (condition) => DropdownMenuItem(
                                            value: condition.id,
                                            child: Text(condition.label),
                                          ),
                                        )
                                        .toList(),
                                    onChanged: (value) =>
                                        setState(() => _assessmentPickerValue = value),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                IconButton.filled(
                                  tooltip: 'Add assessment',
                                  onPressed: _assessmentPickerValue == null
                                      ? null
                                      : _addAssessment,
                                  icon: const Icon(Icons.add),
                                ),
                              ],
                            ),
                            if (_selectedConditions.isNotEmpty) ...[
                              const SizedBox(height: 12),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  for (var i = 0; i < _selectedConditions.length; i++)
                                    InputChip(
                                      label: Text(
                                        CarConditions.byId(_selectedConditions[i])
                                                ?.label ??
                                            _selectedConditions[i],
                                      ),
                                      onDeleted: () => _removeAssessment(i),
                                    ),
                                ],
                              ),
                            ],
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
                                children: CarConditions.recommendationsFor(
                                  _selectedConditions.toSet(),
                                )
                                    .map(
                                      (condition) => ActionChip(
                                        label: Text(condition.upgradeLabel),
                                        avatar: Icon(
                                          _selectedJobTypes.contains(condition.recommendedJobType)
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
                    Text(
                      'Services',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    ...List.generate(_selectedJobTypes.length, (index) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Row(
                          children: [
                            Expanded(
                              child: DropdownButtonFormField<String>(
                                key: ValueKey(
                                  'job_type_${index}_${_selectedJobTypes[index]}',
                                ),
                                value: _selectedJobTypes[index],
                                decoration: InputDecoration(
                                  labelText: 'Job type ${index + 1}',
                                  border: const OutlineInputBorder(),
                                ),
                                items: _jobTypeOptionsForIndex(index)
                                    .map(
                                      (type) => DropdownMenuItem(
                                        value: type,
                                        child: Text(type),
                                      ),
                                    )
                                    .toList(),
                                onChanged: (type) {
                                  if (type != null) {
                                    _updateJobType(index, type);
                                  }
                                },
                              ),
                            ),
                            if (_selectedJobTypes.length > 1) ...[
                              const SizedBox(width: 8),
                              IconButton(
                                tooltip: 'Remove service',
                                onPressed: () => _removeJobType(index),
                                icon: const Icon(Icons.remove_circle_outline),
                              ),
                            ],
                          ],
                        ),
                      );
                    }),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: _selectedJobTypes.length >= JobTypes.all.length
                            ? null
                            : _addJobType,
                        icon: const Icon(Icons.add),
                        label: const Text('Add another service'),
                      ),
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
                      autofillHints: operationalAutofillHints,
                      autocorrect: false,
                      enableSuggestions: false,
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
                  : Text(
                      widget.insertAfterJobId == null
                          ? 'Add to Queue'
                          : 'Insert in Queue',
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
