import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/export/application/adapters/party_export_adapter.dart';
import 'package:billing_baba/features/parties/models/party_model.dart';
import 'package:billing_baba/features/parties/presentation/desktop/widgets/party_export_picker.dart';
import 'package:flutter/material.dart';

const _cardBorder = Color(0xFFE0E0E0);
const _sectionGap = 20.0;

enum PartyExportFormat {
  excel('Excel (.xlsx)', 'Export to Excel'),
  csv('CSV', 'Export to CSV'),
  share('Share', 'Share');

  const PartyExportFormat(this.label, this.actionLabel);
  final String label;
  final String actionLabel;
}

typedef PartyExportChoice = ({
  Set<PartyExportField> fields,
  PartyExportFormat format,
  // Ids of the chosen parties; null when the dialog had no party picker.
  Set<String>? partyIds,
});

/// Asks which party fields to export in a fixed [format]. Returns null when
/// cancelled; the returned set is never empty.
Future<Set<PartyExportField>?> showPartyExportDialog(
  BuildContext context, {
  required String actionLabel,
  required int partyCount,
}) async {
  final choice = await _show(
    context,
    partyCount: partyCount,
    label: actionLabel,
  );
  return choice?.fields;
}

/// Like [showPartyExportDialog] but lets the user also pick the format.
Future<PartyExportChoice?> showPartyExportFormatDialog(
  BuildContext context, {
  required int partyCount,
  List<PartyModel>? parties,
}) => _show(context, partyCount: partyCount, parties: parties);

Future<PartyExportChoice?> _show(
  BuildContext context, {
  required int partyCount,
  String? label,
  List<PartyModel>? parties,
}) {
  return showDialog<PartyExportChoice>(
    context: context,
    builder: (context) => Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      child: _PartyExportDialog(
        actionLabel: label,
        partyCount: partyCount,
        parties: parties,
      ),
    ),
  );
}

class _PartyExportDialog extends StatefulWidget {
  const _PartyExportDialog({
    required this.actionLabel,
    required this.partyCount,
    this.parties,
  });

  /// When null the user picks the format in the dialog.
  final String? actionLabel;
  final int partyCount;

  /// When set, the user can narrow which parties are exported.
  final List<PartyModel>? parties;

  @override
  State<_PartyExportDialog> createState() => _PartyExportDialogState();
}

class _PartyExportDialogState extends State<_PartyExportDialog> {
  // Common fields are selected by default.
  late final Set<PartyExportField> _selected = PartyExportField.defaults;
  PartyExportFormat _format = PartyExportFormat.excel;
  late Set<String>? _partyIds = widget.parties == null
      ? null
      : {for (final p in widget.parties!) p.id};

  int get _partyCount => _partyIds?.length ?? widget.partyCount;

  Future<void> _pickParties() async {
    final result = await showPartyExportPicker(
      context,
      parties: widget.parties!,
      selected: _partyIds!,
    );
    if (result != null) setState(() => _partyIds = result);
  }

  String get _actionLabel => widget.actionLabel ?? _format.actionLabel;

  bool get _allSelected => _selected.length == PartyExportField.values.length;

  void _toggle(PartyExportField field, bool value) {
    setState(() {
      if (value) {
        _selected.add(field);
      } else {
        _selected.remove(field);
      }
    });
  }

