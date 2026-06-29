class CenterServicePrice {
  const CenterServicePrice({
    required this.vehicleType,
    required this.jobType,
    this.price,
  });

  final String vehicleType;
  final String jobType;
  final num? price;

  factory CenterServicePrice.fromJson(Map<String, dynamic> json) {
    return CenterServicePrice(
      vehicleType: json['vehicleType'] as String,
      jobType: json['jobType'] as String,
      price: json['price'] as num?,
    );
  }

  Map<String, dynamic> toJson() => {
        'vehicleType': vehicleType,
        'jobType': jobType,
        if (price != null) 'price': price,
      };
}
