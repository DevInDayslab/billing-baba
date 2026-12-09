import 'package:billing_baba/core/network/api_endpoints.dart';
import 'package:dio/dio.dart';

/// One WhatsApp number linked to the owner's account (masked by the server).
class LinkedWhatsAppNumber {
  const LinkedWhatsAppNumber({
    required this.id,
    required this.phoneMasked,
    required this.linkedAt,
  });

  factory LinkedWhatsAppNumber.fromJson(Map<String, dynamic> json) {
    return LinkedWhatsAppNumber(
      id: json['id'] as String? ?? '',
      phoneMasked: json['phone_masked'] as String? ?? '',
      linkedAt: DateTime.tryParse(json['linked_at'] as String? ?? ''),
    );
  }

  final String id;
  final String phoneMasked;
  final DateTime? linkedAt;
}

class LinkedWhatsAppNumbers {
  const LinkedWhatsAppNumbers({
    required this.max,
    required this.numbers,
    this.senderNumber,
  });

  factory LinkedWhatsAppNumbers.fromJson(Map<String, dynamic> json) {
    final raw = json['numbers'] as List<dynamic>? ?? const [];
    return LinkedWhatsAppNumbers(
      max: json['max'] as int? ?? 3,
      senderNumber: json['sender_number'] as String?,
      numbers: raw
          .whereType<Map<String, dynamic>>()
          .map(LinkedWhatsAppNumber.fromJson)
          .toList(),
    );
  }

  final int max;
  final String? senderNumber;
  final List<LinkedWhatsAppNumber> numbers;

  bool get isFull => numbers.length >= max;
}

/// A one-time code the owner sends from the extra number as `LINK <code>`.
class WhatsAppLinkCode {
  const WhatsAppLinkCode({
    required this.code,
    required this.expiresAt,
    required this.instructions,
    this.senderNumber,
  });

  factory WhatsAppLinkCode.fromJson(Map<String, dynamic> json) {
    return WhatsAppLinkCode(
      code: json['code'] as String? ?? '',
      expiresAt: DateTime.tryParse(json['expires_at'] as String? ?? ''),
      instructions: json['instructions'] as String? ?? '',
      senderNumber: json['sender_number'] as String?,
    );
  }

  final String code;
  final DateTime? expiresAt;
  final String instructions;
  final String? senderNumber;
}

class WhatsAppNumbersRemoteDataSource {
  WhatsAppNumbersRemoteDataSource(this._dio);

  final Dio _dio;

  Future<LinkedWhatsAppNumbers> list() async {
    final response = await _dio.get<Map<String, dynamic>>(
      ApiEndpoints.whatsappNumbers,
    );
    return LinkedWhatsAppNumbers.fromJson(
      (response.data?['data'] as Map<String, dynamic>?) ?? {},
    );
  }

  Future<WhatsAppLinkCode> createLinkCode() async {
    final response = await _dio.post<Map<String, dynamic>>(
      ApiEndpoints.whatsappLinkCode,
    );
    return WhatsAppLinkCode.fromJson(
      (response.data?['data'] as Map<String, dynamic>?) ?? {},
    );
  }

  Future<void> remove(String id) async {
    await _dio.delete<Map<String, dynamic>>(ApiEndpoints.whatsappNumber(id));
  }
}
