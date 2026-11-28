import 'dart:convert';
import 'dart:typed_data';

import 'package:billing_baba/core/network/api_endpoints.dart';
import 'package:billing_baba/features/integrations/nazdikwala/domain/nazdikwala_chat_models.dart';
import 'package:dio/dio.dart';

/// Largest image Nazdik Wala chat accepts from Billing Baba.
const nazdikwalaMaxChatImageBytes = 5 * 1024 * 1024;

/// The image type of [bytes] when the chat can send it, judged by content.
String? nazdikwalaChatImageType(Uint8List bytes) {
  bool startsWith(List<int> magic, [int offset = 0]) {
    if (bytes.length < offset + magic.length) return false;
    for (var i = 0; i < magic.length; i++) {
      if (bytes[offset + i] != magic[i]) return false;
    }
    return true;
  }

  if (startsWith([0x89, 0x50, 0x4E, 0x47])) return 'image/png';
  if (startsWith([0xFF, 0xD8, 0xFF])) return 'image/jpeg';
  if (startsWith('RIFF'.codeUnits) && startsWith('WEBP'.codeUnits, 8)) {
    return 'image/webp';
  }
  return null;
}

class NazdikwalaMessagingRepository {
  NazdikwalaMessagingRepository(this._dio);

  final Dio _dio;

  static const _base = '${ApiEndpoints.nazdikwalaIntegration}/messages';

  Future<List<NazdikwalaConversation>> listConversations() async {
    final data = await _get('$_base/conversations');
    return _list(data['conversations'], NazdikwalaConversation.fromJson);
  }

  Future<(NazdikwalaChatCustomer, List<NazdikwalaChatMessage>)> getThread(
    String conversationId,
  ) async {
    final data = await _get('$_base/conversations/$conversationId');
    return (
      NazdikwalaChatCustomer.fromJson(
        data['conversation'] as Map<String, dynamic>,
      ),
      _list(data['messages'], NazdikwalaChatMessage.fromJson),
    );
  }

  Future<NazdikwalaChatMessage> sendMessage(
    String conversationId, {
    String? body,
    Uint8List? image,
  }) async {
    final data = await _post(
      '$_base/conversations/$conversationId/messages',
      {
        if (body != null) 'body': body,
        if (image != null)
          'image': {
            'content_type': nazdikwalaChatImageType(image),
            'content_base64': base64Encode(image),
          },
      },
    );
    return NazdikwalaChatMessage.fromJson(
      data['message'] as Map<String, dynamic>,
    );
  }

  Future<void> markRead(String conversationId) async {
    await _post('$_base/conversations/$conversationId/read', const {});
  }

  Future<Uint8List> getMessageImage(
    String conversationId,
    String assetId,
  ) async {
    final data = await _get(
      '$_base/conversations/$conversationId/media/$assetId',
    );
    return base64Decode(data['content_base64'] as String);
  }

  Future<List<NazdikwalaVendorNotification>> listNotifications() async {
    final data = await _get(
      '${ApiEndpoints.nazdikwalaIntegration}/notifications',
    );
    return _list(data['notifications'], NazdikwalaVendorNotification.fromJson);
  }

  Future<Map<String, dynamic>> _get(String path) async {
    final response = await _dio.get<Map<String, dynamic>>(path);
    return _data(path, response.data);
  }

  Future<Map<String, dynamic>> _post(
    String path,
    Map<String, dynamic> body,
  ) async {
    final response = await _dio.post<Map<String, dynamic>>(path, data: body);
    return _data(path, response.data);
  }

  Map<String, dynamic> _data(String path, Map<String, dynamic>? body) {
    final data = body?['data'];
    if (data is Map<String, dynamic>) return data;
    throw DioException(
      requestOptions: RequestOptions(path: path),
      message: 'Invalid integration API response',
    );
  }

  List<T> _list<T>(Object? raw, T Function(Map<String, dynamic>) parse) {
    if (raw is! List) return [];
    return raw.whereType<Map<String, dynamic>>().map(parse).toList();
  }
}
