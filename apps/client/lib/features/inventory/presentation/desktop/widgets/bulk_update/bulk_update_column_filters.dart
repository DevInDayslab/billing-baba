import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/bulk_update/bulk_update_columns.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/bulk_update/bulk_update_style.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

String _formatFilterDate(DateTime date) =>
    '${date.day.toString().padLeft(2, '0')}/'
    '${date.month.toString().padLeft(2, '0')}/'
    '${date.year}';

String _formatFilterNumber(double value) => value == value.roundToDouble()
    ? value.toStringAsFixed(0)
    : value.toString();

sealed class BulkColumnFilter {
  const BulkColumnFilter();

  bool matches(Object? value);

  String describe(List<BulkFilterOption> options);
}

final class BulkTextFilter extends BulkColumnFilter {
  const BulkTextFilter(this.query);

  final String query;

  @override
  bool matches(Object? value) => (value as String? ?? '')
      .toLowerCase()
      .contains(query.trim().toLowerCase());

  @override
  String describe(List<BulkFilterOption> options) => '"${query.trim()}"';
}

final class BulkNumberFilter extends BulkColumnFilter {
  const BulkNumberFilter({this.min, this.max});

  final double? min;
  final double? max;

  @override
  bool matches(Object? value) {
    final number = double.tryParse((value as String? ?? '').trim());
    if (number == null) return false;
    if (min != null && number < min!) return false;
    if (max != null && number > max!) return false;
    return true;
  }

  @override
  String describe(List<BulkFilterOption> options) {
    final lo = min;
    final hi = max;
    if (lo != null && hi != null) {
      return '${_formatFilterNumber(lo)} – ${_formatFilterNumber(hi)}';
    }
    if (lo != null) return '≥ ${_formatFilterNumber(lo)}';
    return '≤ ${_formatFilterNumber(hi!)}';
  }
}

final class BulkOptionsFilter extends BulkColumnFilter {
  const BulkOptionsFilter(this.values);

  final Set<String> values;

  @override
  bool matches(Object? value) => values.contains(value);

  @override
  String describe(List<BulkFilterOption> options) {
    final labels = [
      for (final option in options)
        if (values.contains(option.value)) option.label,
    ];
    if (labels.isEmpty) return '${values.length} selected';
    if (labels.length <= 2) return labels.join(', ');
    return '${labels.length} selected';
  }
}

final class BulkDateFilter extends BulkColumnFilter {
  const BulkDateFilter({this.from, this.to});

  final DateTime? from;
  final DateTime? to;

  @override
  bool matches(Object? value) {
    if (value is! DateTime) return false;
    final day = DateUtils.dateOnly(value);
    if (from != null && day.isBefore(DateUtils.dateOnly(from!))) return false;
    if (to != null && day.isAfter(DateUtils.dateOnly(to!))) return false;
    return true;
  }

  @override
  String describe(List<BulkFilterOption> options) {
    final start = from;
    final end = to;
    if (start != null && end != null) {
      return '${_formatFilterDate(start)} – ${_formatFilterDate(end)}';
    }
    if (start != null) return 'from ${_formatFilterDate(start)}';
    return 'until ${_formatFilterDate(end!)}';
  }
}

/// What the filter popup returns: `filter == null` clears the column's filter.
/// A dismissed popup returns nothing and leaves the filter unchanged.
class _FilterMenuResult {
  const _FilterMenuResult(this.filter);

  final BulkColumnFilter? filter;
}

/// Small funnel icon in a column header that opens that column's filter.
class BulkColumnFilterButton extends StatelessWidget {
  const BulkColumnFilterButton({
    required this.column,
    required this.current,
    required this.options,
    required this.onChanged,
  });

  final BulkUpdateColumn column;
  final BulkColumnFilter? current;
  final List<BulkFilterOption> options;
  final ValueChanged<BulkColumnFilter?> onChanged;

  @override
  Widget build(BuildContext context) {
    final active = current != null;
    return PopupMenuButton<_FilterMenuResult>(
      tooltip: 'Filter ${column.filterLabel}',
      padding: EdgeInsets.zero,
      position: PopupMenuPosition.under,
      constraints: const BoxConstraints(minWidth: 260, maxWidth: 300),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      color: AppColors.surface,
      onSelected: (result) => onChanged(result.filter),
      itemBuilder: (context) => [
        _FilterMenuEntry(
          child: _ColumnFilterEditor(
            column: column,
            initial: current,
            options: options,
          ),
        ),
      ],
      child: Container(
        width: 22,
        height: 22,
        decoration: BoxDecoration(
          color: active
              ? AppColors.primary.withValues(alpha: 0.12)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Icon(
          LucideIcons.listFilter,
          size: 13,
          color: active
              ? AppColors.primary
              : AppColors.textSecondary.withValues(alpha: 0.7),
        ),
      ),
    );
  }
}

/// Hosts an arbitrary widget (the filter form) inside a popup menu route.
class _FilterMenuEntry extends PopupMenuEntry<_FilterMenuResult> {
  const _FilterMenuEntry({required this.child});

  final Widget child;

  @override
  double get height => 0;

  @override
  bool represents(_FilterMenuResult? value) => false;

  @override
  State<_FilterMenuEntry> createState() => _FilterMenuEntryState();
}

class _FilterMenuEntryState extends State<_FilterMenuEntry> {
  @override
  Widget build(BuildContext context) => widget.child;
}

class _ColumnFilterEditor extends StatefulWidget {
  const _ColumnFilterEditor({
    required this.column,
    required this.initial,
    required this.options,
  });

  final BulkUpdateColumn column;
  final BulkColumnFilter? initial;
  final List<BulkFilterOption> options;

