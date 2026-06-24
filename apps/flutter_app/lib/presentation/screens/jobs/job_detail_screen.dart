import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import 'package:go_router/go_router.dart';

import '../../../core/di/providers.dart';
import '../../../core/utils/delivery_time.dart';
import '../../../domain/entities/bootstrap.dart' as entities;
import '../../../domain/entities/job.dart';
import '../../../domain/entities/vehicle.dart';
import '../../../domain/entities/vehicle_capture_segments.dart';
import '../../widgets/cancel_wash_dialog.dart';
import '../../widgets/job_payment_dialog.dart';
import '../../widgets/vehicle_top_view.dart';
import 'job_queue_screen.dart';

final jobDetailProvider = FutureProvider.autoDispose.family<Job, String>((ref, jobId) async {
  final dataStore = ref.watch(dataStoreAdapterProvider);
  return dataStore.getJob(jobId);
});

class JobDetailScreen extends ConsumerStatefulWidget {
  const JobDetailScreen({
    required this.jobId,
    this.captureMode = false,
    super.key,
  });

  final String jobId;
  final bool captureMode;

  @override
  ConsumerState<JobDetailScreen> createState() => _JobDetailScreenState();
}

class _JobDetailScreenState extends ConsumerState<JobDetailScreen> {
  final _picker = ImagePicker();
  final _capturedExterior = <VehicleExteriorSegment>{};
  final _capturedInterior = <VehicleInteriorSlot>{};
  VehicleExteriorSegment? _activeExterior;
  VehicleInteriorSlot? _activeInterior;
  bool _busy = false;
  String? _error;
  String? _assignBayId;

  int get _totalCaptured => _capturedExterior.length + _capturedInterior.length;

