import 'prepared_image_upload.dart';

abstract class ImageProcessingAdapter {
  Future<PreparedImageUpload> prepareForUpload(
    List<int> raw, {
    String? contentType,
  });
}
