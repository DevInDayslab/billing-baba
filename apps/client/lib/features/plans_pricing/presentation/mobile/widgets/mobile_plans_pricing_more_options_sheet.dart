import 'package:billing_baba/shared/widgets/mobile/mobile_sheets.dart';
import 'package:billing_baba/shared/widgets/mobile/mobile_sheet_models.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Shown only while the account has an active subscription.
Future<void> showMobilePlansPricingMoreOptionsSheet(
  BuildContext context, {
  required VoidCallback onCancelSubscription,
}) {
  return showMobileMoreActionsSheet(
    context: context,
    title: 'More Options',
    actions: [
      MobileSheetAction(
        label: 'Cancel Subscription',
        icon: LucideIcons.circleX,
        isDestructive: true,
        onTap: onCancelSubscription,
      ),
    ],
  );
}
