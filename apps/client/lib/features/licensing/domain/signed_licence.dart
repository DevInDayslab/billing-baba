import 'dart:convert';

import 'package:billing_baba/features/licensing/domain/licence_public_keys.dart';
import 'package:cryptography/cryptography.dart';

/// Licence signed by the server (Ed25519 JWS). Only a token whose signature
/// checks out with a bundled public key becomes a [SignedLicence].
class SignedLicence {
  const SignedLicence({
    required this.token,
    required this.accountId,
    required this.licensed,
    required this.plan,
    required this.expiresAt,
    required this.verifiedAt,
    required this.enforced,
    required this.maxOfflineDays,
    required this.graceDays,
  });

  final String token;
  final String accountId;
  final bool licensed;
  final String plan;

  /// Plan end (UTC); null when the plan has no end date.
  final DateTime? expiresAt;

  /// Server time of the online check that issued this token (UTC).
  final DateTime verifiedAt;

  /// False only when the server's emergency switch turned the offline limit off.
  final bool enforced;
  final int maxOfflineDays;
  final int graceDays;
}

class SignedLicenceVerifier {
  SignedLicenceVerifier({Map<String, List<int>>? publicKeys})
    : _publicKeys = publicKeys ?? kLicencePublicKeys;

  final Map<String, List<int>> _publicKeys;

  /// Returns null for anything that is not a valid token for [expectedAccountId].
  Future<SignedLicence?> verify(
    String? token, {
    required String expectedAccountId,
  }) async {
    if (token == null || token.isEmpty) return null;
    final parts = token.split('.');
    if (parts.length != 3) return null;
    try {
      final header = _decodeJson(parts[0]);
      if (header['alg'] != 'EdDSA') return null;
      final key = _publicKeys[header['kid']];
      if (key == null) return null;

      final ok = await Ed25519().verify(
        ascii.encode('${parts[0]}.${parts[1]}'),
        signature: Signature(
          base64Url.decode(base64Url.normalize(parts[2])),
          publicKey: SimplePublicKey(key, type: KeyPairType.ed25519),
        ),
      );
      if (!ok) return null;

      final payload = _decodeJson(parts[1]);
      final accountId = payload['account_id'];
      if (accountId is! String || accountId != expectedAccountId) return null;
      final licensed = payload['licensed'];
      final plan = payload['plan'];
      final verifiedAt = DateTime.tryParse(
        payload['verified_at'] as String? ?? '',
      );
      final policy = payload['offline_policy'];
      if (licensed is! bool ||
          plan is! String ||
          verifiedAt == null ||
          policy is! Map<String, dynamic>) {
        return null;
      }
      final enforced = policy['enforced'];
      final maxOfflineDays = policy['max_offline_days'];
      final graceDays = policy['grace_days'];
      if (enforced is! bool || maxOfflineDays is! int || graceDays is! int) {
        return null;
      }
      final expiresRaw = payload['expires_at'];
      DateTime? expiresAt;
      if (expiresRaw != null) {
        if (expiresRaw is! String) return null;
        expiresAt = DateTime.tryParse(expiresRaw)?.toUtc();
        if (expiresAt == null) return null;
      }
      return SignedLicence(
        token: token,
        accountId: accountId,
        licensed: licensed,
        plan: plan,
        expiresAt: expiresAt,
        verifiedAt: verifiedAt.toUtc(),
        enforced: enforced,
        maxOfflineDays: maxOfflineDays,
        graceDays: graceDays,
      );
    } on Object {
      return null;
    }
  }

  static Map<String, dynamic> _decodeJson(String part) {
    final decoded = jsonDecode(
      utf8.decode(base64Url.decode(base64Url.normalize(part))),
    );
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('not an object');
    }
    return decoded;
  }
}
