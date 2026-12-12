/// Uploads run one after another and keep going while the person moves around.
library;

import 'dart:async';
import 'dart:io';

import 'package:billing_baba/features/drive/data/drive_api.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

/// One file to upload, with the folders it sits in below the target folder.
class UploadPlanEntry {
  const UploadPlanEntry(this.path, this.name, this.folders, {this.error});

  final String path;
  final String name;
  final List<String> folders;

  /// Set when the path could not be read.
  final String? error;
}

String _nameOf(String path) => path
    .split(RegExp(r'[\\/]'))
    .lastWhere((p) => p.isNotEmpty, orElse: () => '');

/// Turns picked or dropped files and folders into files to upload. Links are
/// not followed.
Future<List<UploadPlanEntry>> planUploads(List<String> paths) async {
  final result = <UploadPlanEntry>[];
  Future<void> walk(String path, List<String> folders) async {
    final name = _nameOf(path);
    try {
      final type = await FileSystemEntity.type(path, followLinks: false);
      if (type == FileSystemEntityType.directory) {
        final inside = [...folders, name];
        final children = await Directory(path).list(followLinks: false).toList()
          ..sort((a, b) => a.path.compareTo(b.path));
        for (final child in children) {
          await walk(child.path, inside);
        }
      } else if (type == FileSystemEntityType.file) {
        result.add(UploadPlanEntry(path, name, folders));
      }
    } on FileSystemException {
      result.add(
        UploadPlanEntry(path, name, folders, error: 'Could not read this.'),
      );
    }
  }

  for (final path in paths) {
    await walk(path, const []);
  }
  return result;
}

enum UploadStatus { queued, uploading, done, failed, cancelled }

class UploadJob {
  UploadJob._(this.entry, this.folderId, this._made);

  final UploadPlanEntry entry;
  final String id = const Uuid().v4();

  /// Folder the person was in when they added it.
  final String? folderId;

  /// Folders already created for the same batch.
  final Map<String, Future<String>> _made;
  final CancelToken _cancel = CancelToken();

  String get name => entry.name;
  double progress = 0;
  UploadStatus status = UploadStatus.queued;
  String? error;
  String? errorCode;
}

typedef CreateFolder =
    Future<String> Function(String name, String? parentId, String id);
typedef UploadFile =
    Future<void> Function(
      String path,
      String name,
      String? folderId,
      void Function(double progress) onProgress,
      CancelToken cancel,
      String id,
    );

class DriveUploadQueue extends ChangeNotifier {
  DriveUploadQueue({
    required CreateFolder createFolder,
    required UploadFile upload,
    this.parallel = 3,
    this.retryDelays = const [Duration(seconds: 1), Duration(seconds: 4)],
  }) : _createFolder = createFolder,
       _upload = upload;

  /// Files sent at the same time.
  final int parallel;

  /// How long to wait before each new try after a passing failure.
  final List<Duration> retryDelays;

  final CreateFolder _createFolder;
  final UploadFile _upload;
  final List<UploadJob> _jobs = [];
  Completer<void>? _running;
  int _active = 0;
  bool _closed = false;

  /// Errors that would repeat for every remaining file.
  static const _stopAll = {
    'DRIVE_FULL',
    'LICENSE_REQUIRED',
    'DRIVE_READ_ONLY',
    'DRIVE_ACCESS_DENIED',
  };

  List<UploadJob> get jobs => List.unmodifiable(_jobs);
  bool get busy => _running != null;

  Future<void> add(List<UploadPlanEntry> entries, {required String? folderId}) {
    if (entries.isEmpty || _closed) return Future.value();
    final made = <String, Future<String>>{};
    _jobs.addAll([for (final e in entries) UploadJob._(e, folderId, made)]);
    final done = (_running ??= Completer<void>()).future;
    // After this call returns, so nothing can finish before `add` does.
    scheduleMicrotask(_pump);
    _changed();
    return done;
  }

