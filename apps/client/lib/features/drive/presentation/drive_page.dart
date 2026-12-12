import 'package:billing_baba/core/platform/app_platform.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/drive/application/drive_providers.dart';
import 'package:billing_baba/features/drive/data/drive_api.dart';
import 'package:billing_baba/features/drive/presentation/drive_browser.dart';
import 'package:billing_baba/features/drive/presentation/drive_items_view.dart';
import 'package:billing_baba/features/licensing/presentation/subscription_required_dialog.dart';
import 'package:billing_baba/shared/widgets/mobile/mobile_app_bar.dart';
import 'package:billing_baba/shared/widgets/offline_required_notice.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Billing Baba Drive: the business's documents (from WhatsApp or uploaded here).
class DrivePage extends ConsumerWidget {
  const DrivePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDesktop = AppPlatform.current.isDesktop;
    final me = ref.watch(driveMeProvider);

    final body = me.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => DriveMessage(
        icon: LucideIcons.cloudOff,
        title: error is DriveException
            ? error.message
            : 'Could not open Drive. Check your connection.',
        action: OutlinedButton(
          onPressed: () => ref.invalidate(driveMeProvider),
          child: const Text('Try again'),
        ),
      ),
      data: (me) {
        if (!me.licensed && !me.readOnly) {
          return DriveMessage(
            icon: LucideIcons.lock,
            title: 'Billing Baba Drive is available on paid plans',
            subtitle:
                'Keep bills, certificates and documents safe in one place, '
                'with 2 GB for your business. Files you send on WhatsApp appear here too.',
            action: FilledButton(
              onPressed: () =>
                  showSubscriptionRequiredDialog(context, ref: ref),
              child: const Text('Upgrade'),
            ),
          );
        }
        if (!me.hasAccess) {
          return const DriveMessage(
            icon: LucideIcons.shieldOff,
            title: 'Ask the business owner for Drive access',
            subtitle:
                'The owner can turn on Drive for you from the Drive screen (Manage access).',
          );
        }
        return DriveBrowser(me: me);
      },
    );

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: isDesktop
          ? null
          : const MobileAppBar(
              title: 'Drive',
              showBackButton: true,
              showBusinessHeader: false,
              showNotification: false,
              showSettings: false,
            ),
      body: OfflineRequiredNotice(feature: 'Drive', child: body),
    );
  }
}
