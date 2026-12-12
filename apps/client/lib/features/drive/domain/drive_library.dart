/// Everything the Drive screen shows is worked out here from one load of the
/// folders and files (see `GET /drive/tree`).
library;

import 'package:billing_baba/features/drive/domain/drive_models.dart';

sealed class DriveItem {
  String get id;
  String get name;
  DateTime get updatedAt;
  int get size;
  bool get starred;

  /// The folder holding it; null = My Drive.
  String? get parentId;
}

final class DriveFolderItem extends DriveItem {
  DriveFolderItem(this.folder, this.size);

  final DriveFolder folder;

  @override
  final int size;

  @override
  String get id => folder.id;
  @override
  String get name => folder.name;
  @override
  DateTime get updatedAt => folder.updatedAt;
  @override
  bool get starred => folder.starred;
  @override
  String? get parentId => folder.parentId;
}

final class DriveFileItem extends DriveItem {
  DriveFileItem(this.file);

  final DriveFile file;

  @override
  String get id => file.id;
  @override
  String get name => file.title;
  @override
  DateTime get updatedAt => file.updatedAt;
  @override
  int get size => file.fileSize;
  @override
  bool get starred => file.starred;
  @override
  String? get parentId => file.folderId;
}

enum DriveView { myDrive, recent, starred, trash }

enum DriveSort { name, modified, size }

enum DriveType {
  folder('Folders'),
  pdf('PDFs'),
  image('Images'),
  document('Documents'),
  spreadsheet('Spreadsheets'),
  video('Videos'),
  audio('Audio'),
  other('Other');

  const DriveType(this.label);

  final String label;
}

DriveType driveTypeOf(DriveFile file) {
  final mime = file.mimeType;
  if (mime == 'application/pdf') return DriveType.pdf;
  if (mime.startsWith('image/')) return DriveType.image;
  if (mime.startsWith('video/')) return DriveType.video;
  if (mime.startsWith('audio/')) return DriveType.audio;
  if (mime == 'text/csv' ||
      mime.contains('spreadsheet') ||
      mime.contains('ms-excel')) {
    return DriveType.spreadsheet;
  }
  if (mime == 'text/plain' ||
      mime.contains('word') ||
      mime.contains('presentation') ||
      mime.contains('powerpoint')) {
    return DriveType.document;
  }
  return DriveType.other;
}

class DriveLibrary {
  DriveLibrary(this.folders, this.files)
    : _byId = {for (final f in folders) f.id: f};

  final List<DriveFolder> folders;
  final List<DriveFile> files;
  final Map<String, DriveFolder> _byId;

  DriveFolder? folder(String? id) => id == null ? null : _byId[id];

  /// The live folder an item sits in; a lost or trashed parent means My Drive.
  String? _home(String? parentId) {
    final parent = folder(parentId);
    return parent == null || parent.trashedAt != null ? null : parent.id;
  }

  DriveFolderItem item(DriveFolder f) => DriveFolderItem(f, folderSize(f.id));

  List<DriveItem> children(String? folderId) => [
    for (final f in folders)
      if (f.trashedAt == null && _home(f.parentId) == folderId) item(f),
    for (final f in files)
      if (f.trashedAt == null && _home(f.folderId) == folderId)
        DriveFileItem(f),
  ];

  List<DriveItem> recent() {
    final live = [
      for (final f in files)
        if (f.trashedAt == null) f,
    ]..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return [for (final f in live.take(50)) DriveFileItem(f)];
  }

  List<DriveItem> starred() => [
    for (final f in folders)
      if (f.trashedAt == null && f.starred) item(f),
    for (final f in files)
      if (f.trashedAt == null && f.starred) DriveFileItem(f),
  ];

  /// Only what was deleted itself, not everything inside a deleted folder.
  List<DriveItem> trash() => [
    for (final f in folders)
      if (f.trashedAt != null && f.trashRootId == f.id) item(f),
    for (final f in files)
      if (f.trashedAt != null && f.trashRootId == f.id) DriveFileItem(f),
  ];

  /// Folders from the top down to [folderId].
  List<DriveFolder> path(String? folderId) {
    final result = <DriveFolder>[];
    final seen = <String>{};
    var current = folder(folderId);
    while (current != null && seen.add(current.id)) {
      result.insert(0, current);
      current = folder(current.parentId);
    }
    return result;
  }

