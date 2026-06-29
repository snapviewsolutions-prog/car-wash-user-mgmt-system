import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import 'package:go_router/go_router.dart';

import '../../../core/di/providers.dart';
import '../../../core/di/session_controller.dart';
import '../../../core/utils/bay_label_resolver.dart';
import '../../../domain/entities/bootstrap.dart' as entities;
import '../../../domain/entities/job.dart';
import '../../../core/utils/local_image_storage.dart';
import '../../../domain/entities/job_image.dart';
import '../../../domain/entities/vehicle_capture_segments.dart';
import '../../widgets/add_vehicle_job_sheet.dart';
import '../../widgets/cancel_wash_dialog.dart';
import '../../widgets/delivery_time_chip.dart';
import '../../widgets/job_post_completion_actions.dart';
import '../../widgets/job_segment_image.dart';
import '../../widgets/job_status_badge.dart';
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
  final _jobImagesBySegment = <String, JobImageRef>{};
  final _localPathsBySegment = <String, String>{};
  VehicleExteriorSegment? _activeExterior;
  VehicleInteriorSlot? _activeInterior;
  bool _busy = false;
  String? _error;
  String? _assignBayId;
  bool _autoCaptureStarted = false;

  int get _totalCaptured => _capturedExterior.length + _capturedInterior.length;

  @override
  void initState() {
    super.initState();
    Future.microtask(_loadJobImages);
  }

  Future<void> _loadJobImages() async {
    try {
      final dataStore = ref.read(dataStoreAdapterProvider);
      final images = await dataStore.listJobImages(widget.jobId);
      if (!mounted) {
        return;
      }
      setState(() {
        _jobImagesBySegment
          ..clear()
          ..addEntries(images.map((image) => MapEntry(image.segment, image)));
        for (final segment in vehicleExteriorSegments) {
          if (_jobImagesBySegment.containsKey(segment.uploadKey)) {
            _capturedExterior.add(segment);
          }
        }
        for (final slot in vehicleInteriorSlots) {
          if (_jobImagesBySegment.containsKey(slot.uploadKey)) {
            _capturedInterior.add(slot);
          }
        }
      });
      await _syncLocalPathsFromDisk();
    } catch (_) {
      // Job images are optional until the first capture.
    }
    await _syncLocalPathsFromDisk();
  }

  Future<void> _syncLocalPathsFromDisk() async {
    final segments = [
      ...vehicleExteriorSegments.map((segment) => segment.uploadKey),
      ...vehicleInteriorSlots.map((slot) => slot.uploadKey),
    ];
    final updates = <String, String>{};
    for (final segmentKey in segments) {
      final file = await LocalImageStorage.imageFile(widget.jobId, segmentKey);
      if (await file.exists()) {
        updates[segmentKey] = file.path;
      }
    }
    if (!mounted || updates.isEmpty) {
      return;
    }
    setState(() {
      _localPathsBySegment.addAll(updates);
      for (final segment in vehicleExteriorSegments) {
        if (updates.containsKey(segment.uploadKey)) {
          _capturedExterior.add(segment);
        }
      }
      for (final slot in vehicleInteriorSlots) {
        if (updates.containsKey(slot.uploadKey)) {
          _capturedInterior.add(slot);
        }
      }
    });
  }

  Future<void> _captureForSegment(String segmentKey, String label) async {
    final session = ref.read(sessionControllerProvider.notifier);
    session.suppressBackgroundLock();
    XFile? photo;
    try {
      photo = await _picker.pickImage(source: ImageSource.camera);
    } finally {
      session.resumeBackgroundLock();
    }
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
      final uploadResult = await blobStorage.uploadJobImage(
        jobId: widget.jobId,
        content: prepared.bytes,
        segment: segmentKey,
        contentType: prepared.contentType,
      );
      final localPath = uploadResult['localPath'] as String?;
      if (localPath != null) {
        _localPathsBySegment[segmentKey] = localPath;
      }
      await _loadJobImages();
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

  void _maybeAutoCapture(Job job) {
    if (!widget.captureMode ||
        _autoCaptureStarted ||
        _busy ||
        !job.isWaitingInQueue ||
        _totalCaptured > 0) {
      return;
    }
    _autoCaptureStarted = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _captureExterior(VehicleExteriorSegment.front);
      }
    });
  }

  Future<void> _advanceStatus(Job job) async {
    if (job.isInProgress) {
      setState(() {
        _busy = true;
        _error = null;
      });
      try {
        await markJobWashCompleted(ref, job);
        ref.invalidate(jobDetailProvider(widget.jobId));
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Wash complete. Use WhatsApp or Payment below.'),
            ),
          );
        }
      } catch (error) {
        setState(() => _error = error.toString());
      } finally {
        if (mounted) {
          setState(() => _busy = false);
        }
      }
      return;
    }

    if (!job.isWaitingInQueue) {
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final dataStore = ref.read(dataStoreAdapterProvider);
      final updated = await dataStore.patchJob(widget.jobId, status: 'InProgress');
      if (updated.isInProgress) {
        await notifyCustomerWashStartedIfNeeded(
          ref,
          job: updated,
          context: mounted ? context : null,
        );
      }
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

  Widget _segmentThumbnail(String segmentKey) {
    return JobSegmentImage(
      image: _jobImagesBySegment[segmentKey],
      localPath: _localPathsBySegment[segmentKey],
      fit: BoxFit.cover,
    );
  }

  Map<VehicleExteriorSegment, Widget> _exteriorThumbnails() {
    final thumbnails = <VehicleExteriorSegment, Widget>{};
    for (final segment in vehicleExteriorSegments) {
      final key = segment.uploadKey;
      if (_capturedExterior.contains(segment) || _jobImagesBySegment.containsKey(key)) {
        thumbnails[segment] = _segmentThumbnail(key);
      }
    }
    return thumbnails;
  }

  Map<VehicleInteriorSlot, Widget> _interiorThumbnails() {
    final thumbnails = <VehicleInteriorSlot, Widget>{};
    for (final slot in vehicleInteriorSlots) {
      final key = slot.uploadKey;
      if (_capturedInterior.contains(slot) || _jobImagesBySegment.containsKey(key)) {
        thumbnails[slot] = _segmentThumbnail(key);
      }
    }
    return thumbnails;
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
        data: (job) {
          _maybeAutoCapture(job);
          return SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      job.displayPlate,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  JobStatusBadge(status: job.status),
                ],
              ),
              if (job.displayDeliveryAt != null) ...[
                const SizedBox(height: 8),
                DeliveryTimeChip(job: job),
              ],
              if (widget.captureMode && job.isWaitingInQueue) ...[
                const SizedBox(height: 8),
                Text(
                  'Vehicle is queued. Capture photos now, then return to accept the next vehicle.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ],
              const SizedBox(height: 8),
              if (job.vehicleSubtitle != null) Text(job.vehicleSubtitle!),
              if (job.bayId != null)
                Text(
                  'Bay: ${resolveBayLabel(
                    ref.watch(bootstrapProvider).value,
                    job.bayId!,
                    centerId: job.centerId,
                  )}',
                ),
              Text('Photos captured this session: $_totalCaptured'),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ],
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
              if (job.isActive && !job.isAwaitingPayment) ...[
                const SizedBox(height: 16),
                VehicleTopView(
                  captured: _capturedExterior,
                  activeSegment: _activeExterior,
                  busy: _busy,
                  segmentThumbnails: _exteriorThumbnails(),
                  onSegmentTap: _captureExterior,
                ),
                const SizedBox(height: 12),
                VehicleInteriorCaptureRow(
                  captured: _capturedInterior,
                  activeSlot: _activeInterior,
                  busy: _busy,
                  slotThumbnails: _interiorThumbnails(),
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
                  if (job.isInProgress) ...[
                    OutlinedButton.icon(
                      onPressed: _busy
                          ? null
                          : () => showAddVehicleJobSheet(
                                context,
                                ref: ref,
                                anchorJob: job,
                                onAdded: () => ref.invalidate(
                                  jobDetailProvider(widget.jobId),
                                ),
                              ),
                      icon: const Icon(Icons.add),
                      label: const Text('Add service'),
                    ),
                    const SizedBox(height: 8),
                  ],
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
              ] else if (job.isAwaitingPayment) ...[
                const SizedBox(height: 16),
                Text(
                  'Wash complete. Notify the customer and collect payment.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 12),
                JobPostCompletionActions(job: job, ref: ref),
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
        );
        },
      ),
    );
  }
}
