import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/di/providers.dart';
import '../../domain/entities/job_image.dart';
import 'job_segment_image.dart';

Future<bool> _confirmLoadVehiclePhotos(BuildContext context) {
  return showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Load vehicle photos?'),
      content: const Text(
        'This will query cloud storage for previous visit photos and may '
        'download image data. Continue only if you need to review them.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('Load photos'),
        ),
      ],
    ),
  ).then((value) => value ?? false);
}

Future<void> confirmAndShowVehicleHistoryPhotos(
  BuildContext context,
  WidgetRef ref, {
  required String vehicleId,
  required String plateLabel,
}) async {
  final confirmed = await _confirmLoadVehiclePhotos(context);
  if (!confirmed || !context.mounted) {
    return;
  }
  await showVehicleHistoryPhotos(
    context,
    ref,
    vehicleId: vehicleId,
    plateLabel: plateLabel,
  );
}

Future<void> showVehicleHistoryPhotos(
  BuildContext context,
  WidgetRef ref, {
  required String vehicleId,
  required String plateLabel,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) {
      return _VehicleHistoryPhotosSheet(
        vehicleId: vehicleId,
        plateLabel: plateLabel,
      );
    },
  );
}

class _VehicleHistoryPhotosSheet extends ConsumerStatefulWidget {
  const _VehicleHistoryPhotosSheet({
    required this.vehicleId,
    required this.plateLabel,
  });

  final String vehicleId;
  final String plateLabel;

  @override
  ConsumerState<_VehicleHistoryPhotosSheet> createState() =>
      _VehicleHistoryPhotosSheetState();
}

class _VehicleHistoryPhotosSheetState
    extends ConsumerState<_VehicleHistoryPhotosSheet> {
  List<JobImageRef>? _images;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadImageRefs();
  }

  Future<void> _loadImageRefs() async {
    try {
      final dataStore = ref.read(dataStoreAdapterProvider);
      final images = await dataStore.listVehicleImages(widget.vehicleId);
      if (!mounted) {
        return;
      }
      setState(() {
        _images = images;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  Future<void> _openImage(JobImageRef image) async {
    if (!mounted) {
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return Dialog(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppBar(
                title: Text(image.segment),
                automaticallyImplyLeading: false,
                actions: [
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(dialogContext).pop(),
                  ),
                ],
              ),
              Flexible(
                child: InteractiveViewer(
                  child: JobSegmentImage(
                    image: image,
                    fit: BoxFit.contain,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.sizeOf(context).height * 0.75;

    return SafeArea(
      child: SizedBox(
        height: maxHeight,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Previous photos — ${widget.plateLabel}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 4),
              Text(
                'Tap a segment to download and view the photo.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 16),
              Expanded(child: _buildBody(context)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(child: Text(_error!));
    }
    final images = _images ?? [];
    if (images.isEmpty) {
      return const Center(child: Text('No previous photos on file.'));
    }

    return GridView.builder(
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
      ),
      itemCount: images.length,
      itemBuilder: (context, index) {
        final image = images[index];
        return _ThumbnailTile(
          image: image,
          onTap: () => _openImage(image),
        );
      },
    );
  }
}

class _ThumbnailTile extends StatelessWidget {
  const _ThumbnailTile({
    required this.image,
    required this.onTap,
  });

  final JobImageRef image;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return InkWell(
      onTap: onTap,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border.all(color: Theme.of(context).dividerColor),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: ColoredBox(
                color: colorScheme.surfaceContainerHighest,
                child: Center(
                  child: Icon(
                    Icons.photo_outlined,
                    color: colorScheme.primary,
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(4),
              child: Text(
                image.segment,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall,
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
