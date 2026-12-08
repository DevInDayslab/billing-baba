import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/parties/models/party_model.dart';
import 'package:flutter/material.dart';

const _border = Color(0xFFE0E0E0);

enum _BalanceFilter {
  any('Any balance'),
  toReceive('To receive'),
  toPay('To pay'),
  settled('Settled');

  const _BalanceFilter(this.label);
  final String label;
}

/// Lets the user pick which parties to export. Returns the chosen party ids,
/// or null when cancelled.
Future<Set<String>?> showPartyExportPicker(
  BuildContext context, {
  required List<PartyModel> parties,
  required Set<String> selected,
}) {
  return showDialog<Set<String>>(
    context: context,
    builder: (context) => Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      child: _PartyPicker(parties: parties, initial: selected),
    ),
  );
}

class _PartyPicker extends StatefulWidget {
  const _PartyPicker({required this.parties, required this.initial});

  final List<PartyModel> parties;
  final Set<String> initial;

  @override
  State<_PartyPicker> createState() => _PartyPickerState();
}

class _PartyPickerState extends State<_PartyPicker> {
  late final Set<String> _selected = {...widget.initial};
  String _query = '';
  String? _type;
  bool? _active;
  String? _group;
  String? _state;
  _BalanceFilter _balance = _BalanceFilter.any;

  late final List<String> _groups = _distinct((p) => p.partyGroup);
  late final List<String> _states = _distinct((p) => p.state);

  List<String> _distinct(String Function(PartyModel) pick) {
    final values = {
      for (final p in widget.parties)
        if (pick(p).trim().isNotEmpty) pick(p).trim(),
    }.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return values;
  }

  bool _matches(PartyModel p) {
    final q = _query.trim().toLowerCase();
    if (q.isNotEmpty) {
      final hay = [
        p.name,
        p.alias,
        p.legalName,
        p.phone,
        p.gstin,
        ...p.additionalPhones,
      ].join(' ').toLowerCase();
      if (!hay.contains(q)) return false;
    }
    if (_type != null && p.partyType != _type) return false;
    if (_active != null && p.isActive != _active) return false;
    if (_group != null && p.partyGroup.trim() != _group) return false;
    if (_state != null && p.state.trim() != _state) return false;
    return switch (_balance) {
      _BalanceFilter.any => true,
      _BalanceFilter.toReceive => p.hasReceivable,
      _BalanceFilter.toPay => p.hasPayable,
      _BalanceFilter.settled => !p.hasReceivable && !p.hasPayable,
    };
  }

  bool get _filtering =>
      _query.isNotEmpty ||
      _type != null ||
      _active != null ||
      _group != null ||
      _state != null ||
      _balance != _BalanceFilter.any;

  void _clearFilters() => setState(() {
    _query = '';
    _type = null;
    _active = null;
    _group = null;
    _state = null;
    _balance = _BalanceFilter.any;
  });

