import 'dart:io';

import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/backup/application/auto_backup_service.dart';
import 'package:billing_baba/features/backup/application/backup_folder_settings.dart';
import 'package:billing_baba/features/backup/application/backup_service.dart';
import 'package:billing_baba/features/backup/data/backup_folder_writer.dart';
import 'package:billing_baba/features/settings/application/general_settings_provider.dart';
import 'package:billing_baba/features/backup/data/backup_importer.dart';
import 'package:billing_baba/features/backup/presentation/mobile/mobile_backup_export_sheet.dart';
import 'package:billing_baba/shared/utils/platform_file_output.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';

class BackupRestorePage extends ConsumerStatefulWidget {
  const BackupRestorePage({this.embedded = false, super.key});

  final bool embedded;

  @override
  ConsumerState<BackupRestorePage> createState() => _BackupRestorePageState();
}

class _BackupRestorePageState extends ConsumerState<BackupRestorePage> {
  bool _busy = false;
  String? _statusMessage;

  Future<void> _exportBackup() async {
    setState(() {
      _busy = true;
      _statusMessage = null;
    });
    try {
      final service = await ref.read(backupServiceProvider.future);
      final result = await service.exportBackup();
      if (PlatformFileOutput.isMobile) {
        if (!mounted) return;
        setState(() => _busy = false);

        final action = await showMobileBackupExportSheet(context: context);
        if (!mounted || action == null) {
          setState(() => _statusMessage = 'Export cancelled');
          return;
        }

        setState(() => _busy = true);
        switch (action) {
          case MobileBackupExportAction.saveToDevice:
            final path = await PlatformFileOutput.saveToDevice(
              filename: result.suggestedFilename,
              bytes: result.bytes,
              extension: 'biba',
            );
            if (!mounted) return;
            setState(() {
              _statusMessage = path == null
                  ? 'Export cancelled'
                  : 'Backup saved to $path';
            });
            if (path != null) {
              await ref
                  .read(generalSettingsProvider.notifier)
                  .recordLocalBackupNow();
            }
          case MobileBackupExportAction.share:
            await PlatformFileOutput.shareFromTemp(
              filename: result.suggestedFilename,
              bytes: result.bytes,
              mimeType: 'application/zip',
              extension: 'biba',
            );
            if (!mounted) return;
            setState(() => _statusMessage = 'Backup ready to share');
            await ref
                .read(generalSettingsProvider.notifier)
                .recordLocalBackupNow();
        }
        return;
      }
      final path = await PlatformFileOutput.saveViaDialog(
        filename: result.suggestedFilename,
        bytes: result.bytes,
        extension: 'biba',
      );
      if (!mounted) return;
      setState(() {
        _statusMessage = path == null
            ? 'Export cancelled'
            : 'Backup saved to $path';
      });
      if (path != null) {
        await ref.read(generalSettingsProvider.notifier).recordLocalBackupNow();
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _statusMessage = 'Export failed: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restoreBackup() async {
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['biba'],
    );
    if (picked.isEmpty) return;
    if (!mounted) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Restore this backup?'),
        content: Text(
          'Restoring "${picked.single.name}" replaces the data on this device '
          'with the data in the backup. Anything entered after the backup was '
          'made and not yet synced will be lost.\n\n'
          'Create a backup first if you are not sure.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Restore'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    final bytes = await picked.single.readAsBytes();
    if (bytes.isEmpty) {
      setState(() => _statusMessage = 'Could not read backup file');
      return;
    }

    setState(() {
      _busy = true;
      _statusMessage = null;
    });

    try {
      final service = await ref.read(backupServiceProvider.future);
      await service.stageRestore(bytes);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _statusMessage =
            'Backup ready. Restart Billing Baba to finish restoring.';
      });
      await _showRestartToFinish();
    } on BackupRestoreException catch (error) {
      if (!mounted) return;
      setState(() => _statusMessage = 'Restore failed: $error');
    } catch (error) {
      if (!mounted) return;
      setState(() => _statusMessage = 'Restore failed: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _showRestartToFinish() async {
    final isDesktop = !PlatformFileOutput.isMobile;
    final quit = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('Restart to finish restoring'),
        content: Text(
          isDesktop
              ? 'The backup is ready. Billing Baba will put it in place the '
                    'next time it starts. Changes made before restarting will '
                    'be replaced.'
              : 'The backup is ready. Close Billing Baba fully and open it '
                    'again to finish. Changes made before then will be '
                    'replaced.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Later'),
          ),
          if (isDesktop)
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Quit now'),
            ),
        ],
      ),
    );
    if (quit ?? false) exit(0);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final body = Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Local backup (.biba)',
            style: theme.textTheme.titleLarge,
          ),
          const Gap(8),
          Text(
            PlatformFileOutput.isMobile
                ? 'Create a local backup (.biba) or restore from a backup file. '
                      'When exporting, choose to save on this device or share.'
                : 'Create a backup file on this computer, or restore from a '
                      '.biba file. Choose the save location when you create a backup.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          const Gap(24),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              FilledButton.icon(
                onPressed: _busy ? null : _exportBackup,
                icon: const Icon(Icons.upload_file_outlined),
                label: const Text('Create Backup'),
              ),
              OutlinedButton.icon(
                onPressed: _busy ? null : _restoreBackup,
                icon: const Icon(Icons.download_outlined),
                label: const Text('Restore Backup'),
              ),
            ],
          ),
          if (backupFolderSupported) ...[
            const Gap(32),
            const Divider(height: 1),
            const Gap(24),
            const _AutomaticBackupSection(),
          ],
          if (_busy) ...[
            const Gap(24),
            const LinearProgressIndicator(),
          ],
          if (_statusMessage != null) ...[
            const Gap(16),
            Text(_statusMessage!),
          ],
        ],
      ),
    );

    if (widget.embedded) {
      return ColoredBox(
        color: AppColors.surface,
        child: body,
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Backup & Restore')),
      body: body,
    );
  }
}

