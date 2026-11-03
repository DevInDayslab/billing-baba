import 'package:billing_baba/core/network/api_error_parser.dart';
import 'package:billing_baba/features/inventory/application/inventory_error_mapper.dart';
import 'package:billing_baba/features/licensing/domain/license_required_exception.dart';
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
  await showSubscriptionRequiredDialog(
    context,
    ref: ref,
    closeHostRouteOnNavigate: closeHostRouteOnNavigate,
  );
  return true;
}

bool isSubscriptionRequiredMessage(String? message) {
  if (message == null || message.trim().isEmpty) return false;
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
      error.message == LicenseRequiredException.defaultMessage) {
    return true;
  }
  return false;
}