  @override
  State<_ColumnFilterEditor> createState() => _ColumnFilterEditorState();
}

class _ColumnFilterEditorState extends State<_ColumnFilterEditor> {
  late final TextEditingController _text;
  late final TextEditingController _min;
  late final TextEditingController _max;
  late Set<String> _selected;
  DateTime? _from;
  DateTime? _to;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    _text = TextEditingController(
      text: initial is BulkTextFilter ? initial.query : '',
    );
    _min = TextEditingController(
      text: initial is BulkNumberFilter && initial.min != null
          ? _formatFilterNumber(initial.min!)
          : '',
    );
    _max = TextEditingController(
      text: initial is BulkNumberFilter && initial.max != null
          ? _formatFilterNumber(initial.max!)
          : '',
    );
    _selected = initial is BulkOptionsFilter
        ? {...initial.values}
        : {for (final option in widget.options) option.value};
    if (initial is BulkDateFilter) {
      _from = initial.from;
      _to = initial.to;
    }
  }

  @override
  void dispose() {
    _text.dispose();
    _min.dispose();
    _max.dispose();
    super.dispose();
  }

  /// The filter the form describes, or `null` when it filters nothing out.
  BulkColumnFilter? _build() {
    switch (widget.column.filterKind) {
      case BulkFilterKind.text:
        final query = _text.text.trim();
        return query.isEmpty ? null : BulkTextFilter(query);
      case BulkFilterKind.number:
        var min = double.tryParse(_min.text.trim());
        var max = double.tryParse(_max.text.trim());
        if (min == null && max == null) return null;
        if (min != null && max != null && min > max) {
          (min, max) = (max, min);
        }
        return BulkNumberFilter(min: min, max: max);
      case BulkFilterKind.options:
        final all = widget.options.every((o) => _selected.contains(o.value));
        return all ? null : BulkOptionsFilter({..._selected});
      case BulkFilterKind.date:
        var from = _from;
        var to = _to;
        if (from == null && to == null) return null;
        if (from != null && to != null && from.isAfter(to)) {
          (from, to) = (to, from);
        }
        return BulkDateFilter(from: from, to: to);
    }
  }

  bool get _canApply =>
      widget.column.filterKind != BulkFilterKind.options ||
      _selected.isNotEmpty;

  void _apply() {
    if (!_canApply) return;
    Navigator.of(context).pop(_FilterMenuResult(_build()));
  }

  void _clear() => Navigator.of(context).pop(const _FilterMenuResult(null));

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Filter by ${widget.column.filterLabel}',
            style: AppTypography.inter(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 10),
          _body(context),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: widget.initial == null ? null : _clear,
                child: const Text('Clear'),
              ),
              const SizedBox(width: 6),
              FilledButton(
                onPressed: _canApply ? _apply : null,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                child: const Text('Apply'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _body(BuildContext context) {
    switch (widget.column.filterKind) {
      case BulkFilterKind.text:
        return TextField(
          controller: _text,
          autofocus: true,
          style: bulkUpdateFieldTextStyle,
          decoration: bulkUpdateInputDecoration().copyWith(
            hintText: 'Contains...',
          ),
          onSubmitted: (_) => _apply(),
        );
      case BulkFilterKind.number:
        Widget field(TextEditingController controller, String hint) => Expanded(
          child: TextField(
            controller: controller,
            style: bulkUpdateFieldTextStyle,
            keyboardType: const TextInputType.numberWithOptions(
              decimal: true,
            ),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
            ],
            decoration: bulkUpdateInputDecoration().copyWith(
              hintText: hint,
            ),
            onSubmitted: (_) => _apply(),
          ),
        );
        return Row(
          children: [
            field(_min, 'Min'),
            const SizedBox(width: 8),
            field(_max, 'Max'),
          ],
        );
      case BulkFilterKind.options:
        final allSelected = widget.options.every(
          (o) => _selected.contains(o.value),
        );
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _optionTile(
              label: 'Select all',
              checked: allSelected,
              bold: true,
              onTap: () => setState(() {
                _selected = allSelected
                    ? <String>{}
                    : {for (final option in widget.options) option.value};
              }),
            ),
            const Divider(height: 1, color: bulkUpdateBorder),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 220),
              child: ListView(
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                children: [
                  for (final option in widget.options)
                    _optionTile(
                      label: option.label,
                      checked: _selected.contains(option.value),
                      onTap: () => setState(() {
                        if (!_selected.add(option.value)) {
                          _selected.remove(option.value);
                        }
                      }),
                    ),
                ],
              ),
            ),
          ],
        );
      case BulkFilterKind.date:
        Widget dateButton(
          String label,
          DateTime? value, {
          required bool isFrom,
        }) => Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: value ?? DateTime.now(),
                firstDate: DateTime(2000),
                lastDate: DateTime(2100),
              );
              if (picked == null || !mounted) return;
              setState(() => isFrom ? _from = picked : _to = picked);
            },
            child: InputDecorator(
              decoration: bulkUpdateInputDecoration().copyWith(
                labelText: label,
              ),
              child: Text(
                value == null ? 'Any' : _formatFilterDate(value),
                style: bulkUpdateFieldTextStyle.copyWith(
                  color: value == null ? AppColors.textSecondary : null,
                ),
              ),
            ),
          ),
        );
        return Row(
          children: [
            dateButton('From', _from, isFrom: true),
            const SizedBox(width: 8),
            dateButton('To', _to, isFrom: false),
          ],
        );
    }
  }

  Widget _optionTile({
    required String label,
    required bool checked,
    required VoidCallback onTap,
    bool bold = false,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          children: [
            Checkbox(
              value: checked,
              onChanged: (_) => onTap(),
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              activeColor: AppColors.primary,
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: bulkUpdateFieldTextStyle.copyWith(
                  fontWeight: bold ? FontWeight.w500 : FontWeight.w400,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
