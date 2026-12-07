import 'package:billing_baba/features/inventory/presentation/shared/expiry_date_text_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<List<DateTime?>> pump(
    WidgetTester tester, {
    DateTime? initial,
    String? formatId,
  }) async {
    final calls = <DateTime?>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              ExpiryDateTextField(
                value: initial,
                formatId: formatId,
                onChanged: calls.add,
              ),
              const TextField(key: Key('other')),
            ],
          ),
        ),
      ),
    );
    return calls;
  }

  testWidgets('shows the formatted value', (tester) async {
    await pump(tester, initial: DateTime(2027, 2, 28));
    expect(find.text('28/02/2027'), findsOneWidget);
  });

  testWidgets('typed digits are masked as dd/mm/yyyy', (tester) async {
    final calls = await pump(tester);
    await tester.enterText(find.byType(TextField).first, '15042027');
    expect(find.text('15/04/2027'), findsOneWidget);
    expect(calls.last, DateTime(2027, 4, 15));
  });

  testWidgets('mm/yyyy setting masks month and year, month-end', (
    tester,
  ) async {
    final calls = await pump(tester, formatId: 'mm/yyyy');
    await tester.enterText(find.byType(TextField).first, '032027');
    expect(find.text('03/2027'), findsOneWidget);
    expect(calls.last, DateTime(2027, 3, 31));
  });

  testWidgets('clearing reports null', (tester) async {
    final calls = await pump(tester, initial: DateTime(2027, 2, 28));
    await tester.enterText(find.byType(TextField).first, '');
    expect(calls.last, isNull);
  });

  testWidgets('invalid text reports nothing and reverts on blur', (
    tester,
  ) async {
    final calls = await pump(tester, initial: DateTime(2027, 2, 28));
    await tester.enterText(find.byType(TextField).first, '99992027');
    expect(calls, isEmpty);
    await tester.tap(find.byKey(const Key('other')));
    await tester.pumpAndSettle();
    expect(find.text('28/02/2027'), findsOneWidget);
  });

  testWidgets('a past date is rejected like an invalid one', (tester) async {
    final calls = await pump(tester, initial: DateTime(2027, 2, 28));
    await tester.enterText(find.byType(TextField).first, '15042020');
    expect(calls, isEmpty);
  });
}
