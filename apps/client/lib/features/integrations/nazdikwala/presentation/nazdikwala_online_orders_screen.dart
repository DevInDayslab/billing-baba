import 'package:billing_baba/features/integrations/nazdikwala/application/nazdikwala_online_orders_provider.dart';
import 'package:billing_baba/features/integrations/nazdikwala/domain/nazdikwala_online_order_action.dart';
import 'package:billing_baba/features/integrations/nazdikwala/domain/nazdikwala_online_order_models.dart';
import 'package:billing_baba/features/integrations/nazdikwala/presentation/widgets/nazdikwala_online_order_tile.dart';
import 'package:billing_baba/features/integrations/nazdikwala/presentation/widgets/nazdikwala_order_actions.dart';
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
    Future.microtask(_refresh);
  }

  Future<void> _refresh() => ref
      .read(nazdikwalaOnlineOrdersProvider.notifier)
      .refresh(fromNazdikwala: true);

  Future<void> _runAction(
    NazdikwalaOnlineOrder order,
    NazdikwalaOrderAction action,
  ) async {
    final request = await collectNazdikwalaActionRequest(
      context,
      ref,
      order,
      action,
    );
    if (request == null || !mounted) return;
    await _runMutation(
      order.id,
      () => ref
          .read(nazdikwalaOnlineOrdersProvider.notifier)
          .runAction(order.id, request),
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
            onPressed: ordersState.isRefreshing ? null : _refresh,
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
                          onAction: (action) => _runAction(order, action),
                          onFinalize: order.canCreateInvoice
                              ? () => _runMutation(
                                    order.id,
                                    () => ref
                                        .read(nazdikwalaOnlineOrdersProvider
                                            .notifier)
                                        .finalizeOrder(order.id),
                                  )
                              : null,
                        );
                      },
                    ),
    );
  }
}