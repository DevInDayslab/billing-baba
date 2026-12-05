import 'package:billing_baba/core/network/offline_ui_messages.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/inventory/application/inventory_items_provider.dart';
import 'package:billing_baba/features/inventory/application/inventory_units_provider.dart';
import 'package:billing_baba/features/parties/application/parties_providers.dart';
import 'package:billing_baba/features/parties/application/party_groups_provider.dart';
import 'package:billing_baba/features/parties/application/party_service.dart';
import 'package:billing_baba/features/utilities/application/import_from_vyapar_mapper.dart';
import 'package:billing_baba/features/utilities/application/import_items_commit.dart';
import 'package:billing_baba/features/utilities/application/import_parties_commit.dart';
import 'package:billing_baba/features/utilities/application/import_vyapar_history.dart';
import 'package:billing_baba/features/utilities/application/vyapar_history_mapper.dart';
import 'package:billing_baba/features/utilities/data/vyapar_backup_reader.dart';
import 'package:billing_baba/features/utilities/data/vyapar_history.dart';
import 'package:billing_baba/features/utilities/models/import_item_preview_row.dart';
import 'package:billing_baba/features/utilities/models/import_party_preview_row.dart';
import 'package:billing_baba/features/utilities/presentation/desktop/widgets/import_from_vyapar_shell.dart';
import 'package:billing_baba/shared/widgets/desktop_app_toast.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// What can be ticked in the checklist, in the order it is imported.
enum _Part {
  parties('Parties', 'customers and suppliers, with balances'),
  items('Items', 'with prices, tax and stock'),
  sale('Sales invoices', 'with what was paid on each'),
  purchase('Purchase bills', 'with what was paid on each'),
  saleReturn('Sale returns', ''),
  purchaseReturn('Purchase returns', ''),
  payments('Payments in and out', 'settled against bills, oldest first');

  const _Part(this.label, this.detail);

  final String label;
  final String detail;

  VyaparDocumentKind? get kind => switch (this) {
    sale => VyaparDocumentKind.sale,
    purchase => VyaparDocumentKind.purchase,
    saleReturn => VyaparDocumentKind.saleReturn,
    purchaseReturn => VyaparDocumentKind.purchaseReturn,
    _ => null,
  };

  bool get isHistory => this != parties && this != items;
}

/// One import for everything in another app's file: pick the file once,
/// tick what to bring, import it all in order with one progress bar.
class ImportBusinessDataContent extends ConsumerStatefulWidget {
  const ImportBusinessDataContent({
    required this.source,
    required this.onBack,
    super.key,
  });

  final ImportBackupSource source;
  final VoidCallback onBack;

  @override
  ConsumerState<ImportBusinessDataContent> createState() =>
      _ImportBusinessDataContentState();
}

