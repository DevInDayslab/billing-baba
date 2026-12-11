import 'package:billing_baba/features/auth/models/account_profile.dart';
import 'package:billing_baba/features/auth/models/auth_user.dart';
import 'package:billing_baba/features/auth/models/business_summary.dart';
import 'package:billing_baba/features/licensing/domain/account_entitlements.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'auth_session.freezed.dart';
part 'auth_session.g.dart';

AccountEntitlements? _entitlementsFromJson(Object? json) {
  if (json is! Map<String, dynamic>) return null;
  return AccountEntitlements.fromJson(json);
}

Object? _entitlementsToJson(AccountEntitlements? value) => value;

@freezed
abstract class AuthSession with _$AuthSession {
  const factory AuthSession({
    @JsonKey(name: 'access_token') required String accessToken,
    @JsonKey(name: 'refresh_token') required String refreshToken,
    @JsonKey(name: 'expires_in') required int expiresIn,
    required AuthUser user,
    required List<BusinessSummary> businesses,
    @JsonKey(name: 'device_trust_token') String? deviceTrustToken,
    @JsonKey(name: 'device_trust_expires_at') String? deviceTrustExpiresAt,

    /// Set when the account is scheduled for deletion. Such a session may
    /// only cancel the deletion or sign out; the server refuses the rest.
    @JsonKey(name: 'account_deletion') Map<String, dynamic>? accountDeletion,
  }) = _AuthSession;

  factory AuthSession.fromJson(Map<String, dynamic> json) =>
      _$AuthSessionFromJson(json);
}

extension AuthSessionAccountDeletion on AuthSession {
  /// When the account will be deleted; null when no deletion is pending.
  DateTime? get accountDeletionScheduledAt {
    final raw = accountDeletion?['scheduled_deletion_at'];
    return raw is String ? DateTime.tryParse(raw)?.toLocal() : null;
  }

  bool get isAccountDeletionPending => accountDeletionScheduledAt != null;
}

@freezed
abstract class MeResponse with _$MeResponse {
  const factory MeResponse({
    required AuthUser user,
    required List<BusinessSummary> businesses,
    required AccountProfile profile,
    @JsonKey(name: 'selected_business') BusinessSummary? selectedBusiness,
    @JsonKey(fromJson: _entitlementsFromJson, toJson: _entitlementsToJson)
    AccountEntitlements? entitlements,

    /// Server-signed offline licence; absent on servers without a signing key.
    @JsonKey(name: 'licence_token') String? licenceToken,
  }) = _MeResponse;

  factory MeResponse.fromJson(Map<String, dynamic> json) =>
      _$MeResponseFromJson(json);
}
