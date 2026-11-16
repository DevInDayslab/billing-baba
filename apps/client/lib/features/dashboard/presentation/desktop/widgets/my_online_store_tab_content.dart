import 'dart:async';

import 'package:billing_baba/core/routing/app_routes.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/integrations/nazdikwala/application/nazdikwala_integration_provider.dart';
import 'package:billing_baba/features/integrations/nazdikwala/application/nazdikwala_online_orders_provider.dart';
import 'package:billing_baba/features/integrations/nazdikwala/domain/nazdikwala_online_order_fulfillment.dart';
import 'package:billing_baba/features/integrations/nazdikwala/domain/nazdikwala_online_order_models.dart';
import 'package:billing_baba/features/integrations/nazdikwala/presentation/widgets/nazdikwala_online_order_detail_view.dart';
import 'package:billing_baba/features/integrations/nazdikwala/presentation/widgets/nazdikwala_online_orders_table.dart';
import 'package:billing_baba/shared/layout/dashboard_layout.dart';
import 'package:billing_baba/shared/widgets/list_search_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class MyOnlineStoreTabContent extends ConsumerStatefulWidget {
  const MyOnlineStoreTabContent({super.key});

  @override
  ConsumerState<MyOnlineStoreTabContent> createState() =>
      _MyOnlineStoreTabContentState();
}

class _MyOnlineStoreTabContentState
    extends ConsumerState<MyOnlineStoreTabContent> {
  Timer? _refreshTimer;
  String? _mutatingOrderId;
  String _searchQuery = '';
  String? _selectedOrderId;
  bool _isSyncing = false;

  @override
  void initState() {
    super.initState();
    _refreshTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      final phase = ref.read(nazdikwalaIntegrationProvider).phase;
      if (phase == NazdikwalaIntegrationUiPhase.connected) {
        unawaited(ref.read(nazdikwalaOnlineOrdersProvider.notifier).refresh());
      }
    });
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _runMutation(
    String orderId,
    Future<void> Function() action,
  ) async {
    setState(() => _mutatingOrderId = orderId);
    try {
      await action();
    } on Object catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString())),
      );
    } finally {
      if (mounted) {
        setState(() => _mutatingOrderId = null);
      }
    }
  }

  Future<void> _syncStore() async {
    if (_isSyncing) return;
    setState(() => _isSyncing = true);
    try {
      await ref.read(nazdikwalaOnlineOrdersProvider.notifier).refresh();
      await ref.read(nazdikwalaIntegrationProvider.notifier).resync();
    } on Object catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString())),
      );
    } finally {
      if (mounted) {
        setState(() => _isSyncing = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final integration = ref.watch(nazdikwalaIntegrationProvider);
    final ordersState = ref.watch(nazdikwalaOnlineOrdersProvider);

    return LayoutBuilder(
      builder: (context, constraints) {
        final metrics = DashboardLayout.metricsFrom(constraints);
        return DashboardLayoutScope(
          metrics: metrics,
          child: ColoredBox(
            color: AppColors.background,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: switch (integration.phase) {
                NazdikwalaIntegrationUiPhase.disconnected ||
                NazdikwalaIntegrationUiPhase.pairing =>
                  _ConnectNazdikwalaPrompt(integration: integration),
                NazdikwalaIntegrationUiPhase.connected =>
                  _ConnectedStoreView(
                    integration: integration,
                    ordersState: ordersState,
                    searchQuery: _searchQuery,
                    selectedOrderId: _selectedOrderId,
                    isSyncing: _isSyncing || ordersState.isRefreshing,
                    mutatingOrderId: _mutatingOrderId,
                    onSearchChanged: (value) =>
                        setState(() => _searchQuery = value),
                    onSelectOrder: (id) => setState(() => _selectedOrderId = id),
                    onBackToOrders: () => setState(() => _selectedOrderId = null),
                    onSync: _syncStore,
                    onOpenSettings: () =>
                        context.push(AppRoutes.settingsIntegrationsNazdikwala),
                    onBucket: (bucket) => ref
                        .read(nazdikwalaOnlineOrdersProvider.notifier)
                        .setBucket(bucket),
                    onAccept: (id) => _runMutation(
                      id,
                      () => ref
                          .read(nazdikwalaOnlineOrdersProvider.notifier)
                          .acceptOrder(id),
                    ),
                    onReject: (id) => _runMutation(
                      id,
                      () => ref
                          .read(nazdikwalaOnlineOrdersProvider.notifier)
                          .rejectOrder(id),
                    ),
                    onFinalize: (id) => _runMutation(
                      id,
                      () => ref
                          .read(nazdikwalaOnlineOrdersProvider.notifier)
                          .finalizeOrder(id),
                    ),
                    onFulfillment: (id, action) => _runMutation(
                      id,
                      () {
                        final notifier = ref.read(
                          nazdikwalaOnlineOrdersProvider.notifier,
                        );
                        return switch (action.kind) {
                          NazdikwalaFulfillmentMutationKind.toStatus =>
                            notifier.fulfillOrder(
                              id,
                              toStatus: action.toStatus,
                            ),
                          NazdikwalaFulfillmentMutationKind
                              .assignPlatformDelivery =>
                            notifier.fulfillOrder(
                              id,
                              assignPlatformDelivery: true,
                            ),
                        };
                      },
                    ),
                  ),
              },
            ),
          ),
        );
      },
    );
  }
}

