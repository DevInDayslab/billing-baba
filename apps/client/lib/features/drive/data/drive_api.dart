import 'dart:io';

import 'package:billing_baba/core/network/api_endpoints.dart';
import 'package:billing_baba/core/network/api_error_parser.dart';
import 'package:billing_baba/features/drive/domain/drive_models.dart';
import 'package:dio/dio.dart';

/// Thrown with a message that is safe to show to the user.
class DriveException implements Exception {
  DriveException(this.message, {this.code});

  final String message;

  /// Server error code, e.g. `LICENSE_REQUIRED`, `DRIVE_ACCESS_DENIED`, `DRIVE_FULL`.
  final String? code;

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

  /// Streams a file from disk to the Drive. Returns the stored file.
  Future<DriveFile> upload({
    required String path,
    required String name,
    required String mimeType,
    void Function(int sent, int total)? onProgress,
  }) => _run(() async {
    final file = File(path);
    final length = await file.length();
    final r = await _dio.put<Map<String, dynamic>>(
      ApiEndpoints.driveFiles,
      queryParameters: {'name': name, 'type': mimeType},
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
      if (ApiErrorParser.isOffline(error)) {
        throw DriveException(
          'You are offline. Connect to the internet and try again.',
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
      throw DriveException(
        ApiErrorParser.userFacingMessage(error),
        code: code,
      );
    }
  }
}
