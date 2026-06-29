import '../../core/utils/local_image_storage.dart';

class JobImageRef {
  const JobImageRef({
    required this.imageId,
    required this.jobId,
    required this.segment,
    required this.byteSize,
    required this.createdAt,
    this.contentType,
    this.storageKey,
    this.checksum,
  });

  final String imageId;
  final String jobId;
  final String segment;
  final int byteSize;
  final DateTime createdAt;
  final String? contentType;
  final String? storageKey;
  final String? checksum;

  bool get isLocalStorage => LocalImageStorage.isLocalUri(storageKey);

  factory JobImageRef.fromJson(Map<String, dynamic> json) {
    return JobImageRef(
      imageId: json['imageId'] as String,
      jobId: json['jobId'] as String,
      segment: json['segment'] as String,
      byteSize: (json['byteSize'] as num).toInt(),
      createdAt: DateTime.parse(json['createdAt'] as String),
      contentType: json['contentType'] as String?,
      storageKey: json['storageKey'] as String?,
      checksum: json['checksum'] as String?,
    );
  }
}

class JobImageContent {
  const JobImageContent({
    required this.bytes,
    required this.contentType,
  });

  final List<int> bytes;
  final String contentType;
}
