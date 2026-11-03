import 'dart:async';

import 'package:billing_baba/core/providers/api_client_provider.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/licensing/application/account_entitlements_provider.dart';
import 'package:billing_baba/features/subscription/application/create_order_provider.dart';
import 'package:billing_baba/features/subscription/application/subscription_checkout_flow.dart';
import 'package:billing_baba/features/subscription/data/subscription_api.dart';
import 'package:billing_baba/features/subscription/domain/models/subscription_plan_type.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

Future<void> showUpgradePlanSheet(BuildContext context, WidgetRef ref) {
  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (context) => Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: _UpgradePlanSheet(ref: ref),
      ),
    ),
  );
}

class _UpgradePlanSheet extends ConsumerStatefulWidget {
  const _UpgradePlanSheet({required this.ref});

  final WidgetRef ref;

  @override
  ConsumerState<_UpgradePlanSheet> createState() => _UpgradePlanSheetState();
}

class _UpgradePlanSheetState extends ConsumerState<_UpgradePlanSheet> {
  List<PlanCatalogItemDto> _plans = const [];
  PlanCatalogItemDto? _selected;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_loadPlans());
  }

  Future<void> _loadPlans() async {
    try {
      final apiClient = await ref.read(apiClientProvider.future);
      final api = SubscriptionApi(apiClient.dio);
      final plans = await api.fetchPlans();
      if (!mounted) return;
      setState(() {
        _plans = plans;
        _selected = plans.isNotEmpty ? plans.first : null;
        _loading = false;
      });
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _subscribe() async {
    final plan = _selected;
    if (plan == null) return;

    final orderFuture = ref
        .read(createOrderControllerProvider.notifier)
        .createOrder(planId: plan.id);

    await SubscriptionCheckoutFlow.start(
      context,
      ref,
      orderFuture: orderFuture,
      planType: SubscriptionPlanType.pro,
    );

    await ref.read(accountEntitlementsProvider.notifier).refresh();
    if (context.mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final currency = NumberFormat.currency(locale: 'en_IN', symbol: '₹');

    return Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Upgrade your plan',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Subscribe to unlock billing, inventory, POS, and sync across devices.',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          if (_loading) const Center(child: CircularProgressIndicator()),
          if (_error != null)
            Text(_error!, style: const TextStyle(color: AppColors.error)),
          if (!_loading && _error == null) ...[
            DropdownButtonFormField<PlanCatalogItemDto>(
              initialValue: _selected,
              decoration: const InputDecoration(labelText: 'Billing period'),
              items: [
                for (final plan in _plans)
                  DropdownMenuItem(
                    value: plan,
                    child: Text(
                      '${plan.name} — ${currency.format(double.parse(plan.price))}',
                    ),
                  ),
              ],
              onChanged: (value) => setState(() => _selected = value),
            ),
            if (_selected != null) ...[
              const SizedBox(height: AppSpacing.md),
              Text(
                '${currency.format(double.parse(_selected!.price) / (_selected!.durationDays / 30))} / month approx.',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ],
            const SizedBox(height: AppSpacing.lg),
            FilledButton(
              onPressed: _selected == null ? null : _subscribe,
              child: const Text('Subscribe now'),
            ),
          ],
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Continue preview'),
          ),
        ],
      ),
    );
  }
}
