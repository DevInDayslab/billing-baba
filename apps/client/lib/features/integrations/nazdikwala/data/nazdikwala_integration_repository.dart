import 'package:billing_baba/core/network/api_endpoints.dart';
import 'package:billing_baba/features/integrations/nazdikwala/domain/nazdikwala_integration_models.dart';
import 'package:billing_baba/features/integrations/nazdikwala/domain/nazdikwala_online_order_models.dart';
import 'package:dio/dio.dart';
import 'package:uuid/uuid.dart';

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

  Future<List<NazdikwalaOnlineOrder>> listOnlineOrders({String? status}) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '${ApiEndpoints.nazdikwalaIntegration}/online-orders',
      queryParameters: status == null ? null : {'status': status},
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

  Future<void> acceptOnlineOrder(String onlineOrderId) async {
    await _dio.patch<Map<String, dynamic>>(
      '${ApiEndpoints.nazdikwalaIntegration}/online-orders/$onlineOrderId',
      data: {'status': 'accepted'},
    );
  }

  Future<void> rejectOnlineOrder(String onlineOrderId) async {
    await _dio.patch<Map<String, dynamic>>(
      '${ApiEndpoints.nazdikwalaIntegration}/online-orders/$onlineOrderId',
      data: {'status': 'rejected'},
    );
  }

  Future<void> finalizeOnlineOrder(String onlineOrderId) async {
    await _dio.patch<Map<String, dynamic>>(
      '${ApiEndpoints.nazdikwalaIntegration}/online-orders/$onlineOrderId',
      data: {'finalize': true},
    );
  }

  Future<void> patchOnlineOrderFulfillment(
    String onlineOrderId, {
    String? toStatus,
    bool assignPlatformDelivery = false,
  }) async {
    await _dio.patch<Map<String, dynamic>>(
      '${ApiEndpoints.nazdikwalaIntegration}/online-orders/$onlineOrderId',
      data: {
        if (toStatus != null) 'to_status': toStatus,
        if (assignPlatformDelivery) 'assign_platform_delivery': true,
      },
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
