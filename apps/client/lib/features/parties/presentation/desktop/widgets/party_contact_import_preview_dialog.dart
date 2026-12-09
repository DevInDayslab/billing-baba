import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/parties/application/device_contact_import_service.dart';
import 'package:billing_baba/features/parties/application/party_service.dart';
import 'package:billing_baba/features/parties/presentation/desktop/widgets/add_party_dialog.dart';
import 'package:billing_baba/features/utilities/application/import_parties_commit.dart';
import 'package:billing_baba/features/utilities/models/import_item_preview_row.dart';
import 'package:billing_baba/features/utilities/models/import_party_preview_row.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

Future<void> showPartyContactImportPreviewDialog(
  BuildContext context,
  WidgetRef ref, {
  required List<ImportPartyPreviewRow> initialRows,
}) async {
  if (!context.mounted) return;

  await showDialog<void>(
    context: context,
    builder: (dialogContext) => _PartyContactImportPreviewDialog(
      initialRows: initialRows,
    ),
  );
}

class _PartyContactImportPreviewDialog extends ConsumerStatefulWidget {
  const _PartyContactImportPreviewDialog({
    required this.initialRows,
  });

  final List<ImportPartyPreviewRow> initialRows;

  @override
  ConsumerState<_PartyContactImportPreviewDialog> createState() =>
      _PartyContactImportPreviewDialogState();
}

