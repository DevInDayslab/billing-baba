import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/drive/application/drive_actions.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'drive_fakes.dart';

const certificate = 'Sharma Traders GST certificate';

void main() {
  testWidgets('the selection bar fits a narrow window without scrolling', (
    tester,
  ) async {
    await pumpDrive(tester, size: const Size(820, 700));
    // A file has more actions than a folder.
    await tester.tap(find.text(certificate));
    await tester.pumpAndSettle();

    final clear = find.byTooltip('Clear selection');
    expect(
      find.ancestor(of: clear, matching: find.byType(SingleChildScrollView)),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
    // What does not fit is still one click away.
    await tester.tap(find.byTooltip('More actions'));
    await tester.pumpAndSettle();
    expect(find.text('Move to Trash'), findsOneWidget);
  });

  testWidgets('the filters make room for the selection', (tester) async {
    await pumpDrive(tester);
    const type = ValueKey('drive-type-filter');
    expect(find.byKey(type), findsOneWidget);
    await tester.tap(find.text('GST'));
    await tester.pumpAndSettle();
    expect(find.byKey(type), findsNothing);
    expect(find.byTooltip('More actions'), findsNothing);
  });

  testWidgets('the details panel closes from its own arrow', (tester) async {
    await pumpDrive(tester);
    await tester.tap(find.byTooltip('Details'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Close details'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Close details'), findsNothing);
  });

  testWidgets('the sidebar hides to icons and comes back', (tester) async {
    await pumpDrive(tester);
    await tester.tap(find.byTooltip('Hide sidebar'));
    await tester.pumpAndSettle();
    expect(find.text('Starred'), findsNothing);
    expect(find.byTooltip('New'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('drive-view-trash')));
    await tester.pumpAndSettle();
    expect(find.text('Trash'), findsOneWidget, reason: 'only the heading');

    await tester.tap(find.byTooltip('Show sidebar'));
    await tester.pumpAndSettle();
    expect(find.text('Starred'), findsOneWidget);
  });

  testWidgets('filter labels can be read with the app theme', (tester) async {
    await pumpDrive(tester, theme: AppTheme.light);
    for (final (key, label) in [
      ('drive-type-filter', 'Type'),
      ('drive-date-filter', 'Modified'),
    ]) {
      final paragraph = tester.renderObject<RenderParagraph>(
        find.descendant(
          of: find.byKey(ValueKey(key)),
          matching: find.text(label),
        ),
      );
      expect(paragraph.text.style?.color, AppColors.textPrimary, reason: label);
    }
  });

  testWidgets('the item menu opens at the click inside the app shell', (
    tester,
  ) async {
    await pumpDrive(tester, shell: const EdgeInsets.only(left: 224, top: 103));
    final dots = tester.getCenter(find.byTooltip('File actions').first);
    await tester.tapAt(dots);
    await tester.pumpAndSettle();
    final first = tester.getRect(
      find.byType(PopupMenuItem<DriveAction>).first,
    );
    expect(first.top - dots.dy, inInclusiveRange(0, 16));
  });
}
