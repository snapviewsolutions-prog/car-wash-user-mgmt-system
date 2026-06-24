/// Post-upload image processing hook.
///
/// The default [NoOpImageProcessingAdapter] stores images without side effects.
/// Future implementations may call external services for:
/// - license plate detection / OCR
/// - scratch assessment
/// - paint fade analysis
abstract class ImageProcessingAdapter {
  Future<ImageProcessingResult> processImage(ImageProcessingRequest request);
}

class ImageProcessingRequest {
  const ImageProcessingRequest({
    required this.imageId,
    required this.jobId,
    required this.vehicleId,
    required this.enterpriseId,
    required this.storageKey,
    required this.segment,
    required this.byteSize,
  });

  final String imageId;
  final String jobId;
  final String vehicleId;
  final String enterpriseId;
  final String storageKey;
  final String segment;
  final int byteSize;
}

class ImageProcessingResult {
  const ImageProcessingResult({required this.status});

  final String status;
}

/// No-op processor — images are stored only; no external HTTP calls.
class NoOpImageProcessingAdapter implements ImageProcessingAdapter {
  @override
  Future<ImageProcessingResult> processImage(
    ImageProcessingRequest request,
  ) async {
    return const ImageProcessingResult(status: 'stored');
  }
}
