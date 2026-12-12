import 'package:billing_baba/features/dashboard/application/local_business_metrics_provider.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('reads the live business id while the provider is mounted', () {
    var mounted = true;
    var live = 'biz-1';
    final reader = safeBusinessIdReader(
      isMounted: () => mounted,
      read: () => live,
      initial: 'biz-1',
    );

    expect(reader(), 'biz-1');
    live = 'biz-2';
    expect(reader(), 'biz-2');
    mounted = false;
  });

  test('keeps answering with the last known id after disposal', () {
    var mounted = true;
    final reader = safeBusinessIdReader(
      isMounted: () => mounted,
      read: () {
        if (!mounted) throw StateError('Cannot use the Ref after disposed');
        return 'biz-1';
      },
      initial: '',
    );

    expect(reader(), 'biz-1');
    mounted = false;
    expect(reader, returnsNormally);
    expect(reader(), 'biz-1');
  });
}
