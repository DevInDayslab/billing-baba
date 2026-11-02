import 'package:billing_baba/shared/utils/gstin_validator.dart';
import 'package:flutter/widgets.dart';

/// Runs [verify] after the current frame when [rawGstin] is a complete, valid
/// GSTIN that has not already been verified.
void scheduleGstinAutoVerificationIfNeeded({
  required State<StatefulWidget> state,
  required String rawGstin,
  required String? verifiedGstin,
  required bool isVerifying,
  required Future<void> Function() verify,
}) {
  if (isVerifying) return;

  final normalized = GstinValidator.normalize(rawGstin);
  if (!GstinValidator.isValid(normalized)) return;
  if (verifiedGstin != null && normalized == verifiedGstin) return;

  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (state.mounted) {
      verify();
    }
  });
}

bool gstinFieldMatchesVerified(String expectedNormalized, String rawGstin) {
  return GstinValidator.normalize(rawGstin) == expectedNormalized;
}
