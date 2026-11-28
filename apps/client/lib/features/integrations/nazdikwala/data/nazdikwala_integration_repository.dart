import 'package:billing_baba/core/network/api_endpoints.dart';
import 'package:billing_baba/core/network/api_error_parser.dart';
import 'package:billing_baba/features/integrations/nazdikwala/domain/nazdikwala_integration_models.dart';
import 'package:billing_baba/features/integrations/nazdikwala/domain/nazdikwala_online_order_models.dart';
import 'package:dio/dio.dart';
import 'package:uuid/uuid.dart';

/// What to tell the shop when an integration request fails.
String nazdikwalaErrorMessage(Object error) => error is DioException
    ? ApiErrorParser.userFacingMessage(error)
    : error.toString().replaceFirst('Exception: ', '');

class NazdikwalaIntegrationRepository {
  NazdikwalaIntegrationRepository(this._dio);

  final Dio _dio;
  static const _uuid = Uuid();

  Map<String, dynamic> _unwrap(Map<String, dynamic>? body) {
    final data = body?['data'];
    if (data is Map<String, dynamic>) {
      return data;
    }
    if (body != null) {
      return body;
    }
    throw DioException(
      requestOptions: RequestOptions(path: ApiEndpoints.nazdikwalaIntegration),
      message: 'Invalid integration API response',
    );
  }

  Future<NazdikwalaIntegrationStatus> getStatus() async {
    final response = await _dio.get<Map<String, dynamic>>(
      '${ApiEndpoints.nazdikwalaIntegration}/status',
    );
    return NazdikwalaIntegrationStatus.fromJson(_unwrap(response.data));
  }

  Future<NazdikwalaLinkChallenge> initiateLink({required String businessId}) {
    final idempotencyKey = _uuid.v4();
    return _dio
        .post<Map<String, dynamic>>(
          '${ApiEndpoints.nazdikwalaIntegration}/link/initiate',
          data: {
            'schema_version': 1,
            'business_id': businessId,
            'idempotency_key': idempotencyKey,
          },
        )
        .then((response) {
          return NazdikwalaLinkChallenge.fromJson(_unwrap(response.data));
        });
  }

  Future<void> disconnect() async {
    final idempotencyKey = _uuid.v4();
    await _dio.post<Map<String, dynamic>>(
      '${ApiEndpoints.nazdikwalaIntegration}/disconnect',
      data: {
        'schema_version': 1,
        'idempotency_key': idempotencyKey,
      },
    );
  }

