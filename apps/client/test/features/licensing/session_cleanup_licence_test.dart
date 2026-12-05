import 'package:billing_baba/core/constants/storage_keys.dart';
import 'package:billing_baba/core/services/session_cache_cleanup.dart';
import 'package:flutter_test/flutter_test.dart';

import 'licence_test_fakes.dart';

void main() {
  test('sign-out removes the signed licence but keeps latest seen', () async {
    final storage = MemoryStorage();
    storage.secure[StorageKeys.signedLicenceToken] = 'tok';
    storage.secure[StorageKeys.licenceLatestSeen] = '2026-12-06';

    await SessionCacheCleanup(storage).clearAll();

    expect(storage.secure.containsKey(StorageKeys.signedLicenceToken), isFalse);
    expect(storage.secure[StorageKeys.licenceLatestSeen], '2026-12-06');
  });
}
