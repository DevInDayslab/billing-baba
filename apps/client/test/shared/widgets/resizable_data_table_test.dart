import 'package:billing_baba/shared/widgets/resizable_data_table.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _viewportWidth = 600.0;

Future<void> _pumpTable(
  WidgetTester tester, {
  required Map<String, double> savedWidths,
  ValueChanged<Map<String, double>>? onResized,
}) {
  return tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: _viewportWidth,
            child: ResizableDataTable(
              shrinkToFit: true,
              columnWidthsByKey: savedWidths,
              onColumnWidthsChanged: onResized,
              columns: const [
                ResizableDataColumn(
                  persistenceKey: 'a',
                  initialWidth: 300,
                  header: Text('A'),
                ),
                ResizableDataColumn(
                  persistenceKey: 'b',
                  initialWidth: 300,
                  header: Text('B'),
                ),
              ],
              rows: const [
                ResizableDataRow(cells: [Text('1'), Text('2')]),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  // Dragging a column moves in fractional pixels, so the total width can land
  // anywhere around the viewport width, including a fraction above it.
  for (final excess in [0.0, 0.001, 0.3, 0.5, 0.51, 40.0]) {
    testWidgets('does not overflow when columns exceed viewport by $excess px', (
      tester,
    ) async {
      await _pumpTable(tester, savedWidths: {'a': 300, 'b': 300 + excess});

      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('dragging a column wider in fractional steps never overflows', (
    tester,
  ) async {
    Map<String, double>? resized;
    await _pumpTable(
      tester,
      savedWidths: {'a': 300, 'b': 300},
      onResized: (widths) => resized = widths,
    );
    final tableLeft = tester.getTopLeft(find.byType(ResizableDataTable));

    // Grab the border between the two columns.
    final drag = await tester.startGesture(
      tableLeft + const Offset(300, 18),
      kind: PointerDeviceKind.mouse,
    );
    for (var step = 0; step < 12; step++) {
      await drag.moveBy(const Offset(0.1, 0));
      await tester.pump();
      expect(tester.takeException(), isNull);
    }
    await drag.up();
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(resized?['a'], closeTo(301.2, 0.001));
  });
}
