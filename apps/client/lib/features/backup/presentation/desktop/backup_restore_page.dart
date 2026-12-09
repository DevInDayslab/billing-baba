import 'dart:io';
import 'dart:typed_data';

import 'package:billing_baba/core/theme/app_colors.dart';
import 'package:billing_baba/core/theme/app_radius.dart';
import 'package:billing_baba/core/theme/app_spacing.dart';
import 'package:billing_baba/core/theme/app_typography.dart';
import 'package:billing_baba/features/backup/application/auto_backup_service.dart';
import 'package:billing_baba/features/backup/application/backup_folder_settings.dart';
import 'package:billing_baba/features/backup/application/backup_service.dart';
import 'package:billing_baba/features/backup/data/backup_folder_writer.dart';
import 'package:billing_baba/features/backup/data/backup_importer.dart';
import 'package:billing_baba/features/backup/models/backup_manifest.dart';
import 'package:billing_baba/features/backup/presentation/mobile/mobile_backup_export_sheet.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/settings/application/general_settings_provider.dart';
import 'package:billing_baba/shared/utils/platform_file_output.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;

/// Backups older than this are flagged so the owner notices.
const _staleAfter = Duration(days: 2);

class BackupRestorePage extends ConsumerStatefulWidget {
  const BackupRestorePage({this.embedded = false, super.key});

  final bool embedded;

  @override
  ConsumerState<BackupRestorePage> createState() => _BackupRestorePageState();
}

class _BackupRestorePageState extends ConsumerState<BackupRestorePage> {
  bool _backingUp = false;
  bool _working = false;

  void _toast(String message, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          width: 420,
          backgroundColor: error ? AppColors.danger : AppColors.textPrimary,
          content: Text(message),
        ),
      );
  }

  Future<void> _backUpNow() async {
    setState(() => _backingUp = true);
    try {
      await ref.read(autoBackupServiceProvider).backupNow();
      final status = await ref.refresh(autoBackupStatusProvider.future);
      final error = status.lastError;
      if (error != null && error.isNotEmpty) {
        _toast(error, error: true);
      } else {
        _toast('Backed up');
      }
    } on Object catch (error) {
      _toast('Backup failed: $error', error: true);
    } finally {
      if (mounted) setState(() => _backingUp = false);
    }
  }

  Future<void> _saveCopy() async {
    setState(() => _working = true);
    try {
      final service = await ref.read(backupServiceProvider.future);
      final result = await service.exportBackup();
      String? savedTo;
      if (PlatformFileOutput.isMobile) {
        if (!mounted) return;
        setState(() => _working = false);
        final action = await showMobileBackupExportSheet(context: context);
        if (!mounted || action == null) return;
        setState(() => _working = true);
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
      if (savedTo == null) return;
      await ref.read(generalSettingsProvider.notifier).recordLocalBackupNow();
      _toast(
        savedTo == 'share' ? 'Backup ready to share' : 'Saved to $savedTo',
      );
    } on Object catch (error) {
      _toast('Could not save the backup: $error', error: true);
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _restore() async {
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['biba'],
    );
    if (picked.isEmpty || !mounted) return;
    final file = picked.single;

    setState(() => _working = true);
    final Uint8List bytes;
    final BillingBabaBackupManifest manifest;
    final BackupService service;
    try {
      bytes = await file.readAsBytes();
      service = await ref.read(backupServiceProvider.future);
      manifest = service.inspect(bytes);
    } on BackupRestoreException catch (error) {
      _toast('This file can’t be restored: $error', error: true);
      return;
    } on Object {
      _toast('This file isn’t a Billing Baba backup', error: true);
      return;
    } finally {
      if (mounted) setState(() => _working = false);
    }
    if (!mounted) return;

    final business = ref.read(currentBusinessProvider);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => _RestoreConfirmDialog(
        fileName: file.name,
        manifest: manifest,
        sameCompany: business?.id == manifest.businessId,
        currentCompanyName: business?.name,
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _working = true);
    try {
      await service.stageRestore(bytes);
    } on Object catch (error) {
      _toast('Restore could not start: $error', error: true);
      return;
    } finally {
      if (mounted) setState(() => _working = false);
    }
    if (!mounted) return;

    final quit = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) =>
          _RestartToFinishDialog(isDesktop: !PlatformFileOutput.isMobile),
    );
    if (quit ?? false) exit(0);
  }

  @override
  Widget build(BuildContext context) {
    final body = Align(
      alignment: Alignment.topLeft,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xxl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _StatusBanner(busy: _backingUp, onBackUpNow: _backUpNow),
              if (backupFolderSupported) ...[
                const SizedBox(height: AppSpacing.xxxl),
                const _SectionTitle(
                  title: 'Automatic backups',
                  subtitle:
                      'Runs once a day, and after many changes, while '
                      'Billing Baba is open.',
                ),
                const SizedBox(height: AppSpacing.md),
                const _AutomaticSettingsPanel(),
              ],
              const SizedBox(height: AppSpacing.xxxl),
              const _SectionTitle(
                title: 'Backup files',
                subtitle:
                    'Keep a copy somewhere safe, like a pen drive, or bring '
                    'data back from one.',
              ),
              const SizedBox(height: AppSpacing.md),
              _FileActions(
                enabled: !_working && !_backingUp,
                onSave: _saveCopy,
                onRestore: _restore,
              ),
              if (_working) ...[
                const SizedBox(height: AppSpacing.lg),
                ClipRRect(
                  borderRadius: AppRadius.smBorder,
                  child: const LinearProgressIndicator(minHeight: 3),
                ),
              ],
            ],
          ),
        ),
      ),
    );

    if (widget.embedded) {
      return ColoredBox(color: AppColors.background, child: body);
    }
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Backup & Restore')),
      body: body,
    );
  }
}

