import 'dart:async';

import 'package:billing_baba/core/router/app_routes.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_split_layout.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_styles.dart';
import 'package:billing_baba/features/parties/application/parties_providers.dart';
import 'package:billing_baba/features/parties/application/party_service.dart';
import 'package:billing_baba/features/parties/presentation/desktop/widgets/add_party_dialog.dart';
import 'package:billing_baba/features/parties/presentation/desktop/widgets/party_detail_panel.dart';
import 'package:billing_baba/features/parties/presentation/desktop/widgets/party_list_panel.dart';
import 'package:billing_baba/features/parties/parties_navigation.dart';
import 'package:billing_baba/features/parties/presentation/desktop/parties_desktop_layout.dart';
import 'package:billing_baba/features/parties/presentation/desktop/widgets/party_page_title_bar.dart';
import 'package:billing_baba/features/parties/presentation/desktop/widgets/party_settings_side_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _compactBreakpoint = 800.0;

Future<void> openDesktopAddPartyDialog(BuildContext context) async {
  await showAddPartyDialog(context);
}

class DesktopPartyDetailsPage extends ConsumerStatefulWidget {
  const DesktopPartyDetailsPage({this.embedded = false, super.key});

  final bool embedded;

  @override
  ConsumerState<DesktopPartyDetailsPage> createState() =>
      _PartyDetailsPageState();
}

class _PartyDetailsPageState extends ConsumerState<DesktopPartyDetailsPage> {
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
    if (!mounted) return;
    await _restorePreferences();
  }

  Future<void> _restorePreferences() async {
    final current = ref.read(partyListFilterProvider);
    if (PartiesNavigation.isBalanceListFilter(current)) {
      await ref
          .read(partyListProvider.notifier)
          .refresh(
            filter: current,
            searchQuery: ref.read(partyBackendSearchProvider),
          );
      return;
    }

    final service = await ref.read(partyServiceProvider.future);
    final remembered = service.readRememberedListFilter();
    final filter = PartiesNavigation.filterForPageRestore(remembered);
    if (!mounted) return;
    if (filter == current) return;
    ref.read(partyListFilterProvider.notifier).filter = filter;
    await ref.read(partyListProvider.notifier).refresh(filter: filter);
  }

  void _clearSelection() {
    ref.read(selectedPartyIdProvider.notifier).selected = null;
    unawaited(
      ref
          .read(partyServiceProvider.future)
          .then(
            (service) => service.rememberSelectedParty(null),
          ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final selectedId = ref.watch(selectedPartyIdProvider);
    final body = LayoutBuilder(
      builder: (context, constraints) {
        final isCompact = constraints.maxWidth < _compactBreakpoint;

        if (isCompact) {
          if (selectedId == null) {
            return _buildInventoryShell(child: const PartyListPanel());
          }
          return _buildInventoryShell(
            child: PartyDetailPanel(
              partyId: selectedId,
              onBack: _clearSelection,
            ),
          );
        }

        return InventorySplitLayout(
          listFlex: partyListPanelFlex,
          detailFlex: partyDetailPanelFlex,
          listPanel: const PartyListPanel(),
          detailPanel: selectedId == null
              ? const InventoryDetailPlaceholder(
                  message: 'Select a party to see details',
                  icon: Icons.people_outline,
                )
              : PartyDetailPanel(partyId: selectedId),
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
                currentRoute: AppRoutes.partyDetails,
                onAddParty: () => openDesktopAddPartyDialog(context),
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
