import 'package:billing_baba/core/network/api_endpoints.dart';
import 'package:billing_baba/features/integrations/nazdikwala/domain/nazdikwala_integration_models.dart';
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
}
