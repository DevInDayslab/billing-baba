import 'dart:async';

import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_highlighted_text.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_list_header.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_list_table_row.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_search_field.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_styles.dart';
import 'package:billing_baba/features/parties/application/parties_selection_providers.dart';
import 'package:billing_baba/features/parties/application/party_group_providers.dart';
import 'package:billing_baba/features/parties/models/party_group_summary.dart';
import 'package:billing_baba/features/parties/models/party_model.dart';
import 'package:billing_baba/features/parties/presentation/desktop/widgets/party_group_actions.dart';
import 'package:billing_baba/shared/widgets/app_ellipsis_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:billing_baba/shared/widgets/table_filters/table_filters.dart';
import 'package:shimmer/shimmer.dart';

const _groupListAmountHeaderWidth = 112.0;

enum _GroupSortColumn { name, amount }

enum _GroupSortDirection { none, ascending, descending }

class PartyGroupListPanel extends ConsumerStatefulWidget {
  const PartyGroupListPanel({super.key});

  @override
  ConsumerState<PartyGroupListPanel> createState() =>
      _PartyGroupListPanelState();
}

class _PartyGroupListPanelState extends ConsumerState<PartyGroupListPanel> {
  _GroupSortColumn _sortColumn = _GroupSortColumn.name;
  _GroupSortDirection _sortDirection = _GroupSortDirection.none;
  TextColumnFilter? _nameFilter;
  NumberColumnFilter? _amountFilter;

  bool get _hasColumnFilters =>
      (_nameFilter?.isActive ?? false) || _amountFilter != null;

  List<PartyGroupSummary> _columnFiltered(List<PartyGroupSummary> summaries) {
    final name = _nameFilter;
    final amount = _amountFilter;
    if (!_hasColumnFilters) return summaries;
    return summaries
        .where(
          (summary) =>
              (name == null || name.matches(summary.name)) &&
              (amount == null || amount.matches(summary.netBalance.abs())),
        )
        .toList();
  }

  void _toggleSort(_GroupSortColumn column) {
    setState(() {
      if (_sortColumn == column) {
        _sortDirection = switch (_sortDirection) {
          _GroupSortDirection.none => _GroupSortDirection.ascending,
          _GroupSortDirection.ascending => _GroupSortDirection.descending,
          _GroupSortDirection.descending => _GroupSortDirection.none,
        };
      } else {
        _sortColumn = column;
        _sortDirection = _GroupSortDirection.ascending;
      }
    });
  }

  bool _isSorted(_GroupSortColumn column) =>
      _sortColumn == column && _sortDirection != _GroupSortDirection.none;

  bool _isAscending(_GroupSortColumn column) =>
      _sortColumn == column && _sortDirection == _GroupSortDirection.ascending;

  /// Sorts top-level groups; subgroups stay under their parent and are sorted
  /// among themselves.
  List<PartyGroupSummary> _sorted(List<PartyGroupSummary> summaries) {
    if (_sortDirection == _GroupSortDirection.none) return summaries;
    final ascending = _sortDirection == _GroupSortDirection.ascending;

    int compare(PartyGroupSummary a, PartyGroupSummary b) {
      final result = switch (_sortColumn) {
        _GroupSortColumn.name => a.name.toLowerCase().compareTo(
          b.name.toLowerCase(),
        ),
        _GroupSortColumn.amount => a.netBalance.abs().compareTo(
          b.netBalance.abs(),
        ),
      };
      return ascending ? result : -result;
    }

    final blocks = <List<PartyGroupSummary>>[];
    for (final summary in summaries) {
      if (summary.listDepth == 0 || blocks.isEmpty) {
        blocks.add([summary]);
      } else {
        blocks.last.add(summary);
      }
    }
    for (final block in blocks) {
      if (block.length > 2) {
        final children = block.sublist(1)..sort(compare);
        block
          ..removeRange(1, block.length)
          ..addAll(children);
      }
    }
    blocks.sort((a, b) => compare(a.first, b.first));
    return [for (final block in blocks) ...block];
  }

