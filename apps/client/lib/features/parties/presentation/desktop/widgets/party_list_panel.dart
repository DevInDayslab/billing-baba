import 'dart:async';

import 'package:billing_baba/core/constants/storage_keys.dart';
import 'package:billing_baba/core/platform/app_platform.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_async_list.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_list_header.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_list_table_row.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_search_field.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_styles.dart';
import 'package:billing_baba/features/parties/utils/party_search_match.dart';
import 'package:billing_baba/features/parties/application/parties_providers.dart';
import 'package:billing_baba/features/parties/application/party_list_image_warmup.dart';
import 'package:billing_baba/features/parties/application/party_service.dart';
import 'package:billing_baba/features/parties/models/party_list_filter.dart';
import 'package:billing_baba/features/parties/models/party_model.dart';
import 'package:billing_baba/features/parties/presentation/desktop/widgets/party_actions.dart';
import 'package:billing_baba/features/parties/presentation/desktop/widgets/party_avatar.dart';
import 'package:billing_baba/features/parties/presentation/desktop/widgets/party_contact_import_flow.dart';
import 'package:billing_baba/features/parties/presentation/desktop/widgets/party_page_title_bar.dart';
import 'package:billing_baba/features/parties/presentation/widgets/party_name_stack.dart';
import 'package:billing_baba/shared/widgets/app_ellipsis_text.dart';
import 'package:billing_baba/shared/widgets/table_filters/column_filter_trigger.dart';
import 'package:billing_baba/shared/widgets/table_filters/filter_models.dart';
import 'package:billing_baba/shared/widgets/table_filters/filter_result.dart';
import 'package:billing_baba/shared/widgets/table_filters/filter_types.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shimmer/shimmer.dart';

enum PartyListSortColumn { name, amount }

enum _PartyContextAction { edit, delete }

enum PartyListSortDirection { none, ascending, descending }

class _PartyListSortState {
  const _PartyListSortState({
    this.column = PartyListSortColumn.name,
    this.direction = PartyListSortDirection.none,
  });

  final PartyListSortColumn column;
  final PartyListSortDirection direction;

  _PartyListSortState toggle(PartyListSortColumn target) {
    if (column == target) {
      final nextDirection = switch (direction) {
        PartyListSortDirection.none => PartyListSortDirection.ascending,
        PartyListSortDirection.ascending => PartyListSortDirection.descending,
        PartyListSortDirection.descending => PartyListSortDirection.none,
      };
      return _PartyListSortState(column: target, direction: nextDirection);
    }

    return _PartyListSortState(
      column: target,
      direction: PartyListSortDirection.ascending,
    );
  }

  bool isSorted(PartyListSortColumn target) =>
      column == target && direction != PartyListSortDirection.none;

  bool isAscending(PartyListSortColumn target) =>
      column == target && direction == PartyListSortDirection.ascending;
}

/// Fixed width for the Amount column in the Parties left list header.
const partyListAmountHeaderWidth = 120.0;

/// Inset so long currency values do not clip against the list panel edge.
const partyListAmountCellRightInset = AppSpacing.sm;

const _partyListFilterConfig = ColumnFilter(
  id: 'party_status',
  title: 'Filter parties',
  type: FilterType.singleSelect,
  searchable: false,
  values: [
    'Active',
    'Inactive',
    'To Pay',
    'To Receive',
  ],
);

class PartyListPanel extends ConsumerStatefulWidget {
  const PartyListPanel({super.key});

  @override
  ConsumerState<PartyListPanel> createState() => _PartyListPanelState();
}

class _PartyListPanelState extends ConsumerState<PartyListPanel> {
  Timer? _debounce;
  _PartyListSortState _sort = const _PartyListSortState();
  var _contactImportBannerVisible = false;
  var _contactImportBannerLoaded = false;

  @override
  void initState() {
    super.initState();
    if (AppPlatform.current.isDesktop) {
      unawaited(_loadContactImportBannerVisibility());
    }
  }

  Future<void> _loadContactImportBannerVisibility() async {
    final prefs = await SharedPreferences.getInstance();
    final dismissed =
        prefs.getBool(StorageKeys.partyContactImportBannerDismissed) ?? false;
    if (!mounted) return;
    setState(() {
      _contactImportBannerVisible = !dismissed;
      _contactImportBannerLoaded = true;
    });
  }

