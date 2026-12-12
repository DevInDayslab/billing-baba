import 'package:billing_baba/core/providers/business_scope_invalidation.dart';
import 'package:billing_baba/features/drive/application/drive_providers.dart';
import 'package:billing_baba/features/drive/application/drive_upload_queue.dart';
import 'package:billing_baba/features/drive/presentation/drive_page.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'drive_fakes.dart';

void main() {
  test('the Reload menu keeps uploads; leaving a business stops them', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final queue = container.read(driveUploadQueueProvider);

    invalidateAllBusinessScopedProvidersOn(
      container,
      includeDriveUploads: false,
    );
    expect(container.read(driveUploadQueueProvider), same(queue));

    invalidateAllBusinessScopedProvidersOn(container);
    expect(container.read(driveUploadQueueProvider), isNot(same(queue)));
  });

  testWidgets('the screen follows a replaced upload queue', (tester) async {
    await pumpDrive(tester);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(DrivePage)),
    );
    container.invalidate(driveUploadQueueProvider);
    await tester.pumpAndSettle();
    await container.read(driveUploadQueueProvider).add(const [
      UploadPlanEntry('x', 'later.pdf', [], error: 'Could not read this.'),
    ], folderId: null);
    await tester.pumpAndSettle();
    expect(find.text('later.pdf'), findsOneWidget);
  });
}