/// How well protected the data is right now, with the one action that fixes
/// it.
class _StatusBanner extends ConsumerWidget {
  const _StatusBanner({required this.busy, required this.onBackUpNow});

  final bool busy;
  final VoidCallback onBackUpNow;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(autoBackupStatusProvider).value;
    final autoOn =
        ref.watch(generalSettingsProvider).value?.autoBackupEnabled ?? false;
    final folder = ref.watch(backupFolderSettingsProvider).value;

    final last = status?.lastSuccess;
    final error = status?.lastError?.trim();
    final hasError = error != null && error.isNotEmpty;
    final fresh =
        last != null && DateTime.now().difference(last.toLocal()) < _staleAfter;

    final (Color tint, Color ink, IconData icon) = hasError
        ? (AppColors.dangerSoft, AppColors.danger, Icons.error_outline_rounded)
        : fresh
        ? (
            AppColors.successSoft,
            AppColors.success,
            Icons.verified_user_rounded,
          )
        : (AppColors.warningSoft, AppColors.warning, Icons.shield_outlined);

    final headline = hasError
        ? 'Last backup needs attention'
        : last == null
        ? 'No backup yet'
        : 'Backed up ${_relative(last)}';

    final String detail;
    if (hasError) {
      detail = error;
    } else if (!autoOn) {
      detail = last == null
          ? 'Back up now, or turn on automatic backups below.'
          : 'Automatic backups are off.';
    } else {
      final where = (folder?.hasCustomFolder ?? false)
          ? p.basename(folder!.folderPath!)
          : 'the app’s backup folder';
      detail = 'Automatic backups are on, saved to $where.';
    }

    return Container(
      padding: const EdgeInsets.all(AppSpacing.xl),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadius.cardBorder,
        border: Border.all(color: ink.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: tint,
              borderRadius: AppRadius.mdBorder,
            ),
            child: Icon(icon, color: ink, size: 30),
          ),
          const SizedBox(width: AppSpacing.lg),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  headline,
                  style: AppTypography.inter(
                    fontSize: AppTypography.titleSize,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  detail,
                  style: AppTypography.inter(
                    fontSize: AppTypography.bodySize,
                    color: hasError ? ink : AppColors.textSecondary,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.lg),
          FilledButton.icon(
            onPressed: busy ? null : onBackUpNow,
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.xl,
                vertical: AppSpacing.lg,
              ),
              shape: RoundedRectangleBorder(borderRadius: AppRadius.mdBorder),
            ),
            icon: busy
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.cloud_done_outlined, size: 18),
            label: Text(busy ? 'Backing up' : 'Back up now'),
          ),
        ],
      ),
    );
  }

  static String _relative(DateTime at) {
    final diff = DateTime.now().difference(at.toLocal());
    if (diff.inMinutes < 1) return 'just now';
    if (diff.inMinutes < 60) {
      return '${diff.inMinutes} minute${diff.inMinutes == 1 ? '' : 's'} ago';
    }
    if (diff.inHours < 24) {
      return '${diff.inHours} hour${diff.inHours == 1 ? '' : 's'} ago';
    }
    if (diff.inDays == 1) return 'yesterday';
    if (diff.inDays < 7) return '${diff.inDays} days ago';
    return 'on ${DateFormat('d MMM yyyy').format(at.toLocal())}';
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: AppTypography.inter(
            fontSize: AppTypography.subtitleSize,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: AppSpacing.xxs),
        Text(
          subtitle,
          style: AppTypography.inter(
            fontSize: AppTypography.captionSize + 1,
            color: AppColors.textSecondary,
          ),
        ),
      ],
    );
  }
}

