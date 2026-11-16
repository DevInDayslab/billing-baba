import 'dart:async';

import 'package:billing_baba/core/routing/app_routes.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/integrations/nazdikwala/application/nazdikwala_integration_provider.dart';
import 'package:billing_baba/features/integrations/nazdikwala/application/nazdikwala_online_orders_provider.dart';
import 'package:billing_baba/features/integrations/nazdikwala/domain/nazdikwala_online_order_fulfillment.dart';
import 'package:billing_baba/features/integrations/nazdikwala/domain/nazdikwala_online_order_models.dart';
import 'package:billing_baba/features/integrations/nazdikwala/presentation/widgets/nazdikwala_online_order_tile.dart';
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
                    isSyncing: _isSyncing || ordersState.isRefreshing,
                    mutatingOrderId: _mutatingOrderId,
                    onSearchChanged: (value) =>
                        setState(() => _searchQuery = value),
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
    required this.isSyncing,
    required this.mutatingOrderId,
    required this.onSearchChanged,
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
  final bool isSyncing;
  final String? mutatingOrderId;
  final ValueChanged<String> onSearchChanged;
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _PageToolbar(
          isSyncing: isSyncing,
          storeLabel: integration.status?.nazdikwalaVendorName,
          onSearchChanged: onSearchChanged,
          onSync: onSync,
          onOpenNotificationSettings: onOpenSettings,
        ),
        const SizedBox(height: 10),
        _StorePulseStrip(
          active: ordersState.activeCount,
          pending: ordersState.pendingCount,
          inFulfillment: ordersState.inFulfillmentCount,
          completed: ordersState.completedCount,
        ),
        const SizedBox(height: 10),
        _OrderBucketFilters(
          selected: ordersState.bucket,
          activeCount: ordersState.activeCount,
          completedCount: ordersState.completedCount,
          onSelected: onBucket,
        ),
        if (ordersState.errorMessage != null) ...[
          const SizedBox(height: 12),
          Text(
            ordersState.errorMessage!,
            style: AppTypography.inter(fontSize: 13, color: AppColors.error),
          ),
        ],
        const SizedBox(height: 10),
        Expanded(
          child: ordersState.isLoading
              ? const Center(child: CircularProgressIndicator())
              : visibleOrders.isEmpty
                  ? const _EmptyOrders()
                  : ListView.separated(
                      padding: const EdgeInsets.only(bottom: 8),
                      itemCount: visibleOrders.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (context, index) {
                        final order = visibleOrders[index];
                        final busy = mutatingOrderId == order.id;
                        return NazdikwalaOnlineOrderTile(
                          order: order,
                          isBusy: busy,
                          onAccept: order.awaitsVendorAcceptance
                              ? () => onAccept(order.id)
                              : null,
                          onReject: order.awaitsVendorAcceptance
                              ? () => onReject(order.id)
                              : null,
                          onFinalize: order.canCreateInvoice
                              ? () => onFinalize(order.id)
                              : null,
                          onFulfillment: order.status == 'accepted' &&
                                  !order.canCreateInvoice
                              ? (action) => onFulfillment(order.id, action)
                              : null,
                        );
                      },
                    ),
        ),
      ],
    );
  }

  static int _compareOrdersForBucket(
    NazdikwalaOnlineStoreBucket bucket,
    NazdikwalaOnlineOrder a,
    NazdikwalaOnlineOrder b,
  ) {
    if (bucket == NazdikwalaOnlineStoreBucket.active) {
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

class _PageToolbar extends StatelessWidget {
  const _PageToolbar({
    required this.isSyncing,
    required this.storeLabel,
    required this.onSearchChanged,
    required this.onSync,
    required this.onOpenNotificationSettings,
  });

  final bool isSyncing;
  final String? storeLabel;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onSync;
  final VoidCallback onOpenNotificationSettings;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: ListSearchField(
            hint: 'Search order ID, customer or amount…',
            onChanged: onSearchChanged,
          ),
        ),
        const SizedBox(width: 10),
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
        const SizedBox(width: 6),
        PopupMenuButton<String>(
          tooltip: 'More',
          icon: const Icon(LucideIcons.ellipsisVertical, size: 18),
          onSelected: (value) {
            if (value == 'notifications') onOpenNotificationSettings();
          },
          itemBuilder: (context) => [
            PopupMenuItem(
              value: 'notifications',
              child: Row(
                children: [
                  const Icon(LucideIcons.bell, size: 16),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Order alerts',
                          style: AppTypography.inter(fontSize: 13),
                        ),
                        if (storeLabel != null && storeLabel!.isNotEmpty)
                          Text(
                            storeLabel!,
                            style: AppTypography.inter(
                              fontSize: 11,
                              color: AppColors.textSecondary,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _StorePulseStrip extends StatelessWidget {
  const _StorePulseStrip({
    required this.active,
    required this.pending,
    required this.inFulfillment,
    required this.completed,
  });

  final int active;
  final int pending;
  final int inFulfillment;
  final int completed;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.divider),
      ),
      child: Row(
        children: [
          if (pending > 0) ...[
            _PulseStat(
              label: 'New',
              value: pending,
              accent: AppColors.warning,
              showDot: true,
            ),
            const _StripDivider(),
          ],
          if (inFulfillment > 0) ...[
            _PulseStat(
              label: 'In progress',
              value: inFulfillment,
              accent: AppColors.primary,
            ),
            const _StripDivider(),
          ],
          _PulseStat(
            label: active == 0 ? 'Nothing active' : 'Active total',
            value: active,
            accent: AppColors.textPrimary,
            muted: active == 0,
          ),
          const Spacer(),
          Text(
            '$completed completed',
            style: AppTypography.inter(
              fontSize: 12,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _StripDivider extends StatelessWidget {
  const _StripDivider();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 28,
      margin: const EdgeInsets.symmetric(horizontal: 12),
      color: AppColors.divider,
    );
  }
}

class _PulseStat extends StatelessWidget {
  const _PulseStat({
    required this.label,
    required this.value,
    required this.accent,
    this.showDot = false,
    this.muted = false,
  });

  final String label;
  final int value;
  final Color accent;
  final bool showDot;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showDot) ...[
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
        ],
        Text(
          muted ? label : '$value $label',
          style: AppTypography.inter(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: muted ? AppColors.textSecondary : accent,
          ),
        ),
      ],
    );
  }
}

class _OrderBucketFilters extends StatelessWidget {
  const _OrderBucketFilters({
    required this.selected,
    required this.activeCount,
    required this.completedCount,
    required this.onSelected,
  });

  final NazdikwalaOnlineStoreBucket selected;
  final int activeCount;
  final int completedCount;
  final ValueChanged<NazdikwalaOnlineStoreBucket> onSelected;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _FilterPill(
          label: 'Active ($activeCount)',
          selected: selected == NazdikwalaOnlineStoreBucket.active,
          showAttentionDot: activeCount > 0,
          onTap: () => onSelected(NazdikwalaOnlineStoreBucket.active),
        ),
        const SizedBox(width: 8),
        _FilterPill(
          label: 'Completed ($completedCount)',
          selected: selected == NazdikwalaOnlineStoreBucket.completed,
          onTap: () => onSelected(NazdikwalaOnlineStoreBucket.completed),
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
    this.showAttentionDot = false,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final bool showAttentionDot;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.tabActiveTint : AppColors.surface,
      shape: StadiumBorder(
        side: BorderSide(
          color: selected ? AppColors.primary.withValues(alpha: 0.35) : AppColors.divider,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(24),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: AppTypography.inter(
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  color: selected ? AppColors.primary : AppColors.textPrimary,
                ),
              ),
              if (showAttentionDot) ...[
                const SizedBox(width: 6),
                Container(
                  width: 7,
                  height: 7,
                  decoration: const BoxDecoration(
                    color: AppColors.warning,
                    shape: BoxShape.circle,
                  ),
                ),
              ],
            ],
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