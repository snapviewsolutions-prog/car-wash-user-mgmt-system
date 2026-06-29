class PatronSummary {
  const PatronSummary({
    required this.patronId,
    this.displayName,
    required this.tier,
    this.primaryPhone,
    this.maskedPrimaryPhone,
    this.vehicleCount,
    this.visitsLast365d,
    this.spendInrLast365d,
    this.weightedScore,
  });

  final String patronId;
  final String? displayName;
  final String tier;
  final String? primaryPhone;
  final String? maskedPrimaryPhone;
  final int? vehicleCount;
  final int? visitsLast365d;
  final num? spendInrLast365d;
  final num? weightedScore;

  factory PatronSummary.fromJson(Map<String, dynamic> json) {
    return PatronSummary(
      patronId: json['patronId'] as String,
      displayName: json['displayName'] as String?,
      tier: json['tier'] as String? ?? 'Bronze',
      primaryPhone: json['primaryPhone'] as String?,
      maskedPrimaryPhone: json['maskedPrimaryPhone'] as String?,
      vehicleCount: json['vehicleCount'] as int?,
      visitsLast365d: json['visitsLast365d'] as int?,
      spendInrLast365d: json['spendInrLast365d'] as num?,
      weightedScore: json['weightedScore'] as num?,
    );
  }
}

class PatronDetail {
  const PatronDetail({
    required this.patronId,
    this.displayName,
    required this.tier,
    this.primaryPhone,
    this.maskedPrimaryPhone,
    this.frequencyScore,
    this.monetaryScore,
    this.weightedScore,
    this.visitsLast365d,
    this.spendInrLast365d,
    this.tierCalculatedAt,
    this.fastTrackActive = false,
    this.fastTrackExpiresAt,
    this.secondaryPhones = const [],
  });

  final String patronId;
  final String? displayName;
  final String tier;
  final String? primaryPhone;
  final String? maskedPrimaryPhone;
  final int? frequencyScore;
  final int? monetaryScore;
  final num? weightedScore;
  final int? visitsLast365d;
  final num? spendInrLast365d;
  final String? tierCalculatedAt;
  final bool fastTrackActive;
  final String? fastTrackExpiresAt;
  final List<String> secondaryPhones;

  factory PatronDetail.fromJson(Map<String, dynamic> json) {
    return PatronDetail(
      patronId: json['patronId'] as String,
      displayName: json['displayName'] as String?,
      tier: json['tier'] as String? ?? 'Bronze',
      primaryPhone: json['primaryPhone'] as String?,
      maskedPrimaryPhone: json['maskedPrimaryPhone'] as String?,
      frequencyScore: json['frequencyScore'] as int?,
      monetaryScore: json['monetaryScore'] as int?,
      weightedScore: json['weightedScore'] as num?,
      visitsLast365d: json['visitsLast365d'] as int?,
      spendInrLast365d: json['spendInrLast365d'] as num?,
      tierCalculatedAt: json['tierCalculatedAt'] as String?,
      fastTrackActive: json['fastTrackActive'] as bool? ?? false,
      fastTrackExpiresAt: json['fastTrackExpiresAt'] as String?,
      secondaryPhones: (json['secondaryPhones'] as List<dynamic>?)
              ?.map((e) => e as String)
              .toList() ??
          const [],
    );
  }
}

class PhoneResolveResult {
  const PhoneResolveResult({
    required this.status,
    this.conflict = false,
    this.code,
    this.message,
    this.existingPatronId,
    this.displayName,
    this.maskedPrimaryPhone,
    this.patron,
  });

  final String status;
  final bool conflict;
  final String? code;
  final String? message;
  final String? existingPatronId;
  final String? displayName;
  final String? maskedPrimaryPhone;
  final PatronSummary? patron;

  factory PhoneResolveResult.fromJson(Map<String, dynamic> json) {
    final patronJson = json['patron'] as Map<String, dynamic>?;
    return PhoneResolveResult(
      status: json['status'] as String,
      conflict: json['conflict'] as bool? ?? false,
      code: json['code'] as String?,
      message: json['message'] as String?,
      existingPatronId: json['existingPatronId'] as String?,
      displayName: json['displayName'] as String?,
      maskedPrimaryPhone: json['maskedPrimaryPhone'] as String?,
      patron: patronJson == null ? null : PatronSummary.fromJson(patronJson),
    );
  }
}

class PlateLookupResult {
  const PlateLookupResult({
    required this.status,
    this.registrationNumber,
    this.ownerName,
    this.message,
    this.patron,
  });

  final String status;
  final String? registrationNumber;
  final String? ownerName;
  final String? message;
  final PatronSummary? patron;

  factory PlateLookupResult.fromJson(Map<String, dynamic> json) {
    final patronJson = json['patron'] as Map<String, dynamic>?;
    return PlateLookupResult(
      status: json['status'] as String,
      registrationNumber: json['registrationNumber'] as String?,
      ownerName: json['ownerName'] as String?,
      message: json['message'] as String?,
      patron: patronJson == null ? null : PatronSummary.fromJson(patronJson),
    );
  }
}
