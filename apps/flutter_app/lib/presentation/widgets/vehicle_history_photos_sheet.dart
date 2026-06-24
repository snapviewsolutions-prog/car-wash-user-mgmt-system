import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/di/providers.dart';
import '../../domain/entities/job_image.dart';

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
    _loadImages();
  }

  Future<void> _loadImages() async {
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
    try {
      final dataStore = ref.read(dataStoreAdapterProvider);
      final content = await dataStore.getJobImageContent(
        image.jobId,
        image.imageId,
      );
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
                    child: Image.memory(
                      Uint8List.fromList(content.bytes),
                      fit: BoxFit.contain,
                      errorBuilder: (context, error, stackTrace) => const Padding(
                        padding: EdgeInsets.all(24),
                        child: Text('Could not display image'),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      );
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to load photo: $error')),
      );
    }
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
                'Photos from earlier visits for this vehicle.',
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

class _ThumbnailTile extends ConsumerStatefulWidget {
  const _ThumbnailTile({
    required this.image,
    required this.onTap,
  });

  final JobImageRef image;
  final VoidCallback onTap;

  @override
  ConsumerState<_ThumbnailTile> createState() => _ThumbnailTileState();
}

class _ThumbnailTileState extends ConsumerState<_ThumbnailTile> {
  Uint8List? _previewBytes;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadPreview();
  }

  Future<void> _loadPreview() async {
    try {
      final dataStore = ref.read(dataStoreAdapterProvider);
      final content = await dataStore.getJobImageContent(
        widget.image.jobId,
        widget.image.imageId,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _previewBytes = Uint8List.fromList(content.bytes);
        _loading = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: widget.onTap,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border.all(color: Theme.of(context).dividerColor),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: _loading
                  ? const Center(
                      child: SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : _previewBytes != null
                      ? ClipRRect(
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(7),
                          ),
                          child: Image.memory(
                            _previewBytes!,
                            fit: BoxFit.cover,
                          ),
                        )
                      : ColoredBox(
                          color: Theme.of(context)
                              .colorScheme
                              .surfaceContainerHighest,
                          child: const Center(
                            child: Icon(Icons.broken_image, size: 28),
                          ),
                        ),
            ),
            Padding(
              padding: const EdgeInsets.all(4),
              child: Text(
                widget.image.segment,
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
