import 'package:billing_baba/features/licensing/domain/account_entitlements.dart';
import 'package:intl/intl.dart';

/// User-facing copy for the subscription-required modal.
class SubscriptionRequiredCopy {
  const SubscriptionRequiredCopy({
    required this.title,
    required this.body,
    required this.primaryActionLabel,
  });

  final String title;
  final String body;
  final String primaryActionLabel;

  static SubscriptionRequiredCopy fromEntitlements(
    AccountEntitlements? entitlements,
  ) {
    final hadPaidPlan =
        entitlements != null && entitlements.plan != 'no_plan';
    final expiry = _parseExpiry(entitlements?.expiresAt);
    final expiredByDate =
        expiry != null && !expiry.isAfter(DateTime.now());
    final status = entitlements?.status.toLowerCase() ?? '';
    final lapsed = status == 'expired' ||
        status == 'cancelled' ||
        expiredByDate;

    if (hadPaidPlan && lapsed) {
      final planLabel = entitlements!.planName;
      if (expiry != null) {
        final formatted = DateFormat('dd MMMM yyyy').format(expiry.toLocal());
        return SubscriptionRequiredCopy(
          title: 'Subscription expired',
          body:
              'Your $planLabel plan expired on $formatted. Without renewing, '
              'you cannot save changes, create bills, or sync across devices.',
          primaryActionLabel: 'Renew subscription',
        );
      }
      return SubscriptionRequiredCopy(
        title: 'Subscription expired',
        body:
            'Your $planLabel plan is no longer active. Renew to continue '
            'billing, inventory, POS, and cloud sync.',
        primaryActionLabel: 'Renew subscription',
      );
    }

    if (entitlements == null || !hadPaidPlan) {
      return const SubscriptionRequiredCopy(
        title: 'Subscribe to unlock full access',
        body:
            'Explore your business in preview mode — browse parties, items, '
            'and reports. Subscribe to create invoices, update inventory, '
            'run POS, and sync on every device.',
        primaryActionLabel: 'View plans & subscribe',
      );
    }

    return const SubscriptionRequiredCopy(
      title: 'Active subscription required',
      body:
          'You need an active subscription to save or change data in '
          'Billing Baba.',
      primaryActionLabel: 'Buy subscription now',
    );
  }

  static DateTime? _parseExpiry(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    return DateTime.tryParse(raw);
  }
}
