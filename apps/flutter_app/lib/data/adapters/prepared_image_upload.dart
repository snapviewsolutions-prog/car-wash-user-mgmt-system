class PreparedImageUpload {
  const PreparedImageUpload({
    required this.bytes,
    required this.contentType,
  });

  final List<int> bytes;
  final String contentType;
}
