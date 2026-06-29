import '../../core/utils/plate_utils.dart';

class Job {
  const Job({
    required this.jobId,
    required this.enterpriseId,
    required this.centerId,
    required this.vehicleId,
    required this.status,
    this.registrationNumber,
    this.bayId,
    this.technicianId,
    this.price,
    this.paymentMethod,
    this.amountPaid,
    this.cashAmount,
    this.upiAmount,
    this.make,
    this.model,
    this.color,
    this.vehicleType,
    this.jobType,
    this.requestedDeliveryAt,
    this.expectedDeliveryAt,
    this.startedAt,
    this.completedAt,
    this.cancelledAt,
    this.createdAt,
    this.queuePosition,
    this.isImmediate,
    this.deadlineWarning = false,
    this.loyaltyTier,
    this.ownerPhone,
  });

  final String jobId;
  final String enterpriseId;
  final String centerId;
  final String vehicleId;
  final String status;
  final String? registrationNumber;
  final String? bayId;
  final String? technicianId;
  final num? price;
  final String? paymentMethod;
  final num? amountPaid;
  final num? cashAmount;
  final num? upiAmount;
  final String? make;
  final String? model;
  final String? color;
  final String? vehicleType;
  final String? jobType;
  final String? requestedDeliveryAt;
  final String? expectedDeliveryAt;
  final String? startedAt;
  final String? completedAt;
  final String? cancelledAt;
  final String? createdAt;
  final int? queuePosition;
  final bool? isImmediate;
  final bool deadlineWarning;
  final String? loyaltyTier;
  final String? ownerPhone;

  bool get isCompleted => status == 'Completed';

  bool get isCancelled => status == 'Cancelled';

  bool get isAwaitingPayment => status == 'AwaitingPayment';

  bool get isActive => !isCompleted && !isCancelled;

  bool get isInLiveQueue =>
      isWaitingInQueue || isInProgress || isAwaitingPayment;

  bool get isWaitingInQueue => status == 'Queued' || status == 'Pending';

  bool get isInProgress => status == 'InProgress';

  /// Plate for queue cards; falls back to internal vehicle id.
  String get displayPlate {
    final plate = registrationNumber;
    if (plate == null || plate.isEmpty) {
      return vehicleId;
    }
    return formatPlateDisplay(plate);
  }

  String? get vehicleSubtitle {
    final parts = <String>[
      if (vehicleType != null && vehicleType!.isNotEmpty) vehicleType!,
      if (make != null && make!.isNotEmpty) make!,
      if (model != null && model!.isNotEmpty) model!,
      if (color != null && color!.isNotEmpty) color!,
    ];
    if (parts.isEmpty) {
      return null;
    }
    return parts.join(' • ');
  }

  /// Display deadline: customer-requested time, else computed expectation.
  String? get displayDeliveryAt => requestedDeliveryAt ?? expectedDeliveryAt;

  factory Job.fromJson(Map<String, dynamic> json) {
    return Job(
      jobId: json['jobId'] as String,
      enterpriseId: json['enterpriseId'] as String,
      centerId: json['centerId'] as String,
      vehicleId: json['vehicleId'] as String,
      status: json['status'] as String,
      registrationNumber: json['registrationNumber'] as String?,
      bayId: json['bayId'] as String?,
      technicianId: json['technicianId'] as String?,
      price: json['price'] as num?,
      paymentMethod: json['paymentMethod'] as String?,
      amountPaid: json['amountPaid'] as num?,
      cashAmount: json['cashAmount'] as num?,
      upiAmount: json['upiAmount'] as num?,
      make: json['make'] as String?,
      model: json['model'] as String?,
      color: json['color'] as String?,
      vehicleType: json['vehicleType'] as String?,
      jobType: json['jobType'] as String?,
      requestedDeliveryAt: json['requestedDeliveryAt'] as String?,
      expectedDeliveryAt: json['expectedDeliveryAt'] as String?,
      startedAt: json['startedAt'] as String?,
      completedAt: json['completedAt'] as String?,
      cancelledAt: json['cancelledAt'] as String?,
      createdAt: json['createdAt'] as String?,
      queuePosition: json['queuePosition'] as int?,
      isImmediate: json['isImmediate'] as bool?,
      deadlineWarning: json['deadlineWarning'] as bool? ?? false,
      loyaltyTier: json['loyaltyTier'] as String?,
      ownerPhone: json['ownerPhone'] as String?,
    );
  }
}
