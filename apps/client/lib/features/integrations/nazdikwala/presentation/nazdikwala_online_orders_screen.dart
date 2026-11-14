import 'package:billing_baba/features/integrations/nazdikwala/application/nazdikwala_integration_provider.dart';
import 'package:billing_baba/features/integrations/nazdikwala/domain/nazdikwala_online_order_models.dart';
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
  List<NazdikwalaOnlineOrder> _orders = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final repo = await ref.read(nazdikwalaIntegrationRepositoryProvider.future);
      final orders = await repo.listOnlineOrders();
      if (!mounted) {
        return;
      }
      setState(() {
        _orders = orders;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Nazdikwala marketplace orders'),
        actions: [
          IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Text(_error!))
              : _orders.isEmpty
                  ? const Center(child: Text('No online orders yet'))
                  : ListView.separated(
                      itemCount: _orders.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final order = _orders[index];
                        return _OnlineOrderTile(
                          order: order,
                          onAccept: () => _mutate(
                            () => ref
                                .read(nazdikwalaIntegrationRepositoryProvider.future)
                                .then((repo) => repo.acceptOnlineOrder(order.id)),
                          ),
                          onReject: () => _mutate(
                            () => ref
                                .read(nazdikwalaIntegrationRepositoryProvider.future)
                                .then((repo) => repo.rejectOnlineOrder(order.id)),
                          ),
                          onFinalize: () => _mutate(
                            () => ref
                                .read(nazdikwalaIntegrationRepositoryProvider.future)
                                .then((repo) => repo.finalizeOnlineOrder(order.id)),
                          ),
                        );
                      },
                    ),
    );
  }

  Future<void> _mutate(Future<void> Function() action) async {
    try {
      await action();
      await _load();
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString())),
      );
    }
  }
}

class _OnlineOrderTile extends StatelessWidget {
  const _OnlineOrderTile({
    required this.order,
    required this.onAccept,
    required this.onReject,
    required this.onFinalize,
  });

  final NazdikwalaOnlineOrder order;
  final VoidCallback onAccept;
  final VoidCallback onReject;
  final VoidCallback onFinalize;

  @override
  Widget build(BuildContext context) {
    final payload = order.orderPayload ?? const {};
    final orderNumber = payload['order_number']?.toString() ?? order.externalOrderId;
    return ListTile(
      title: Text('Order $orderNumber'),
      subtitle: Text(
        'Status: ${order.status} · Total: ₹${order.totalAmount}',
      ),
      trailing: Wrap(
        spacing: 8,
        children: [
          if (order.status == 'pending')
            TextButton(onPressed: onAccept, child: const Text('Accept')),
          if (order.status == 'pending')
            TextButton(onPressed: onReject, child: const Text('Reject')),
          if (order.status == 'accepted')
            FilledButton(onPressed: onFinalize, child: const Text('Invoice')),
        ],
      ),
    );
  }
}