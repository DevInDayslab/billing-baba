import 'dart:convert';
import 'dart:io';

import 'package:billing_baba/core/constants/storage_keys.dart';
import 'package:billing_baba/core/database/drift_database_paths.dart';
import 'package:billing_baba/core/providers/storage_service_provider.dart';
import 'package:billing_baba/core/services/storage_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

/// What the device has kept from its last online licence check.
class StoredLicence {
  const StoredLicence({this.token, this.deviceTimeAtVerify, this.latestSeen});

  final String? token;
  final DateTime? deviceTimeAtVerify;
  final DateTime? latestSeen;
}

/// Second, independent copy of the latest-seen time, so clearing one place
/// cannot reset the clock check.
abstract class LicenceClockFile {
  Future<DateTime?> read();
  Future<void> write(DateTime t);
}

/// `licence_clock.json` next to the local database file. The database itself
/// is never touched.
class FileLicenceClockFile implements LicenceClockFile {
  FileLicenceClockFile({DriftDatabasePaths? paths})
    : _paths = paths ?? DriftDatabasePaths();

  final DriftDatabasePaths _paths;

  Future<File> _file() async {
    final dir = await _paths.resolveDatabaseDirectory();
    return File(p.join(dir.path, 'licence_clock.json'));
  }

  @override
  Future<DateTime?> read() async {
    try {
      final file = await _file();
      if (!file.existsSync()) return null;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map<String, dynamic>) return null;
      return DateTime.tryParse(decoded['latest_seen'] as String? ?? '');
    } on Object {
      return null;
    }
  }

  @override
  Future<void> write(DateTime t) async {
    try {
      final file = await _file();
      await file.parent.create(recursive: true);
      await file.writeAsString(
        jsonEncode({'latest_seen': t.toUtc().toIso8601String()}),
        flush: true,
      );
    } on Object {
      // Best effort: the secure-storage copy still exists.
    }
  }
}

/// Keeps the signed licence, the device time it was received, and the
/// forward-only latest-seen time (secure storage + [LicenceClockFile]).
class LicenceStore {
  LicenceStore({
    required this._storage,
    required this._clockFile,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final StorageService _storage;
  final LicenceClockFile _clockFile;
  final DateTime Function() _clock;

  DateTime _now() => _clock().toUtc();

  Future<DateTime?> _readSecureTime(String key) async {
    try {
      return DateTime.tryParse(await _storage.readSecure(key) ?? '')?.toUtc();
    } on Object {
      return null;
    }
  }

  static DateTime? _later(DateTime? a, DateTime? b) {
    if (a == null) return b;
    if (b == null) return a;
    return a.isAfter(b) ? a : b;
  }

  /// The token and the device time it was received are one stored value, so
  /// they can never be written (or edited) separately.
  Future<StoredLicence> load() async {
    String? token;
    DateTime? verifiedAt;
    try {
      final raw = await _storage.readSecure(StorageKeys.signedLicenceToken);
      final decoded = raw == null ? null : jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        final t = decoded['token'];
        final at = decoded['device_time_at_verify'];
        if (t is String && t.isNotEmpty && at is String) {
          verifiedAt = DateTime.tryParse(at)?.toUtc();
          if (verifiedAt != null) token = t;
        }
      }
    } on Object {
      token = null;
      verifiedAt = null;
    }
    final secureSeen = await _readSecureTime(StorageKeys.licenceLatestSeen);
    final fileSeen = (await _clockFile.read())?.toUtc();
    return StoredLicence(
      token: token,
      deviceTimeAtVerify: token == null ? null : verifiedAt,
      latestSeen: _later(secureSeen, fileSeen),
    );
  }

  Future<void> _writeLatestSeen(DateTime t) async {
    await _storage.writeSecure(
      StorageKeys.licenceLatestSeen,
      t.toIso8601String(),
    );
    await _clockFile.write(t);
  }

  /// After a successful online check: the count restarts from now.
  Future<void> saveVerified(String token) async {
    final now = _now();
    await _storage.writeSecure(
      StorageKeys.signedLicenceToken,
      jsonEncode({
        'token': token,
        'device_time_at_verify': now.toIso8601String(),
      }),
    );
    await _writeLatestSeen(now);
  }

  /// Records the current time as seen, unless a later time is already stored.
  Future<void> touchLatestSeen() async {
    final now = _now();
    final current = (await load()).latestSeen;
    if (current != null && !now.isAfter(current)) return;
    await _writeLatestSeen(now);
  }

  /// On logout / account switch. Latest-seen is kept so signing out and back
  /// in cannot reset the clock check.
  Future<void> clear() async {
    await _storage.deleteSecure(StorageKeys.signedLicenceToken);
  }

  /// The old unsigned plan cache is no longer trusted.
  Future<void> deleteLegacyUnsignedCache() async {
    await _storage.remove(StorageKeys.cachedEntitlements);
  }
}

final licenceStoreProvider = FutureProvider<LicenceStore>((ref) async {
  final storage = await ref.watch(storageServiceProvider.future);
  return LicenceStore(storage: storage, clockFile: FileLicenceClockFile());
});