/// Desktop: the switch, where backups go, and how many to keep, as one list.
class _AutomaticSettingsPanel extends ConsumerWidget {
  const _AutomaticSettingsPanel();

  Future<void> _chooseFolder(BuildContext context, WidgetRef ref) async {
    final current = ref.read(backupFolderSettingsProvider).value?.folderPath;
    final path = await FilePicker.getDirectoryPath(
      dialogTitle: 'Choose where automatic backups are saved',
      initialDirectory: current,
      lockParentWindow: true,
    );
    if (path == null) return;
    try {
      await ref.read(backupFolderSettingsProvider.notifier).setFolder(path);
    } on Object catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not use that folder: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled =
        ref.watch(generalSettingsProvider).value?.autoBackupEnabled ?? false;
    final folder = ref.watch(backupFolderSettingsProvider).value;
    final custom = folder?.hasCustomFolder ?? false;
    final keep = folder?.keepCount ?? kDefaultBackupKeepCount;

    return _Panel(
      children: [
        _Row(
          icon: Icons.schedule_rounded,
          title: 'Back up automatically',
          subtitle: enabled ? 'On' : 'Off',
          trailing: Switch(
            value: enabled,
            onChanged: (value) => ref
                .read(generalSettingsProvider.notifier)
                .patch((s) => s.copyWith(autoBackupEnabled: value)),
          ),
        ),
        _Row(
          icon: Icons.folder_rounded,
          title: custom
              ? p.basename(folder!.folderPath!)
              : 'App’s backup folder',
          subtitle: custom
              ? folder!.folderPath!
              : 'Hidden inside Billing Baba’s data. Choose a folder you '
                    'can find, or a pen drive.',
          trailing: Wrap(
            spacing: AppSpacing.sm,
            children: [
              if (custom)
                TextButton(
                  onPressed: () => ref
                      .read(backupFolderSettingsProvider.notifier)
                      .clearFolder(),
                  child: const Text('Use app folder'),
                ),
              OutlinedButton(
                onPressed: () => _chooseFolder(context, ref),
                child: Text(custom ? 'Change' : 'Choose folder'),
              ),
            ],
          ),
        ),
        _Row(
          icon: Icons.layers_rounded,
          title: 'Backups to keep',
          subtitle: custom
              ? 'Older automatic backups in this folder are removed. Your '
                    'own files there are never touched.'
              : 'The app folder keeps the latest $kDefaultBackupKeepCount.',
          trailing: custom
              ? SegmentedButton<int>(
                  showSelectedIcon: false,
                  style: SegmentedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    selectedBackgroundColor: AppColors.tabActiveTint,
                    selectedForegroundColor: AppColors.primary,
                  ),
                  segments: [
                    for (final n in kBackupKeepCountOptions)
                      ButtonSegment(value: n, label: Text('$n')),
                  ],
                  selected: {keep},
                  onSelectionChanged: (s) => ref
                      .read(backupFolderSettingsProvider.notifier)
                      .setKeepCount(s.first),
                )
              : null,
        ),
      ],
    );
  }
}

class _FileActions extends StatelessWidget {
  const _FileActions({
    required this.enabled,
    required this.onSave,
    required this.onRestore,
  });

  final bool enabled;
  final VoidCallback onSave;
  final VoidCallback onRestore;

  @override
  Widget build(BuildContext context) {
    final save = _ActionTile(
      icon: Icons.download_rounded,
      title: 'Save a copy',
      subtitle: 'Choose where to save a backup file right now.',
      onTap: enabled ? onSave : null,
    );
    final restore = _ActionTile(
      icon: Icons.settings_backup_restore_rounded,
      title: 'Restore from a file',
      subtitle: 'Replace this device’s data with a backup file.',
      onTap: enabled ? onRestore : null,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 520) {
          return Column(
            children: [
              save,
              const SizedBox(height: AppSpacing.md),
              restore,
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: save),
            const SizedBox(width: AppSpacing.md),
            Expanded(child: restore),
          ],
        );
      },
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      borderRadius: AppRadius.mdBorder,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppRadius.mdBorder,
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            borderRadius: AppRadius.mdBorder,
            border: Border.all(color: AppColors.divider),
          ),
          child: Row(
            children: [
              Icon(icon, color: AppColors.primary, size: 24),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: AppTypography.inter(
                        fontSize: AppTypography.bodySize,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xxs),
                    Text(
                      subtitle,
                      style: AppTypography.inter(
                        fontSize: AppTypography.captionSize,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                color: AppColors.navInactive,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadius.mdBorder,
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0)
              const Divider(height: 1, indent: 60, color: AppColors.divider),
            children[i],
          ],
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.md + 2,
      ),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: AppColors.iconBackground,
              borderRadius: AppRadius.smBorder,
            ),
            child: Icon(icon, size: 18, color: AppColors.textSecondary),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.inter(
                    fontSize: AppTypography.bodySize,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: AppSpacing.xxs),
                Text(
                  subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.inter(
                    fontSize: AppTypography.captionSize,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: AppSpacing.lg),
            trailing!,
          ],
        ],
      ),
    );
  }
}

