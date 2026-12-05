import 'dart:async';

import 'package:billing_baba/features/licensing/domain/license_mutation_gate.dart';

/// Applies to every test file.
///
/// The app starts unlicensed until entitlements load, which would block every
/// local write under test. Licensing tests set the gate themselves.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  LicenseMutationGate.instance.setLicensed(true);
  await testMain();
}
