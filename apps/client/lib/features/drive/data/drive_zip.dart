/// Downloading a folder: its files are fetched one at a time into a zip.
library;

import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:billing_baba/features/drive/domain/drive_library.dart';
import 'package:billing_baba/features/drive/domain/drive_models.dart';

/// Where each file of [folder] goes inside the zip.
Map<DriveFile, String> zipEntries(DriveLibrary library, DriveFolder folder) {
  final result = <DriveFile, String>{};
  final taken = <String>{};
  final seen = <String>{};
  void walk(String folderId, String prefix) {
    if (!seen.add(folderId)) return;
    for (final item in library.children(folderId)) {
      switch (item) {
        case DriveFolderItem(:final folder):
          walk(folder.id, '$prefix${safeDriveName(folder.name)}/');
        case DriveFileItem(:final file):
          result[file] = uniqueName('$prefix${driveFileName(file)}', taken);
      }
    }
  }

  walk(folder.id, '');
  return result;
}

/// `bill.pdf`, then `bill (1).pdf`; case does not make names different.
String uniqueName(String path, Set<String> taken) {
  final dot = path.lastIndexOf('.');
  final slash = path.lastIndexOf('/');
  final base = dot > slash + 1 ? path.substring(0, dot) : path;
  final ext = dot > slash + 1 ? path.substring(dot) : '';
  var candidate = path;
  for (var n = 1; !taken.add(candidate.toLowerCase()); n++) {
    candidate = '$base ($n)$ext';
  }
  return candidate;
}

/// Writes the zip at [target]. Nothing half-made is left behind on failure.
Future<File> buildZip(
  Map<DriveFile, String> entries,
  Future<void> Function(DriveFile file, String path) fetch, {
  required String target,
}) async {
  final temp = await Directory.systemTemp.createTemp('drive_dl');
  final encoder = ZipFileEncoder();
  var open = false;
  try {
    encoder.create(target);
    open = true;
    var n = 0;
    for (final entry in entries.entries) {
      final part = '${temp.path}${Platform.pathSeparator}${n++}';
      await fetch(entry.key, part);
      await encoder.addFile(File(part), entry.value);
      await File(part).delete();
    }
    open = false;
    await encoder.close();
    return File(target);
  } on Object {
    if (open) await encoder.close();
    final partial = File(target);
    if (partial.existsSync()) await partial.delete();
    rethrow;
  } finally {
    await temp.delete(recursive: true);
  }
}
