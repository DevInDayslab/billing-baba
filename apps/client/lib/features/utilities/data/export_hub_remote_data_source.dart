import 'package:billing_baba/core/network/api_endpoints.dart';
import 'package:billing_baba/core/network/api_error_parser.dart';
import 'package:billing_baba/core/providers/api_client_provider.dart';
import 'package:billing_baba/features/export/models/export_sheet.dart';
import 'package:billing_baba/features/utilities/application/export_hub_sheets.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final exportHubRemoteDataSourceProvider =
    FutureProvider<ExportHubRemoteDataSource>((ref) async {
      final api = await ref.watch(apiClientProvider.future);
      return ExportHubRemoteDataSource(api.dio);
    });

/// The exports the server builds: transaction sheets and the Tally file.
class ExportHubRemoteDataSource {
  ExportHubRemoteDataSource(this._dio);

  final Dio _dio;

  Future<List<ExportSheet>> fetchSheets(
    List<String> types,
    ExportDateRange range,
  ) async {
    final data = await _get(ApiEndpoints.exportsSheets, {
      'types': types.join(','),
      ...exportRangeQuery(range),
    });
    return ExportHubSheets.fromServer(data['sheets'] as List);
  }

  Future<TallyExportResult> fetchTally(ExportDateRange range) async {
    final data = await _get(
      ApiEndpoints.exportsTally,
      exportRangeQuery(range),
    );
    return TallyExportResult.fromJson(data);
  }

  Future<Map<String, dynamic>> _get(
    String endpoint,
    Map<String, String> query,
  ) async {
    final response = await _dio.get<Map<String, dynamic>>(
      endpoint,
      queryParameters: query,
    );
    return response.data!['data'] as Map<String, dynamic>;
  }

  /// What to tell the user when an export fails.
  static String messageFor(Object error) {
    if (error is DioException) {
      if (ApiErrorParser.isOffline(error)) {
        return 'Connect to the internet to export this.';
      }
      return ApiErrorParser.errorMessage(error) ?? 'Could not export.';
    }
    return 'Could not export.';
  }
}
