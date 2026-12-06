import 'dart:convert';

import 'package:cryptography/cryptography.dart';

/// Test-only signer that produces licence tokens in the same format as the API
/// (`apps/api/src/shared/entitlements/licence-token.ts`).
class LicenceTestSigner {
  LicenceTestSigner._(this.keyId, this._keyPair, this.publicKeyBytes);

  static Future<LicenceTestSigner> create({required String keyId}) async {
    final keyPair = await Ed25519().newKeyPair();
    final publicKey = await keyPair.extractPublicKey();
    return LicenceTestSigner._(keyId, keyPair, publicKey.bytes);
  }

  final String keyId;
  final SimpleKeyPair _keyPair;
  final List<int> publicKeyBytes;

  static String _encode(Object value) =>
      base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');

  Future<String> sign({
    required String accountId,
    bool licensed = true,
    String plan = 'pro',
    String? expiresAt = '2027-01-31T00:00:00.000Z',
    String verifiedAt = '2026-12-05T10:00:00.000Z',
    bool enforced = true,
    int maxOfflineDays = 14,
    int graceDays = 3,
    String alg = 'EdDSA',
  }) async {
    final header = _encode({'alg': alg, 'typ': 'JWT', 'kid': keyId});
    final payload = _encode({
      'account_id': accountId,
      'licensed': licensed,
      'plan': plan,
      'expires_at': expiresAt,
      'verified_at': verifiedAt,
      'offline_policy': {
        'enforced': enforced,
        'max_offline_days': maxOfflineDays,
        'grace_days': graceDays,
      },
      'iat': DateTime.parse(verifiedAt).millisecondsSinceEpoch ~/ 1000,
    });
    final signingInput = '$header.$payload';
    final signature = await Ed25519().sign(
      ascii.encode(signingInput),
      keyPair: _keyPair,
    );
    final sig = base64Url.encode(signature.bytes).replaceAll('=', '');
    return '$signingInput.$sig';
  }
}
