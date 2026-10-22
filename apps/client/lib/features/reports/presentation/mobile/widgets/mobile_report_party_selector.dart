import 'dart:async';

import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/parties/application/parties_providers.dart';
import 'package:billing_baba/features/reports/application/report_filters_provider.dart';
import 'package:billing_baba/features/reports/presentation/mobile/widgets/mobile_report_theme.dart';
import 'package:billing_baba/shared/widgets/mobile/forms/mobile_party_picker_sheet.dart';
import 'package:billing_baba/shared/widgets/mobile/mobile_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Party picker for reports that require a selected party (party statement).
class MobileReportPartySelector extends ConsumerWidget {
  const MobileReportPartySelector({
    required this.onPartyChanged,
    super.key,
  });

  final VoidCallback onPartyChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final partyId = ref.watch(
      reportFiltersProvider.select((state) => state.partyId),
    );
    final partiesAsync = ref.watch(partyPickerListProvider);
    final parties = partiesAsync.asData?.value ?? const [];
    final selected = parties.where((party) => party.id == partyId).firstOrNull;
    final isLoading = partiesAsync.isLoading && parties.isEmpty;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        0,
        AppSpacing.lg,
        AppSpacing.sm,
      ),
      child: MobileCard(
        onTap: isLoading || parties.isEmpty
            ? null
            : () => unawaited(_pickParty(context, ref)),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.md,
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: MobileReportTheme.accentSoft,
                borderRadius: AppRadius.mdBorder,
              ),
              child: const Icon(
                LucideIcons.user,
                size: 18,
                color: MobileReportTheme.accent,
              ),
            ),
            const Gap(AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Party',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: AppColors.textSecondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Gap(2),
                  Text(
                    isLoading
                        ? 'Loading parties…'
                        : parties.isEmpty
                        ? 'No parties found'
                        : (selected?.name ?? 'Select party'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
            if (!isLoading && parties.isNotEmpty)
              const Icon(
                LucideIcons.chevronDown,
                size: 18,
                color: AppColors.textSecondary,
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickParty(BuildContext context, WidgetRef ref) async {
    final selected = await showMobilePartyPickerSheet(context);
    if (selected == null) return;
    ref.read(reportFiltersProvider.notifier).setPartyId(selected.id);
    onPartyChanged();
  }
}
