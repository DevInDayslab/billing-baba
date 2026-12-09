import 'dart:convert';

import 'package:billing_baba/features/licensing/domain/signed_licence.dart';
import 'package:flutter_test/flutter_test.dart';

import 'licence_test_tokens.dart';

void main() {
  late LicenceTestSigner signer;

  setUp(() async {
    signer = await LicenceTestSigner.create(keyId: 'k1');
  });

  SignedLicenceVerifier verifier() =>
      SignedLicenceVerifier(publicKeys: {'k1': signer.publicKeyBytes});

  test('valid token is parsed', () async {
    // Signer defaults: expires 2027-01-31, verified 2026-12-05T10:00Z.
    final token = await signer.sign(accountId: 'acc-1');
    final licence = await verifier().verify(token, expectedAccountId: 'acc-1');
    expect(licence, isNotNull);
    expect(licence!.accountId, 'acc-1');
    expect(licence.licensed, isTrue);
    expect(licence.plan, 'pro');
    expect(licence.expiresAt, DateTime.utc(2027, 1, 31));
    expect(licence.expiresAt!.isUtc, isTrue);
    expect(licence.verifiedAt, DateTime.utc(2026, 12, 5, 10));
    expect(licence.enforced, isTrue);
    expect(licence.maxOfflineDays, 14);
    expect(licence.graceDays, 3);
    expect(licence.token, token);
  });

  test('changed payload is rejected', () async {
    final token = await signer.sign(accountId: 'acc-1');
    final parts = token.split('.');
    final payload =
        jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))))
            as Map<String, dynamic>;
    payload['expires_at'] = '2099-01-01T00:00:00.000Z';
    final forged = base64Url
        .encode(utf8.encode(jsonEncode(payload)))
        .replaceAll('=', '');
    final licence = await verifier().verify(
      '${parts[0]}.$forged.${parts[2]}',
      expectedAccountId: 'acc-1',
    );
    expect(licence, isNull);
  });

  test('unknown key id is rejected', () async {
    final other = await LicenceTestSigner.create(keyId: 'k2');
    final token = await other.sign(accountId: 'acc-1');
    expect(
      await verifier().verify(token, expectedAccountId: 'acc-1'),
      isNull,
    );
  });

  test('token for another account is rejected', () async {
    final token = await signer.sign(accountId: 'acc-2');
    expect(
      await verifier().verify(token, expectedAccountId: 'acc-1'),
      isNull,
    );
  });

  test('alg none is rejected', () async {
    final token = await signer.sign(accountId: 'acc-1', alg: 'none');
    expect(
      await verifier().verify(token, expectedAccountId: 'acc-1'),
      isNull,
    );
  });

  test('null expiry is allowed', () async {
    final token = await signer.sign(accountId: 'acc-1', expiresAt: null);
    final licence = await verifier().verify(token, expectedAccountId: 'acc-1');
    expect(licence, isNotNull);
    expect(licence!.expiresAt, isNull);
  });

  test('empty and malformed tokens are rejected', () async {
    expect(await verifier().verify(null, expectedAccountId: 'acc-1'), isNull);
    expect(await verifier().verify('', expectedAccountId: 'acc-1'), isNull);
    expect(await verifier().verify('a.b', expectedAccountId: 'acc-1'), isNull);
    expect(
      await verifier().verify('a.b.c', expectedAccountId: 'acc-1'),
      isNull,
    );
  });
}
