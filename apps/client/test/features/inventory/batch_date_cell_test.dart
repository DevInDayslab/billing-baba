import 'package:billing_baba/features/inventory/presentation/desktop/widgets/add_item/batch_date_cell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget host({
  String? formatId,
  DateTime? value,
  bool isExpiry = true,
  required ValueChanged<DateTime?> onChanged,
  VoidCallback? onPick,
}) => MaterialApp(
  home: Scaffold(
    body: SizedBox(
      width: 300,
      child: BatchDateCell(
        value: value,
        formatId: formatId,
        isExpiry: isExpiry,
        onChanged: onChanged,
        onPickTap: onPick ?? () {},
      ),
    ),
  ),
);

void main() {
  String textOf(WidgetTester t) =>
      t.widget<TextField>(find.byType(TextField)).controller!.text;

  testWidgets('digits are auto-formatted as dd/mm/yyyy and parsed', (
    tester,
  ) async {
    DateTime? got;
    await tester.pumpWidget(host(onChanged: (d) => got = d));
    await tester.enterText(find.byType(TextField), '1502');
    expect(textOf(tester), '15/02');
    expect(got, isNull);
    await tester.enterText(find.byType(TextField), '15022027');
    expect(textOf(tester), '15/02/2027');
    expect(got, DateTime(2027, 2, 15));
  });

  testWidgets('letters are ignored and the year stops at four digits', (
    tester,
  ) async {
    await tester.pumpWidget(host(onChanged: (_) {}));
    await tester.enterText(find.byType(TextField), '15ab0220279');
    expect(textOf(tester), '15/02/2027');
  });

  testWidgets('an impossible date is flagged and not reported', (tester) async {
    DateTime? got;
    await tester.pumpWidget(host(onChanged: (d) => got = d));
    await tester.enterText(find.byType(TextField), '31022027');
    expect(got, isNull);
  });

  testWidgets('month/year format: expiry is month end, mfg is month start', (
    tester,
  ) async {
    DateTime? exp;
    await tester.pumpWidget(
      host(formatId: 'mm/yyyy', onChanged: (d) => exp = d),
    );
    await tester.enterText(find.byType(TextField), '022027');
    expect(textOf(tester), '02/2027');
    expect(exp, DateTime(2027, 2, 28));

    DateTime? mfg;
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      host(formatId: 'mm/yyyy', isExpiry: false, onChanged: (d) => mfg = d),
    );
    await tester.enterText(find.byType(TextField), '022027');
    expect(mfg, DateTime(2027, 2));
  });

  testWidgets('clearing the text clears the date', (tester) async {
    DateTime? got = DateTime(2027);
    await tester.pumpWidget(
      host(value: DateTime(2027, 2, 28), onChanged: (d) => got = d),
    );
    await tester.enterText(find.byType(TextField), '');
    expect(got, isNull);
  });

  testWidgets('the calendar icon still opens the picker', (tester) async {
    var picked = 0;
    await tester.pumpWidget(host(onChanged: (_) {}, onPick: () => picked++));
    await tester.tap(find.byIcon(Icons.calendar_today));
    expect(picked, 1);
  });

  testWidgets('a picked value shows up in the text', (tester) async {
    await tester.pumpWidget(host(onChanged: (_) {}));
    await tester.pumpWidget(
      host(value: DateTime(2027, 2, 28), onChanged: (_) {}),
    );
    expect(find.text('28/02/2027'), findsOneWidget);
  });

  testWidgets('a past expiry is rejected, a past mfg date is fine', (
    tester,
  ) async {
    DateTime? exp;
    await tester.pumpWidget(host(onChanged: (d) => exp = d));
    await tester.enterText(find.byType(TextField), '15022020');
    expect(exp, isNull);

    DateTime? mfg;
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(host(isExpiry: false, onChanged: (d) => mfg = d));
    await tester.enterText(find.byType(TextField), '15022020');
    expect(mfg, DateTime(2020, 2, 15));
  });
}
