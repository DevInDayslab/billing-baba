import 'package:billing_baba/features/inventory/models/item_model.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_detail_header.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_share_details_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _item = InventoryItem(id: '1', name: 'Widget', type: ItemType.product);

Future<InventoryShareSelection?> _openAndShare(
  WidgetTester tester, {
  required Future<void> Function() beforeShare,
}) async {
  SharedPreferences.setMockInitialValues({});
  await tester.binding.setSurfaceSize(const Size(1400, 1000));
  addTearDown(() => tester.binding.setSurfaceSize(null));

  InventoryShareSelection? result;
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async {
              result = await showInventoryShareDetailsDialog(
                context,
                item: _item,
                channelLabel: 'WhatsApp',
                fields: inventoryShareFieldsFor(
                  InventoryDetailHeaderMode.product,
                  hasImage: false,
                ),
                rowsFor: (_) => const [],
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  await beforeShare();
  await tester.tap(find.widgetWithText(FilledButton, 'Share via WhatsApp'));
  await tester.pumpAndSettle();
  return result;
}

void main() {
  testWidgets('one switch picks the delivery, replacing the two-segment banner', (
    tester,
  ) async {
    await _openAndShare(
      tester,
      beforeShare: () async {
        expect(find.byType(SegmentedButton<InventoryShareMode>), findsNothing);
        expect(find.byKey(inventoryShareModeSwitchKey), findsOneWidget);
      },
    );
  });

  testWidgets('sends everything as one image by default', (tester) async {
    final result = await _openAndShare(tester, beforeShare: () async {});
    expect(result?.mode, InventoryShareMode.singleImage);
  });

  testWidgets('switching off sends the details and image separately', (
    tester,
  ) async {
    final result = await _openAndShare(
      tester,
      beforeShare: () async {
        await tester.tap(find.byKey(inventoryShareModeSwitchKey));
        await tester.pumpAndSettle();
        expect(
          tester.widget<Switch>(find.byKey(inventoryShareModeSwitchKey)).value,
          isFalse,
        );
      },
    );
    expect(result?.mode, InventoryShareMode.separate);
  });
}
