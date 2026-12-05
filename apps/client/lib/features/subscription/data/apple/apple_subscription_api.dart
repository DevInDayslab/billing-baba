import 'package:dio/dio.dart';
import 'package:billing_baba/core/network/api_endpoints.dart';

/// Backend verdict for a StoreKit transaction. Entitlement comes from the
/// server only — the app never decides on its own that a plan is active.
class AppleVerifyResult {
  const AppleVerifyResult({
    required this.entitled,
    required this.expiresAt,
    required this.providerStatus,
    this.autoRenew,
  });

  factory AppleVerifyResult.fromJson(Map<String, dynamic> json) {
    final expires = json['expiresAt'] as String?;
    return AppleVerifyResult(
      entitled: json['entitled'] as bool? ?? false,
      expiresAt: expires == null ? null : DateTime.tryParse(expires)?.toLocal(),
      providerStatus: json['providerStatus'] as String? ?? 'expired',
      autoRenew: json['autoRenew'] as bool?,
    );
  }

  final bool entitled;
  final DateTime? expiresAt;
  final String providerStatus;
  final bool? autoRenew;
}

class AppleRestoreResult {
  const AppleRestoreResult({
    required this.restored,
    required this.failed,
    required this.entitled,
  });

  factory AppleRestoreResult.fromJson(Map<String, dynamic> json) =>
      AppleRestoreResult(
        restored: json['restored'] as int? ?? 0,
        failed: json['failed'] as int? ?? 0,
        entitled: json['entitled'] as bool? ?? false,
      );

  final int restored;
  final int failed;
  final bool entitled;
}

class AppleEligibility {
  const AppleEligibility({required this.eligible, this.reason});

  final bool eligible;
  final String? reason;
}

/// Server error codes the purchase UI reacts to.
abstract final class AppleApiErrorCodes {
  static const ownedByOther = 'APPLE_SUBSCRIPTION_OWNED_BY_OTHER';
  static const accountMismatch = 'APPLE_ACCOUNT_MISMATCH';
  static const rejected = 'APPLE_TRANSACTION_REJECTED';
  static const verificationFailed = 'APPLE_VERIFICATION_FAILED';
  static const notConfigured = 'APPLE_NOT_CONFIGURED';
}

class AppleSubscriptionApi {
  AppleSubscriptionApi(this._dio);

  final Dio _dio;

  Future<AppleVerifyResult> verify(String signedTransaction) async {
    final response = await _dio.post<Map<String, dynamic>>(
      ApiEndpoints.subscriptionAppleVerify,
      data: {'signedTransaction': signedTransaction},
    );
    return AppleVerifyResult.fromJson(_data(response));
  }

  Future<AppleRestoreResult> restore(List<String> signedTransactions) async {
    final response = await _dio.post<Map<String, dynamic>>(
      ApiEndpoints.subscriptionAppleRestore,
      data: {'signedTransactions': signedTransactions},
    );
    return AppleRestoreResult.fromJson(_data(response));
  }

  Future<AppleEligibility> eligibility() async {
    final response = await _dio.get<Map<String, dynamic>>(
      ApiEndpoints.subscriptionAppleEligibility,
    );
    final data = _data(response);
    return AppleEligibility(
      eligible: data['eligible'] as bool? ?? true,
      reason: data['reason'] as String?,
    );
  }

  Map<String, dynamic> _data(Response<Map<String, dynamic>> response) {
    final data = response.data?['data'];
    if (data is Map<String, dynamic>) return data;
    throw const FormatException('Unexpected response from server');
  }
}
