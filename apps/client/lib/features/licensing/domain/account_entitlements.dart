class AccountEntitlements {
  const AccountEntitlements({
    required this.licensed,
    required this.plan,
    required this.planName,
    required this.status,
    this.expiresAt,
    this.remainingDays,
    required this.gstCompanyLimit,
    required this.gstCompanyCount,
    required this.maxGstCompaniesReached,
  });

  factory AccountEntitlements.fromJson(Map<String, dynamic> json) {
    return AccountEntitlements(
      licensed: json['licensed'] as bool? ?? false,
      plan: json['plan'] as String? ?? 'no_plan',
      planName: json['planName'] as String? ?? 'No Plan',
      status: json['status'] as String? ?? 'active',
      expiresAt: json['expiresAt'] as String?,
      remainingDays: json['remainingDays'] as int?,
      gstCompanyLimit: json['gstCompanyLimit'] as int? ?? 2,
      gstCompanyCount: json['gstCompanyCount'] as int? ?? 0,
      maxGstCompaniesReached: json['maxGstCompaniesReached'] as bool? ?? false,
    );
  }

  static const unlicensed = AccountEntitlements(
    licensed: false,
    plan: 'no_plan',
    planName: 'No Plan',
    status: 'active',
    gstCompanyLimit: 2,
    gstCompanyCount: 0,
    maxGstCompaniesReached: false,
  );

  final bool licensed;
  final String plan;
  final String planName;
  final String status;
  final String? expiresAt;
  final int? remainingDays;
  final int gstCompanyLimit;
  final int gstCompanyCount;
  final bool maxGstCompaniesReached;
}
