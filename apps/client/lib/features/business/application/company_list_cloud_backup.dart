import 'dart:async';

import 'package:billing_baba/core/network/api_error_parser.dart';
import 'package:billing_baba/core/network/offline_ui_messages.dart';
import 'package:billing_baba/core/platform/app_platform.dart';
import 'package:billing_baba/features/app_lock/presentation/company_passcode_gate.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/business/application/company_list_backup_provider.dart';
import 'package:billing_baba/features/collaboration/application/company_directory_provider.dart';
import 'package:billing_baba/features/collaboration/application/company_session_service.dart';
import 'package:billing_baba/features/collaboration/application/company_session_service_provider.dart';
import 'package:billing_baba/features/collaboration/domain/models/company_list_entry.dart';
import 'package:billing_baba/shared/widgets/desktop_app_toast.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _backupTimeout = Duration(seconds: 120);

/// Backs [entry] up from the company list, behind that company's passcode.
Future<void> runCompanyCloudBackup({
  required WidgetRef ref,
  required BuildContext context,
  required CompanyListEntry entry,
}) async {
  if (ref.read(companyListBackupProvider.notifier).isSyncing(entry.id)) return;
  await runProtectedCompanyAction(
    context,
    businessId: entry.id,
    companyName: entry.name,
    action: () => _backUp(ref: ref, context: context, entry: entry),
  );
}

Future<void> _backUp({
  required WidgetRef ref,
  required BuildContext context,
  required CompanyListEntry entry,
}) async {
  final backupNotifier = ref.read(companyListBackupProvider.notifier);

  backupNotifier.setSyncing(entry.id);

  try {
    final sessionService = await ref.read(companySessionServiceProvider.future);
    final result = await sessionService
        .backupCompanyToCloud(entry)
        .timeout(
          _backupTimeout,
          onTimeout: () => throw const BusinessSelectionFailed(
            'Backup timed out. Check your connection and try again.',
          ),
        );

    if (!result.success) {
      backupNotifier.setFailed(entry.id);
      if (context.mounted) {
        _showBackupToast(
          context,
          message: result.message ?? 'Could not back up ${entry.name}',
          success: false,
        );
      }
      return;
    }

    final completedAt = result.completedAt.toLocal();
    backupNotifier.setSucceeded(entry.id, completedAt);
    ref.read(businessListProvider.notifier).markCloudBackupSynced(entry.id);
    ref.invalidate(companyDirectoryProvider);

    if (context.mounted) {
      _showBackupToast(
        context,
        message: 'Backup complete for ${entry.name}',
        success: true,
      );
    }
  } on CompanySessionOpenBlocked catch (error) {
    backupNotifier.clear(entry.id);
    if (context.mounted) {
      _showBackupToast(context, message: error.message, success: false);
    }
  } on BusinessSelectionFailed catch (error) {
    backupNotifier.setFailed(entry.id);
    if (context.mounted) {
      _showBackupToast(context, message: error.message, success: false);
    }
  } on Object catch (error) {
    backupNotifier.setFailed(entry.id);
    if (!context.mounted) return;
    final message = error is DioException
        ? ApiErrorParser.userFacingMessage(error)
        : OfflineUiMessages.messageFor(error);
    _showBackupToast(context, message: message, success: false);
  }
}

void _showBackupToast(
  BuildContext context, {
  required String message,
  required bool success,
}) {
  if (AppPlatform.current.isDesktop) {
    DesktopAppToast.show(
      context: context,
      message: message,
      variant: success
          ? DesktopToastVariant.success
          : DesktopToastVariant.error,
      duration: const Duration(seconds: 4),
    );
    return;
  }

  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(message),
      behavior: SnackBarBehavior.floating,
    ),
  );
}
