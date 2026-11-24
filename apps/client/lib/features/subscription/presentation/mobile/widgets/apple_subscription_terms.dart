import 'package:billing_baba/core/config/app_config.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:url_launcher/url_launcher.dart';

/// Apple-required subscription disclosure shown before purchase (price,
/// renewal terms, how to cancel, Terms and Privacy links — guideline 3.1.2).
class AppleSubscriptionTerms extends StatelessWidget {
  const AppleSubscriptionTerms({
    required this.product,
    required this.durationLabel,
    super.key,
  });

  final ProductDetails product;
  final String durationLabel;

  Future<void> _open(String url) =>
      launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);

  @override
  Widget build(BuildContext context) {
    const bodyStyle = TextStyle(
      fontSize: 12.5,
      height: 1.45,
      color: AppColors.textSecondary,
    );
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadius.mdBorder,
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '${product.title.isEmpty ? 'Billing Baba Pro' : product.title}'
                ' · $durationLabel',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              Text(
                product.price,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Payment is charged to your Apple ID at confirmation of purchase. '
            'The subscription renews automatically for the same period at '
            '${product.price} unless you turn off auto-renew at least 24 hours '
            'before the end of the current period. Manage or cancel anytime in '
            'Settings > [your name] > Subscriptions on your iPhone or iPad. '
            'Taxes are included where applicable.',
            style: bodyStyle,
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.md,
            children: [
              InkWell(
                onTap: () => _open(AppConfig.termsOfServiceUrl),
                child: const Padding(
                  padding: EdgeInsets.symmetric(vertical: 6),
                  child: Text(
                    'Terms of Use',
                    style: TextStyle(
                      fontSize: 12.5,
                      decoration: TextDecoration.underline,
                    ),
                  ),
                ),
              ),
              InkWell(
                onTap: () => _open(AppConfig.privacyPolicyUrl),
                child: const Padding(
                  padding: EdgeInsets.symmetric(vertical: 6),
                  child: Text(
                    'Privacy Policy',
                    style: TextStyle(
                      fontSize: 12.5,
                      decoration: TextDecoration.underline,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
