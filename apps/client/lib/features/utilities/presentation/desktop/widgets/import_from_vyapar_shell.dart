import 'package:billing_baba/core/network/offline_ui_messages.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_styles.dart';
import 'package:billing_baba/features/utilities/data/tally_ledger_reader.dart';
import 'package:billing_baba/features/utilities/data/vyapar_backup_reader.dart';
import 'package:billing_baba/features/utilities/presentation/desktop/widgets/import_from_business_shell.dart'
    show ImportStatusSetter;
import 'package:billing_baba/shared/widgets/desktop_app_toast.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

const _cardBorder = Color(0xFFE0E0E0);

/// Where an import reads from, and how to tell the user to get the file.
class ImportBackupSource {
  const ImportBackupSource({
    required this.name,
    required this.fileNoun,
    required this.steps,
    required this.read,
  });

  /// The other app's name, for example `Vyapar`.
  final String name;

  /// What the user picks, for example `backup` or `ledger list`.
  final String fileNoun;
  final List<String> steps;
  final Future<VyaparBackup> Function(Uint8List bytes) read;

  static const vyapar = ImportBackupSource(
    name: 'Vyapar',
    fileNoun: 'backup',
    steps: [
      'Open Vyapar on your computer.',
      'Go to Backup & Restore and choose "Backup to computer".',
      'Choose that backup file here.',
    ],
    read: VyaparBackupReader.read,
  );

  static const tally = ImportBackupSource(
    name: 'Tally',
    fileNoun: 'ledger list',
    steps: [
      'Open TallyPrime and go to Display More Reports › List of Accounts.',
      'Press Export (Alt+E), choose Excel (Spreadsheet) and export.',
      'Choose that .xlsx file here.',
    ],
    read: TallyLedgerReader.read,
  );
}

typedef VyaparImportRunner =
    Future<void> Function(
      BuildContext context,
      VyaparBackup backup,
      ImportStatusSetter setStatus,
    );

/// Desktop flow shared by parties and items: pick a Vyapar backup, see what
/// it holds, then choose what to import.
class ImportFromVyaparShell extends StatefulWidget {
  const ImportFromVyaparShell({
    required this.title,
    required this.noun,
    required this.countOf,
    required this.skippedOf,
    required this.onBack,
    required this.run,
    this.errorMessage,
    this.source = ImportBackupSource.vyapar,
    super.key,
  });

  final ImportBackupSource source;
  final String title;

  /// Plural noun for what this flow imports, for example `parties`.
  final String noun;
  final int Function(VyaparBackup backup) countOf;
  final List<VyaparSkipped> Function(VyaparBackup backup) skippedOf;
  final VoidCallback onBack;
  final VyaparImportRunner run;
  final String? Function(Object error)? errorMessage;

  @override
  State<ImportFromVyaparShell> createState() => _ImportFromVyaparShellState();
}

class _ImportFromVyaparShellState extends State<ImportFromVyaparShell> {
  VyaparBackup? _backup;
  String? _fileName;
  bool _busy = false;
  String? _statusText;
  double? _progress;

  void _setStatus(String? status, {double? progress}) {
    if (!mounted) return;
    setState(() {
      _statusText = status;
      _progress = progress;
    });
  }

