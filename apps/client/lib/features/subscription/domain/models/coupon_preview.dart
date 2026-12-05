/// Server answer to "what would this coupon do to this plan?".
///
/// Amounts are GST-inclusive rupees, the same basis as the plan price: the
/// server applies the percentage to the price Razorpay would charge.
class CouponPreview {
  const CouponPreview.valid({
    required this.code,
    required this.discountPercent,
    required this.originalAmount,
    required this.discountAmount,
    required this.payableAmount,
  }) : isValid = true,
       message = null;

  const CouponPreview.invalid(this.message)
    : isValid = false,
      code = null,
      discountPercent = 0,
      originalAmount = 0,
      discountAmount = 0,
      payableAmount = 0;

  factory CouponPreview.fromJson(Map<String, dynamic> json) {
    if (json['valid'] != true) {
      return CouponPreview.invalid(
        json['message'] as String? ?? 'This coupon cannot be applied.',
      );
    }
    double amount(String key) => double.tryParse('${json[key]}') ?? 0;
    return CouponPreview.valid(
      code: json['code'] as String? ?? '',
      discountPercent: (json['discountPercent'] as num?)?.toDouble() ?? 0,
      originalAmount: amount('originalAmount'),
      discountAmount: amount('discountAmount'),
      payableAmount: amount('payableAmount'),
    );
  }

  final bool isValid;
  final String? code;
  final String? message;
  final double discountPercent;
  final double originalAmount;
  final double discountAmount;
  final double payableAmount;
}
