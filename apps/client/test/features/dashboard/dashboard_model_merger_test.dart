import 'package:billing_baba/features/dashboard/models/dashboard_model.dart';
import 'package:billing_baba/features/dashboard/models/dashboard_model_merger.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const remote = DashboardOverviewModel(
    totalReceivable: 100,
    receivablePartyCount: 1,
    totalPayable: 16500,
    payablePartyCount: 1,
  );

  test('uses API To Pay when the local ledger is empty', () {
    const local = DashboardOverviewModel(
      totalReceivable: 0,
      receivablePartyCount: 0,
      totalPayable: 0,
      payablePartyCount: 0,
    );

    final merged = DashboardModelMerger.mergeOverview(remote, local);

    expect(merged.totalPayable, 16500);
    expect(merged.payablePartyCount, 1);
    expect(merged.totalReceivable, 100);
    expect(merged.receivablePartyCount, 1);
  });

  test('keeps a non-zero local To Pay ahead of the API', () {
    const local = DashboardOverviewModel(
      totalReceivable: 0,
      receivablePartyCount: 0,
      totalPayable: 16500,
      payablePartyCount: 2,
    );

    final merged = DashboardModelMerger.mergeOverview(remote, local);

    expect(merged.totalPayable, 16500);
    expect(merged.payablePartyCount, 2);
    expect(merged.totalReceivable, 100);
  });
}