  Future<Map<String, dynamic>> listCatalogImportCandidates({
    int limit = 100,
    String? cursor,
  }) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '${ApiEndpoints.nazdikwalaIntegration}/catalog/import-candidates',
      queryParameters: {
        'limit': limit,
        if (cursor != null) 'cursor': cursor,
      },
    );
    return _unwrap(response.data);
  }

  Future<Map<String, dynamic>> importCatalogProducts({
    required List<Map<String, dynamic>> items,
  }) async {
    final idempotencyKey = _uuid.v4();
    final response = await _dio.post<Map<String, dynamic>>(
      '${ApiEndpoints.nazdikwalaIntegration}/catalog/import',
      data: {
        'schema_version': 1,
        'idempotency_key': idempotencyKey,
        'items': items,
      },
    );
    return _unwrap(response.data);
  }

  Future<NazdikwalaIntegrationStatus> resync() async {
    final idempotencyKey = _uuid.v4();
    final response = await _dio.post<Map<String, dynamic>>(
      '${ApiEndpoints.nazdikwalaIntegration}/resync',
      data: {
        'schema_version': 1,
        'idempotency_key': idempotencyKey,
      },
    );
    return NazdikwalaIntegrationStatus.fromJson(_unwrap(response.data));
  }

  Future<void> reconnect({required String nazdikwalaVendorId}) async {
    final idempotencyKey = _uuid.v4();
    await _dio.post<Map<String, dynamic>>(
      '${ApiEndpoints.nazdikwalaIntegration}/reconnect',
      data: {
        'schema_version': 1,
        'nazdikwala_vendor_id': nazdikwalaVendorId,
        'idempotency_key': idempotencyKey,
      },
    );
  }

  /// [refresh] makes the server re-read unfinished orders from Nazdik Wala.
  Future<List<NazdikwalaOnlineOrder>> listOnlineOrders({
    String? status,
    bool refresh = false,
  }) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '${ApiEndpoints.nazdikwalaIntegration}/online-orders',
      queryParameters: {
        if (status != null) 'status': status,
        if (refresh) 'refresh': 'true',
      },
    );
    final envelope = _unwrap(response.data);
    final raw = envelope['data'];
    if (raw is! List) {
      return [];
    }
    return raw
        .whereType<Map<String, dynamic>>()
        .map(NazdikwalaOnlineOrder.fromJson)
        .toList();
  }

  /// One order, re-read from Nazdik Wala when the server can reach it.
  Future<NazdikwalaOnlineOrder> getOnlineOrder(String onlineOrderId) async {
    final response = await _dio.get<Map<String, dynamic>>(
      _onlineOrderPath(onlineOrderId),
    );
    return _onlineOrderFrom(response.data);
  }

  /// Runs an order action and returns the order as Nazdik Wala now has it.
  Future<NazdikwalaOnlineOrder> runOnlineOrderAction(
    String onlineOrderId,
    Map<String, dynamic> request,
  ) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '${_onlineOrderPath(onlineOrderId)}/actions',
      data: request,
    );
    return _onlineOrderFrom(response.data);
  }

  Future<String> getPaymentScreenshotBase64(String onlineOrderId) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '${_onlineOrderPath(onlineOrderId)}/payment-screenshot',
    );
    return _unwrap(response.data)['content_base64'] as String;
  }

  Future<List<NazdikwalaDeliveryContact>> listDeliveryContacts() async {
    final response = await _dio.get<Map<String, dynamic>>(
      '${ApiEndpoints.nazdikwalaIntegration}/delivery-contacts',
    );
    final raw = _unwrap(response.data)['contacts'];
    if (raw is! List) return const [];
    return [
      for (final contact in raw)
        if (contact is Map)
          NazdikwalaDeliveryContact(
            name: contact['name']?.toString() ?? '',
            phone: contact['phone']?.toString() ?? '',
          ),
    ];
  }

  Future<void> acceptOnlineOrder(String onlineOrderId) async {
    await runOnlineOrderAction(onlineOrderId, {'action': 'accept'});
  }

  Future<void> rejectOnlineOrder(String onlineOrderId) async {
    await runOnlineOrderAction(onlineOrderId, {'action': 'reject'});
  }

  Future<void> finalizeOnlineOrder(String onlineOrderId) async {
    await _dio.patch<Map<String, dynamic>>(
      _onlineOrderPath(onlineOrderId),
      data: {'finalize': true},
    );
  }

  String _onlineOrderPath(String onlineOrderId) =>
      '${ApiEndpoints.nazdikwalaIntegration}/online-orders/$onlineOrderId';

  NazdikwalaOnlineOrder _onlineOrderFrom(Map<String, dynamic>? body) {
    return NazdikwalaOnlineOrder.fromJson(
      _unwrap(body)['data'] as Map<String, dynamic>,
    );
  }

  Future<bool> patchOrderPopupsEnabled({required bool enabled}) async {
    final idempotencyKey = _uuid.v4();
    final response = await _dio.patch<Map<String, dynamic>>(
      '${ApiEndpoints.nazdikwalaIntegration}/settings',
      data: {
        'schema_version': 1,
        'order_popups_enabled': enabled,
        'idempotency_key': idempotencyKey,
      },
    );
    final envelope = _unwrap(response.data);
    final settings = envelope['settings'];
    if (settings is Map<String, dynamic>) {
      return settings['order_popups_enabled'] == true;
    }
    return enabled;
  }
}