/// Shows what is in the file before anything is replaced: when it was made
/// and whether it is this company's.
class _RestoreConfirmDialog extends StatelessWidget {
  const _RestoreConfirmDialog({
    required this.fileName,
    required this.manifest,
    required this.sameCompany,
    required this.currentCompanyName,
  });

  final String fileName;
  final BillingBabaBackupManifest manifest;
  final bool sameCompany;
  final String? currentCompanyName;

  @override
  Widget build(BuildContext context) {
    final created = DateTime.tryParse(manifest.createdAt)?.toLocal();
    final createdLabel = created == null
        ? 'Unknown date'
        : DateFormat('d MMM yyyy, h:mm a').format(created);

    return _DialogShell(
      icon: Icons.settings_backup_restore_rounded,
      iconInk: AppColors.primary,
      iconTint: AppColors.tabActiveTint,
      title: 'Restore this backup?',
      body: [
        Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: AppColors.background,
            borderRadius: AppRadius.mdBorder,
            border: Border.all(color: AppColors.divider),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Fact(label: 'Backed up', value: createdLabel),
              const SizedBox(height: AppSpacing.sm),
              _Fact(
                label: 'Company',
                value: sameCompany
                    ? (currentCompanyName ?? 'This company')
                    : 'A different company',
                valueColor: sameCompany ? null : AppColors.warning,
              ),
              const SizedBox(height: AppSpacing.sm),
              _Fact(label: 'File', value: fileName),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        Text(
          'Everything on this device is replaced with this backup. Changes '
          'made after $createdLabel that haven’t synced will be lost.',
          style: AppTypography.inter(
            fontSize: AppTypography.bodySize,
            color: AppColors.textSecondary,
            height: 1.45,
          ),
        ),
      ],
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Restore backup'),
        ),
      ],
    );
  }
}

class _RestartToFinishDialog extends StatelessWidget {
  const _RestartToFinishDialog({required this.isDesktop});

  final bool isDesktop;

  @override
  Widget build(BuildContext context) {
    return _DialogShell(
      icon: Icons.check_circle_rounded,
      iconInk: AppColors.success,
      iconTint: AppColors.successSoft,
      title: 'Backup ready to restore',
      body: [
        Text(
          isDesktop
              ? 'Quit Billing Baba and open it again. The backup is put in '
                    'place as it starts.'
              : 'Close Billing Baba fully and open it again. The backup is '
                    'put in place as it starts.',
          style: AppTypography.inter(
            fontSize: AppTypography.bodySize,
            color: AppColors.textSecondary,
            height: 1.45,
          ),
        ),
      ],
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Later'),
        ),
        if (isDesktop)
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Quit Billing Baba'),
          ),
      ],
    );
  }
}

class _DialogShell extends StatelessWidget {
  const _DialogShell({
    required this.icon,
    required this.iconInk,
    required this.iconTint,
    required this.title,
    required this.body,
    required this.actions,
  });

  final IconData icon;
  final Color iconInk;
  final Color iconTint;
  final String title;
  final List<Widget> body;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(borderRadius: AppRadius.dialogBorder),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xxl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: iconTint,
                  borderRadius: AppRadius.mdBorder,
                ),
                child: Icon(icon, color: iconInk, size: 26),
              ),
              const SizedBox(height: AppSpacing.lg),
              Text(
                title,
                style: AppTypography.inter(
                  fontSize: AppTypography.titleSize,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              ...body,
              const SizedBox(height: AppSpacing.xxl),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  for (var i = 0; i < actions.length; i++) ...[
                    if (i > 0) const SizedBox(width: AppSpacing.sm),
                    actions[i],
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.label, required this.value, this.valueColor});

  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 88,
          child: Text(
            label,
            style: AppTypography.inter(
              fontSize: AppTypography.captionSize + 1,
              color: AppColors.textSecondary,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.inter(
              fontSize: AppTypography.captionSize + 1,
              fontWeight: FontWeight.w600,
              color: valueColor ?? AppColors.textPrimary,
            ),
          ),
        ),
      ],
    );
  }
}
