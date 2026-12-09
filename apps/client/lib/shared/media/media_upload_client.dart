import 'package:billing_baba/core/network/pinned_api_http_client.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

/// Uploads bytes via presigned intent → PUT → complete flow.
class MediaUploadClient {
  MediaUploadClient(this._apiDio);

  final Dio _apiDio;
  final Dio _rawDio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 60),
      receiveTimeout: const Duration(seconds: 60),
    ),
  )..httpClientAdapter = createBypassSslHttpClientAdapter();

  Future<Map<String, dynamic>> upload({
    required String endpoint,
    required Uint8List bytes,
    required String mimeType,
    Map<String, dynamic>? completeExtra,
    void Function(double progress)? onProgress,
  }) async {
    onProgress?.call(0);
    Map<String, dynamic> intent;
    try {
      final intentResponse = await _apiDio.post<Map<String, dynamic>>(
        endpoint,
        data: {
          'mime_type': mimeType,
          'file_size': bytes.length,
        },
      );

      final data = intentResponse.data?['data'];
      if (data is! Map<String, dynamic>) {
        throw DioException(
          requestOptions: intentResponse.requestOptions,
          message: 'Invalid upload intent response',
        );
      }
      intent = data;
    } on DioException catch (error) {
      throw DioException(
        requestOptions: error.requestOptions,
        response: error.response,
        type: error.type,
        error: error.error,
        message: 'Upload intent failed: ${error.message ?? error.type.name}',
      );
    }

    final uploadUrl = intent['upload_url'] as String?;
    final intentId = intent['intent_id'] as String?;
    if (uploadUrl == null || intentId == null) {
      throw DioException(
        requestOptions: RequestOptions(path: endpoint),
        message: 'Upload intent missing upload_url or intent_id',
      );
    }

    final uploadHost = _hostOf(uploadUrl);
    if (kDebugMode) {
      debugPrint(
        '[MediaUpload] intent ok intentId=$intentId host=$uploadHost '
        'bytes=${bytes.length} mime=$mimeType',
      );
    }

    final headers = <String, String>{};
    final rawHeaders = intent['headers'];
    if (rawHeaders is Map) {
      rawHeaders.forEach((key, value) {
        if (key is String && value != null) {
          headers[key] = value.toString();
        }
      });
    }
    // Presigned PUT signatures include Content-Type and often Content-Length.
    // Do not set Options.contentType — Dio may append charset and break S3/Tigris.
    headers.putIfAbsent('Content-Type', () => mimeType);
    headers.putIfAbsent('Content-Length', () => bytes.length.toString());

    final signedLength = int.tryParse(headers['Content-Length'] ?? '');
    if (signedLength != null && signedLength != bytes.length) {
      throw DioException(
        requestOptions: RequestOptions(path: endpoint),
        message:
            'Upload size mismatch (signed $signedLength bytes, sending '
            '${bytes.length}). Try picking the image again.',
      );
    }

    try {
      await _putToStorage(
        uploadUrl: uploadUrl,
        bytes: bytes,
        headers: headers,
        uploadHost: uploadHost,
        onProgress: onProgress,
      );
    } on DioException catch (error) {
      final status = error.response?.statusCode;
      final retriable =
          status == 403 ||
          status == 408 ||
          status == 429 ||
          (status != null && status >= 500);
      if (retriable) {
        if (kDebugMode) {
          debugPrint('[MediaUpload] PUT retry after status=$status');
        }
        try {
          await _putToStorage(
            uploadUrl: uploadUrl,
            bytes: bytes,
            headers: headers,
            uploadHost: uploadHost,
            onProgress: onProgress,
          );
        } on DioException catch (retryError) {
          throw DioException(
            requestOptions: retryError.requestOptions,
            response: retryError.response,
            type: retryError.type,
            error: retryError.error,
            message: _storagePutFailureMessage(retryError, uploadHost),
          );
        }
      } else {
        if (kDebugMode) {
          debugPrint(
            '[MediaUpload] PUT failed host=$uploadHost '
            'type=${error.type} status=$status '
            'msg=${error.message}',
          );
        }
        throw DioException(
          requestOptions: error.requestOptions,
          response: error.response,
          type: error.type,
          error: error.error,
          message: _storagePutFailureMessage(error, uploadHost),
        );
      }
    }

    try {
      final completeResponse = await _apiDio.post<Map<String, dynamic>>(
        endpoint,
        data: {
          'intent_id': intentId,
          ...?completeExtra,
        },
      );

      final data = completeResponse.data?['data'];
      if (data is! Map<String, dynamic>) {
        throw DioException(
          requestOptions: completeResponse.requestOptions,
          message: 'Invalid upload complete response',
        );
      }
      onProgress?.call(1);
      if (kDebugMode) {
        debugPrint('[MediaUpload] complete ok intentId=$intentId');
      }
      return data;
    } on DioException catch (error) {
      if (kDebugMode) {
        debugPrint(
          '[MediaUpload] complete failed intentId=$intentId '
          'type=${error.type} status=${error.response?.statusCode}',
        );
      }
      throw DioException(
        requestOptions: error.requestOptions,
        response: error.response,
        type: error.type,
        error: error.error,
        message: 'Upload complete failed: ${error.message ?? error.type.name}',
      );
    }
  }

  Future<void> _putToStorage({
    required String uploadUrl,
    required Uint8List bytes,
    required Map<String, String> headers,
    required String uploadHost,
    void Function(double progress)? onProgress,
  }) async {
    try {
      await _rawDio.put<void>(
        uploadUrl,
        data: bytes,
        onSendProgress: onProgress == null
            ? null
            : (sent, total) {
                if (total > 0) onProgress((sent / total).clamp(0.0, 1.0));
              },
        options: Options(
          headers: headers,
          followRedirects: false,
          sendTimeout: const Duration(seconds: 60),
          receiveTimeout: const Duration(seconds: 60),
        ),
      );
      if (kDebugMode) {
        debugPrint('[MediaUpload] PUT ok host=$uploadHost');
      }
    } on DioException catch (error) {
      if (kDebugMode) {
        debugPrint(
          '[MediaUpload] PUT failed host=$uploadHost '
          'type=${error.type} status=${error.response?.statusCode} '
          'msg=${error.message}',
        );
      }
      rethrow;
    }
  }

  static String _hostOf(String url) {
    try {
      return Uri.parse(url).host;
    } on FormatException {
      return 'unknown';
    }
  }

  static String _storagePutFailureMessage(DioException error, String host) {
    final status = error.response?.statusCode;
    final responseBody = _responseBodyText(error);
    if (status == 403) {
      if (responseBody.contains('SignatureDoesNotMatch')) {
        return 'Storage rejected the upload signature (403 on $host). '
            'On Railway, re-link billing-baba-api S3_* variables to '
            'billing-baba-storage-bucket credentials (ACCESS_KEY_ID / SECRET_ACCESS_KEY).';
      }
      return 'Storage refused the upload (403 on $host). '
          'On the API, confirm S3_PUBLIC_ENDPOINT matches your bucket host, '
          'credentials can write to the bucket, and S3_PUBLIC_BASE_URL is set if required.';
    }
    if (status == 401) {
      return 'Storage rejected upload credentials (401 on $host). '
          'Check S3 access key and secret on the API.';
    }
    final brief = error.message?.trim();
    if (brief != null &&
        brief.isNotEmpty &&
        !brief.toLowerCase().contains('validatestatus')) {
      return 'Storage upload failed (PUT to $host): $brief';
    }
    return 'Storage upload failed (PUT to $host). Please try again.';
  }

  static String _responseBodyText(DioException error) {
    final data = error.response?.data;
    if (data == null) return '';
    if (data is String) return data;
    return data.toString();
  }
}

String mimeTypeFromFilename(String filename) {
  final lower = filename.toLowerCase();
  if (lower.endsWith('.png')) return 'image/png';
  if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) {
    return 'image/jpeg';
  }
  if (lower.endsWith('.webp')) return 'image/webp';
  return 'application/octet-stream';
}

bool isAllowedMime(String mimeType, Set<String> allowed) =>
    allowed.contains(mimeType);