  @override
  Widget build(BuildContext context) {
    final shown = widget.parties.where(_matches).toList();
    final allShownSelected =
        shown.isNotEmpty && shown.every((p) => _selected.contains(p.id));

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 720, maxHeight: 720),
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
                20,
                AppSpacing.sm,
                AppSpacing.sm,
                AppSpacing.sm,
              ),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: _border)),
              ),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Choose Parties to Export',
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
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
              child: TextField(
                autofocus: true,
                onChanged: (v) => setState(() => _query = v),
                decoration: const InputDecoration(
                  hintText: 'Search name, alias, phone or GSTIN',
                  prefixIcon: Icon(Icons.search, size: 20),
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _FilterMenu<String>(
                    label: 'Type',
                    value: _type,
                    options: const {
                      'customer': 'Customer',
                      'supplier': 'Supplier',
                      'both': 'Customer & Supplier',
                    },
                    onChanged: (v) => setState(() => _type = v),
                  ),
                  _FilterMenu<bool>(
                    label: 'Status',
                    value: _active,
                    options: const {true: 'Active', false: 'Inactive'},
                    onChanged: (v) => setState(() => _active = v),
                  ),
                  _FilterMenu<_BalanceFilter>(
                    label: 'Balance',
                    value: _balance == _BalanceFilter.any ? null : _balance,
                    options: {
                      for (final b in _BalanceFilter.values)
                        if (b != _BalanceFilter.any) b: b.label,
                    },
                    onChanged: (v) =>
                        setState(() => _balance = v ?? _BalanceFilter.any),
                  ),
                  if (_groups.isNotEmpty)
                    _FilterMenu<String>(
                      label: 'Group',
                      value: _group,
                      options: {for (final g in _groups) g: g},
                      onChanged: (v) => setState(() => _group = v),
                    ),
                  if (_states.isNotEmpty)
                    _FilterMenu<String>(
                      label: 'State',
                      value: _state,
                      options: {for (final s in _states) s: s},
                      onChanged: (v) => setState(() => _state = v),
                    ),
                  if (_filtering)
                    TextButton(
                      onPressed: _clearFilters,
                      child: const Text('Reset filters'),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 12, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${shown.length} shown · ${_selected.length} of '
                      '${widget.parties.length} selected',
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: shown.isEmpty
                        ? null
                        : () => setState(() {
                            final ids = shown.map((p) => p.id);
                            if (allShownSelected) {
                              _selected.removeAll(ids);
                            } else {
                              _selected.addAll(ids);
                            }
                          }),
                    child: Text(
                      allShownSelected
                          ? (_filtering ? 'Deselect shown' : 'Deselect all')
                          : (_filtering ? 'Select shown' : 'Select all'),
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: _border),
            Flexible(
              child: shown.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(32),
                      child: Center(child: Text('No parties match')),
                    )
                  : ListView.builder(
                      shrinkWrap: true,
                      itemCount: shown.length,
                      itemBuilder: (context, i) {
                        final p = shown[i];
                        final sub = [
                          p.partyTypeLabel,
                          if (p.phone.isNotEmpty) p.phone,
                          if (p.partyGroup.trim().isNotEmpty) p.partyGroup,
                        ].join(' · ');
                        return CheckboxListTile(
                          dense: true,
                          value: _selected.contains(p.id),
                          activeColor: AppColors.error,
                          controlAffinity: ListTileControlAffinity.leading,
                          title: Text(p.name),
                          subtitle: Text(sub),
                          onChanged: (v) => setState(() {
                            if (v ?? false) {
                              _selected.add(p.id);
                            } else {
                              _selected.remove(p.id);
                            }
                          }),
                        );
                      },
                    ),
            ),
            const Divider(height: 1, color: _border),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _selected.isEmpty
                        ? null
                        : () => Navigator.of(context).pop(_selected),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.error,
                      foregroundColor: Colors.white,
                    ),
                    child: Text('Done (${_selected.length})'),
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

class _FilterMenu<T> extends StatelessWidget {
  const _FilterMenu({
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final String label;
  final T? value;
  final Map<T, String> options;
  final ValueChanged<T?> onChanged;

  @override
  Widget build(BuildContext context) {
    final active = value != null;
    final keys = options.keys.toList();
    return PopupMenuButton<int>(
      tooltip: label,
      onSelected: (i) => onChanged(i < 0 ? null : keys[i]),
      itemBuilder: (_) => [
        PopupMenuItem<int>(value: -1, child: Text('All ($label)')),
        for (var i = 0; i < keys.length; i++)
          PopupMenuItem<int>(value: i, child: Text(options[keys[i]]!)),
      ],
      child: Chip(
        label: Text(active ? '$label: ${options[value]}' : label),
        backgroundColor: active ? const Color(0xFFFDECEC) : Colors.white,
        side: BorderSide(color: active ? AppColors.error : _border),
        labelStyle: TextStyle(
          fontSize: 12.5,
          color: active ? AppColors.error : AppColors.textPrimary,
        ),
        visualDensity: VisualDensity.compact,
      ),
    );
  }
}
