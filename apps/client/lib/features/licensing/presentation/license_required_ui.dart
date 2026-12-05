import 'package:billing_baba/core/network/api_error_parser.dart';
import 'package:billing_baba/features/inventory/application/inventory_error_mapper.dart';
import 'package:billing_baba/features/licensing/application/account_entitlements_provider.dart';
import 'package:billing_baba/features/licensing/domain/license_mutation_gate.dart';
import 'package:billing_baba/features/licensing/domain/license_required_exception.dart';
import 'package:billing_baba/features/licensing/domain/offline_licence_policy.dart';
import 'package:billing_baba/features/licensing/presentation/offline_licence_banner.dart';
import 'package:billing_baba/features/licensing/presentation/subscription_required_dialog.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Returns true when [error] is handled by showing the subscription modal.
Future<bool> presentSubscriptionRequiredForError(
  BuildContext context,
  Object error, {
  WidgetRef? ref,
  bool closeHostRouteOnNavigate = false,
}) async {
  if (!isSubscriptionRequiredApiError(error)) return false;
  final offlineReason =
      _offlineReasonOf(error) ??
      LicenseMutationGate.instance.offlineReadOnlyReason;
  if (isLicenseRequiredError(error) && offlineReason != null) {
    await _presentOfflineReadOnly(context, offlineReason);
    return true;
  }
  await showSubscriptionRequiredDialog(
    context,
    ref: ref,
    closeHostRouteOnNavigate: closeHostRouteOnNavigate,
  );
  return true;
}

/// Shows the subscription modal when [message] is a license/subscription error.
Future<bool> presentSubscriptionRequiredForMessage(
  BuildContext context,
  String message, {
  WidgetRef? ref,
  bool closeHostRouteOnNavigate = false,
}) async {
  if (!isSubscriptionRequiredMessage(message)) return false;
  final offlineReason =
      LicenseRequiredException.offlineReasonForMessage(message) ??
      LicenseMutationGate.instance.offlineReadOnlyReason;
  if (offlineReason != null) {
    await _presentOfflineReadOnly(context, offlineReason);
    return true;
  }
  await showSubscriptionRequiredDialog(
    context,
    ref: ref,
    closeHostRouteOnNavigate: closeHostRouteOnNavigate,
  );
  return true;
}

/// Writes are blocked because the licence could not be confirmed online (not
/// because there is no plan): explain how to get back to billing instead of
/// offering "Subscribe".
Future<void> _presentOfflineReadOnly(
  BuildContext context,
  ReadOnlyReason reason,
) {
  final container = ProviderScope.containerOf(context, listen: false);
  return showOfflineReadOnlyDialog(
    context,
    reason,
    onRetry: () async {
      await container.read(accountEntitlementsProvider.notifier).refresh();
    },
  );
}

bool isSubscriptionRequiredMessage(String? message) {
  if (message == null || message.trim().isEmpty) return false;
  if (LicenseRequiredException.isLicenseMessage(message.trim())) return true;
  final lower = message.toLowerCase();
  return lower.contains('active subscription') && lower.contains('required');
}

bool isSubscriptionRequiredApiError(Object error) {
  if (isLicenseRequiredError(error)) return true;
  if (error is DioException) {
    if (ApiErrorParser.errorCode(error) == 'LICENSE_REQUIRED') {
      return true;
    }
    return isSubscriptionRequiredMessage(ApiErrorParser.errorMessage(error));
  }
  return false;
}

bool isLicenseRequiredError(Object error) {
  if (error is LicenseRequiredException) return true;
  if (error is InventoryException &&
      LicenseRequiredException.isLicenseMessage(error.message)) {
    return true;
  }
  return false;
}

ReadOnlyReason? _offlineReasonOf(Object error) {
  if (error is LicenseRequiredException) return error.offlineReason;
  if (error is InventoryException) {
    return LicenseRequiredException.offlineReasonForMessage(error.message);
  }
  return null;
}
