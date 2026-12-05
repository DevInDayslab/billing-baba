import 'package:billing_baba/features/subscription/application/subscription_error_mapper.dart';
import 'package:billing_baba/features/subscription/application/subscription_service_provider.dart';
import 'package:billing_baba/features/subscription/domain/models/create_order_result.dart';
import 'package:billing_baba/features/subscription/domain/models/subscription_plan.dart';
import 'package:billing_baba/features/subscription/domain/models/subscription_plan_type.dart';
import 'package:flutter/foundation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'create_order_provider.g.dart';

@Riverpod(keepAlive: true)
class CreateOrderController extends _$CreateOrderController {
  @override
  AsyncValue<CreateOrderResult?> build() => const AsyncData(null);

  Future<CreateOrderResult?> createOrder({
    required String planId,
    String? couponCode,
  }) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final service = await ref.read(subscriptionServiceProvider.future);
      final result = await service.createOrder(
        planId: planId,
        couponCode: couponCode,
      );
      debugPrint('create-order response: $result');
      return result;
    });
    return state.asData?.value;
  }

  Future<CreateOrderResult?> createOrderForPlanType(
    SubscriptionPlanType planType, {
    String? couponCode,
  }) async {
    final service = await ref.read(subscriptionServiceProvider.future);
    final plans = await service.getPlans();
    SubscriptionPlan? match;
    for (final plan in plans) {
      if (plan.planType == planType) {
        match = plan;
        break;
      }
    }
    if (match == null) return null;
    return createOrder(planId: match.id, couponCode: couponCode);
  }

  String? errorMessage() {
    final error = state.error;
    if (error == null) return null;
    return SubscriptionErrorMapper.messageFor(error);
  }
}
