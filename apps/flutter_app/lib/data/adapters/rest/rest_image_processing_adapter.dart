import '../image_processing_adapter.dart';
import '../prepared_image_upload.dart';

class PassThroughImageProcessingAdapter implements ImageProcessingAdapter {
  @override
  Future<PreparedImageUpload> prepareForUpload(
    List<int> raw, {
    String? contentType,
  }) async {
    return PreparedImageUpload(
      bytes: raw,
      contentType: contentType ?? 'image/jpeg',
    );
  }
}
