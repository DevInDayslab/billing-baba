import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_styles.dart';
import 'package:flutter/material.dart';

const _border = Color(0xFFE0E0E0);
const _positiveColor = Color(0xFF2E7D32);

/// One selectable line in [showImportSelectDialog].
class ImportSelectEntry<T> {
  const ImportSelectEntry({
    required this.key,
    required this.payload,
    required this.title,
    required this.subtitle,
    required this.selectable,
    this.trailingText,
    this.trailingPositive = true,
  });

  /// Stable across rebuilds (the sheet row number).
  final int key;
  final T payload;
  final String title;
  final String subtitle;

  /// False for rows that cannot be imported (duplicates, errors). Their
  /// subtitle is shown in red.
  final bool selectable;
  final String? trailingText;
  final bool trailingPositive;
}

/// Lets the user tick which records of another business to copy.
///
/// [buildEntries] is called again whenever the optional checkbox
/// ([optionLabel], off unless [initialOption]) is toggled. Returns the payloads of the
/// ticked entries, or null if cancelled.
Future<List<T>?> showImportSelectDialog<T>(
  BuildContext context, {
  required String title,
  required String optionLabel,
  required String searchHint,
  required List<ImportSelectEntry<T>> Function({required bool option})
  buildEntries,
  bool initialOption = false,
}) {
  return showDialog<List<T>>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _ImportSelectDialog<T>(
      title: title,
      optionLabel: optionLabel,
      searchHint: searchHint,
      buildEntries: buildEntries,
      initialOption: initialOption,
    ),
  );
}

class _ImportSelectDialog<T> extends StatefulWidget {
  const _ImportSelectDialog({
    required this.title,
    required this.optionLabel,
    required this.searchHint,
    required this.buildEntries,
    this.initialOption = false,
  });

  final bool initialOption;
  final String title;
  final String optionLabel;
  final String searchHint;
  final List<ImportSelectEntry<T>> Function({required bool option})
  buildEntries;

  @override
  State<_ImportSelectDialog<T>> createState() => _ImportSelectDialogState<T>();
}

class _ImportSelectDialogState<T> extends State<_ImportSelectDialog<T>> {
  late bool _option = widget.initialOption;
  String _query = '';

  /// Keys the user unticked. Selectable entries are ticked by default.
  final Set<int> _unticked = {};

  bool _isSelected(ImportSelectEntry<T> entry) =>
      entry.selectable && !_unticked.contains(entry.key);

  bool _matches(ImportSelectEntry<T> entry) {
    final query = _query.trim().toLowerCase();
    if (query.isEmpty) return true;
    return entry.title.toLowerCase().contains(query) ||
        entry.subtitle.toLowerCase().contains(query);
  }

  void _setTicked(ImportSelectEntry<T> entry, {required bool ticked}) {
    if (ticked) {
      _unticked.remove(entry.key);
    } else {
      _unticked.add(entry.key);
    }
  }

  @override
  Widget build(BuildContext context) {
    final entries = widget.buildEntries(option: _option);
    final visible = entries.where(_matches).toList();
    final selectableVisible = visible.where((e) => e.selectable).toList();
    final selectableTotal = entries.where((e) => e.selectable).length;
    final selected = entries.where(_isSelected).toList();
    final allVisibleSelected =
        selectableVisible.isNotEmpty && selectableVisible.every(_isSelected);

    return Dialog(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(borderRadius: AppRadius.lgBorder),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 860, maxHeight: 640),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Text(
                widget.title,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            const Divider(height: 1, color: _border),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.md,
                AppSpacing.lg,
                AppSpacing.sm,
              ),
              child: TextField(
                onChanged: (value) => setState(() => _query = value),
                decoration: InputDecoration(
                  isDense: true,
                  prefixIcon: const Icon(Icons.search, size: 20),
                  hintText: widget.searchHint,
                  border: const OutlineInputBorder(),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              child: CheckboxListTile(
                dense: true,
                controlAffinity: ListTileControlAffinity.leading,
                value: allVisibleSelected,
                onChanged: selectableVisible.isEmpty
                    ? null
                    : (value) => setState(() {
                        for (final entry in selectableVisible) {
                          _setTicked(entry, ticked: value ?? false);
                        }
                      }),
                title: Text(
                  'Select all (${selected.length} of $selectableTotal '
                  'selected)',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ),
            const Divider(height: 1, color: _border),
            Flexible(
              child: visible.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(AppSpacing.xl),
                      child: Center(child: Text('Nothing matches.')),
                    )
                  : ListView.separated(
                      shrinkWrap: true,
                      itemCount: visible.length,
                      separatorBuilder: (_, _) =>
                          const Divider(height: 1, color: _border),
                      itemBuilder: (context, index) {
                        final entry = visible[index];
                        return _EntryRow<T>(
                          entry: entry,
                          ticked: _isSelected(entry),
                          showTrailing: _option,
                          onChanged: (ticked) => setState(
                            () => _setTicked(entry, ticked: ticked),
                          ),
                        );
                      },
                    ),
            ),
            const Divider(height: 1, color: _border),
            Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Row(
                children: [
                  Checkbox(
                    value: _option,
                    onChanged: (value) =>
                        setState(() => _option = value ?? false),
                  ),
                  Expanded(
                    child: Text(
                      widget.optionLabel,
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  FilledButton(
                    onPressed: selected.isEmpty
                        ? null
                        : () => Navigator.of(
                            context,
                          ).pop(selected.map((e) => e.payload).toList()),
                    style: FilledButton.styleFrom(
                      backgroundColor: inventoryPrimaryOrange,
                      foregroundColor: Colors.white,
                    ),
                    child: Text('Import ${selected.length}'),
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

class _EntryRow<T> extends StatelessWidget {
  const _EntryRow({
    required this.entry,
    required this.ticked,
    required this.showTrailing,
    required this.onChanged,
  });

  final ImportSelectEntry<T> entry;
  final bool ticked;
  final bool showTrailing;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return CheckboxListTile(
      dense: true,
      controlAffinity: ListTileControlAffinity.leading,
      value: ticked,
      onChanged: entry.selectable ? (value) => onChanged(value ?? false) : null,
      title: Text(
        entry.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        entry.subtitle,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 12,
          color: entry.selectable
              ? AppColors.textSecondary
              : inventoryNegativeColor,
        ),
      ),
      secondary: showTrailing && entry.selectable && entry.trailingText != null
          ? Text(
              entry.trailingText!,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: entry.trailingPositive
                    ? _positiveColor
                    : inventoryNegativeColor,
              ),
            )
          : null,
    );
  }
}
