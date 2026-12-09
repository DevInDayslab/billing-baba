import 'dart:io';

import 'package:billing_baba/core/constants/storage_keys.dart';
import 'package:billing_baba/core/platform/app_platform.dart';
import 'package:billing_baba/core/providers/storage_service_provider.dart';
import 'package:billing_baba/core/services/storage_service.dart';
import 'package:billing_baba/features/backup/data/backup_folder_writer.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:macos_secure_bookmarks/macos_secure_bookmarks.dart';

/// Device-local backup destination. Never synced: a folder on one computer
/// means nothing on another.
class BackupFolderSettings {
  const BackupFolderSettings({
    required this.folderPath,
    required this.keepCount,
  });

  /// Null means the app's own backup folder.
  final String? folderPath;
  final int keepCount;

  bool get hasCustomFolder => folderPath != null && folderPath!.isNotEmpty;
}

/// Desktop only: mobile keeps its existing save/share export.
bool get backupFolderSupported => !kIsWeb && AppPlatform.current.isDesktop;

final backupFolderSettingsProvider =
    AsyncNotifierProvider<BackupFolderSettingsNotifier, BackupFolderSettings>(
      BackupFolderSettingsNotifier.new,
    );

class BackupFolderSettingsNotifier extends AsyncNotifier<BackupFolderSettings> {
  late StorageService _storage;

  @override
  Future<BackupFolderSettings> build() async {
    _storage = await ref.watch(storageServiceProvider.future);
    return _read();
  }

  BackupFolderSettings _read() {
    final path = _storage.read(StorageKeys.backupFolderPath)?.trim();
    final keep = int.tryParse(_storage.read(StorageKeys.backupKeepCount) ?? '');
    return BackupFolderSettings(
      folderPath: (path == null || path.isEmpty) ? null : path,
      keepCount: kBackupKeepCountOptions.contains(keep)
          ? keep!
          : kDefaultBackupKeepCount,
    );
  }

  Future<void> setFolder(String path) async {
    if (!kIsWeb && Platform.isMacOS) {
      // Sandboxed macOS forgets folder access on restart unless we keep a
      // security-scoped bookmark.
      final bookmark = await SecureBookmarks().bookmark(Directory(path));
      await _storage.write(StorageKeys.backupFolderBookmark, bookmark);
    }
    await _storage.write(StorageKeys.backupFolderPath, path);
    state = AsyncData(_read());
  }

  Future<void> clearFolder() async {
    await _storage.remove(StorageKeys.backupFolderPath);
    await _storage.remove(StorageKeys.backupFolderBookmark);
    state = AsyncData(_read());
  }

  Future<void> setKeepCount(int count) async {
    await _storage.write(StorageKeys.backupKeepCount, '$count');
    state = AsyncData(_read());
  }

  /// Runs [action] with access to the chosen folder (macOS bookmark resolved
  /// and released around it). Returns null when no folder is chosen.
  Future<T?> withFolder<T>(Future<T> Function(Directory folder) action) async {
    final settings = state.value ?? await future;
    final path = settings.folderPath;
    if (path == null) return null;

    if (kIsWeb || !Platform.isMacOS) {
      return action(Directory(path));
    }

    final bookmark = _storage.read(StorageKeys.backupFolderBookmark);
    if (bookmark == null || bookmark.isEmpty) {
      throw const FileSystemException('Folder permission missing');
    }
    final bookmarks = SecureBookmarks();
    final entity = await bookmarks.resolveBookmark(bookmark, isDirectory: true);
    final granted = await bookmarks.startAccessingSecurityScopedResource(
      entity,
    );
    if (!granted) {
      throw const FileSystemException('Folder permission was not granted');
    }
    try {
      return await action(Directory(entity.path));
    } finally {
      await bookmarks.stopAccessingSecurityScopedResource(entity);
    }
  }
}
