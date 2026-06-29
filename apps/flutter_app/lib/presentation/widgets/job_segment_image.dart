import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/di/providers.dart';
import '../../core/utils/local_image_storage.dart';
import '../../domain/entities/job_image.dart';

/// Renders a job segment photo from local disk or cloud storage.
class JobSegmentImage extends ConsumerStatefulWidget {
  const JobSegmentImage({
    this.image,
    this.localPath,
    this.fit = BoxFit.cover,
    this.placeholder,
    super.key,
  });

  final JobImageRef? image;
  final String? localPath;
  final BoxFit fit;
  final Widget? placeholder;

  @override
  ConsumerState<JobSegmentImage> createState() => _JobSegmentImageState();
}

class _JobSegmentImageState extends ConsumerState<JobSegmentImage> {
  String? _resolvedLocalPath;
  Uint8List? _cloudBytes;
  bool _loading = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _resolvedLocalPath = widget.localPath;
    if (widget.image != null) {
      _load();
    }
  }

  @override
  void didUpdateWidget(covariant JobSegmentImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.localPath != widget.localPath) {
      _resolvedLocalPath = widget.localPath;
    }
    if (oldWidget.image != widget.image) {
      _load();
    }
  }

  Future<void> _load() async {
    final image = widget.image;
    if (image == null) {
      return;
    }

    if (image.isLocalStorage && image.storageKey != null) {
      setState(() {
        _loading = true;
        _failed = false;
        _cloudBytes = null;
      });
      try {
        final path = await LocalImageStorage.resolveLocalPath(image.storageKey!);
        if (!mounted) {
          return;
        }
        setState(() {
          _resolvedLocalPath = path;
          _loading = false;
        });
      } catch (_) {
        if (!mounted) {
          return;
        }
        setState(() {
          _resolvedLocalPath = null;
          _loading = false;
          _failed = true;
        });
      }
      return;
    }

    setState(() {
      _loading = true;
      _failed = false;
      _resolvedLocalPath = null;
    });
    try {
      final dataStore = ref.read(dataStoreAdapterProvider);
      final content = await dataStore.getJobImageContent(image.jobId, image.imageId);
      if (!mounted) {
        return;
      }
      setState(() {
        _cloudBytes = Uint8List.fromList(content.bytes);
        _loading = false;
      });
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return widget.placeholder ??
          const Center(
            child: SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          );
    }

    final localPath = _resolvedLocalPath;
    if (localPath != null) {
      final file = File(localPath);
      if (file.existsSync()) {
        return Image.file(
          file,
          fit: widget.fit,
          errorBuilder: (context, error, stackTrace) => _failure(),
        );
      }
      return _failure();
    }

    final cloudBytes = _cloudBytes;
    if (cloudBytes != null) {
      return Image.memory(
        cloudBytes,
        fit: widget.fit,
        errorBuilder: (context, error, stackTrace) => _failure(),
      );
    }

    if (_failed) {
      return _failure();
    }

    return widget.placeholder ?? const SizedBox.shrink();
  }

  Widget _failure() =>
      widget.placeholder ??
      ColoredBox(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        child: const Center(child: Icon(Icons.broken_image, size: 20)),
      );
}
