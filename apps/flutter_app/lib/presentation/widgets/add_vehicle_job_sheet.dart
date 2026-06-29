import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/di/providers.dart';
import '../../domain/entities/job.dart';
import '../../domain/entities/job_types.dart';
import '../screens/jobs/job_queue_screen.dart';

Future<void> showAddVehicleJobSheet(
  BuildContext context, {
  required WidgetRef ref,
  required Job anchorJob,
  VoidCallback? onAdded,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Theme.of(context).colorScheme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (context) => _AddVehicleJobSheet(
      anchorJob: anchorJob,
      onAdded: onAdded,
    ),
  );
}

class _AddVehicleJobSheet extends ConsumerStatefulWidget {
  const _AddVehicleJobSheet({
    required this.anchorJob,
    this.onAdded,
  });

  final Job anchorJob;
  final VoidCallback? onAdded;

  @override
  ConsumerState<_AddVehicleJobSheet> createState() => _AddVehicleJobSheetState();
}

class _AddVehicleJobSheetState extends ConsumerState<_AddVehicleJobSheet> {
  String _selectedJobType = JobTypes.bodyWash;
  bool _loading = false;
  String? _error;

  Future<void> _submit() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final dataStore = ref.read(dataStoreAdapterProvider);
      await dataStore.createJob(
        vehicleId: widget.anchorJob.vehicleId,
        centerId: widget.anchorJob.centerId,
        make: widget.anchorJob.make,
        model: widget.anchorJob.model,
        color: widget.anchorJob.color,
        vehicleType: widget.anchorJob.vehicleType,
        jobType: _selectedJobType,
        insertAfterJobId: widget.anchorJob.isWaitingInQueue
            ? widget.anchorJob.jobId
            : null,
      );
      ref.invalidate(liveQueueProvider);
      ref.invalidate(jobListProvider);
      widget.onAdded?.call();

      if (!mounted) {
        return;
      }
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Added $_selectedJobType for ${widget.anchorJob.displayPlate}',
          ),
        ),
      );
    } catch (error) {
      if (mounted) {
        setState(() => _error = error.toString());
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: colorScheme.outline,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Add service',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 4),
              Text(
                widget.anchorJob.isInProgress
                    ? '${widget.anchorJob.displayPlate} — added to this visit'
                    : '${widget.anchorJob.displayPlate} — queued after this job',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: colorScheme.onSurfaceVariant,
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
                onChanged: (value) {
                  if (value != null) {
                    setState(() => _selectedJobType = value);
                  }
                },
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  style: TextStyle(color: colorScheme.error),
                ),
              ],
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _loading ? null : _submit,
                child: _loading
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Add to queue'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
