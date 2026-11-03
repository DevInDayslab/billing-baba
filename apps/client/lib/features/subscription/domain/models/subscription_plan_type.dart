import 'package:freezed_annotation/freezed_annotation.dart';

enum SubscriptionPlanType {
  @JsonValue('no_plan')
  none,
  @JsonValue('gold')
  gold,
  @JsonValue('platinum')
  platinum,
  @JsonValue('pro')
  pro;

  static SubscriptionPlanType fromApi(String value) => switch (value) {
    'gold' => SubscriptionPlanType.gold,
    'platinum' => SubscriptionPlanType.platinum,
    'pro' => SubscriptionPlanType.pro,
    _ => SubscriptionPlanType.none,
  };
}

extension SubscriptionPlanTypeX on SubscriptionPlanType {
  String get apiValue => switch (this) {
    SubscriptionPlanType.none => 'no_plan',
    SubscriptionPlanType.gold => 'gold',
    SubscriptionPlanType.platinum => 'platinum',
    SubscriptionPlanType.pro => 'pro',
  };

  String get displayName => switch (this) {
    SubscriptionPlanType.none => 'No Plan',
    SubscriptionPlanType.gold => 'Gold',
    SubscriptionPlanType.platinum => 'Platinum',
    SubscriptionPlanType.pro => 'Billing Baba Pro',
  };

  bool get isPurchasable => this == SubscriptionPlanType.pro;
}
