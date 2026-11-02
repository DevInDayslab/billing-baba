import 'package:billing_baba/shared/utils/gstin_auto_verification.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('gstinFieldMatchesVerified compares normalized values', () {
    expect(
      gstinFieldMatchesVerified('29ABCDE1234F1Z5', '29abcde1234f1z5'),
      isTrue,
    );
    expect(
      gstinFieldMatchesVerified('29ABCDE1234F1Z5', '27ABCDE1234F1Z5'),
      isFalse,
    );
  });

  testWidgets('scheduleGstinAutoVerificationIfNeeded runs verify once valid', (
    tester,
  ) async {
    var verifyCount = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: _GstinAutoVerifyHarness(
          onVerify: () async {
            verifyCount++;
          },
        ),
      ),
    );

    final state = tester.state<_GstinAutoVerifyHarnessState>(
      find.byType(_GstinAutoVerifyHarness),
    );

    scheduleGstinAutoVerificationIfNeeded(
      state: state,
      rawGstin: '29ABCDE1234F1Z5',
      verifiedGstin: null,
      isVerifying: false,
      verify: state.verify,
    );

    await tester.pump();
    expect(verifyCount, 1);

    scheduleGstinAutoVerificationIfNeeded(
      state: state,
      rawGstin: '29ABCDE1234F1Z5',
      verifiedGstin: '29ABCDE1234F1Z5',
      isVerifying: false,
      verify: state.verify,
    );

    await tester.pump();
    expect(verifyCount, 1);
  });
}

class _GstinAutoVerifyHarness extends StatefulWidget {
  const _GstinAutoVerifyHarness({required this.onVerify});

  final Future<void> Function() onVerify;

  @override
  State<_GstinAutoVerifyHarness> createState() =>
      _GstinAutoVerifyHarnessState();
}

class _GstinAutoVerifyHarnessState extends State<_GstinAutoVerifyHarness> {
  Future<void> verify() => widget.onVerify();

  @override
  Widget build(BuildContext context) => const SizedBox();
}
