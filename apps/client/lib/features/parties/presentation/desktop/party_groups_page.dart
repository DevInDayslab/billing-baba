import 'dart:async';

import 'package:billing_baba/core/router/app_routes.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_split_layout.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_styles.dart';
import 'package:billing_baba/features/parties/application/parties_providers.dart';
import 'package:billing_baba/features/parties/application/party_groups_provider.dart';
import 'package:billing_baba/features/parties/models/party_group_entry.dart';
import 'package:billing_baba/features/parties/utils/party_group_registry.dart';
import 'package:billing_baba/features/parties/application/party_service.dart';
import 'package:billing_baba/features/parties/presentation/desktop/widgets/party_group_detail_panel.dart';
import 'package:billing_baba/features/parties/presentation/desktop/widgets/party_group_list_panel.dart';
import 'package:billing_baba/features/parties/presentation/desktop/parties_desktop_layout.dart';
import 'package:billing_baba/features/parties/presentation/desktop/widgets/party_page_title_bar.dart';
import 'package:billing_baba/features/parties/presentation/desktop/widgets/party_settings_side_panel.dart';
import 'package:billing_baba/features/parties/presentation/desktop/widgets/party_group_dialog_actions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _compactBreakpoint = 800.0;

bool _registryContainsSelection(List<PartyGroupEntry> entries, String? name) {
  if (name == null) return false;
  return entries.any((entry) => entry.name == name);
}

class DesktopPartyGroupsPage extends ConsumerStatefulWidget {
  const DesktopPartyGroupsPage({this.embedded = false, super.key});

  final bool embedded;

  @override
  ConsumerState<DesktopPartyGroupsPage> createState() =>
      _PartyGroupsPageState();
}

class _PartyGroupsPageState extends ConsumerState<DesktopPartyGroupsPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_initializePage());
    });
  }

  Future<void> _initializePage() async {
    final partiesAsync = ref.read(partyListProvider);
    if (!partiesAsync.hasValue) {
      await ref.read(partyListProvider.notifier).refresh();
    }
    await ref.read(partyGroupsProvider.notifier).sync();
    await ref.read(allPartiesListProvider.future);
    if (!mounted) return;
    _ensureSelection();
  }

  void _ensureSelection() {
    final selected = ref.read(selectedPartyGroupProvider);
    final groups = ref.read(partyGroupsProvider);
    if (_registryContainsSelection(groups, selected)) return;
    final rows = buildPartyGroupListRows(groups);
    if (rows.isNotEmpty) {
      ref.read(selectedPartyGroupProvider.notifier).selected = rows.first.name;
    }
  }

  void _clearSelection() {
    ref.read(selectedPartyGroupProvider.notifier).selected = null;
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(selectedPartyGroupProvider, (previous, next) {
      if (next == null) return;
      final parent = partyGroupByName(
        ref.read(partyGroupsProvider),
        next,
      )?.parentName;
      if (parent != null) {
        ref.read(expandedPartyGroupParentsProvider.notifier).expand(parent);
      }
    });

    ref.listen(partyGroupsProvider, (previous, next) {
      final selected = ref.read(selectedPartyGroupProvider);
      if (_registryContainsSelection(next, selected)) return;
      final rows = buildPartyGroupListRows(next);
      if (rows.isNotEmpty) {
        ref.read(selectedPartyGroupProvider.notifier).selected =
            rows.first.name;
      } else {
        ref.read(selectedPartyGroupProvider.notifier).selected = null;
      }
    });

    final selectedGroup = ref.watch(selectedPartyGroupProvider);

    final body = LayoutBuilder(
      builder: (context, constraints) {
        final isCompact = constraints.maxWidth < _compactBreakpoint;

        if (isCompact) {
          if (selectedGroup == null) {
            return _buildInventoryShell(child: const PartyGroupListPanel());
          }
          return _buildInventoryShell(
            child: PartyGroupDetailPanel(
              groupName: selectedGroup,
              onBack: _clearSelection,
            ),
          );
        }

        return InventorySplitLayout(
          listFlex: partyListPanelFlex,
          detailFlex: partyDetailPanelFlex,
          listPanel: const PartyGroupListPanel(),
          detailPanel: selectedGroup == null
              ? const InventoryDetailPlaceholder(
                  message: 'Select a group to view parties',
                )
              : PartyGroupDetailPanel(groupName: selectedGroup),
        );
      },
    );

    if (widget.embedded) {
      return body;
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: PartiesDesktopLayout.titleBarPadding,
              child: PartyPageTitleBar(
                currentRoute: AppRoutes.partyGroups,
                onAddGroup: () => openDesktopAddGroupDialog(context, ref),
                onSettingsTap: () => unawaited(
                  showPartySettingsSidePanel(context: context),
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: PartiesDesktopLayout.workspacePadding,
                child: body,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInventoryShell({required Widget child}) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadius.lgBorder,
        border: Border.all(color: inventoryCardBorder),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A000000),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: AppRadius.lgBorder,
        child: child,
      ),
    );
  }
}