  void _toggleAll() {
    setState(() {
      if (_allSelected) {
        _selected.clear();
      } else {
        _selected.addAll(PartyExportField.values);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final fields = PartyExportField.values;
    final canContinue = _selected.isNotEmpty;

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 780, maxHeight: 720),
      child: Material(
        color: AppColors.surface,
        borderRadius: AppRadius.lgBorder,
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(
                _sectionGap,
                AppSpacing.sm,
                AppSpacing.sm,
                AppSpacing.sm,
              ),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: _cardBorder)),
              ),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Select Export Fields',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close, size: 20),
                    color: AppColors.textSecondary,
                    tooltip: 'Close',
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                _sectionGap,
                AppSpacing.md,
                _sectionGap,
                AppSpacing.xs,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '$_partyCount '
                      '${_partyCount == 1 ? 'party' : 'parties'} '
                      'will be exported',
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                  if (widget.parties != null)
                    OutlinedButton.icon(
                      onPressed: _pickParties,
                      icon: const Icon(Icons.people_alt_outlined, size: 18),
                      label: Text(
                        'Choose parties ($_partyCount of '
                        '${widget.parties!.length})',
                      ),
                    ),
                  TextButton(
                    onPressed: _toggleAll,
                    child: Text(_allSelected ? 'Deselect all' : 'Select all'),
                  ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  _sectionGap,
                  AppSpacing.xs,
                  _sectionGap,
                  AppSpacing.md,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final section in PartyExportSection.values) ...[
                      Padding(
                        padding: const EdgeInsets.only(
                          top: AppSpacing.sm,
                          bottom: 2,
                        ),
                        child: Text(
                          section.label.toUpperCase(),
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.6,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                      _FieldWrap(
                        fields: [
                          for (final f in fields)
                            if (f.section == section) f,
                        ],
                        selected: _selected,
                        onChanged: _toggle,
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const Divider(height: 1, color: _cardBorder),
            if (widget.actionLabel == null)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  _sectionGap,
                  AppSpacing.md,
                  _sectionGap,
                  0,
                ),
                child: Wrap(
                  spacing: AppSpacing.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    const Text(
                      'Format:',
                      style: TextStyle(
                        fontSize: 13,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    for (final format in PartyExportFormat.values)
                      ChoiceChip(
                        label: Text(format.label),
                        selected: _format == format,
                        showCheckmark: false,
                        onSelected: (_) => setState(() => _format = format),
                        backgroundColor: Colors.white,
                        selectedColor: AppColors.error,
                        side: BorderSide(
                          color: _format == format
                              ? AppColors.error
                              : const Color(0xFF9E9E9E),
                        ),
                        labelStyle: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: _format == format
                              ? Colors.white
                              : AppColors.textPrimary,
                        ),
                      ),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.all(_sectionGap),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      canContinue
                          ? '${_selected.length} of ${fields.length} selected'
                          : 'Select at least one field to continue',
                      style: TextStyle(
                        fontSize: 13,
                        color: canContinue
                            ? AppColors.textSecondary
                            : AppColors.error,
                      ),
                    ),
                  ),
                  FilledButton(
                    onPressed: canContinue
                        ? () => Navigator.of(context).pop<PartyExportChoice>((
                            fields: Set<PartyExportField>.of(_selected),
                            format: _format,
                            partyIds: _partyIds,
                          ))
                        : null,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.error,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.lg,
                        vertical: AppSpacing.sm,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: AppRadius.mdBorder,
                      ),
                    ),
                    child: Text(
                      _actionLabel,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FieldWrap extends StatelessWidget {
  const _FieldWrap({
    required this.fields,
    required this.selected,
    required this.onChanged,
  });

  final List<PartyExportField> fields;
  final Set<PartyExportField> selected;
  final void Function(PartyExportField field, bool value) onChanged;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      children: [
        for (final field in fields)
          SizedBox(
            width: 226,
            child: _FieldCheckbox(
              label: field.label,
              value: selected.contains(field),
              onChanged: (value) => onChanged(field, value),
            ),
          ),
      ],
    );
  }
}

class _FieldCheckbox extends StatelessWidget {
  const _FieldCheckbox({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => onChanged(!value),
      borderRadius: AppRadius.smBorder,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            SizedBox(
              width: 20,
              height: 20,
              child: Checkbox(
                value: value,
                onChanged: (checked) => onChanged(checked ?? false),
                activeColor: AppColors.error,
                side: const BorderSide(color: Color(0xFFBDBDBD)),
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 14,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
