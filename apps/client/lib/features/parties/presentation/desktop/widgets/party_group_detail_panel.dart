import 'dart:async';

import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/export/application/adapters/party_export_adapter.dart';
import 'package:billing_baba/features/export/models/export_request.dart';
import 'package:billing_baba/features/export/presentation/desktop/widgets/export_actions.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_list_table_row.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_styles.dart';
import 'package:billing_baba/features/parties/application/parties_selection_providers.dart';
import 'package:billing_baba/features/parties/application/party_group_providers.dart';
import 'package:billing_baba/features/parties/application/party_groups_provider.dart';
import 'package:billing_baba/features/parties/utils/party_group_registry.dart';
import 'package:billing_baba/features/parties/models/party_group_summary.dart';
import 'package:billing_baba/features/parties/models/party_model.dart';
import 'package:billing_baba/features/parties/application/party_service.dart';
import 'package:billing_baba/features/parties/presentation/desktop/widgets/party_group_dialog_actions.dart';
import 'package:billing_baba/features/parties/presentation/desktop/widgets/party_export_dialog.dart';
import 'package:billing_baba/features/parties/presentation/desktop/widgets/party_actions.dart';
import 'package:billing_baba/features/parties/presentation/desktop/widgets/party_avatar.dart';
import 'package:billing_baba/features/parties/presentation/widgets/party_name_stack.dart';
import 'package:billing_baba/shared/widgets/app_ellipsis_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class PartyGroupDetailPanel extends ConsumerStatefulWidget {
  const PartyGroupDetailPanel({
    required this.groupName,
    this.onBack,
    super.key,
  });

  final String groupName;
  final VoidCallback? onBack;

  @override
  ConsumerState<PartyGroupDetailPanel> createState() =>
      _PartyGroupDetailPanelState();
}

enum _PartyExportAction { excel, csv, share }

enum _PartyGroupContextAction { changeGroup, edit, delete }

/// Fixed widths shared by the table header and rows so columns line up.
const _checkboxColumnWidth = 28.0;
const _amountColumnWidth = 88.0;

enum _PartySortColumn { name, amount }

enum _PartySortDirection { none, ascending, descending }

class _PartyGroupDetailPanelState extends ConsumerState<PartyGroupDetailPanel> {
  final Set<String> _checkedIds = {};
  _PartySortColumn _sortColumn = _PartySortColumn.name;
  _PartySortDirection _sortDirection = _PartySortDirection.none;