class _ConnectNazdikwalaPrompt extends ConsumerWidget {
  const _ConnectNazdikwalaPrompt({required this.integration});

  final NazdikwalaIntegrationState integration;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isPairing = integration.phase == NazdikwalaIntegrationUiPhase.pairing;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: AppColors.tabActiveTint,
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Icon(
                LucideIcons.store,
                size: 32,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'My Online Store',
              style: AppTypography.inter(
                fontSize: 22,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              isPairing
                  ? 'Finish linking Nazdikwala in Settings to receive marketplace orders here.'
                  : 'Connect your Nazdikwala vendor store to manage online orders, accept them, and create invoices.',
              textAlign: TextAlign.center,
              style: AppTypography.inter(
                fontSize: 14,
                color: AppColors.textSecondary,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 28),
            FilledButton.icon(
              onPressed: () =>
                  context.push(AppRoutes.settingsIntegrationsNazdikwala),
              icon: const Icon(LucideIcons.link, size: 18),
              label: Text(isPairing ? 'View connection' : 'Connect Nazdikwala'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ConnectedStoreView extends StatelessWidget {
  const _ConnectedStoreView({
    required this.integration,
    required this.ordersState,
    required this.searchQuery,
    required this.selectedOrderId,
    required this.isSyncing,
    required this.mutatingOrderId,
    required this.onSearchChanged,
    required this.onSelectOrder,
    required this.onBackToOrders,
    required this.onSync,
    required this.onOpenSettings,
    required this.onBucket,
    required this.onAccept,
    required this.onReject,
    required this.onFinalize,
    required this.onFulfillment,
  });

  final NazdikwalaIntegrationState integration;
  final NazdikwalaOnlineOrdersState ordersState;
  final String searchQuery;
  final String? selectedOrderId;
  final bool isSyncing;
  final String? mutatingOrderId;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<String> onSelectOrder;
  final VoidCallback onBackToOrders;
  final VoidCallback onSync;
  final VoidCallback onOpenSettings;
  final ValueChanged<NazdikwalaOnlineStoreBucket> onBucket;
  final Future<void> Function(String id) onAccept;
  final Future<void> Function(String id) onReject;
  final Future<void> Function(String id) onFinalize;
  final Future<void> Function(
    String id,
    NazdikwalaFulfillmentAction action,
  ) onFulfillment;

  @override
  Widget build(BuildContext context) {
    final visibleOrders = ordersState.filteredOrders
        .where((o) => _matchesSearch(o, searchQuery))
        .toList()
      ..sort(
        (a, b) => _compareOrdersForBucket(ordersState.bucket, a, b),
      );

    NazdikwalaOnlineOrder? selectedOrder;
    if (selectedOrderId != null) {
      for (final order in ordersState.orders) {
        if (order.id == selectedOrderId) {
          selectedOrder = order;
          break;
        }
      }
    }

    final Widget ordersBody;
    if (ordersState.isLoading) {
      ordersBody = const Center(child: CircularProgressIndicator());
    } else if (selectedOrder != null) {
      final order = selectedOrder;
      ordersBody = NazdikwalaOnlineOrderDetailView(
        order: order,
        isBusy: mutatingOrderId == order.id,
        onBack: onBackToOrders,
        onAccept: order.awaitsVendorAcceptance
            ? () => onAccept(order.id)
            : null,
        onReject: order.awaitsVendorAcceptance
            ? () => onReject(order.id)
            : null,
        onFinalize:
            order.canCreateInvoice ? () => onFinalize(order.id) : null,
        onFulfillment: order.status == 'accepted' && !order.canCreateInvoice
            ? (action) => onFulfillment(order.id, action)
            : null,
      );
    } else if (visibleOrders.isEmpty) {
      ordersBody = const _EmptyOrders();
    } else {
      ordersBody = NazdikwalaOnlineOrdersTable(
        orders: visibleOrders,
        onOpen: (order) => onSelectOrder(order.id),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (selectedOrder == null) ...[
          _OrdersPageHeader(
            isSyncing: isSyncing,
            storeLabel: integration.status?.nazdikwalaVendorName,
            newOrderCount: ordersState.newOrdersCount,
            onSync: onSync,
            onOpenNotificationSettings: onOpenSettings,
          ),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: ListSearchField(
              hint: 'Search order ID, customer or amount…',
              onChanged: onSearchChanged,
            ),
          ),
          _OrderBucketFilters(
            selected: ordersState.bucket,
            onSelected: onBucket,
          ),
        ],
        if (ordersState.errorMessage != null) ...[
          const SizedBox(height: 12),
          Text(
            ordersState.errorMessage!,
            style: AppTypography.inter(fontSize: 13, color: AppColors.error),
          ),
        ],
        const SizedBox(height: 10),
        Expanded(child: ordersBody),
      ],
    );
  }

  static int _compareOrdersForBucket(
    NazdikwalaOnlineStoreBucket bucket,
    NazdikwalaOnlineOrder a,
    NazdikwalaOnlineOrder b,
  ) {
    if (bucket == NazdikwalaOnlineStoreBucket.active ||
        bucket == NazdikwalaOnlineStoreBucket.newOrders) {
      return b.receivedAt.compareTo(a.receivedAt);
    }
    final rank = switch (a.status) {
      'accepted' => 0,
      'completed' || 'finalized' || 'invoiced' => 1,
      'rejected' => 2,
      _ => 3,
    };
    final otherRank = switch (b.status) {
      'accepted' => 0,
      'completed' || 'finalized' || 'invoiced' => 1,
      'rejected' => 2,
      _ => 3,
    };
    final byStatus = rank.compareTo(otherRank);
    if (byStatus != 0) return byStatus;
    return b.receivedAt.compareTo(a.receivedAt);
  }

  static bool _matchesSearch(NazdikwalaOnlineOrder order, String query) {
    if (query.trim().isEmpty) return true;
    final q = query.trim().toLowerCase();
    return order.displayOrderNumber.toLowerCase().contains(q) ||
        order.displayCustomerName.toLowerCase().contains(q) ||
        order.displayTotalAmount.toLowerCase().contains(q) ||
        order.totalAmount.contains(q);
  }
}

class _OrdersPageHeader extends StatelessWidget {
  const _OrdersPageHeader({
    required this.isSyncing,
    required this.storeLabel,
    required this.newOrderCount,
    required this.onSync,
    required this.onOpenNotificationSettings,
  });

  final bool isSyncing;
  final String? storeLabel;
  final int newOrderCount;
  final VoidCallback onSync;
  final VoidCallback onOpenNotificationSettings;

  static const _accent = Color(0xFFF97316);

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Orders',
                style: AppTypography.inter(
                  fontSize: 28,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Accept, pack, and fulfill the same orders as the vendor app.',
                style: AppTypography.inter(
                  fontSize: 14,
                  color: AppColors.textSecondary,
                  height: 1.4,
                ),
              ),
              if (storeLabel != null && storeLabel!.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  storeLabel!,
                  style: AppTypography.inter(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ],
          ),
        ),
        Stack(
          clipBehavior: Clip.none,
          children: [
            IconButton(
              tooltip: 'Order alerts',
              onPressed: onOpenNotificationSettings,
              icon: const Icon(LucideIcons.bell, size: 20),
            ),
            if (newOrderCount > 0)
              Positioned(
                top: 6,
                right: 6,
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: const BoxDecoration(
                    color: _accent,
                    shape: BoxShape.circle,
                  ),
                  constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
                  child: Text(
                    '$newOrderCount',
                    textAlign: TextAlign.center,
                    style: AppTypography.inter(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(width: 4),
        OutlinedButton.icon(
          onPressed: isSyncing ? null : onSync,
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            side: const BorderSide(color: AppColors.divider),
          ),
          icon: isSyncing
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(LucideIcons.refreshCw, size: 16),
          label: const Text('Sync'),
        ),
      ],
    );
  }
}

class _OrderBucketFilters extends StatelessWidget {
  const _OrderBucketFilters({
    required this.selected,
    required this.onSelected,
  });

  final NazdikwalaOnlineStoreBucket selected;
  final ValueChanged<NazdikwalaOnlineStoreBucket> onSelected;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 10,
      runSpacing: 8,
      children: [
        _FilterPill(
          label: 'Active',
          selected: selected == NazdikwalaOnlineStoreBucket.active,
          onTap: () => onSelected(NazdikwalaOnlineStoreBucket.active),
        ),
        _FilterPill(
          label: 'New',
          selected: selected == NazdikwalaOnlineStoreBucket.newOrders,
          onTap: () => onSelected(NazdikwalaOnlineStoreBucket.newOrders),
        ),
        _FilterPill(
          label: 'Completed',
          selected: selected == NazdikwalaOnlineStoreBucket.completed,
          onTap: () => onSelected(NazdikwalaOnlineStoreBucket.completed),
        ),
        _FilterPill(
          label: 'All',
          selected: selected == NazdikwalaOnlineStoreBucket.all,
          onTap: () => onSelected(NazdikwalaOnlineStoreBucket.all),
        ),
      ],
    );
  }
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  static const _accent = Color(0xFFF97316);

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      shape: StadiumBorder(
        side: BorderSide(
          color: selected
              ? _accent.withValues(alpha: 0.55)
              : AppColors.divider,
          width: selected ? 1.5 : 1,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(24),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          child: Text(
            label,
            style: AppTypography.inter(
              fontSize: 14,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              color: selected ? _accent : AppColors.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyOrders extends StatelessWidget {
  const _EmptyOrders();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: AppColors.chipBackground,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              LucideIcons.inbox,
              size: 28,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'No orders in this view',
            style: AppTypography.inter(
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Try the other tab or change your search. New marketplace orders show up here and in notifications.',
            textAlign: TextAlign.center,
            style: AppTypography.inter(
              fontSize: 13,
              color: AppColors.textSecondary,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}