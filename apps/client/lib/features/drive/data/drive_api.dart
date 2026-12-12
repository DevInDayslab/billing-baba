import 'dart:io';

import 'package:billing_baba/core/network/api_endpoints.dart';
import 'package:billing_baba/core/network/api_error_parser.dart';
import 'package:billing_baba/features/drive/domain/drive_library.dart';
import 'package:billing_baba/features/drive/domain/drive_models.dart';
import 'package:dio/dio.dart';

/// Thrown with a message that is safe to show to the user.
class DriveException implements Exception {
  DriveException(this.message, {this.code, this.retryable = false});

  final String message;

  /// Server error code, e.g. `LICENSE_REQUIRED`, `DRIVE_ACCESS_DENIED`, `DRIVE_FULL`.
  final String? code;

  /// The same request may well work if sent again.
  final bool retryable;

  bool get isLicenseRequired => code == 'LICENSE_REQUIRED';
  bool get isAccessDenied => code == 'DRIVE_ACCESS_DENIED';

  @override
  String toString() => message;
}

class DriveApi {
  DriveApi(this._dio);

  final Dio _dio;

  Future<DriveMe> me() => _run(() async {
    final r = await _dio.get<Map<String, dynamic>>(ApiEndpoints.driveMe);
    return DriveMe.fromJson(_data(r));
  });

  Future<List<DriveFile>> list({String q = '', int offset = 0}) =>
      _run(() async {
        final r = await _dio.get<Map<String, dynamic>>(
          ApiEndpoints.driveFiles,
          queryParameters: {
            if (q.trim().isNotEmpty) 'q': q.trim(),
            'limit': 100,
            'offset': offset,
          },
        );
        final data = r.data?['data'];
        if (data is! List) return const <DriveFile>[];
        return data
            .whereType<Map<String, dynamic>>()
            .map(DriveFile.fromJson)
            .toList();
      });

  Future<DriveUsage> usage() => _run(() async {
    final r = await _dio.get<Map<String, dynamic>>(ApiEndpoints.driveUsage);
    return DriveUsage.fromJson(_data(r));
  });

  /// A short-lived signed link to open or download the file.
  Future<String> downloadUrl(String id) => _run(() async {
    final r = await _dio.get<Map<String, dynamic>>(
      ApiEndpoints.driveFileUrl(id),
    );
    return '${_data(r)['url']}';
  });

  Future<void> delete(String id) => _run(() async {
    await _dio.delete<Map<String, dynamic>>(ApiEndpoints.driveFile(id));
  });

  /// Every folder and file, Trash included.
  Future<DriveLibrary> tree() => _run(() async {
    final r = await _dio.get<Map<String, dynamic>>(ApiEndpoints.driveTree);
    final data = _data(r);
    List<Map<String, dynamic>> rows(String key) =>
        (data[key] as List? ?? const [])
            .whereType<Map<String, dynamic>>()
            .toList();
    return DriveLibrary(
      rows('folders').map(DriveFolder.fromJson).toList(),
      rows('files').map(DriveFile.fromJson).toList(),
    );
  });

  /// [id] makes a repeated request safe: the same folder comes back.
  Future<DriveFolder> createFolder(
    String name,
    String? parentId, {
    String? id,
  }) => _run(() async {
    final r = await _dio.post<Map<String, dynamic>>(
      ApiEndpoints.driveFolders,
      data: {'id': ?id, 'name': name, 'parent_id': parentId},
    );
    return DriveFolder.fromJson(_data(r));
  });

  /// Changes any of `name`, `color`, `parent_id` (null = My Drive), `starred`.
  Future<void> updateFolder(String id, Map<String, Object?> changes) =>
      _run(() async {
        await _dio.patch<Map<String, dynamic>>(
          ApiEndpoints.driveFolder(id),
          data: changes,
        );
      });

  /// Changes any of `title`, `folder_id` (null = My Drive), `starred`.
  Future<void> updateFile(String id, Map<String, Object?> changes) =>
      _run(() async {
        await _dio.patch<Map<String, dynamic>>(
          ApiEndpoints.driveFile(id),
          data: changes,
        );
      });