  Future<void> _captureForSegment(String segmentKey, String label) async {
    final photo = await _picker.pickImage(source: ImageSource.camera);
    if (photo == null) {
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final bytes = await photo.readAsBytes();
      final imageProcessing = ref.read(imageProcessingAdapterProvider);
      final blobStorage = ref.read(blobStorageAdapterProvider);
      final prepared = await imageProcessing.prepareForUpload(
        bytes,
        contentType: 'image/jpeg',
      );
      await blobStorage.uploadJobImage(
        jobId: widget.jobId,
        content: prepared.bytes,
        segment: segmentKey,
        contentType: prepared.contentType,
      );
      ref.invalidate(jobDetailProvider(widget.jobId));
      ref.invalidate(liveQueueProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$label photo saved')),
        );
      }
    } catch (error) {
      setState(() => _error = error.toString());
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _captureExterior(VehicleExteriorSegment segment) async {
    setState(() => _activeExterior = segment);
    await _captureForSegment(segment.uploadKey, segment.label);
    if (mounted && _error == null) {
      setState(() {
        _capturedExterior.add(segment);
        _activeExterior = null;
      });
    } else if (mounted) {
      setState(() => _activeExterior = null);
    }
  }

  Future<void> _captureInterior(VehicleInteriorSlot slot) async {
    setState(() => _activeInterior = slot);
    await _captureForSegment(slot.uploadKey, slot.label);
    if (mounted && _error == null) {
      setState(() {
        _capturedInterior.add(slot);
        _activeInterior = null;
      });
    } else if (mounted) {
      setState(() => _activeInterior = null);
    }
  }

  Future<void> _advanceStatus(Job job) async {
    if (!job.isWaitingInQueue) {
      final result = await showJobPaymentDialog(context, job: job);
      if (!mounted) {
        return;
      }
      if (result is CancelWashMarker) {
        await _cancelJob(job, confirmed: true);
        return;
      }
      if (result is! JobPaymentResult) {
        return;
      }
      await _completeJob(job, result);
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final dataStore = ref.read(dataStoreAdapterProvider);
      final updated = await dataStore.patchJob(widget.jobId, status: 'InProgress');
      ref.invalidate(jobDetailProvider(widget.jobId));
      ref.invalidate(jobListProvider);
      ref.invalidate(liveQueueProvider);
      if (mounted && updated.isInProgress) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Job started')),
        );
      }
    } catch (error) {
      setState(() => _error = error.toString());
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _completeJob(Job job, JobPaymentResult payment) async {
    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final dataStore = ref.read(dataStoreAdapterProvider);
      final updated = await dataStore.patchJob(
        widget.jobId,
        status: 'Completed',
        paymentMethod: payment.paymentMethod,
        amountPaid: payment.amountPaid,
        cashAmount: payment.cashAmount,
        upiAmount: payment.upiAmount,
      );
      ref.invalidate(jobDetailProvider(widget.jobId));
      ref.invalidate(jobListProvider);
      ref.invalidate(liveQueueProvider);

      if (updated.isCompleted) {
        final vehicles = await dataStore.listVehicles();
        Vehicle? vehicle;
        for (final entry in vehicles) {
          if (entry.vehicleId == updated.vehicleId) {
            vehicle = entry;
            break;
          }
        }
        final plate = vehicle?.registrationNumber ?? updated.vehicleId;
        final notification = ref.read(notificationAdapterProvider);
        await notification.sendWhatsApp(
          message: 'Vehicle $plate wash status: ${updated.status}',
        );
      }
    } catch (error) {
      setState(() => _error = error.toString());
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _cancelJob(Job job, {bool confirmed = false}) async {
    if (!confirmed) {
      final ok = await confirmCancelWash(
        context,
        plateLabel: job.displayPlate,
      );
      if (!ok || !mounted) {
        return;
      }
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final dataStore = ref.read(dataStoreAdapterProvider);
      await dataStore.patchJob(widget.jobId, status: 'Cancelled');
      ref.invalidate(jobDetailProvider(widget.jobId));
      ref.invalidate(jobListProvider);
      ref.invalidate(liveQueueProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Wash cancelled. No payment charged.')),
        );
        context.go('/jobs');
      }
    } catch (error) {
      setState(() => _error = error.toString());
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _assignBay(Job job) async {
    if (_assignBayId == null) {
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final dataStore = ref.read(dataStoreAdapterProvider);
      await dataStore.patchJob(widget.jobId, bayId: _assignBayId);
      ref.invalidate(jobDetailProvider(widget.jobId));
      ref.invalidate(jobListProvider);
      ref.invalidate(liveQueueProvider);
    } catch (error) {
      setState(() => _error = error.toString());
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  List<entities.Bay> _baysForJob(Job job) {
    final bootstrap = ref.read(bootstrapProvider).value;
    if (bootstrap == null) {
      return const [];
    }
    for (final center in bootstrap.centers) {
      if (center.centerId == job.centerId) {
        return center.bays;
      }
    }
    return const [];
  }

  String? _selectedBayId(Job job) {
    final bays = _baysForJob(job);
    final candidate = _assignBayId ?? job.bayId;
    if (candidate != null && bays.any((bay) => bay.bayId == candidate)) {
      return candidate;
    }
    return bays.isNotEmpty ? bays.first.bayId : null;
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    final jobAsync = ref.watch(jobDetailProvider(widget.jobId));

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.captureMode ? 'Vehicle Photos' : 'Job Detail'),
        leading: widget.captureMode
            ? IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => context.go('/jobs'),
              )
            : null,
      ),
      body: jobAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(child: Text('Failed to load job: $error')),
        data: (job) => SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Status: ${job.status}', style: Theme.of(context).textTheme.titleLarge),
              if (widget.captureMode && job.isWaitingInQueue) ...[
                const SizedBox(height: 8),
                Text(
                  'Vehicle is queued. Capture photos now, then return to accept the next vehicle.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ],
              const SizedBox(height: 8),
              Text('Vehicle: ${job.displayPlate}'),
              if (job.vehicleType != null) Text('Type: ${job.vehicleType}'),
              if (job.bayId != null) Text('Bay: ${job.bayId}'),
              Text('Photos captured this session: $_totalCaptured'),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ],
              if (job.displayDeliveryAt != null)
                Text(deliveryLabel(job)),
              if (user != null &&
                  user.role.canViewBays &&
                  job.isWaitingInQueue &&
                  _baysForJob(job).isNotEmpty) ...[
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  initialValue: _selectedBayId(job),
                  decoration: const InputDecoration(
                    labelText: 'Assign bay',
                    border: OutlineInputBorder(),
                  ),
                  items: _baysForJob(job)
                      .map(
                        (bay) => DropdownMenuItem(
                          value: bay.bayId,
                          child: Text(bay.label),
                        ),
                      )
                      .toList(),
                  onChanged: (bayId) => setState(() => _assignBayId = bayId),
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: _busy ? null : () => _assignBay(job),
                  child: const Text('Save assignment'),
                ),
              ],
              if (job.isActive) ...[
                const SizedBox(height: 16),
                VehicleTopView(
                  captured: _capturedExterior,
                  activeSegment: _activeExterior,
                  busy: _busy,
                  onSegmentTap: _captureExterior,
                ),
                const SizedBox(height: 12),
                VehicleInteriorCaptureRow(
                  captured: _capturedInterior,
                  activeSlot: _activeInterior,
                  busy: _busy,
                  onSlotTap: _captureInterior,
                ),
                const SizedBox(height: 20),
                if (widget.captureMode && job.isWaitingInQueue) ...[
                  FilledButton(
                    onPressed: _busy ? null : () => context.go('/jobs'),
                    child: const Text('Done — back to queue'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: _busy ? null : () => _advanceStatus(job),
                    child: const Text('Start wash now'),
                  ),
                ] else ...[
                  FilledButton(
                    onPressed: _busy ? null : () => _advanceStatus(job),
                    child: Text(job.isWaitingInQueue ? 'Start Job' : 'Mark Completed'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Theme.of(context).colorScheme.error,
                      side: BorderSide(color: Theme.of(context).colorScheme.error),
                    ),
                    onPressed: _busy ? null : () => _cancelJob(job),
                    child: const Text('Cancel Wash'),
                  ),
                ],
              ] else if (job.isCancelled)
                const Padding(
                  padding: EdgeInsets.only(top: 24),
                  child: Text('Wash cancelled. No payment was charged.'),
                )
              else
                const Padding(
                  padding: EdgeInsets.only(top: 24),
                  child: Text('Job completed.'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