class _PartyContactImportPreviewDialogState
    extends ConsumerState<_PartyContactImportPreviewDialog> {
  late List<ImportPartyPreviewRow> _rows;
  var _importing = false;

  @override
  void initState() {
    super.initState();
    _rows = List<ImportPartyPreviewRow>.from(widget.initialRows);
  }

  int get _selectedValidCount => _rows.where((row) => row.canImport).length;

  Future<void> _import() async {
    if (_importing || _selectedValidCount == 0) return;
    setState(() => _importing = true);
    try {
      final result = await commitImportPartyRows(
        ref.read(partyListProvider.notifier),
        _rows,
      );
      if (!mounted) return;
      if (result != null) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Saved ${result.successCount} parties'
              '${result.failedCount > 0 ? ', ${result.failedCount} failed' : ''}.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  Future<void> _editRow(int index) async {
    final row = _rows[index];
    final result = row.importResult;
    if (result == null || row.status != ImportRowStatus.valid) return;

    final prefill = DeviceContactPrefill(
      displayName: result.partyName,
      phones: result.phone.isNotEmpty ? [result.phone] : const [],
      email: result.email.isEmpty ? null : result.email,
      address: result.billingAddress.isEmpty ? null : result.billingAddress,
    );

    final saved = await showAddPartyDialogWithContactPrefill(
      context,
      prefill: prefill,
    );
    if (!mounted || saved == null) return;

    setState(() {
      _rows[index] = row.copyWith(
        isSelected: false,
        status: ImportRowStatus.duplicate,
        issueMessage: 'Added as party',
      );
    });
  }

  static final _ctrlStyle = TextButton.styleFrom(
    foregroundColor: AppColors.primary,
    disabledForegroundColor: AppColors.navInactive,
    textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
  );

  String _query = '';
  _Filter _filter = _Filter.fresh;

  bool _selectable(ImportPartyPreviewRow r) =>
      r.status == ImportRowStatus.valid;

  int _countFor(_Filter f) =>
      _rows.where((r) => f.matches(r.status)).length;

  int get _selectableCount => _rows.where(_selectable).length;

  void _setAll({required bool selected}) {
    setState(() {
      _rows = [
        for (final r in _rows)
          _selectable(r) ? r.copyWith(isSelected: selected) : r,
      ];
    });
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final visible = <int>[
      for (var i = 0; i < _rows.length; i++)
        if (_filter.matches(_rows[i].status) &&
            (q.isEmpty ||
                _rows[i].partyName.toLowerCase().contains(q) ||
                _rows[i].mobile.contains(q)))
          i,
    ];
    final allSelected =
        _selectableCount > 0 && _selectedValidCount == _selectableCount;

    return Dialog(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 12,
      shadowColor: Colors.black26,
      insetPadding: const EdgeInsets.all(32),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600, maxHeight: 680),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header
            Container(
              padding: const EdgeInsets.fromLTRB(24, 20, 12, 16),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFFF5F1FF), Colors.white],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.contacts_rounded,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Import contacts',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${_rows.length} contacts found in your Google '
                          'account. Choose who to add as parties.',
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed:
                        _importing ? null : () => Navigator.of(context).pop(),
                    icon: const Icon(
                      Icons.close_rounded,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            // Search + select controls
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 4, 24, 8),
              child: Column(
                children: [
                  TextField(
                    onChanged: (v) => setState(() => _query = v),
                    decoration: InputDecoration(
                      hintText: 'Search by name or number',
                      prefixIcon: const Icon(Icons.search_rounded, size: 20),
                      isDense: true,
                      filled: true,
                      fillColor: AppColors.background,
                      contentPadding: const EdgeInsets.symmetric(vertical: 12),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      for (final f in _Filter.values) ...[
                        ChoiceChip(
                          label: Text('${f.label} (${_countFor(f)})'),
                          labelStyle: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: _filter == f
                                ? Colors.white
                                : AppColors.textPrimary,
                          ),
                          backgroundColor: Colors.white,
                          selectedColor: AppColors.primary,
                          side: BorderSide(
                            color: _filter == f
                                ? AppColors.primary
                                : AppColors.chipBorder,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                          ),
                          selected: _filter == f,
                          onSelected: (_) => setState(() => _filter = f),
                          showCheckmark: false,
                        ),
                        const SizedBox(width: 8),
                      ],
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.tabActiveTint,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          '$_selectedValidCount of $_selectableCount selected',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                      const Spacer(),
                      TextButton.icon(
                        onPressed: _importing || allSelected
                            ? null
                            : () => _setAll(selected: true),
                        style: _ctrlStyle,
                        icon: const Icon(Icons.done_all_rounded, size: 18),
                        label: const Text('Select all'),
                      ),
                      TextButton.icon(
                        onPressed: _importing || _selectedValidCount == 0
                            ? null
                            : () => _setAll(selected: false),
                        style: _ctrlStyle,
                        icon: const Icon(Icons.deselect_rounded, size: 18),
                        label: const Text('Deselect all'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: AppColors.divider),
            // List
            Flexible(
              child: visible.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(48),
                      child: Center(
                        child: Text(
                          _filter == _Filter.duplicates
                              ? 'No duplicates found.'
                              : 'No matching contacts.',
                        ),
                      ),
                    )
                  : ListView.separated(
                      shrinkWrap: true,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      itemCount: visible.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 2),
                      itemBuilder: (context, n) =>
                          _buildRow(visible[n]),
                    ),
            ),
            // Footer
            Container(
              padding: const EdgeInsets.fromLTRB(24, 14, 24, 16),
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: AppColors.divider)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed:
                        _importing ? null : () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 22,
                        vertical: 14,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: _importing || _selectedValidCount == 0
                        ? null
                        : _import,
                    icon: _importing
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.person_add_alt_1_rounded, size: 18),
                    label: Text('Add $_selectedValidCount parties'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRow(int index) {
    final row = _rows[index];
    final canSelect = _selectable(row);
    final selected = row.isSelected && canSelect;
    final initial =
        row.partyName.trim().isEmpty ? '?' : row.partyName.trim()[0];
    final isError = row.status == ImportRowStatus.error;

    return Material(
      color: selected ? AppColors.tabActiveTint : Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: canSelect
            ? () => setState(() {
                  _rows[index] = row.copyWith(isSelected: !selected);
                })
            : null,
        child: Opacity(
          opacity: canSelect ? 1 : 0.55,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Checkbox(
                  value: selected,
                  onChanged: canSelect
                      ? (v) => setState(() {
                            _rows[index] =
                                row.copyWith(isSelected: v ?? false);
                          })
                      : null,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(5),
                  ),
                ),
                CircleAvatar(
                  radius: 18,
                  backgroundColor: AppColors.primary.withValues(alpha: 0.12),
                  child: Text(
                    initial.toUpperCase(),
                    style: const TextStyle(
                      color: AppColors.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        row.partyName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        row.issueMessage ?? row.mobile,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: isError
                              ? AppColors.error
                              : AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                if (row.status == ImportRowStatus.duplicate)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.warningSoft,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Text(
                      'Duplicate',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppColors.warning,
                      ),
                    ),
                  ),
                if (canSelect) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.chipBackground,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      row.typeLabel,
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Edit',
                    visualDensity: VisualDensity.compact,
                    onPressed: _importing ? null : () => _editRow(index),
                    icon: const Icon(
                      Icons.edit_outlined,
                      size: 18,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

enum _Filter {
  fresh('New'),
  duplicates('Duplicates'),
  issues('Issues');

  const _Filter(this.label);
  final String label;

  bool matches(ImportRowStatus status) => switch (this) {
        _Filter.fresh => status == ImportRowStatus.valid,
        _Filter.duplicates => status == ImportRowStatus.duplicate,
        _Filter.issues => status == ImportRowStatus.error,
      };
}
