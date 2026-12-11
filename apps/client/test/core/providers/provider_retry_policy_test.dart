import 'package:billing_baba/core/providers/provider_retry_policy.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Stands in for Drive / Refer & Earn when the server refuses the connection.
final _unreachableServer = FutureProvider.autoDispose<String>((ref) async {
  throw DioException.connectionError(
    requestOptions: RequestOptions(path: '/api/v1/drive/me'),
    reason: 'The remote computer refused the network connection',
  );
});

void main() {
  test('Riverpod default keeps a failed request loading while it retries', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final sub = container.listen(_unreachableServer, (_, _) {});
    addTearDown(sub.close);

    await Future<void>.delayed(const Duration(milliseconds: 50));

    // This is the endless spinner: the error is there, but state is loading.
    expect(sub.read().isLoading, isTrue);
    expect(sub.read().hasError, isTrue);
  });

  test('the app policy reports a failed request as an error at once', () async {
    final container = ProviderContainer(retry: noAutomaticProviderRetry);
    addTearDown(container.dispose);
    final sub = container.listen(_unreachableServer, (_, _) {});
    addTearDown(sub.close);

    await Future<void>.delayed(const Duration(milliseconds: 50));

    final state = sub.read();
    expect(state.isLoading, isFalse);
    expect(state, isA<AsyncError<String>>());
    expect(state.error, isA<DioException>());
  });
}
