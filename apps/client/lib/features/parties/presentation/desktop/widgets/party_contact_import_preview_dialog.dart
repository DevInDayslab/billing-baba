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

  int get _selectedValidCount =>
      _rows.where((row) => row.canImport).length;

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

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Review imported contacts'),
      content: SizedBox(
        width: 520,
        height: 420,
        child: _rows.isEmpty
            ? const Center(child: Text('No contacts to import.'))
            : ListView.builder(
                itemCount: _rows.length,
                itemBuilder: (context, index) {
                  final row = _rows[index];
                  final canSelect = row.status == ImportRowStatus.valid;
                  return CheckboxListTile(
                    value: row.isSelected && canSelect,
                    onChanged: canSelect
                        ? (selected) {
                            setState(() {
                              _rows[index] = row.copyWith(
                                isSelected: selected ?? false,
                              );
                            });
                          }
                        : null,
                    title: Text(row.partyName),
                    subtitle: Text(
                      row.issueMessage ??
                          '${row.mobile} · ${row.typeLabel}',
                      style: TextStyle(
                        color: row.status == ImportRowStatus.error
                            ? AppColors.error
                            : AppColors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                    secondary: canSelect
                        ? TextButton(
                            onPressed: _importing
                                ? null
                                : () => _editRow(index),
                            child: const Text('Edit'),
                          )
                        : null,
                  );
                },
              ),
      ),
      actions: [
        TextButton(
          onPressed: _importing ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _importing || _selectedValidCount == 0 ? null : _import,
          child: _importing
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text('Save $_selectedValidCount'),
        ),
      ],
    );
  }
}
