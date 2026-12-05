import 'dart:convert';

import 'package:billing_baba/core/constants/storage_keys.dart';
import 'package:billing_baba/features/licensing/domain/account_entitlements.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('AccountEntitlements survives a JSON round trip', () {
    const original = AccountEntitlements(
      licensed: true,
      plan: 'pro',
      planName: 'Billing Baba Pro',
      status: 'active',
      expiresAt: '2030-01-01T00:00:00.000Z',
      remainingDays: 30,
      gstCompanyLimit: 5,
      gstCompanyCount: 1,
      maxGstCompaniesReached: false,
      provider: 'apple',
      autoRenews: true,
      environment: 'Production',
      providerStatus: 'active',
    );
    final copy = AccountEntitlements.fromJson(
      jsonDecode(jsonEncode(original.toJson())) as Map<String, dynamic>,
    );
    expect(copy.licensed, isTrue);
    expect(copy.provider, 'apple');
    expect(copy.expiresAt, original.expiresAt);
    expect(copy.autoRenews, isTrue);
    expect(StorageKeys.cachedEntitlements, isNotEmpty);
  });
}