  Future<void> copyFile(String id) => _run(() async {
    await _dio.post<Map<String, dynamic>>(
      ApiEndpoints.driveFileCopy(id),
      data: const <String, Object?>{},
    );
  });

  Future<void> trash(List<String> fileIds, List<String> folderIds) =>
      _items(ApiEndpoints.driveTrash, fileIds, folderIds);

  Future<void> restore(List<String> fileIds, List<String> folderIds) =>
      _items(ApiEndpoints.driveTrashRestore, fileIds, folderIds);

  Future<void> deleteForever(List<String> fileIds, List<String> folderIds) =>
      _items(ApiEndpoints.driveTrashDelete, fileIds, folderIds);

  Future<void> emptyTrash() =>
      _items(ApiEndpoints.driveTrashEmpty, const [], const []);

  /// The server takes at most 500 ids of each kind per call.
  Future<void> _items(
    String url,
    List<String> fileIds,
    List<String> folderIds,
  ) => _run(() async {
    var start = 0;
    do {
      await _dio.post<Map<String, dynamic>>(
        url,
        data: {
          'file_ids': fileIds.skip(start).take(500).toList(),
          'folder_ids': folderIds.skip(start).take(500).toList(),
        },
      );
      start += 500;
    } while (start < fileIds.length || start < folderIds.length);
  });

  /// Streams a file from disk to the Drive. Returns the stored file.
  Future<DriveFile> upload({
    required String path,
    required String name,
    required String mimeType,
    void Function(int sent, int total)? onProgress,
    String? folderId,
    String? id,
    CancelToken? cancel,
  }) => _run(() async {
    final file = File(path);
    final length = await file.length();
    final r = await _dio.put<Map<String, dynamic>>(
      ApiEndpoints.driveFiles,
      queryParameters: {
        'name': name,
        'type': mimeType,
        'folder_id': ?folderId,
        'id': ?id,
      },
      cancelToken: cancel,
      data: file.openRead(),
      options: Options(
        contentType: mimeType,
        headers: {Headers.contentLengthHeader: length},
        sendTimeout: const Duration(minutes: 30),
        receiveTimeout: const Duration(minutes: 5),
      ),
      onSendProgress: onProgress,
    );
    return DriveFile.fromJson(_data(r)['file'] as Map<String, dynamic>);
  });

  Future<List<DriveMember>> members() => _run(() async {
    final r = await _dio.get<Map<String, dynamic>>(ApiEndpoints.driveAccess);
    final data = r.data?['data'];
    if (data is! List) return const <DriveMember>[];
    return data
        .whereType<Map<String, dynamic>>()
        .map(DriveMember.fromJson)
        .toList();
  });

  Future<void> setAccess(String accountId, {required bool enabled}) =>
      _run(() async {
        await _dio.put<Map<String, dynamic>>(
          ApiEndpoints.driveMemberAccess(accountId),
          data: {'enabled': enabled},
        );
      });

  Map<String, dynamic> _data(Response<Map<String, dynamic>> response) {
    final data = response.data?['data'];
    if (data is! Map<String, dynamic>) {
      throw DriveException('Unexpected response from the server.');
    }
    return data;
  }

  Future<T> _run<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on DioException catch (error) {
      if (CancelToken.isCancel(error)) {
        throw DriveException('Cancelled', code: 'CANCELLED');
      }
      if (ApiErrorParser.isOffline(error)) {
        throw DriveException(
          'You are offline. Connect to the internet and try again.',
          retryable: true,
        );
      }
      final code = ApiErrorParser.errorCode(error);
      final message = ApiErrorParser.errorMessage(error);
      if (code != null &&
          message != null &&
          (code.startsWith('DRIVE_') ||
              code == 'LICENSE_REQUIRED' ||
              code == 'BLOCKED_TYPE' ||
              code == 'FORBIDDEN' ||
              code == 'NOT_FOUND')) {
        throw DriveException(message, code: code);
      }
      final status = error.response?.statusCode;
      throw DriveException(
        ApiErrorParser.userFacingMessage(error),
        code: code,
        // No status means the connection failed or timed out.
        retryable:
            status == null ||
            status >= 500 ||
            status == 408 ||
            status == 429 ||
            code == 'UPLOAD_FAILED',
      );
    }
  }
}