  /// Starts waiting files until [parallel] are on their way.
  void _pump() {
    while (!_closed && _active < parallel) {
      final waiting = _jobs.where((j) => j.status == UploadStatus.queued);
      if (waiting.isEmpty) break;
      final job = waiting.first..status = UploadStatus.uploading;
      _active++;
      unawaited(
        _run(job).whenComplete(() {
          _active--;
          _pump();
        }),
      );
    }
    if (_active == 0) {
      final done = _running;
      _running = null;
      done?.complete();
    }
    _changed();
  }

  Future<void> _run(UploadJob job) async {
    _changed();
    try {
      if (job.entry.error != null) throw DriveException(job.entry.error!);
      if (await File(job.entry.path).length() == 0) {
        throw DriveException('This file is empty.');
      }
      var parent = job.folderId;
      for (final name in job.entry.folders) {
        final key = '$parent/$name';
        final made = job._made[key] ??= _createIn(name, parent, job._cancel);
        try {
          parent = await made;
        } on Object {
          unawaited(job._made.remove(key));
          rethrow;
        }
      }
      if (job._cancel.isCancelled) {
        job.status = UploadStatus.cancelled;
      } else {
        await _retrying(job._cancel, () {
          job.progress = 0;
          return _upload(
            job.entry.path,
            job.name,
            parent,
            (value) {
              job.progress = value;
              _changed();
            },
            job._cancel,
            job.id,
          );
        });
        job.status = UploadStatus.done;
      }
    } on Object catch (error) {
      if (job._cancel.isCancelled) {
        job.status = UploadStatus.cancelled;
      } else {
        _fail(job, error);
        if (error is DriveException && _stopAll.contains(error.code)) {
          for (final other in _jobs) {
            if (other.status == UploadStatus.queued) _fail(other, error);
          }
        }
      }
    }
    _changed();
  }

  /// If the folder being uploaded into is gone, the upload goes to My Drive.
  Future<String> _createIn(
    String name,
    String? parentId,
    CancelToken cancel,
  ) async {
    // One id for every try, so a retry cannot make a second folder.
    final id = const Uuid().v4();
    Future<String> at(String? parent) =>
        _retrying(cancel, () => _createFolder(name, parent, id));
    try {
      return await at(parentId);
    } on DriveException catch (error) {
      if (parentId == null || error.code != 'NOT_FOUND') rethrow;
      return at(null);
    }
  }

  /// Tries again after a dropped connection or a server hiccup.
  Future<T> _retrying<T>(
    CancelToken cancel,
    Future<T> Function() action,
  ) async {
    for (final delay in retryDelays) {
      try {
        return await action();
      } on DriveException catch (error) {
        if (!error.retryable || cancel.isCancelled || _closed) rethrow;
        await Future.any([Future<void>.delayed(delay), cancel.whenCancel]);
        if (cancel.isCancelled || _closed) rethrow;
      }
    }
    return action();
  }

  void _fail(UploadJob job, Object error) {
    job
      ..status = UploadStatus.failed
      ..error = error is DriveException
          ? error.message
          : 'Could not upload this file.'
      ..errorCode = error is DriveException ? error.code : null;
  }

  void cancel(UploadJob job) {
    if (job.status == UploadStatus.queued) {
      job.status = UploadStatus.cancelled;
    }
    job._cancel.cancel();
    _changed();
  }

  /// Removes everything that is no longer waiting or running.
  void clearFinished() {
    _jobs.removeWhere(
      (j) =>
          j.status != UploadStatus.queued && j.status != UploadStatus.uploading,
    );
    _changed();
  }

  /// Stops everything, e.g. when the person switches business.
  void close() {
    _closed = true;
    for (final job in _jobs) {
      job._cancel.cancel();
    }
    _jobs.clear();
  }

  void _changed() {
    if (!_closed) notifyListeners();
  }
}
