import 'dart:typed_data';

import 'package:flutter_image_compress/flutter_image_compress.dart';

import 'image_processing_adapter.dart';
import 'prepared_image_upload.dart';

/// Resizes and encodes camera captures as WebP (JPEG fallback) before upload.
class CompressingImageProcessingAdapter implements ImageProcessingAdapter {
  CompressingImageProcessingAdapter({
    this.maxDimension = 1920,
    this.quality = 82,
  });

  final int maxDimension;
  final int quality;

  @override
  Future<PreparedImageUpload> prepareForUpload(
    List<int> raw, {
    String? contentType,
  }) async {
    if (raw.isEmpty) {
      throw ArgumentError('Cannot compress empty image bytes');
    }

    final input = raw is Uint8List ? raw : Uint8List.fromList(raw);

    final webp = await FlutterImageCompress.compressWithList(
      input,
      minWidth: maxDimension,
      minHeight: maxDimension,
      quality: quality,
      format: CompressFormat.webp,
    );

    if (webp.isNotEmpty && webp.length < raw.length) {
      return PreparedImageUpload(bytes: webp, contentType: 'image/webp');
    }

    final jpeg = await FlutterImageCompress.compressWithList(
      input,
      minWidth: maxDimension,
      minHeight: maxDimension,
      quality: quality,
      format: CompressFormat.jpeg,
    );

    if (jpeg.isNotEmpty) {
      return PreparedImageUpload(bytes: jpeg, contentType: 'image/jpeg');
    }

    return PreparedImageUpload(
      bytes: raw,
      contentType: contentType ?? 'image/jpeg',
    );
  }
}
