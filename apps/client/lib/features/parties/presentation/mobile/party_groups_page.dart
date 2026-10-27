import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/parties/application/party_groups_provider.dart';
import 'package:billing_baba/features/parties/utils/party_group_registry.dart';
import 'package:billing_baba/shared/widgets/mobile/mobile_app_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class MobilePartyGroupsPage extends ConsumerWidget {
  const MobilePartyGroupsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final groups = ref.watch(partyGroupsProvider);
    final rows = buildPartyGroupListRows(groups);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: const MobileAppBar(
        title: 'Party groups',
        showBusinessHeader: false,
        showNotification: false,
      ),
      body: rows.isEmpty
          ? const Center(
              child: Text(
                'No party groups',
                style: TextStyle(color: AppColors.textSecondary),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.all(AppSpacing.lg),
              itemCount: rows.length,
              separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
              itemBuilder: (context, index) {
                final row = rows[index];
                return Card(
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    side: const BorderSide(color: Color(0xFFE0E0E0)),
                  ),
                  child: ListTile(
                    leading: Icon(
                      row.isParentHeader
                          ? Icons.folder_outlined
                          : Icons.groups_outlined,
                      color: AppColors.textSecondary,
                    ),
                    contentPadding: EdgeInsets.only(
                      left: AppSpacing.lg + row.depth * 12.0,
                      right: AppSpacing.lg,
                    ),
                    title: Text(
                      row.name,
                      style: AppTypography.inter(
                        fontSize: AppTypography.bodySize,
                        fontWeight: FontWeight.w600,
                        color: row.isParentHeader
                            ? AppColors.textSecondary
                            : AppColors.textPrimary,
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }
}
