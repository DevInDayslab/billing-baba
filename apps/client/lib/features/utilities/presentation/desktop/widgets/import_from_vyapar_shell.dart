import 'package:billing_baba/core/network/offline_ui_messages.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/utilities/data/busy_backup_reader.dart';
import 'package:billing_baba/features/utilities/data/tally_reader.dart';
import 'package:billing_baba/features/utilities/data/vyapar_backup_reader.dart';
import 'package:billing_baba/features/utilities/presentation/desktop/widgets/import_from_business_shell.dart'
    show ImportStatusSetter;
import 'package:billing_baba/features/utilities/presentation/desktop/widgets/import_ui_kit.dart';
import 'package:billing_baba/shared/widgets/desktop_app_toast.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

/// Where an import reads from, and how to tell the user to get the file.
class ImportBackupSource {
  const ImportBackupSource({
    required this.name,
    required this.fileNoun,
    required this.steps,
    required this.read,
    required this.logoAsset,
    required this.accent,
    required this.tagline,
    required this.brings,
    this.logoZoom = 1,
    this.readAll,
  });

  /// How far to enlarge the logo, for logos with a wide white margin.
  final double logoZoom;

  /// The other app's logo, square, shown on its tile and header.
  final String logoAsset;

  /// The other app's brand colour, used sparingly as a tint.
  final Color accent;

  /// One line on what the user gives us, for example `Your Vyapar backup`.
  final String tagline;

  /// What comes across, as short chips.
  final List<String> brings;

  /// The other app's name, for example `Vyapar`.
  final String name;

  /// What the user picks, for example `backup` or `ledger list`.
  final String fileNoun;
  final List<String> steps;
  final Future<VyaparBackup> Function(Uint8List bytes) read;

  /// Set when the app exports in several files that belong together (Tally:
  /// a ledger list and voucher exports); the picker then takes many.
  final Future<VyaparBackup> Function(List<Uint8List> files)? readAll;

  bool get allowsManyFiles => readAll != null;

  static const vyapar = ImportBackupSource(
    name: 'Vyapar',
    fileNoun: 'backup',
    steps: [
      'Open Vyapar on your computer.',
      'Go to Backup & Restore and choose "Backup to computer".',
      'Choose that backup file here.',
    ],
    read: VyaparBackupReader.read,
    logoAsset: 'assets/images/vyapaar-logo-512.png',
    accent: Color(0xFFED1A3B),
    tagline: 'One backup file from Vyapar on your computer.',
    brings: ['Parties', 'Items', 'Sales', 'Purchases', 'Returns', 'Payments'],
  );

  static const tally = ImportBackupSource(
    name: 'Tally',
    fileNoun: 'exports',
    steps: [
      'In TallyPrime, export the list of ledgers to Excel: Display More '
          'Reports › List of Accounts › Export (Alt+E).',
      'Export your vouchers to Excel the same way (Day Book or each '
          'register: Sales, Purchase, Receipt, Payment, notes).',
      'Choose all those .xlsx files here together.',
    ],
    read: TallyReader.read,
    readAll: TallyReader.readAll,
    logoAsset: 'assets/images/tally-logo-512.png',
    logoZoom: 1.7,
    accent: Color(0xFFD7262E),
    tagline: 'Your ledger list and voucher exports from TallyPrime.',
    brings: ['Parties', 'Items', 'Sales', 'Purchases', 'Returns', 'Payments'],
  );

  static const busy = ImportBackupSource(
    name: 'BUSY',
    fileNoun: 'backup',
    steps: [
      'Open the company in BUSY.',
      'Go to Company › Backup Data and save the backup to this computer.',
      'Choose that backup file (.zip) here.',
    ],
    read: BusyBackupReader.read,
    logoAsset: 'assets/images/busy-logo-512.png',
    logoZoom: 1.35,
    accent: Color(0xFF1E7BF2),
    tagline: 'The backup BUSY saves for your company.',
    brings: ['Parties', 'Items', 'Sales', 'Purchases', 'Payments'],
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
      padding: const EdgeInsets.all(AppSpacing.xxl + 4),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: importCardBorder),
        boxShadow: importCardShadow,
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
    final noun = '${source.name} ${source.fileNoun}';
    return ImportPanel(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 5,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Get your file from ${source.name}',
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),
                for (var i = 0; i < steps.length; i++)
                  _StepLine(
                    number: i + 1,
                    text: steps[i],
                    last: i == steps.length - 1,
                  ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.xxl),
          Expanded(
            flex: 4,
            child: _DropZone(
              source: source,
              busy: busy,
              label: 'Choose $noun',
              onChoose: onChoose,
            ),
          ),
        ],
      ),
    );
  }
}

class _StepLine extends StatelessWidget {
  const _StepLine({
    required this.number,
    required this.text,
    required this.last,
  });

  final int number;
  final String text;
  final bool last;

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Column(
            children: [
              Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.primary.withValues(alpha: 0.1),
                ),
                child: Text(
                  '$number',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
                ),
              ),
              if (!last)
                Expanded(
                  child: Container(
                    width: 2,
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    color: AppColors.primary.withValues(alpha: 0.12),
                  ),
                ),
            ],
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(top: 4, bottom: last ? 0 : 20),
              child: Text(
                text,
                style: const TextStyle(
                  height: 1.45,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DropZone extends StatelessWidget {
  const _DropZone({
    required this.source,
    required this.busy,
    required this.label,
    required this.onChoose,
  });

  final ImportBackupSource source;
  final bool busy;
  final String label;
  final VoidCallback onChoose;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.primary.withValues(alpha: 0.03),
      borderRadius: BorderRadius.circular(AppRadius.button),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.button),
        onTap: busy ? null : onChoose,
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.xl,
            vertical: AppSpacing.xxxl,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.button),
            border: Border.all(
              color: AppColors.primary.withValues(alpha: 0.25),
              width: 1.5,
            ),
          ),
          child: Column(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.primary.withValues(alpha: 0.1),
                ),
                child: busy
                    ? const Padding(
                        padding: EdgeInsets.all(16),
                        child: CircularProgressIndicator(strokeWidth: 2.5),
                      )
                    : const Icon(
                        Icons.upload_file_rounded,
                        color: AppColors.primary,
                        size: 26,
                      ),
              ),
              const SizedBox(height: AppSpacing.lg),
              ImportPrimaryButton(
                label: label,
                icon: Icons.folder_open_rounded,
                onPressed: busy ? null : onChoose,
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                source.allowsManyFiles
                    ? 'Select several files at once'
                    : 'Any ${source.name} ${source.fileNoun} file',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.lock_outline_rounded,
                    size: 13,
                    color: AppColors.textSecondary,
                  ),
                  SizedBox(width: 4),
                  Text(
                    'Read on this computer',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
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
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        disabledBackgroundColor: AppColors.chipBackground,
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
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
      padding: const EdgeInsets.all(AppSpacing.xl),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: importCardBorder),
        boxShadow: importCardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Text(
                  text,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              if (percent != null)
                Text(
                  '$percent%',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 8,
              backgroundColor: AppColors.primary.withValues(alpha: 0.08),
            ),
          ),
        ],
      ),
    );
  }
}
