import 'package:billing_baba/features/subscription/application/subscription_server_pricing.dart';
import 'package:billing_baba/features/subscription/domain/models/coupon_preview.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('CouponPreview.fromJson', () {
    test('parses an accepted coupon', () {
      final preview = CouponPreview.fromJson({
        'valid': true,
        'code': 'LAUNCH20',
        'discountPercent': 20,
        'originalAmount': '999.00',
        'discountAmount': '199.80',
        'payableAmount': '799.20',
        'payablePaise': 79920,
      });
      expect(preview.isValid, isTrue);
      expect(preview.code, 'LAUNCH20');
      expect(preview.discountAmount, 199.8);
      expect(preview.payableAmount, 799.2);
    });

    test('keeps the server reason for a rejected coupon', () {
      final preview = CouponPreview.fromJson({
        'valid': false,
        'reason': 'EXPIRED',
        'message': 'This coupon has expired.',
      });
      expect(preview.isValid, isFalse);
      expect(preview.message, 'This coupon has expired.');
    });
  });

  group('SubscriptionServerPricing.fromPlanAmount', () {
    test('without a coupon the total is the plan price', () {
      final pricing = SubscriptionServerPricing.fromPlanAmount(999);
      expect(pricing.couponDiscount, 0);
      expect(pricing.total, closeTo(999, 0.001));
    });

    test('total equals price minus the GST-inclusive server discount', () {
      // Server says: 20% off 999 = 199.80 (GST-inclusive).
      final pricing = SubscriptionServerPricing.fromPlanAmount(
        999,
        couponDiscountOnTaxable: 199.8 / 1.18,
      );
      expect(pricing.total, closeTo(799.2, 0.001));
      expect(
        pricing.subtotal + pricing.gstAmount,
        closeTo(pricing.total, 1e-9),
      );
    });

    test('a discount larger than the price never goes negative', () {
      final pricing = SubscriptionServerPricing.fromPlanAmount(
        100,
        couponDiscountOnTaxable: 1000,
      );
      expect(pricing.total, 0);
    });
  });
}
