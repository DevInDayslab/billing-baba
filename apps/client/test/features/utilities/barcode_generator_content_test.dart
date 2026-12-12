import 'package:billing_baba/features/inventory/application/inventory_items_provider.dart';
import 'package:billing_baba/features/utilities/application/barcode_generator_provider.dart';
import 'package:billing_baba/features/utilities/presentation/desktop/widgets/barcode_generator_content.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<ProviderContainer> pump(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1640, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = ProviderContainer(
      overrides: [inventoryItemListProvider.overrideWithValue(const [])],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(body: BarcodeGeneratorContent()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  double previewRatio(WidgetTester tester) {
    final size = tester.getSize(
      find.byKey(const ValueKey('barcode-label-preview')),
    );
    return size.width / size.height;
  }

  testWidgets('picking a size updates the header and preview', (tester) async {
    await pump(tester);
    expect(find.text('A4 · 50×25 mm · 44 per sheet'), findsOneWidget);
    expect(find.text('44 labels per sheet'), findsOneWidget);
    expect(previewRatio(tester), closeTo(2, 0.01));

    await tester.tap(find.text('A4 · 50×25 mm · 44 per sheet'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('38×25 mm · 2 across'));
    await tester.pumpAndSettle();

    expect(find.text('Label roll · 38×25 mm · 2 across'), findsOneWidget);
    expect(find.text('2 labels per row'), findsOneWidget);
    expect(previewRatio(tester), closeTo(38 / 25, 0.01));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a custom size is validated and applied', (tester) async {
    final container = await pump(tester);
    await tester.tap(find.text('A4 · 50×25 mm · 44 per sheet'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Custom size…'));
    await tester.pumpAndSettle();

    final width = find.widgetWithText(TextField, 'Label width (mm)');
    await tester.enterText(width, '900');
    await tester.tap(find.text('Use size'));
    await tester.pumpAndSettle();
    expect(find.textContaining('15–210 mm'), findsOneWidget);

    await tester.enterText(width, '40');
    await tester.enterText(
      find.widgetWithText(TextField, 'Label height (mm)'),
      '30',
    );
    await tester.tap(find.text('Use size'));
    await tester.pumpAndSettle();

    final layout = container.read(barcodeGeneratorProvider).layout;
    expect(layout.label, 'Label roll · 40×30 mm');
    expect(previewRatio(tester), closeTo(4 / 3, 0.01));
  });

  testWidgets('an unscannable code warns and blocks printing', (tester) async {
    final container = await pump(tester);
    final notifier = container.read(barcodeGeneratorProvider.notifier);
    notifier.updateDraft(
      BarcodeGeneratorDraft(
        itemName: 'Widget',
        itemCode: 'A' * 60,
        noOfLabels: '1',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('too long'), findsOneWidget);

    notifier.addEntry();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Generate'));
    await tester.tap(find.text('Generate'));
    await tester.pumpAndSettle();

    expect(find.text('These labels cannot be printed'), findsOneWidget);
    expect(find.text('Print anyway'), findsNothing);
  });
}
