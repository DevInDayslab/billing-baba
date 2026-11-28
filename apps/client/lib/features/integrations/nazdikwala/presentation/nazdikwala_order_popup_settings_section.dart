import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/integrations/nazdikwala/application/nazdikwala_integration_provider.dart';
import 'package:billing_baba/features/settings/presentation/desktop/widgets/general_settings_form_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class NazdikwalaOrderPopupSettingsSection extends ConsumerWidget {
  const NazdikwalaOrderPopupSettingsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final integration = ref.watch(nazdikwalaIntegrationProvider);
    final enabled = integration.status?.orderPopupsEnabled ?? false;
    final canToggle =
        integration.phase == NazdikwalaIntegrationUiPhase.connected;

    return GeneralSettingsSectionCard(
      title: 'Notifications',
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Show new order pop-ups',
                      style: AppTypography.inter(
                        fontSize: AppTypography.bodyMediumSize,
                        fontWeight: FontWeight.w500,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'When enabled, new Nazdikwala marketplace orders appear '
                      'in the app so you can accept or decline without leaving '
                      'Billing Baba.',
                      style: AppTypography.inter(
                        fontSize: 13,
                        color: AppColors.textSecondary,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
              Switch(
                value: enabled,
                onChanged: canToggle
                    ? (next) => ref
                          .read(nazdikwalaIntegrationProvider.notifier)
                          .setOrderPopupsEnabled(next)
                    : null,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