  /// [id] and every folder inside it.
  Set<String> subtree(String id) {
    final inside = {id};
    var grew = true;
    while (grew) {
      grew = false;
      for (final f in folders) {
        if (inside.contains(f.parentId) && inside.add(f.id)) grew = true;
      }
    }
    return inside;
  }

  /// Live folders [moving] can go into.
  List<DriveFolder> moveTargets(Iterable<DriveItem> moving) {
    final blocked = <String>{
      for (final i in moving)
        if (i is DriveFolderItem) ...subtree(i.id),
    };
    return [
      for (final f in folders)
        if (f.trashedAt == null && !blocked.contains(f.id)) f,
    ];
  }

  int folderSize(String folderId) {
    final trashed = folder(folderId)?.trashedAt != null;
    final inside = subtree(folderId);
    return files.fold(
      0,
      (total, f) =>
          inside.contains(f.folderId) && (f.trashedAt != null) == trashed
          ? total + f.fileSize
          : total,
    );
  }
}

/// Filters and sorts a view. Folders always come first.
List<DriveItem> arrange(
  List<DriveItem> items, {
  required DriveSort sort,
  required bool ascending,
  DriveType? type,
  DateTime? since,
}) {
  final kept = [
    for (final i in items)
      if ((since == null || !i.updatedAt.isBefore(since)) &&
          (type == null ||
              switch (i) {
                DriveFolderItem() => type == DriveType.folder,
                DriveFileItem(:final file) => driveTypeOf(file) == type,
              }))
        i,
  ];
  int byName(DriveItem a, DriveItem b) =>
      a.name.toLowerCase().compareTo(b.name.toLowerCase());
  kept.sort((a, b) {
    final aFolder = a is DriveFolderItem;
    if (aFolder != (b is DriveFolderItem)) return aFolder ? -1 : 1;
    var order = switch (sort) {
      DriveSort.name => byName(a, b),
      DriveSort.modified => a.updatedAt.compareTo(b.updatedAt),
      DriveSort.size => a.size.compareTo(b.size),
    };
    if (order == 0) order = byName(a, b);
    return ascending ? order : -order;
  });
  return kept;
}

/// A name that is safe to create on disk or inside a zip.
String safeDriveName(String name) {
  final cleaned = name
      .replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]'), ' ')
      .trim()
      // Windows drops trailing dots and spaces, which also covers `.` and `..`.
      .replaceAll(RegExp(r'[. ]+$'), '');
  return cleaned.isEmpty ? 'file' : cleaned;
}

/// A file name for saving or sharing: the title plus the right extension.
String driveFileName(DriveFile file) {
  var ext = file.extension == 'bin' ? '' : file.extension;
  if (ext.isEmpty) {
    for (final entry in _extensions.entries) {
      if (entry.value == file.mimeType) {
        ext = entry.key;
        break;
      }
    }
  }
  final base = safeDriveName(file.title);
  return ext.isEmpty || base.toLowerCase().endsWith('.$ext')
      ? base
      : '$base.$ext';
}

/// MIME type from a file name (the server reads PDFs and images; others are
/// stored as they are).
String driveMimeType(String name) {
  final dot = name.lastIndexOf('.');
  final ext = dot < 0 ? '' : name.substring(dot + 1).toLowerCase();
  return _extensions[ext] ?? 'application/octet-stream';
}

const _extensions = <String, String>{
  'pdf': 'application/pdf',
  'jpg': 'image/jpeg',
  'jpeg': 'image/jpeg',
  'png': 'image/png',
  'webp': 'image/webp',
  'heic': 'image/heic',
  'gif': 'image/gif',
  'txt': 'text/plain',
  'csv': 'text/csv',
  'doc': 'application/msword',
  'docx':
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  'xls': 'application/vnd.ms-excel',
  'xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  'ppt': 'application/vnd.ms-powerpoint',
  'pptx':
      'application/vnd.openxmlformats-officedocument.presentationml.presentation',
  'zip': 'application/zip',
  'mp4': 'video/mp4',
  'mov': 'video/quicktime',
  'mp3': 'audio/mpeg',
  'ogg': 'audio/ogg',
};