  @override
  void didUpdateWidget(covariant PartyGroupDetailPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.groupName != widget.groupName) _checkedIds.clear();
  }

  void _toggleSort(_PartySortColumn column) {
    setState(() {
      if (_sortColumn == column) {
        _sortDirection = switch (_sortDirection) {
          _PartySortDirection.none => _PartySortDirection.ascending,
          _PartySortDirection.ascending => _PartySortDirection.descending,
          _PartySortDirection.descending => _PartySortDirection.none,
        };
      } else {
        _sortColumn = column;
        _sortDirection = _PartySortDirection.ascending;
      }
    });
  }

  List<PartyModel> _sortedParties(List<PartyModel> parties) {
    if (_sortDirection == _PartySortDirection.none) return parties;
    final ascending = _sortDirection == _PartySortDirection.ascending;
    return List<PartyModel>.from(parties)..sort((a, b) {
      final result = switch (_sortColumn) {
        _PartySortColumn.name => a.name.toLowerCase().compareTo(
          b.name.toLowerCase(),
        ),
        _PartySortColumn.amount => a.balance.abs().compareTo(b.balance.abs()),
      };
      return ascending ? result : -result;
    });
  }

  void _setAll(List<PartyModel> parties, {required bool selected}) {
    setState(() {
      _checkedIds.clear();
      if (selected) _checkedIds.addAll(parties.map((p) => p.id));
    });
  }

  void _toggleOne(String id, bool selected) {
    setState(() {
      if (selected) {
        _checkedIds.add(id);
      } else {
        _checkedIds.remove(id);
      }
    });
  }

  Future<void> _export(
    _PartyExportAction action,
    List<PartyModel> toExport,
    String label,
  ) async {
    if (toExport.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No parties to export'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    final fields = await showPartyExportDialog(
      context,
      actionLabel: switch (action) {
        _PartyExportAction.excel => 'Export to Excel',
        _PartyExportAction.csv => 'Export to CSV',
        _PartyExportAction.share => 'Share',
      },
      partyCount: toExport.length,
    );
    if (fields == null || fields.isEmpty || !mounted) return;
    final sheet = buildPartyExportSheet(
      parties: toExport,
      registry: ref.read(partyGroupsProvider),
      fields: fields,
    );
    final filenameBase = partyExportFilename(label);
    switch (action) {
      case _PartyExportAction.excel:
        await ExportActions.exportXlsx(
          context,
          sheet: sheet,
          filenameBase: filenameBase,
        );
      case _PartyExportAction.csv:
        await ExportActions.exportCsv(
          context,
          sheet: sheet,
          filenameBase: filenameBase,
        );
      case _PartyExportAction.share:
        await ExportActions.share(
          context,
          ExportRequest.xlsxSingle(sheet: sheet, filenameBase: filenameBase),
        );
    }
  }

  Future<void> _showPartyContextMenu(
    PartyModel party,
    Offset globalPosition,
  ) async {
    // Right-click also selects the party so the detail panel follows.
    ref.read(selectedPartyIdProvider.notifier).selected = party.id;

    // The desktop shell scales the UI (FittedBox), so convert the screen-space
    // pointer position into the navigator overlay's own coordinate space.
    final overlay =
        Navigator.of(context).overlay!.context.findRenderObject()! as RenderBox;
    final localPosition = overlay.globalToLocal(globalPosition);
    final action = await showMenu<_PartyGroupContextAction>(
      context: context,
      position: RelativeRect.fromRect(
        localPosition & const Size(1, 1),
        Offset.zero & overlay.size,
      ),
      color: AppColors.surface,
      elevation: 4,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
        side: const BorderSide(color: inventoryCardBorder),
      ),
      items: const [
        PopupMenuItem(
          value: _PartyGroupContextAction.changeGroup,
          child: Row(
            children: [
              Icon(Icons.folder_open_outlined, size: 18),
              SizedBox(width: 10),
              Text('Change group'),
            ],
          ),
        ),
        PopupMenuItem(
          value: _PartyGroupContextAction.edit,
          child: Row(
            children: [
              Icon(Icons.edit_outlined, size: 18),
              SizedBox(width: 10),
              Text('Edit'),
            ],
          ),
        ),
        PopupMenuItem(
          value: _PartyGroupContextAction.delete,
          child: Row(
            children: [
              Icon(Icons.delete_outline, size: 18, color: AppColors.error),
              SizedBox(width: 10),
              Text('Delete', style: TextStyle(color: AppColors.error)),
            ],
          ),
        ),
      ],
    );
    if (action == null || !mounted) return;
    switch (action) {
      case _PartyGroupContextAction.changeGroup:
        await PartyActions.changeGroup(context, ref, party);
      case _PartyGroupContextAction.edit:
        await PartyActions.edit(context, ref, party);
      case _PartyGroupContextAction.delete:
        await PartyActions.delete(context, ref, party);
    }
  }

  @override
  Widget build(BuildContext context) {
    final groupName = widget.groupName;
    final registry = ref.watch(partyGroupsProvider);
    final summary = ref.watch(selectedPartyGroupSummaryProvider);
    final title = formatPartyGroupSelectionLabel(registry, groupName);
    final parties = _sortedParties(ref.watch(partiesInSelectedGroupProvider));
    final isLoading = ref.watch(partyGroupMembersLoadingProvider);
    final selectedPartyId = ref.watch(selectedPartyIdProvider);

    if (summary == null) {
      return const SizedBox.shrink();
    }

    // Drop selections for parties that left the group.
    final visibleIds = {for (final p in parties) p.id};
    _checkedIds.removeWhere((id) => !visibleIds.contains(id));

    final entry = partyGroupByName(registry, groupName);
    final isRootGroup = entry?.parentName == null;
    final checkedCount = _checkedIds.length;
    final allChecked = parties.isNotEmpty && checkedCount == parties.length;
    final toExport = checkedCount == 0
        ? parties
        : parties.where((p) => _checkedIds.contains(p.id)).toList();
    final displayTitle = title.isEmpty ? summary.name : title;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _PartyGroupDetailHeader(
          summary: summary,
          title: displayTitle,
          onBack: widget.onBack,
          onAddSubgroup: isRootGroup
              ? () => openDesktopAddSubgroupDialog(context, ref, groupName)
              : null,
          exportLabel: checkedCount == 0
              ? 'Export all'
              : 'Export ($checkedCount)',
          onExport: parties.isEmpty
              ? null
              : (action) => _export(action, toExport, displayTitle),
        ),
        const Divider(height: 1, color: inventoryCardBorder),
        _PartyGroupTableHeader(
          checkedCount: checkedCount,
          allChecked: allChecked,
          enabled: parties.isNotEmpty,
          sortColumn: _sortColumn,
          sortDirection: _sortDirection,
          onSort: _toggleSort,
          onToggleAll: () => _setAll(parties, selected: !allChecked),
          onClear: () => _setAll(parties, selected: false),
        ),
        Expanded(
          child: isLoading
              ? const Center(child: CircularProgressIndicator())
              : parties.isEmpty
              ? const Center(
                  child: Text(
                    'No parties in this group yet.',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 14,
                    ),
                  ),
                )
              : ListView.builder(
                  itemCount: parties.length,
                  itemBuilder: (context, index) {
                    final party = parties[index];
                    return _PartyInGroupTile(
                      party: party,
                      index: index,
                      isSelected: party.id == selectedPartyId,
                      isChecked: _checkedIds.contains(party.id),
                      onChecked: (value) => _toggleOne(party.id, value),
                      onTap: () async {
                        ref.read(selectedPartyIdProvider.notifier).selected =
                            party.id;
                        final service = await ref.read(
                          partyServiceProvider.future,
                        );
                        await service.rememberSelectedParty(party.id);
                      },
                      onDoubleTap: () => PartyActions.edit(context, ref, party),
                      onSecondaryTapDown: (details) => unawaited(
                        _showPartyContextMenu(party, details.globalPosition),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _GroupCheckbox extends StatelessWidget {
  const _GroupCheckbox({
    required this.value,
    required this.onChanged,
    this.tristate = false,
  });

  final bool? value;
  final ValueChanged<bool>? onChanged;
  final bool tristate;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: _checkboxColumnWidth,
      child: Checkbox(
        value: value,
        tristate: tristate,
        onChanged: onChanged == null ? null : (v) => onChanged!(v ?? false),
        visualDensity: VisualDensity.compact,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
    );
  }
}

class _PartyGroupTableHeader extends StatelessWidget {
  const _PartyGroupTableHeader({
    required this.checkedCount,
    required this.allChecked,
    required this.enabled,
    required this.sortColumn,
    required this.sortDirection,
    required this.onSort,
    required this.onToggleAll,
    required this.onClear,
  });

  final _PartySortColumn sortColumn;
  final _PartySortDirection sortDirection;
  final ValueChanged<_PartySortColumn> onSort;

  final int checkedCount;
  final bool allChecked;
  final bool enabled;
  final VoidCallback onToggleAll;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final hasSelection = checkedCount > 0;
    return Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      decoration: const BoxDecoration(
        color: Color(0xFFF5F5F5),
        border: Border(bottom: BorderSide(color: inventoryCardBorder)),
      ),
      child: Row(
        children: [
          _GroupCheckbox(
            value: allChecked ? true : (hasSelection ? null : false),
            tristate: true,
            onChanged: enabled ? (_) => onToggleAll() : null,
          ),
          Expanded(
            child: hasSelection
                ? Row(
                    children: [
                      Text(
                        '$checkedCount selected',
                        style: InventoryStyles.listHeaderStyle,
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      TextButton(
                        onPressed: onClear,
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          minimumSize: const Size(0, 28),
                        ),
                        child: const Text('Clear'),
                      ),
                    ],
                  )
                : Align(
                    alignment: Alignment.centerLeft,
                    child: _SortableHeaderLabel(
                      label: 'PARTY NAME',
                      active:
                          sortColumn == _PartySortColumn.name &&
                          sortDirection != _PartySortDirection.none,
                      ascending:
                          sortColumn == _PartySortColumn.name &&
                          sortDirection == _PartySortDirection.ascending,
                      onTap: () => onSort(_PartySortColumn.name),
                    ),
                  ),
          ),
          SizedBox(
            width: _amountColumnWidth,
            child: Align(
              alignment: Alignment.centerRight,
              child: _SortableHeaderLabel(
                label: 'AMOUNT',
                active:
                    sortColumn == _PartySortColumn.amount &&
                    sortDirection != _PartySortDirection.none,
                ascending:
                    sortColumn == _PartySortColumn.amount &&
                    sortDirection == _PartySortDirection.ascending,
                onTap: () => onSort(_PartySortColumn.amount),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SortableHeaderLabel extends StatelessWidget {
  const _SortableHeaderLabel({
    required this.label,
    required this.active,
    required this.ascending,
    required this.onTap,
  });

  final String label;
  final bool active;
  final bool ascending;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: InventoryStyles.listHeaderStyle),
          if (active) ...[
            const SizedBox(width: 4),
            Icon(
              ascending ? Icons.arrow_upward : Icons.arrow_downward,
              size: 14,
              color: AppColors.textSecondary,
            ),
          ],
        ],
      ),
    );
  }
}

class _ExportIconButton extends StatelessWidget {
  const _ExportIconButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onPressed,
      icon: Icon(icon, size: 20),
      color: AppColors.textSecondary,
      tooltip: tooltip,
      visualDensity: VisualDensity.compact,
    );
  }
}

class _PartyGroupDetailHeader extends StatelessWidget {
  const _PartyGroupDetailHeader({
    required this.summary,
    required this.title,
    required this.exportLabel,
    this.onExport,
    this.onBack,
    this.onAddSubgroup,
  });

  final PartyGroupSummary summary;
  final String title;
  final String exportLabel;
  final ValueChanged<_PartyExportAction>? onExport;
  final VoidCallback? onBack;
  final VoidCallback? onAddSubgroup;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (onBack != null)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: IconButton(
                onPressed: onBack,
                icon: const Icon(Icons.arrow_back),
                tooltip: 'Back',
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
              ),
            ),
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              _ExportIconButton(
                icon: Icons.table_chart_outlined,
                tooltip: 'Export to Excel ($exportLabel)',
                onPressed: onExport == null
                    ? null
                    : () => onExport!(_PartyExportAction.excel),
              ),
              _ExportIconButton(
                icon: Icons.description_outlined,
                tooltip: 'Export to CSV ($exportLabel)',
                onPressed: onExport == null
                    ? null
                    : () => onExport!(_PartyExportAction.csv),
              ),
              _ExportIconButton(
                icon: Icons.share_outlined,
                tooltip: 'Share Excel file ($exportLabel)',
                onPressed: onExport == null
                    ? null
                    : () => onExport!(_PartyExportAction.share),
              ),
              const SizedBox(width: AppSpacing.xs),
              if (onAddSubgroup != null)
                TextButton.icon(
                  onPressed: onAddSubgroup,
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Add subgroup'),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            '${summary.partyCount} ${summary.partyCount == 1 ? 'party' : 'parties'}',
            style: const TextStyle(
              fontSize: 13,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.lg,
            runSpacing: AppSpacing.xs,
            children: [
              _SummaryChip(
                label: 'To Receive',
                value: PartyModel.displayOutstanding(summary.totalReceivable),
                color: inventoryPositiveColor,
              ),
              _SummaryChip(
                label: 'To Pay',
                value: PartyModel.displayOutstanding(-summary.totalPayable),
                color: inventoryNegativeColor,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SummaryChip extends StatelessWidget {
  const _SummaryChip({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '$label: ',
          style: const TextStyle(
            fontSize: 13,
            color: AppColors.textSecondary,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      ],
    );
  }
}

class _PartyInGroupTile extends StatelessWidget {
  const _PartyInGroupTile({
    required this.party,
    required this.index,
    required this.isSelected,
    required this.isChecked,
    required this.onChecked,
    required this.onTap,
    required this.onDoubleTap,
    required this.onSecondaryTapDown,
  });

  final PartyModel party;
  final int index;
  final bool isSelected;
  final bool isChecked;
  final ValueChanged<bool> onChecked;
  final VoidCallback onTap;
  final VoidCallback onDoubleTap;
  final GestureTapDownCallback onSecondaryTapDown;

  @override
  Widget build(BuildContext context) {
    final amountColor = party.hasReceivable
        ? inventoryPositiveColor
        : party.hasPayable
        ? inventoryNegativeColor
        : AppColors.textSecondary;
    final amountText = PartyModel.displayOutstanding(party.balance);

    final row = InventoryListTableRow(
      index: index,
      isSelected: isSelected,
      onTap: onTap,
      onDoubleTap: onDoubleTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
        child: Row(
          children: [
            _GroupCheckbox(value: isChecked, onChanged: onChecked),
            PartyAvatar(
              name: party.name,
              seed: party.id,
              partyId: party.id,
              diameter: 28,
              profileImageUrl: party.profileImageUrl,
              profileMediaAssetId: party.profileMediaAssetId,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: PartyNameStack(
                party: party,
                showStatusDot: true,
                nameStyle: InventoryStyles.listCellStyle.copyWith(
                  fontWeight: FontWeight.w500,
                  color: party.isActive
                      ? AppColors.textPrimary
                      : AppColors.textSecondary,
                ),
              ),
            ),
            SizedBox(
              width: _amountColumnWidth,
              child: AppEllipsisText(
                amountText,
                textAlign: TextAlign.right,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: amountColor,
                ),
              ),
            ),
          ],
        ),
      ),
    );

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onSecondaryTapDown: onSecondaryTapDown,
      child: row,
    );
  }
}
