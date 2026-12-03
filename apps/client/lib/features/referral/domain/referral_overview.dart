/// What the Refer & Earn screen shows, as returned by `GET /referrals/me`.
class ReferralOverview {
  const ReferralOverview({
    required this.code,
    required this.rewardDays,
    required this.enabled,
    required this.canEnterCode,
    required this.joinedWithCode,
    required this.shareText,
    required this.stats,
    required this.history,
  });

  factory ReferralOverview.fromJson(Map<String, dynamic> json) {
    final stats = json['stats'] as Map<String, dynamic>? ?? const {};
    final history = json['history'] as List<dynamic>? ?? const [];
    return ReferralOverview(
      code: json['code'] as String? ?? '',
      rewardDays: (json['rewardDays'] as num?)?.toInt() ?? 30,
      enabled: json['enabled'] as bool? ?? true,
      canEnterCode: json['canEnterCode'] as bool? ?? false,
      joinedWithCode: json['joinedWithCode'] as bool? ?? false,
      shareText: json['shareText'] as String? ?? '',
      stats: ReferralStats(
        referred: (stats['referred'] as num?)?.toInt() ?? 0,
        purchased: (stats['purchased'] as num?)?.toInt() ?? 0,
        daysEarned: (stats['daysEarned'] as num?)?.toInt() ?? 0,
        daysWaiting: (stats['daysWaiting'] as num?)?.toInt() ?? 0,
      ),
      history: history
          .whereType<Map<String, dynamic>>()
          .map(ReferralHistoryItem.fromJson)
          .toList(),
    );
  }

  final String code;
  final int rewardDays;
  final bool enabled;

  /// True only while the account can still add someone else's code.
  final bool canEnterCode;
  final bool joinedWithCode;
  final String shareText;
  final ReferralStats stats;
  final List<ReferralHistoryItem> history;
}

class ReferralStats {
  const ReferralStats({
    required this.referred,
    required this.purchased,
    required this.daysEarned,
    required this.daysWaiting,
  });

  final int referred;
  final int purchased;

  /// Days already added to the licence.
  final int daysEarned;

  /// Days that will be added at the next purchase.
  final int daysWaiting;
}

class ReferralHistoryItem {
  const ReferralHistoryItem({
    required this.id,
    required this.who,
    required this.status,
    required this.rewardDays,
    required this.rewardState,
    required this.signedUpAt,
    required this.purchasedAt,
  });

  factory ReferralHistoryItem.fromJson(Map<String, dynamic> json) {
    DateTime? parse(Object? value) =>
        value is String ? DateTime.tryParse(value)?.toLocal() : null;
    return ReferralHistoryItem(
      id: json['id'] as String? ?? '',
      who: json['who'] as String? ?? 'A friend',
      status: json['status'] as String? ?? 'signed_up',
      rewardDays: (json['rewardDays'] as num?)?.toInt() ?? 0,
      rewardState: json['rewardState'] as String? ?? 'none',
      signedUpAt: parse(json['signedUpAt']),
      purchasedAt: parse(json['purchasedAt']),
    );
  }

  final String id;
  final String who;

  /// `signed_up` or `purchased`.
  final String status;
  final int rewardDays;

  /// `none`, `applied`, `banked` or `capped`.
  final String rewardState;
  final DateTime? signedUpAt;
  final DateTime? purchasedAt;

  bool get isPurchased => status == 'purchased';
}