  Future<void> _dismissContactImportBanner() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(StorageKeys.partyContactImportBannerDismissed, true);
    if (!mounted) return;
    setState(() => _contactImportBannerVisible = false);
  }

  Future<void> _openPartyContactImport() async {
    await _dismissContactImportBanner();
    if (!mounted) return;
    await startDesktopPartyContactImport(context, ref);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  /// Search filters the already-loaded list in memory (see [build]); it must
  /// not re-fetch the whole party table on every query change.
  void _onSearchChanged(String query) {
    ref.read(partySearchQueryProvider.notifier).query = query;
    // A query pushed from elsewhere (e.g. global search) pre-filters the
    // provider; clear it once so in-panel searching sees the full list.
    if (ref.read(partyBackendSearchProvider).isNotEmpty) {
      ref.read(partyBackendSearchProvider.notifier).query = '';
    }
  }

  Future<void> _onFilterSelected(PartyListFilter filter) async {
    ref.read(partyListFilterProvider.notifier).filter = filter;
    final service = await ref.read(partyServiceProvider.future);
    await service.rememberListFilter(filter);
    await ref.read(partyListProvider.notifier).refresh(filter: filter);
  }

  void _toggleSort(PartyListSortColumn column) {
    setState(() => _sort = _sort.toggle(column));
  }

  List<PartyModel> _sortedParties(
    List<PartyModel> parties,
    Map<String, double>? outstandingIndex,
  ) {
    if (_sort.direction == PartyListSortDirection.none) {
      final sorted = List<PartyModel>.from(parties)
        ..sort(
          (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
        );
      return sorted;
    }

    final ascending = _sort.direction == PartyListSortDirection.ascending;
    final sorted = List<PartyModel>.from(parties)
      ..sort((a, b) {
        final comparison = switch (_sort.column) {
          PartyListSortColumn.name => a.name.toLowerCase().compareTo(
            b.name.toLowerCase(),
          ),
          PartyListSortColumn.amount =>
            projectedPartyBalance(a, outstandingIndex).abs().compareTo(
              projectedPartyBalance(b, outstandingIndex).abs(),
            ),
        };
        return ascending ? comparison : -comparison;
      });
    return sorted;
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
    final action = await showMenu<_PartyContextAction>(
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
          value: _PartyContextAction.edit,
          child: Row(
            children: [
              Icon(Icons.edit_outlined, size: 18),
              SizedBox(width: 10),
              Text('Edit'),
            ],
          ),
        ),
        PopupMenuItem(
          value: _PartyContextAction.delete,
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
      case _PartyContextAction.edit:
        await PartyActions.edit(context, ref, party);
      case _PartyContextAction.delete:
        // Deletes when the party has no activity; otherwise offers to mark it
        // inactive (decided by the delete-status check inside the flow).
        await PartyActions.delete(context, ref, party);
    }
  }

  Future<void> _onRefresh() {
    final activeFilter = ref.read(partyListFilterProvider);
    return ref
        .read(partyListProvider.notifier)
        .refresh(filter: activeFilter);
  }

  @override
  Widget build(BuildContext context) {
    final partiesAsync = ref.watch(partyListProvider);
    final outstandingIndex = ref.watch(partyOutstandingIndexProvider).value;
    final activeFilter = ref.watch(partyListFilterProvider);
    final fallbackParties = ref.watch(partiesListProvider);
    final rawParties = partiesAsync.asData?.value;
    final searchQuery = ref.watch(partySearchQueryProvider);
    final queryWords = PartySearchMatch.queryWords(searchQuery);
    final sourceParties =
        rawParties ??
        (activeFilter == PartyListFilter.toReceive ||
                activeFilter == PartyListFilter.toPay
            ? const <PartyModel>[]
            : fallbackParties);
    final parties = _sortedParties(
      queryWords.isEmpty
          ? sourceParties
          : sourceParties
                .where(
                  (party) => PartySearchMatch.matchesFields(
                    queryWords: queryWords,
                    fields: [
                      party.name,
                      party.legalName,
                      party.alias,
                      party.additionalField1,
                      party.phone,
                      ...party.additionalPhones,
                      party.gstin,
                      party.email,
                      party.partyGroup,
                    ],
                  ),
                )
                .toList(),
      outstandingIndex,
    );
    final selectedId = ref.watch(selectedPartyIdProvider);
    final usingCache = ref.watch(partiesUsingCacheProvider);
    final isFiltered =
        activeFilter != PartyListFilter.all || searchQuery.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (usingCache)
          const Padding(
            padding: EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.sm,
              AppSpacing.md,
              0,
            ),
            child: _OfflineBanner(),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.md,
            AppSpacing.md,
            0,
          ),
          child: Row(
            children: [
              Expanded(
                child: InventorySearchField(
                  hint: 'Search Party Name',
                  initialValue: searchQuery,
                  debounceDuration: const Duration(milliseconds: 300),
                  onChanged: _onSearchChanged,
                  onDebouncedChanged: _onSearchChanged,
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              const PartyMoreMenu(),
            ],
          ),
        ),
        if (AppPlatform.current.isDesktop &&
            _contactImportBannerLoaded &&
            _contactImportBannerVisible) ...[
          const SizedBox(height: AppSpacing.sm),
          _PartyContactImportBanner(
            onTap: () => unawaited(_openPartyContactImport()),
            onDismiss: () => unawaited(_dismissContactImportBanner()),
          ),
        ],
        const SizedBox(height: 14),
        InventoryListHeader(
          height: inventoryListHeaderCompactHeight,
          showColumnSeparators: false,
          includeTrailingSpace: false,
          columns: [
            InventoryListColumn(
              label: 'PARTY NAME',
              sortable: true,
              isSorted: _sort.isSorted(PartyListSortColumn.name),
              sortAscending: _sort.isAscending(PartyListSortColumn.name),
              onSort: () => _toggleSort(PartyListSortColumn.name),
            ),
            InventoryListColumn(
              label: 'AMOUNT',
              fixedWidth: partyListAmountHeaderWidth,
              alignEnd: true,
              leading: TableColumnFilterTrigger(
                config: _partyListFilterConfig,
                iconOnly: true,
                alignment: Alignment.centerRight,
                initialValue: _toSelectFilter(activeFilter),
                onApply: (result) =>
                    _onFilterSelected(_fromSelectFilter(result)),
              ),
              sortable: true,
              isSorted: _sort.isSorted(PartyListSortColumn.amount),
              sortAscending: _sort.isAscending(PartyListSortColumn.amount),
              onSort: () => _toggleSort(PartyListSortColumn.amount),
            ),
          ],
        ),
        Expanded(
          child: partiesAsync.isLoading && parties.isEmpty
              ? const _PartyListSkeleton()
              : InventoryAsyncList<PartyModel>(
                  asyncValue: partiesAsync,
                  items: parties,
                  onRefresh: _onRefresh,
                  emptyMessage: isFiltered
                      ? 'No parties found'
                      : 'No parties yet. Add your first party.',
                  itemBuilder: (context, party, index) {
                    if (index == 0) {
                      ref
                          .read(partyListImageWarmupProvider)
                          .warmParties(parties);
                    }
                    return _PartyListTile(
                      party: party,
                      displayBalance: projectedPartyBalance(
                        party,
                        outstandingIndex,
                      ),
                      index: index,
                      isSelected: party.id == selectedId,
                      searchQuery: searchQuery,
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

SelectColumnFilter? _toSelectFilter(PartyListFilter filter) {
  if (filter == PartyListFilter.all) return null;
  return SelectColumnFilter(value: filter.label);
}

PartyListFilter _fromSelectFilter(FilterResult? result) {
  if (result == null || !result.isActive) return PartyListFilter.all;
  if (result is SelectFilterResult) {
    final value = result.filter.value;
    return PartyListFilter.values.firstWhere(
      (filter) => filter.label == value,
      orElse: () => PartyListFilter.all,
    );
  }
  return PartyListFilter.all;
}

class _PartyListTile extends StatelessWidget {
  const _PartyListTile({
    required this.party,
    required this.displayBalance,
    required this.index,
    required this.isSelected,
    required this.searchQuery,
    required this.onTap,
    required this.onDoubleTap,
    required this.onSecondaryTapDown,
  });

  final PartyModel party;
  final double displayBalance;
  final int index;
  final bool isSelected;
  final String searchQuery;
  final VoidCallback onTap;
  final VoidCallback onDoubleTap;
  final GestureTapDownCallback onSecondaryTapDown;

  @override
  Widget build(BuildContext context) {
    final amountColor = displayBalance > 0
        ? inventoryPositiveColor
        : displayBalance < 0
        ? inventoryNegativeColor
        : AppColors.textSecondary;
    final amountText = PartyModel.displayOutstanding(displayBalance);
    final row = InventoryListTableRow(
      index: index,
      isSelected: isSelected,
      onTap: onTap,
      onDoubleTap: onDoubleTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
        child: Row(
          children: [
            PartyAvatar(
              key: ValueKey(
                'party-avatar-${party.id}-${party.profileMediaAssetId ?? party.profileImageUrl ?? 'none'}',
              ),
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
                searchQuery: searchQuery,
                nameStyle: InventoryStyles.listCellStyle.copyWith(
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                  color: party.isActive
                      ? AppColors.textPrimary
                      : AppColors.textSecondary,
                ),
              ),
            ),
            SizedBox(
              width: partyListAmountHeaderWidth,
              child: Padding(
                padding: const EdgeInsets.only(
                  right: partyListAmountCellRightInset,
                ),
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

class _PartyListSkeleton extends StatelessWidget {
  const _PartyListSkeleton();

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

class _PartyContactImportBanner extends StatelessWidget {
  const _PartyContactImportBanner({
    required this.onTap,
    required this.onDismiss,
  });

  final VoidCallback onTap;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFF2E7D32),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: onTap,
              child: const Padding(
                padding: EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.sm,
                  AppSpacing.xs,
                  AppSpacing.sm,
                ),
                child: Text(
                  'Easily convert your Google contacts into parties',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
              ),
            ),
          ),
          IconButton(
            onPressed: onDismiss,
            tooltip: 'Dismiss',
            padding: const EdgeInsets.all(AppSpacing.sm),
            constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
            icon: const Icon(Icons.close, color: Colors.white, size: 20),
          ),
        ],
      ),
    );
  }
}

class _OfflineBanner extends StatelessWidget {
  const _OfflineBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: Colors.orange.shade50,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: Colors.orange.shade200),
      ),
      child: Text(
        'Working offline · Showing locally synchronized data.',
        style: TextStyle(color: Colors.orange.shade900, fontSize: 12),
      ),
    );
  }
}
