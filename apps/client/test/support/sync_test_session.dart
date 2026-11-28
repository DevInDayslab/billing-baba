import 'dart:convert';

import 'package:billing_baba/core/constants/storage_keys.dart';

/// An unsigned access token scoped to [businessId]; sync only reads the claim.
String fakeAccessToken(String businessId) {
  final claims = base64Url.encode(
    utf8.encode(jsonEncode({'business_id': businessId})),
  );
  return 'header.${claims.replaceAll('=', '')}.signature';
}

/// SharedPreferences seed that signs the test session in on desktop hosts.
Map<String, Object> syncTestSession(String businessId) => {
  StorageKeys.lastOpenedBusinessId: businessId,
  'secure__${StorageKeys.accessToken}': fakeAccessToken(businessId),
};