  Future<void> _pickBackup() async {
    // Vyapar names its backups `*.vyb` or `*.vyp.zip`, extensions vary by
    // version, so any file is accepted and checked when read.
    final picked = await FilePicker.pickFiles();
    if (!mounted || picked.isEmpty) return;
    final file = picked.first;

    setState(() => _busy = true);
    _setStatus('Reading ${file.name}...');
    try {
      final backup = await widget.source.read(await file.readAsBytes());
      if (!mounted) return;
      setState(() {
        _backup = backup;
        _fileName = file.name;
      });
    } on VyaparBackupException catch (error) {
      _toast(error.message, DesktopToastVariant.error);
    } on Object catch (error) {
      _toast(
        'Could not read this file. ${OfflineUiMessages.messageFor(error)}',
        DesktopToastVariant.error,
      );
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        _setStatus(null);
      }
    }
  }

  Future<void> _import() async {
    final backup = _backup;
    if (backup == null) return;
    setState(() => _busy = true);
    try {
      await widget.run(context, backup, _setStatus);
    } on Object catch (error) {
      _toast(
        widget.errorMessage?.call(error) ?? OfflineUiMessages.messageFor(error),
        DesktopToastVariant.error,
      );
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        _setStatus(null);
      }
    }
  }

  void _toast(String message, DesktopToastVariant variant) {
    if (!mounted) return;
    DesktopAppToast.show(context: context, message: message, variant: variant);
  }

  @override
  Widget build(BuildContext context) {
    final backup = _backup;
    return ColoredBox(
      color: AppColors.background,
      child: Align(
        alignment: Alignment.topCenter,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 780),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    IconButton(
                      tooltip: 'Back',
                      onPressed: _busy ? null : widget.onBack,
                      icon: const Icon(Icons.arrow_back),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Flexible(
                      child: Text(
                        widget.title,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.lg),
                if (_statusText != null) ...[
                  ImportProgressCard(text: _statusText!, progress: _progress),
                  const SizedBox(height: AppSpacing.lg),
                ],
                if (backup == null)
                  ImportChooseFileCard(
                    source: widget.source,
                    busy: _busy,
                    onChoose: _pickBackup,
                  )
                else
                  _BackupSummaryCard(
                    source: widget.source,
                    backup: backup,
                    fileName: _fileName ?? '',
                    noun: widget.noun,
                    count: widget.countOf(backup),
                    skipped: widget.skippedOf(backup),
                    busy: _busy,
                    onImport: _import,
                    onChooseAnother: _pickBackup,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class ImportPanel extends StatelessWidget {
  const ImportPanel({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.xl),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadius.lgBorder,
        border: Border.all(color: _cardBorder),
      ),
      child: child,
    );
  }
}

class ImportChooseFileCard extends StatelessWidget {
  const ImportChooseFileCard({
    required this.source,
    required this.busy,
    required this.onChoose,
    super.key,
  });

  final ImportBackupSource source;
  final bool busy;
  final VoidCallback onChoose;

  @override
  Widget build(BuildContext context) {
    final steps = source.steps;
    return ImportPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Bring your data across from ${source.name}',
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Your ${source.name} ${source.fileNoun} is read on this computer. '
            'Nothing is added until you choose what to import.',
            style: const TextStyle(
              color: AppColors.textSecondary,
              height: 1.4,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          for (var i = 0; i < steps.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 11,
                    backgroundColor: inventoryPrimaryOrange.withValues(
                      alpha: 0.12,
                    ),
                    child: Text(
                      '${i + 1}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: inventoryPrimaryOrange,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        steps[i],
                        style: const TextStyle(color: AppColors.textPrimary),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: AppSpacing.lg),
          Align(
            alignment: Alignment.centerLeft,
            child: ImportPrimaryButton(
              label: 'Choose ${source.name} ${source.fileNoun}',
              icon: Icons.upload_file_outlined,
              onPressed: busy ? null : onChoose,
            ),
          ),
        ],
      ),
    );
  }
}

class _BackupSummaryCard extends StatelessWidget {
  const _BackupSummaryCard({
    required this.source,
    required this.backup,
    required this.fileName,
    required this.noun,
    required this.count,
    required this.skipped,
    required this.busy,
    required this.onImport,
    required this.onChooseAnother,
  });

  final ImportBackupSource source;
  final VyaparBackup backup;
  final String fileName;
  final String noun;
  final int count;
  final List<VyaparSkipped> skipped;
  final bool busy;
  final VoidCallback onImport;
  final VoidCallback onChooseAnother;

  @override
  Widget build(BuildContext context) {
    final company = backup.companyName.isEmpty
        ? '${source.name} ${source.fileNoun}'
        : backup.companyName;
    return ImportPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.check_circle_rounded,
                color: AppColors.success,
                size: 22,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  company,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Padding(
            padding: const EdgeInsets.only(left: 30),
            child: Text(
              fileName,
              style: const TextStyle(color: AppColors.textSecondary),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(
            count == 0
                ? 'No $noun in this ${source.fileNoun}.'
                : '$count $noun found.',
            style: const TextStyle(
              fontSize: 15,
              color: AppColors.textPrimary,
            ),
          ),
          if (backup.savedAt case final savedAt?) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Balances and stock are as of '
              '${DateFormat('d MMM yyyy, h:mm a').format(savedAt)}, '
              'when this backup was taken.',
              style: const TextStyle(color: AppColors.textSecondary),
            ),
          ],
          if (skipped.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            ImportSkippedList(skipped: skipped),
          ],
          const SizedBox(height: AppSpacing.xl),
          Row(
            children: [
              ImportPrimaryButton(
                label: 'Choose $noun to import',
                icon: Icons.checklist_rounded,
                onPressed: busy || count == 0 ? null : onImport,
              ),
              const SizedBox(width: AppSpacing.md),
              TextButton(
                onPressed: busy ? null : onChooseAnother,
                child: Text('Use another ${source.fileNoun}'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class ImportSkippedList extends StatelessWidget {
  const ImportSkippedList({required this.skipped, super.key});

  final List<VyaparSkipped> skipped;

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: EdgeInsets.zero,
        childrenPadding: const EdgeInsets.only(bottom: AppSpacing.sm),
        title: Text(
          '${skipped.length} not imported',
          style: const TextStyle(
            fontSize: 14,
            color: AppColors.textSecondary,
          ),
        ),
        children: [
          for (final entry in skipped)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      entry.name,
                      style: const TextStyle(color: AppColors.textPrimary),
                    ),
                  ),
                  Text(
                    entry.reason,
                    style: const TextStyle(color: AppColors.textSecondary),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class ImportPrimaryButton extends StatelessWidget {
  const ImportPrimaryButton({
    required this.label,
    required this.icon,
    required this.onPressed,
    super.key,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return FilledButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, size: 18),
      label: Text(
        label,
        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      ),
      style: FilledButton.styleFrom(
        backgroundColor: inventoryPrimaryOrange,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
        ),
      ),
    );
  }
}

class ImportProgressCard extends StatelessWidget {
  const ImportProgressCard({
    required this.text,
    required this.progress,
    super.key,
  });

  final String text;
  final double? progress;

  @override
  Widget build(BuildContext context) {
    final percent = progress == null ? null : (progress! * 100).round();
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadius.mdBorder,
        border: Border.all(color: _cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            percent == null ? text : '$text $percent%',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: AppSpacing.sm),
          LinearProgressIndicator(value: progress),
        ],
      ),
    );
  }
}
