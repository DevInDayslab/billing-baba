import 'package:billing_baba/core/network/api_endpoints.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

/// Whether the signed-in account is waiting to be deleted.
@immutable
class AccountDeletionStatus {
  const AccountDeletionStatus({this.scheduledAt, this.graceDays = 7});

  factory AccountDeletionStatus.fromJson(Map<String, dynamic> json) {
    final raw = json['scheduled_deletion_at'];
    final grace = json['grace_days'];
    return AccountDeletionStatus(
      scheduledAt: raw is String ? DateTime.tryParse(raw)?.toLocal() : null,
      graceDays: grace is int ? grace : 7,
    );
  }

  static const none = AccountDeletionStatus();

  /// When the account will be erased; null when no deletion is pending.
  final DateTime? scheduledAt;

  /// Cooling-off period the server applies to a new request.
  final int graceDays;

  bool get isScheduled => scheduledAt != null;

  @override
  bool operator ==(Object other) =>
      other is AccountDeletionStatus &&
      other.scheduledAt == scheduledAt &&
      other.graceDays == graceDays;

  @override
  int get hashCode => Object.hash(scheduledAt, graceDays);
}

/// Proof that the user controls the account's mobile number.
@immutable
class AccountOwnerVerification {
  /// MSG91 OTP access token for the account's number.
  const AccountOwnerVerification.otp(String accessToken)
    : _accessToken = accessToken,
      _reviewOtp = null;

  /// The App Review account's fixed OTP (no SMS is sent to that number).
  const AccountOwnerVerification.review(String otp)
    : _accessToken = null,
      _reviewOtp = otp;

  final String? _accessToken;
  final String? _reviewOtp;

  Map<String, dynamic> toJson() => {
    if (_accessToken != null) 'access_token': _accessToken,
    if (_reviewOtp != null) 'review_otp': _reviewOtp,
  };
}

/// Account deletion: requested with an OTP, carried out by the server after
/// a cooling-off period, cancellable (with an OTP) until then.
class AccountDeletionRepository {
  AccountDeletionRepository(this._dio);

  final Dio _dio;

  static const _path = '${ApiEndpoints.auth}/me/deletion';
  static const _cancelPath = '${ApiEndpoints.auth}/me/cancel-deletion';

  Future<AccountDeletionStatus> status() async {
    final response = await _dio.get<Map<String, dynamic>>(_path);
    return _parse(response);
  }

  Future<AccountDeletionStatus> request(
    AccountOwnerVerification verification,
  ) async {
    final response = await _dio.post<Map<String, dynamic>>(
      _path,
      data: verification.toJson(),
    );
    return _parse(response);
  }

  Future<AccountDeletionStatus> cancel(
    AccountOwnerVerification verification,
  ) async {
    final response = await _dio.post<Map<String, dynamic>>(
      _cancelPath,
      data: verification.toJson(),
    );
    return _parse(response);
  }

  AccountDeletionStatus _parse(Response<Map<String, dynamic>> response) {
    final data = response.data?['data'];
    if (data is! Map<String, dynamic>) {
      throw DioException(
        requestOptions: response.requestOptions,
        message: 'Invalid account deletion response',
      );
    }
    return AccountDeletionStatus.fromJson(data);
  }
}
