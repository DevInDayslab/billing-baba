import 'package:billing_baba/core/theme/app_colors.dart';
import 'package:billing_baba/core/theme/app_radius.dart';
import 'package:billing_baba/core/theme/app_spacing.dart';
import 'package:billing_baba/core/theme/app_typography.dart';
import 'package:billing_baba/features/auth/application/auth_provider.dart';
import 'package:billing_baba/features/licensing/application/account_entitlements_provider.dart';
import 'package:billing_baba/features/licensing/domain/offline_license_policy.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

/// Floating notice while the plan comes from the saved copy and the owner
/// needs to go online soon (or already must).
class OfflineLicenseNotice extends ConsumerStatefulWidget {
  const OfflineLicenseNotice({super.key});

  @override
  ConsumerState<OfflineLicenseNotice> createState() =>
      _OfflineLicenseNoticeState();
}

class _OfflineLicenseNoticeState extends ConsumerState<OfflineLicenseNotice> {
  OfflineLicenseStatus? _dismissed;

  @override
  Widget build(BuildContext context) {
    final signedIn = ref.watch(authProvider.select((s) => s.session != null));
    final offline = ref.watch(offlineLicenseStateProvider);
    final message = signedIn && offline != null
        ? offlineLicenseMessage(offline)
        : null;
    if (message == null) return const SizedBox.shrink();

    final blocked = !offline!.canEdit;
    // Warnings can be hidden for the session; a block cannot.
    if (!blocked && _dismissed == offline.status) {
      return const SizedBox.shrink();
    }

    final ink = blocked ? AppColors.danger : AppColors.warning;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: Material(
          color: AppColors.surface,
          elevation: 6,
          shadowColor: Colors.black26,
          shape: RoundedRectangleBorder(
            borderRadius: AppRadius.mdBorder,
            side: BorderSide(color: ink.withValues(alpha: 0.35)),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.md,
              AppSpacing.sm,
              AppSpacing.md,
            ),
            child: Row(
              children: [
                Icon(
                  blocked ? Icons.cloud_off_rounded : Icons.wifi_off_rounded,
                  color: ink,
                  size: 22,
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Text(
                    message,
                    style: AppTypography.inter(
                      fontSize: AppTypography.bodySize,
                      color: AppColors.textPrimary,
                      height: 1.35,
                    ),
                  ),
                ),
                if (!blocked)
                  // No tooltip: this sits above the Navigator, so there is no
                  // Overlay for one.
                  Semantics(
                    button: true,
                    label: 'Hide',
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => setState(() => _dismissed = offline.status),
                      child: const Padding(
                        padding: EdgeInsets.all(AppSpacing.sm),
                        child: Icon(Icons.close_rounded, size: 18),
                      ),
                    ),
                  )
                else
                  const SizedBox(width: AppSpacing.sm),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// What to tell the owner, or null when nothing needs saying.
@visibleForTesting
String? offlineLicenseMessage(OfflineLicenseState state) {
  final by = state.until == null
      ? null
      : DateFormat('d MMM').format(state.until!.toLocal());
  switch (state.status) {
    case OfflineLicenseStatus.active:
      if (!state.warn || by == null) return null;
      return 'Billing Baba hasn’t been able to check your plan for a while. '
          'Connect to the internet by $by to keep editing.';
    case OfflineLicenseStatus.inGrace:
      return 'Your plan has ended. Connect to the internet by '
          '${by ?? 'soon'} to renew and keep editing.';
    case OfflineLicenseStatus.needsCheck:
      return 'Connect to the internet to keep editing. Your plan hasn’t been '
          'checked for 30 days.';
    case OfflineLicenseStatus.expired:
      return 'Your plan has ended. Connect to the internet to renew and '
          'keep editing.';
    case OfflineLicenseStatus.unlicensed:
      return null;
  }
}