  @override
  Widget build(BuildContext context) {
    final summaries = _sorted(
      _columnFiltered(ref.watch(partyGroupSummariesProvider)),
    );
    final selectedGroup = ref.watch(selectedPartyGroupProvider);
    final searchQuery = ref.watch(partyGroupSearchQueryProvider);
    final isLoading = ref.watch(partyGroupsPageLoadingProvider);
    final showExpandSlot = summaries.any((g) => g.hasSubgroups);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.md,
            AppSpacing.md,
            0,
          ),
          child: InventorySearchField(
            hint: 'Search Group Name',
            initialValue: searchQuery,
            debounceDuration: const Duration(milliseconds: 300),
            onChanged: (query) {
              ref.read(partyGroupSearchQueryProvider.notifier).query = query;
            },
            onDebouncedChanged: (query) {
              ref.read(partyGroupSearchQueryProvider.notifier).query = query;
            },
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        InventoryListHeader(
          height: inventoryListHeaderCompactHeight,
          showColumnSeparators: false,
          includeTrailingSpace: false,
          columns: [
            InventoryListColumn(
              label: 'GROUP NAME',
              sortable: true,
              isSorted: _isSorted(_GroupSortColumn.name),
              sortAscending: _isAscending(_GroupSortColumn.name),
              onSort: () => _toggleSort(_GroupSortColumn.name),
              trailing: TableColumnFilterTrigger(
                config: const ColumnFilter(
                  id: 'group_name',
                  title: 'Group Name',
                  type: FilterType.text,
                  hintText: 'Group name',
                ),
                iconOnly: true,
                initialValue: _nameFilter,
                onApply: (result) => setState(
                  () => _nameFilter =
                      FilterUtils.fromResult(result) as TextColumnFilter?,
                ),
              ),
            ),
            InventoryListColumn(
              label: 'AMOUNT',
              fixedWidth: _groupListAmountHeaderWidth,
              alignEnd: true,
              sortable: true,
              isSorted: _isSorted(_GroupSortColumn.amount),
              sortAscending: _isAscending(_GroupSortColumn.amount),
              onSort: () => _toggleSort(_GroupSortColumn.amount),
              trailing: TableColumnFilterTrigger(
                config: const ColumnFilter(
                  id: 'group_amount',
                  title: 'Amount',
                  type: FilterType.number,
                  hintText: 'Enter amount',
                ),
                iconOnly: true,
                initialValue: _amountFilter,
                onApply: (result) => setState(
                  () => _amountFilter =
                      FilterUtils.fromResult(result) as NumberColumnFilter?,
                ),
              ),
            ),
          ],
        ),
        Expanded(
          child: isLoading
              ? const _PartyGroupListSkeleton()
              : summaries.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: Text(
                      searchQuery.trim().isNotEmpty || _hasColumnFilters
                          ? 'No groups found'
                          : 'No party groups yet. Add your first group.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 14,
                      ),
                    ),
                  ),
                )
              : ListView.builder(
                  itemCount: summaries.length,
                  itemBuilder: (context, index) {
                    final summary = summaries[index];
                    final expandedParents = ref.watch(
                      expandedPartyGroupParentsProvider,
                    );
                    final isParentExpanded =
                        summary.hasSubgroups &&
                        expandedParents.any(
                          (name) =>
                              name.toLowerCase() == summary.name.toLowerCase(),
                        );
                    return _PartyGroupListTile(
                      summary: summary,
                      index: index,
                      isSelected: summary.name == selectedGroup,
                      searchQuery: searchQuery,
                      isParentExpanded: isParentExpanded,
                      showExpandSlot: showExpandSlot,
                      onToggleExpand: summary.hasSubgroups
                          ? () => ref
                                .read(
                                  expandedPartyGroupParentsProvider.notifier,
                                )
                                .toggle(summary.name)
                          : null,
                      onTap: () {
                        ref.read(selectedPartyGroupProvider.notifier).selected =
                            summary.name;
                      },
                      onSecondaryTapDown: (details) => unawaited(
                        PartyGroupActions.showContextMenu(
                          context,
                          ref,
                          groupName: summary.name,
                          globalPosition: details.globalPosition,
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _PartyGroupListSkeleton extends StatelessWidget {
  const _PartyGroupListSkeleton();

  @override
  Widget build(BuildContext context) {
    return Shimmer.fromColors(
      baseColor: Colors.grey.shade300,
      highlightColor: Colors.grey.shade100,
      child: ListView.builder(
        itemCount: 8,
        itemBuilder: (context, index) => Container(
          height: inventoryItemListRowHeight,
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: inventoryCardBorder)),
          ),
          margin: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
        ),
      ),
    );
  }
}

class _PartyGroupListTile extends StatelessWidget {
  const _PartyGroupListTile({
    required this.summary,
    required this.index,
    required this.isSelected,
    required this.searchQuery,
    required this.onTap,
    required this.onSecondaryTapDown,
    this.showExpandSlot = false,
    this.isParentExpanded = false,
    this.onToggleExpand,
  });

  final PartyGroupSummary summary;
  final int index;
  final bool isSelected;
  final String searchQuery;
  final VoidCallback onTap;
  final GestureTapDownCallback onSecondaryTapDown;
  final bool isParentExpanded;
  final bool showExpandSlot;
  final VoidCallback? onToggleExpand;

  @override
  Widget build(BuildContext context) {
    final amountColor = summary.netBalance > 0
        ? inventoryPositiveColor
        : summary.netBalance < 0
        ? inventoryNegativeColor
        : AppColors.textSecondary;
    final amountText = PartyModel.displayOutstanding(summary.netBalance);

    final row = InventoryListTableRow(
      index: index,
      isSelected: isSelected,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
        child: Row(
          children: [
            SizedBox(width: summary.listDepth * 16.0),
            if (showExpandSlot)
              SizedBox(
                width: 24,
                height: 28,
                child: summary.hasSubgroups
                    ? IconButton(
                        onPressed: onToggleExpand,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        icon: Icon(
                          isParentExpanded
                              ? Icons.keyboard_arrow_down
                              : Icons.keyboard_arrow_right,
                          size: 20,
                          color: AppColors.textSecondary,
                        ),
                        tooltip: isParentExpanded
                            ? 'Collapse subgroups'
                            : 'Expand subgroups',
                      )
                    : null,
              ),
            Icon(
              summary.isParentHeader
                  ? Icons.folder_outlined
                  : Icons.groups_outlined,
              size: 16,
              color: Colors.grey.shade500,
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 3,
              child: InventoryHighlightedText(
                text: summary.name,
                query: searchQuery,
                style: InventoryStyles.listCellStyle.copyWith(
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                  color: summary.isParentHeader
                      ? AppColors.textSecondary
                      : null,
                ),
              ),
            ),
            SizedBox(
              width: _groupListAmountHeaderWidth,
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
