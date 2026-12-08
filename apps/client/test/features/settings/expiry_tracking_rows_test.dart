import 'package:billing_baba/core/services/storage_service.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/item_settings/expiry_tracking_settings_rows.dart';
import 'package:billing_baba/features/settings/application/expiry_tracking_provider.dart';
import 'package:billing_baba/features/settings/repositories/expiry_tracking_settings_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('switch reveals warn-days field and persists', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final storage = StorageService(
      preferences: await SharedPreferences.getInstance(),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          expiryTrackingSettingsRepositoryProvider.overrideWith(
            (ref) async => ExpiryTrackingSettingsRepository(storage, 'biz-1'),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(body: ExpiryTrackingSettingsRows()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Track expiry dates'), findsOneWidget);
    expect(find.text('days before expiry'), findsNothing);

    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();
    expect(find.text('days before expiry'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);

    await tester.enterText(find.byType(TextField), '14');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    final saved = await ExpiryTrackingSettingsRepository(storage, 'biz-1').load();
    expect(saved.enabled, isTrue);
    expect(saved.warnDays, 14);
  });
}
