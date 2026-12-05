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
import 'package:billing_baba/features/utilities/presentation/desktop/widgets/import_ui_kit.dart';
import 'package:billing_baba/shared/widgets/desktop_app_toast.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// What can be ticked in the checklist, in the order it is imported.
enum _Part {
  parties(
    'Parties',
    'Customers and suppliers, with balances',
    Icons.people_alt_outlined,
  ),
  items('Items', 'With prices, tax and stock', Icons.inventory_2_outlined),
  sale('Sales invoices', 'With what was paid on each', Icons.receipt_long),
  purchase(
    'Purchase bills',
    'With what was paid on each',
    Icons.shopping_bag_outlined,
  ),
  saleReturn('Sale returns', 'Credit notes', Icons.assignment_return_outlined),
  purchaseReturn(
    'Purchase returns',
    'Debit notes',
    Icons.keyboard_return_rounded,
  ),
  payments(
    'Payments in and out',
    'Settled against bills, oldest first',
    Icons.payments_outlined,
  );

  const _Part(this.label, this.detail, this.icon);

  final String label;
  final String detail;
  final IconData icon;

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
    final source = widget.source;
    final readAll = source.readAll;
    final files = readAll != null ? picked : [picked.first];
    final name = files.length == 1
        ? files.first.name
        : '${files.length} files (${files.map((f) => f.name).join(', ')})';
    setState(() {
      _busy = true;
      _status = 'Reading $name...';
      _progress = null;
    });
    try {
      final backup = readAll != null
          ? await readAll([for (final f in files) await f.readAsBytes()])
          : await source.read(await files.first.readAsBytes());
      if (!mounted) return;
      setState(() {
        _backup = backup;
        _fileName = name;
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
          padding: const EdgeInsets.all(AppSpacing.xxxl),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 920),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ImportSourceHeader(
                  source: widget.source,
                  onBack: _busy ? null : widget.onBack,
                ),
                const SizedBox(height: AppSpacing.xxl),
                ImportStepper(
                  current: summary != null
                      ? 2
                      : backup == null
                      ? 0
                      : 1,
                ),
                const SizedBox(height: AppSpacing.xxl),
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
    final total = selected.fold<int>(0, (s, p) => s + countOf(p));
    return ImportPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(AppSpacing.lg),
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(color: importCardBorder),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.description_outlined,
                  color: AppColors.primary,
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        company,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        fileName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                TextButton.icon(
                  onPressed: busy ? null : onChooseAnother,
                  icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                  label: const Text('Change'),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xxl),
          const Text(
            'Choose what to bring across',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 2),
          const Text(
            'Everything found is ticked. Bills need their parties and items, '
            'so those stay with them.',
            style: TextStyle(color: AppColors.textSecondary),
          ),
          const SizedBox(height: AppSpacing.lg),
          if (parts.isEmpty)
            Text('Nothing to import in this ${source.fileNoun}.')
          else
            LayoutBuilder(
              builder: (context, box) {
                final wide = box.maxWidth >= 600;
                final width = wide
                    ? (box.maxWidth - AppSpacing.md) / 2
                    : box.maxWidth;
                return Wrap(
                  spacing: AppSpacing.md,
                  runSpacing: AppSpacing.md,
                  children: [
                    for (final part in parts)
                      SizedBox(
                        width: width,
                        child: _PartTile(
                          part: part,
                          count: countOf(part),
                          selected: selected.contains(part),
                          onTap: busy
                              ? null
                              : () => onToggle(
                                  part,
                                  on: !selected.contains(part),
                                ),
                        ),
                      ),
                  ],
                );
              },
            ),
          if (selected.any((p) => p.isHistory)) ...[
            const SizedBox(height: AppSpacing.lg),
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(AppRadius.sm),
              ),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    size: 18,
                    color: AppColors.primary,
                  ),
                  SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      'Balances and stock will match what you have today: '
                      'opening figures are set to the day before your first '
                      'bill.',
                      style: TextStyle(height: 1.4),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (backup.skippedItems.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            ImportSkippedList(skipped: backup.skippedItems),
          ],
          const SizedBox(height: AppSpacing.xl),
          const Divider(height: 1, color: importCardBorder),
          const SizedBox(height: AppSpacing.xl),
          Row(
            children: [
              Expanded(
                child: Text(
                  selected.isEmpty
                      ? 'Tick at least one thing to import'
                      : '$total records ready to import',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
              ImportPrimaryButton(
                label: 'Import now',
                icon: Icons.download_rounded,
                onPressed: busy ? null : onImport,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PartTile extends StatelessWidget {
  const _PartTile({
    required this.part,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  final _Part part;
  final int count;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppRadius.md);
    return Material(
      color: selected
          ? AppColors.primary.withValues(alpha: 0.04)
          : AppColors.surface,
      borderRadius: radius,
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            borderRadius: radius,
            border: Border.all(
              color: selected ? AppColors.primary : importCardBorder,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: selected
                      ? AppColors.primary.withValues(alpha: 0.1)
                      : AppColors.iconBackground,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  part.icon,
                  size: 20,
                  color: selected ? AppColors.primary : AppColors.textSecondary,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            part.label,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        ImportChip(
                          label: '$count',
                          color: selected
                              ? AppColors.primary
                              : AppColors.textSecondary,
                          background: selected
                              ? AppColors.primary.withValues(alpha: 0.1)
                              : AppColors.chipBackground,
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      part.detail,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: selected ? AppColors.primary : AppColors.surface,
                  border: Border.all(
                    color: selected ? AppColors.primary : AppColors.chipBorder,
                    width: 1.5,
                  ),
                ),
                child: selected
                    ? const Icon(
                        Icons.check_rounded,
                        size: 14,
                        color: Colors.white,
                      )
                    : null,
              ),
            ],
          ),
        ),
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
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: ok ? AppColors.successSoft : AppColors.warningSoft,
                ),
                child: Icon(
                  ok ? Icons.check_rounded : Icons.priority_high_rounded,
                  color: ok ? AppColors.success : AppColors.warning,
                ),
              ),
              const SizedBox(width: AppSpacing.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      ok ? 'You are all set' : 'Imported, with a few problems',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      ok
                          ? 'Your data is in this company and syncing.'
                          : 'Most of it came across. Check the notes below.',
                      style: const TextStyle(color: AppColors.textSecondary),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xl),
          Wrap(
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.md,
            children: [
              for (final (label, count) in summary.lines)
                Container(
                  width: 150,
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: AppColors.background,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    border: Border.all(color: importCardBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$count',
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      Text(
                        label,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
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
          Align(
            alignment: Alignment.centerRight,
            child: ImportPrimaryButton(
              label: 'Done',
              icon: Icons.check_rounded,
              onPressed: onDone,
            ),
          ),
        ],
      ),
    );
  }
}
