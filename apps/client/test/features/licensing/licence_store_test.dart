import 'package:billing_baba/core/constants/storage_keys.dart';
import 'package:billing_baba/features/licensing/data/licence_store.dart';
import 'package:flutter_test/flutter_test.dart';

import 'licence_test_fakes.dart';

void main() {
  final t = DateTime.utc(2026, 12, 5, 10);
  late MemoryStorage storage;
  late MemoryClockFile file;
  late DateTime now;

  LicenceStore store() => LicenceStore(
    storage: storage,
    clockFile: file,
    clock: () => now,
  );

  setUp(() {
    storage = MemoryStorage();
    file = MemoryClockFile();
    now = t;
  });

  test('saveVerified stores the token, check time and latest seen', () async {
    await store().saveVerified('tok');
    final loaded = await store().load();
    expect(loaded.token, 'tok');
    expect(loaded.deviceTimeAtVerify, t);
    expect(loaded.latestSeen, t);
    expect(file.value, t);
  });

  test('saveVerified resets latest seen to now even if it was later', () async {
    now = t.add(const Duration(days: 5));
    await store().touchLatestSeen();
    now = t;
    await store().saveVerified('tok');
    expect((await store().load()).latestSeen, t);
    expect(file.value, t);
  });

  test('touchLatestSeen never moves backwards', () async {
    now = t.add(const Duration(days: 2));
    await store().touchLatestSeen();
    now = t;
    await store().touchLatestSeen();
    expect((await store().load()).latestSeen, t.add(const Duration(days: 2)));
    expect(file.value, t.add(const Duration(days: 2)));
  });

  test('load uses the later of the two latest-seen copies', () async {
    storage.secure[StorageKeys.licenceLatestSeen] = t
        .add(const Duration(days: 1))
        .toIso8601String();
    file.value = t.add(const Duration(days: 3));
    expect((await store().load()).latestSeen, t.add(const Duration(days: 3)));

    storage.secure[StorageKeys.licenceLatestSeen] = t
        .add(const Duration(days: 4))
        .toIso8601String();
    expect((await store().load()).latestSeen, t.add(const Duration(days: 4)));
  });

  test('deleted secure copy falls back to the file copy', () async {
    now = t.add(const Duration(days: 3));
    await store().touchLatestSeen();
    storage.secure.remove(StorageKeys.licenceLatestSeen);
    expect((await store().load()).latestSeen, t.add(const Duration(days: 3)));
  });

  test('deleteLegacyUnsignedCache removes the old cache', () async {
    storage.local[StorageKeys.cachedEntitlements] = '{}';
    await store().deleteLegacyUnsignedCache();
    expect(storage.local.containsKey(StorageKeys.cachedEntitlements), isFalse);
  });

  test(
    'clear removes the token and check time but keeps latest seen',
    () async {
      await store().saveVerified('tok');
      await store().clear();
      final loaded = await store().load();
      expect(loaded.token, isNull);
      expect(loaded.deviceTimeAtVerify, isNull);
      expect(loaded.latestSeen, t);
    },
  );

  test('token and check time are saved together in one value', () async {
    await store().saveVerified('tok');
    final licenceKeys = storage.secure.keys
        .where((k) => k != StorageKeys.licenceLatestSeen)
        .toList();
    expect(licenceKeys, [StorageKeys.signedLicenceToken]);
    final loaded = await store().load();
    expect(loaded.token, 'tok');
    expect(loaded.deviceTimeAtVerify, t);
  });

  test('a stored value that is not the expected shape loads as nothing',
      () async {
    storage.secure[StorageKeys.signedLicenceToken] = 'not-json';
    final loaded = await store().load();
    expect(loaded.token, isNull);
    expect(loaded.deviceTimeAtVerify, isNull);
  });
}
