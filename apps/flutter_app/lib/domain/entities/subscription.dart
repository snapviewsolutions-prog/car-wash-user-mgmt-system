class Subscription {
  const Subscription({
    required this.plan,
    required this.status,
    this.expiresAt,
    this.daysUntilExpiry,
    this.showRenewalWarning = false,
  });

  final String plan;
  final String status;
  final String? expiresAt;
  final int? daysUntilExpiry;
  final bool showRenewalWarning;

  bool get isExpired => status == 'expired';
  bool get isSuspended => status == 'suspended';

  factory Subscription.fromJson(Map<String, dynamic>? json) {
    if (json == null) {
      return const Subscription(plan: 'trial', status: 'active');
    }
    return Subscription(
      plan: json['plan'] as String? ?? 'trial',
      status: json['status'] as String? ?? 'active',
      expiresAt: json['expiresAt'] as String?,
      daysUntilExpiry: json['daysUntilExpiry'] as int?,
      showRenewalWarning: json['showRenewalWarning'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
        'plan': plan,
        'status': status,
        if (expiresAt != null) 'expiresAt': expiresAt,
        if (daysUntilExpiry != null) 'daysUntilExpiry': daysUntilExpiry,
        'showRenewalWarning': showRenewalWarning,
      };
}
