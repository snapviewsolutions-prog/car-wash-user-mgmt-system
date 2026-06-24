class JobImageRef {
  const JobImageRef({
    required this.imageId,
    required this.jobId,
    required this.segment,
    required this.byteSize,
    required this.createdAt,
    this.contentType,
  });

  final String imageId;
  final String jobId;
  final String segment;
  final int byteSize;
  final DateTime createdAt;
  final String? contentType;

  factory JobImageRef.fromJson(Map<String, dynamic> json) {
    return JobImageRef(
      imageId: json['imageId'] as String,
      jobId: json['jobId'] as String,
      segment: json['segment'] as String,
      byteSize: (json['byteSize'] as num).toInt(),
      createdAt: DateTime.parse(json['createdAt'] as String),
      contentType: json['contentType'] as String?,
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
