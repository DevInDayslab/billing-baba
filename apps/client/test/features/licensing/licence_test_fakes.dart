import 'package:billing_baba/core/services/storage_service.dart';
import 'package:billing_baba/features/licensing/data/licence_store.dart';

class MemoryStorage extends StorageService {
  final secure = <String, String>{};
  final local = <String, String>{};

  @override
  Future<void> init() async {}

  @override
  String? read(String key) => local[key];

  @override
  Future<void> write(String key, String value) async {
    local[key] = value;
  }

  @override
  Future<void> remove(String key) async {
    local.remove(key);
  }

  @override
  Future<String?> readSecure(String key) async => secure[key];

  @override
  Future<void> writeSecure(String key, String value) async {
    secure[key] = value;
  }

  @override
  Future<void> deleteSecure(String key) async {
    secure.remove(key);
  }
}

class MemoryClockFile implements LicenceClockFile {
  DateTime? value;

  @override
  Future<DateTime?> read() async => value;

  @override
  Future<void> write(DateTime t) async {
    value = t;
  }
}