/// Desktop: daily automatic backups to a folder the user chooses.
class _AutomaticBackupSection extends ConsumerStatefulWidget {
  const _AutomaticBackupSection();

  @override
  ConsumerState<_AutomaticBackupSection> createState() =>
      _AutomaticBackupSectionState();
}

class _AutomaticBackupSectionState
    extends ConsumerState<_AutomaticBackupSection> {
  bool _running = false;
  String? _message;

  Future<void> _chooseFolder() async {
    final current = ref.read(backupFolderSettingsProvider).value?.folderPath;
    final path = await FilePicker.getDirectoryPath(
      dialogTitle: 'Choose a folder for automatic backups',
      initialDirectory: current,
      lockParentWindow: true,
    );
    if (path == null) return;
    try {
      await ref.read(backupFolderSettingsProvider.notifier).setFolder(path);
      if (mounted) setState(() => _message = null);
    } on Object catch (error) {
      if (mounted) {
        setState(() => _message = 'Could not use that folder: $error');
      }
    }
  }

  Future<void> _backupNow() async {
    setState(() {
      _running = true;
      _message = null;
    });
    try {
      await ref.read(autoBackupServiceProvider).backupNow();
      final status = await ref.refresh(autoBackupStatusProvider.future);
      if (mounted) {
        setState(() => _message = status.lastError ?? 'Backup saved');
      }
    } on Object catch (error) {
      if (mounted) setState(() => _message = 'Backup failed: $error');
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final secondary = theme.textTheme.bodyMedium?.copyWith(
      color: AppColors.textSecondary,
    );
    final enabled =
        ref.watch(generalSettingsProvider).value?.autoBackupEnabled ?? false;
    final folder = ref.watch(backupFolderSettingsProvider).value;
    final status = ref.watch(autoBackupStatusProvider).value;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('Automatic backups', style: theme.textTheme.titleMedium),
          subtitle: Text(
            'Once a day, and after many changes, while the app is open.',
            style: secondary,
          ),
          value: enabled,
          onChanged: (value) => ref
              .read(generalSettingsProvider.notifier)
              .patch((s) => s.copyWith(autoBackupEnabled: value)),
        ),
        const Gap(12),
        Text('Save backups to', style: theme.textTheme.labelLarge),
        const Gap(6),
        Row(
          children: [
            const Icon(Icons.folder_outlined, size: 20),
            const Gap(8),
            Expanded(
              child: Text(
                folder?.folderPath ?? "App's backup folder (default)",
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const Gap(12),
            OutlinedButton(
              onPressed: _chooseFolder,
              child: const Text('Choose folder'),
            ),
            if (folder?.hasCustomFolder ?? false) ...[
              const Gap(8),
              TextButton(
                onPressed: () => ref
                    .read(backupFolderSettingsProvider.notifier)
                    .clearFolder(),
                child: const Text('Use default'),
              ),
            ],
          ],
        ),
        const Gap(16),
        Row(
          children: [
            Text('Keep the last', style: theme.textTheme.labelLarge),
            const Gap(12),
            DropdownButton<int>(
              value: folder?.keepCount ?? kDefaultBackupKeepCount,
              items: [
                for (final n in kBackupKeepCountOptions)
                  DropdownMenuItem(value: n, child: Text('$n backups')),
              ],
              onChanged: (folder?.hasCustomFolder ?? false)
                  ? (n) {
                      if (n == null) return;
                      ref
                          .read(backupFolderSettingsProvider.notifier)
                          .setKeepCount(n);
                    }
                  : null,
            ),
          ],
        ),
        if (!(folder?.hasCustomFolder ?? false))
          Text(
            'The app folder always keeps the last '
            '$kDefaultBackupKeepCount backups.',
            style: secondary,
          ),
        const Gap(16),
        Row(
          children: [
            FilledButton.tonalIcon(
              onPressed: _running ? null : _backupNow,
              icon: const Icon(Icons.backup_outlined),
              label: const Text('Back up now'),
            ),
            const Gap(16),
            Expanded(
              child: Text(
                _message ?? status?.caption() ?? '',
                style: secondary,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
