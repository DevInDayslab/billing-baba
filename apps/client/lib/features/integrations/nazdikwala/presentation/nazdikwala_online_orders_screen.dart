import 'package:billing_baba/features/integrations/nazdikwala/application/nazdikwala_online_orders_provider.dart';
import 'package:billing_baba/features/integrations/nazdikwala/domain/nazdikwala_online_order_fulfillment.dart';
import 'package:billing_baba/features/integrations/nazdikwala/presentation/widgets/nazdikwala_online_order_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class NazdikwalaOnlineOrdersScreen extends ConsumerStatefulWidget {
  const NazdikwalaOnlineOrdersScreen({super.key});

  @override
  ConsumerState<NazdikwalaOnlineOrdersScreen> createState() =>
      _NazdikwalaOnlineOrdersScreenState();
}

class _NazdikwalaOnlineOrdersScreenState
    extends ConsumerState<NazdikwalaOnlineOrdersScreen> {
  String? _mutatingOrderId;

  @override
  void initState() {
    super.initState();
    Future.microtask(
      () => ref.read(nazdikwalaOnlineOrdersProvider.notifier).refresh(),
    );
  }

  Future<void> _runMutation(
    String orderId,
    Future<void> Function() action,
  ) async {
    setState(() => _mutatingOrderId = orderId);
    try {
      await action();
    } catch (error) {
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

  @override
  Widget build(BuildContext context) {
    final ordersState = ref.watch(nazdikwalaOnlineOrdersProvider);
    final orders = ordersState.filteredOrders;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Nazdikwala marketplace orders'),
        actions: [
          IconButton(
            onPressed: ordersState.isRefreshing
                ? null
                : () =>
                    ref.read(nazdikwalaOnlineOrdersProvider.notifier).refresh(),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: ordersState.isLoading
          ? const Center(child: CircularProgressIndicator())
          : ordersState.errorMessage != null && orders.isEmpty
              ? Center(child: Text(ordersState.errorMessage!))
              : orders.isEmpty
                  ? const Center(child: Text('No online orders yet'))
                  : ListView.separated(
                      padding: const EdgeInsets.all(16),
                      itemCount: orders.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 12),
                      itemBuilder: (context, index) {
                        final order = orders[index];
                        final busy = _mutatingOrderId == order.id;
                        return NazdikwalaOnlineOrderTile(
                          order: order,
                          isBusy: busy,
                          onAccept: order.awaitsVendorAcceptance
                              ? () => _runMutation(
                                    order.id,
                                    () => ref
                                        .read(nazdikwalaOnlineOrdersProvider
                                            .notifier)
                                        .acceptOrder(order.id),
                                  )
                              : null,
                          onReject: order.awaitsVendorAcceptance
                              ? () => _runMutation(
                                    order.id,
                                    () => ref
                                        .read(nazdikwalaOnlineOrdersProvider
                                            .notifier)
                                        .rejectOrder(order.id),
                                  )
                              : null,
                          onFinalize: order.canCreateInvoice
                              ? () => _runMutation(
                                    order.id,
                                    () => ref
                                        .read(nazdikwalaOnlineOrdersProvider
                                            .notifier)
                                        .finalizeOrder(order.id),
                                  )
                              : null,
                          onFulfillment: order.status == 'accepted' &&
                                  !order.canCreateInvoice
                              ? (action) => _runMutation(
                                    order.id,
                                    () {
                                      final notifier = ref.read(
                                        nazdikwalaOnlineOrdersProvider.notifier,
                                      );
                                      return switch (action.kind) {
                                        NazdikwalaFulfillmentMutationKind
                                            .toStatus =>
                                          notifier.fulfillOrder(
                                            order.id,
                                            toStatus: action.toStatus,
                                          ),
                                        NazdikwalaFulfillmentMutationKind
                                            .assignPlatformDelivery =>
                                          notifier.fulfillOrder(
                                            order.id,
                                            assignPlatformDelivery: true,
                                          ),
                                      };
                                    },
                                  )
                              : null,
                        );
                      },
                    ),
    );
  }
}