class _ImportBusinessDataContentState
    extends ConsumerState<ImportBusinessDataContent> {
  VyaparBackup? _backup;
  String _fileName = '';
  final Set<_Part> _selected = {};
  bool _busy = false;
  String? _status;
  double? _progress;
  _Summary? _summary;

  int _countOf(_Part part, VyaparBackup b) => switch (part) {
    _Part.parties => b.parties.length,
    _Part.items => b.items.length,
    _Part.payments => b.payments.length,
    _ => b.documents.where((d) => d.kind == part.kind).length,
  };

  Future<void> _pickFile() async {
    final picked = await FilePicker.pickFiles();
    if (!mounted || picked.isEmpty) return;
    final file = picked.first;
    setState(() {
      _busy = true;
      _status = 'Reading ${file.name}...';
      _progress = null;
    });
    try {
      final backup = await widget.source.read(await file.readAsBytes());
      if (!mounted) return;
      setState(() {
        _backup = backup;
        _fileName = file.name;
        _summary = null;
        _selected
          ..clear()
          ..addAll(_Part.values.where((p) => _countOf(p, backup) > 0));
      });
    } on VyaparBackupException catch (error) {
      _toast(error.message);
    } on Object catch (error) {
      _toast(
        'Could not read this file. ${OfflineUiMessages.messageFor(error)}',
      );
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _status = null;
        });
      }
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    DesktopAppToast.show(
      context: context,
      message: message,
    );
  }

  void _toggle(_Part part, {required bool on}) {
    setState(() {
      if (on) {
        _selected.add(part);
        // Bills need the parties and items they name.
        if (part.isHistory) _selected.addAll({_Part.parties, _Part.items});
      } else {
        _selected.remove(part);
        if (part == _Part.parties || part == _Part.items) {
          _selected.removeWhere((p) => p.isHistory);
        }
      }
    });
  }

  Future<void> _import() async {
    final original = _backup;
    if (original == null) return;
    final withHistory = _selected.any((p) => p.isHistory);
    final pickedDocuments = [
      for (final d in original.documents)
        if (_selected.any((p) => p.kind == d.kind)) d,
    ];
    final pickedPayments = _selected.contains(_Part.payments)
        ? original.payments
        : const <VyaparPayment>[];

    setState(() {
      _busy = true;
      _summary = null;
      _status = 'Checking what is already in this company...';
      _progress = null;
    });
    final summary = _Summary();
    try {
      final existingParties = await ref.read(allPartiesListProvider.future);
      final group =
          ref
              .read(partyGroupsProvider)
              .map((g) => g.name)
              .where((n) => n.toLowerCase() == 'general')
              .firstOrNull ??
          '';
      final businessState = ref
          .read(businessProfileProvider)
          .asData
          ?.value
          .state;
      await ref.read(inventoryItemsProvider.future);
      final existingItems = ref.read(inventoryItemListProvider);
      await ref.read(inventoryUnitsProvider.notifier).refresh(searchQuery: '');
      final units = await ref.read(inventoryUnitsProvider.future);

      List<ImportPartyPreviewRow> partyRows(VyaparBackup b, DateTime asOf) =>
          buildVyaparPartyImportRows(
            backup: b,
            existingParties: existingParties,
            includeBalances: true,
            asOf: asOf,
            businessState: businessState,
            partyGroup: group,
          ).map((r) => r.copyWith(isSelected: true)).toList();
      List<ImportItemPreviewRow> itemRows(VyaparBackup b, DateTime asOf) =>
          buildVyaparItemImportRows(
            backup: b,
            existingItems: existingItems,
            units: units,
            includeStock: true,
            asOf: asOf,
          ).map((r) => r.copyWith(isSelected: true)).toList();

      // Decide which bills can come across before saving anything, so the
      // openings only take back what will really be imported.
      var backup = original;
      var asOf = original.savedAt ?? DateTime.now();
      var plan = const HistoryPlan(documents: [], payments: [], skipped: []);
      if (withHistory) {
        final everything = VyaparHistoryMapper.withHistory(
          original.withHistory(pickedDocuments, pickedPayments),
        );
        plan = VyaparHistoryMapper.plan(
          documents: pickedDocuments,
          payments: pickedPayments,
          newParties: {
            for (final r in partyRows(everything, asOf))
              if (r.canImport) r.partyName,
          },
          newItems: {
            for (final r in itemRows(everything, asOf))
              if (r.canImport) r.itemName,
          },
        );
        backup = VyaparHistoryMapper.withHistory(
          original.withHistory(plan.documents, plan.payments),
        );
        asOf = VyaparHistoryMapper.openingDate(backup) ?? asOf;
        summary.notImported
          ..addAll(original.skippedHistory)
          ..addAll(plan.skipped);
      }

      if (_selected.contains(_Part.parties)) {
        _set('Adding parties...', 0);
        final rows = partyRows(backup, asOf);
        final result = await commitImportPartyRows(
          ref.read(partyListProvider.notifier),
          rows,
          onProgress: (done, total) =>
              _set('Adding parties...', done / total * 0.2),
        );
        summary
          ..add('Parties', result?.successCount ?? 0, result?.errors)
          ..skipped += rows.where((r) => !r.canImport).length;
      }

      if (_selected.contains(_Part.items)) {
        _set('Adding items...', 0.2);
        final rows = itemRows(backup, asOf);
        final result = await commitImportItemRows(
          ref.read(inventoryItemsProvider.notifier),
          rows,
          onProgress: (done, total) =>
              _set('Adding items...', 0.2 + done / total * 0.2),
        );
        summary
          ..add('Items', result?.successCount ?? 0, result?.errors)
          ..skipped += rows.where((r) => !r.canImport).length;
      }

      if (withHistory) {
        _set('Adding bills and payments...', 0.4);
        final result = await importVyaparHistory(
          ref,
          documents: plan.documents,
          payments: plan.payments,
          onProgress: (done, total) =>
              _set('Adding bills and payments...', 0.4 + done / total * 0.6),
        );
        for (final kind in VyaparDocumentKind.values) {
          if (pickedDocuments.any((d) => d.kind == kind)) {
            summary.add(kind.label, result.documentCounts[kind] ?? 0, null);
          }
        }
        if (pickedPayments.isNotEmpty) {
          summary.add('Payments', result.paymentCount, null);
        }
        summary.errors.addAll(result.errors);
        summary.balanceGaps.addAll(result.balanceGaps);
        summary.totalDifferences.addAll([
          for (final d in plan.documents)
            if ((VyaparHistoryMapper.appTotal(d) - d.total).abs() >= 1)
              '${d.kind.singular} ${d.number} (${d.partyName}): '
                      '${_money(VyaparHistoryMapper.appTotal(d))} here, '
                      '${_money(d.total)} in Vyapar'
                  .trim(),
        ]);
      }
    } on Object catch (error) {
      summary.errors.add(
        error is PartyException
            ? error.message
            : OfflineUiMessages.messageFor(error),
      );
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _status = null;
          _summary = summary;
        });
      }
    }
  }

  static String _money(double v) => '₹${v.toStringAsFixed(2)}';

  void _set(String status, double progress) {
    if (!mounted) return;
    setState(() {
      _status = status;
      _progress = progress.clamp(0, 1);
    });
  }

  @override
  Widget build(BuildContext context) {
    final backup = _backup;
    final summary = _summary;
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
                    Text(
                      'Import From ${widget.source.name}',
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.lg),
                if (_status != null) ...[
                  ImportProgressCard(text: _status!, progress: _progress),
                  const SizedBox(height: AppSpacing.lg),
                ],
                if (summary != null)
                  _SummaryCard(summary: summary, onDone: widget.onBack)
                else if (backup == null)
                  ImportChooseFileCard(
                    source: widget.source,
                    busy: _busy,
                    onChoose: _pickFile,
                  )
                else
                  _ChecklistCard(
                    source: widget.source,
                    backup: backup,
                    fileName: _fileName,
                    countOf: (p) => _countOf(p, backup),
                    selected: _selected,
                    busy: _busy,
                    onToggle: _toggle,
                    onImport: _selected.isEmpty ? null : _import,
                    onChooseAnother: _pickFile,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ChecklistCard extends StatelessWidget {
  const _ChecklistCard({
    required this.source,
    required this.backup,
    required this.fileName,
    required this.countOf,
    required this.selected,
    required this.busy,
    required this.onToggle,
    required this.onImport,
    required this.onChooseAnother,
  });

  final ImportBackupSource source;
  final VyaparBackup backup;
  final String fileName;
  final int Function(_Part) countOf;
  final Set<_Part> selected;
  final bool busy;
  final void Function(_Part, {required bool on}) onToggle;
  final VoidCallback? onImport;
  final VoidCallback onChooseAnother;

  @override
  Widget build(BuildContext context) {
    final parts = _Part.values.where((p) => countOf(p) > 0).toList();
    final company = backup.companyName.isEmpty
        ? '${source.name} ${source.fileNoun}'
        : backup.companyName;
    return ImportPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            company,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            fileName,
            style: const TextStyle(color: AppColors.textSecondary),
          ),
          const SizedBox(height: AppSpacing.lg),
          const Text(
            'Choose what to bring across',
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: AppSpacing.sm),
          if (parts.isEmpty)
            Text('Nothing to import in this ${source.fileNoun}.')
          else
            for (final part in parts)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                dense: true,
                value: selected.contains(part),
                onChanged: busy
                    ? null
                    : (on) => onToggle(part, on: on ?? false),
                title: Text(
                  '${part.label}  ·  ${countOf(part)}',
                  style: const TextStyle(fontSize: 14),
                ),
                subtitle: part.detail.isEmpty ? null : Text(part.detail),
              ),
          if (selected.any((p) => p.isHistory)) ...[
            const SizedBox(height: AppSpacing.sm),
            const Text(
              'Balances and stock will match what you have today: '
              'opening figures are set to the day before your first bill.',
              style: TextStyle(color: AppColors.textSecondary),
            ),
          ],
          if (backup.skippedItems.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            ImportSkippedList(skipped: backup.skippedItems),
          ],
          const SizedBox(height: AppSpacing.xl),
          Row(
            children: [
              ImportPrimaryButton(
                label: 'Import',
                icon: Icons.download_rounded,
                onPressed: busy ? null : onImport,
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

class _Summary {
  final List<(String, int)> lines = [];
  final List<String> errors = [];
  int skipped = 0;

  /// Bills and payments left out on purpose, with why.
  final List<VyaparSkipped> notImported = [];

  /// Per party, how far the balance is off because a bill or payment
  /// failed to save.
  final Map<String, double> balanceGaps = {};

  /// Bills whose total here differs from Vyapar (charges, round-off).
  final List<String> totalDifferences = [];

  void add(String label, int count, List<String>? errs) {
    lines.add((label, count));
    if (errs != null) errors.addAll(errs);
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.summary, required this.onDone});

  final _Summary summary;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final ok = summary.errors.isEmpty && summary.balanceGaps.isEmpty;
    return ImportPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                ok ? Icons.check_circle_rounded : Icons.error_outline_rounded,
                color: ok ? AppColors.success : AppColors.warning,
              ),
              const SizedBox(width: AppSpacing.sm),
              Text(
                ok ? 'Import finished' : 'Import finished with problems',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          for (final (label, count) in summary.lines)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Text('$label: $count added'),
            ),
          if (summary.skipped > 0)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: Text(
                '${summary.skipped} parties or items were left out: already '
                'in this company, or with details the app cannot take.',
                style: const TextStyle(color: AppColors.textSecondary),
              ),
            ),
          if (summary.balanceGaps.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            const Text(
              'Check these balances. A bill or payment below did not save, '
              'so add this by hand to match Vyapar:',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            for (final e in summary.balanceGaps.entries)
              Text(
                '${e.key}: ₹${e.value.abs().toStringAsFixed(2)} more '
                '${e.value > 0 ? 'to receive' : 'to pay'}',
              ),
          ],
          if (summary.totalDifferences.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            const Text(
              'Totals that differ from Vyapar (extra charges or round-off '
              'are not carried; balances still match):',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            for (final line in summary.totalDifferences)
              Text(
                line,
                style: const TextStyle(color: AppColors.textSecondary),
              ),
          ],
          if (summary.notImported.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            ImportSkippedList(skipped: summary.notImported),
          ],
          if (!ok) ...[
            const SizedBox(height: AppSpacing.md),
            Text(
              '${summary.errors.length} not imported:',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            for (final e in summary.errors)
              Text(e, style: const TextStyle(color: AppColors.textSecondary)),
          ],
          const SizedBox(height: AppSpacing.xl),
          ImportPrimaryButton(
            label: 'Done',
            icon: Icons.check_rounded,
            onPressed: onDone,
          ),
        ],
      ),
    );
  }
}
