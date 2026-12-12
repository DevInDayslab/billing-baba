import 'package:billing_baba/features/backup/application/backup_service.dart';
import 'package:billing_baba/features/backup/presentation/mobile/mobile_backup_export_sheet.dart';
import 'package:billing_baba/features/settings/application/general_settings_provider.dart';
import 'package:billing_baba/shared/utils/platform_file_output.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Writes a `.biba` copy of the open company where the user chooses: a save
/// dialog on desktop, save or share on mobile.
///
/// Returns what to tell the user, or null if they cancelled. [onBusy] is true
/// while the app is working and false while it waits for the user's choice.
Future<String?> saveBackupCopy(
  BuildContext context,
  WidgetRef ref, {
  required ValueChanged<bool> onBusy,
}) async {
  onBusy(true);
  try {
    final service = await ref.read(backupServiceProvider.future);
    final result = await service.exportBackup();
    String? savedTo;
    if (PlatformFileOutput.isMobile) {
      if (!context.mounted) return null;
      onBusy(false);
      final action = await showMobileBackupExportSheet(context: context);
      if (!context.mounted || action == null) return null;
      onBusy(true);
      switch (action) {
        case MobileBackupExportAction.saveToDevice:
          savedTo = await PlatformFileOutput.saveToDevice(
            filename: result.suggestedFilename,
            bytes: result.bytes,
            extension: 'biba',
          );
        case MobileBackupExportAction.share:
          await PlatformFileOutput.shareFromTemp(
            filename: result.suggestedFilename,
            bytes: result.bytes,
            mimeType: 'application/zip',
            extension: 'biba',
          );
          savedTo = 'share';
      }
    } else {
      savedTo = await PlatformFileOutput.saveViaDialog(
        filename: result.suggestedFilename,
        bytes: result.bytes,
        extension: 'biba',
      );
    }
    if (savedTo == null) return null;
    await ref.read(generalSettingsProvider.notifier).recordLocalBackupNow();
    return savedTo == 'share' ? 'Backup ready to share' : 'Saved to $savedTo';
  } finally {
    onBusy(false);
  }
}
