import 'dart:async';

import 'package:billing_baba/core/network/api_error_parser.dart';
import 'package:billing_baba/core/network/offline_ui_messages.dart';
import 'package:billing_baba/core/router/app_routes.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/auth/application/auth_provider.dart';
import 'package:billing_baba/features/business/application/business_profile_sync.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/business/application/company_list_cloud_backup.dart';
import 'package:billing_baba/features/business/presentation/desktop/widgets/business_card.dart';
import 'package:billing_baba/features/business/presentation/desktop/widgets/business_card_menu.dart';
import 'package:billing_baba/features/business/presentation/desktop/widgets/create_business_dialog.dart';
import 'package:billing_baba/features/business/presentation/desktop/widgets/delete_business_dialog.dart';
import 'package:billing_baba/features/business/presentation/desktop/widgets/edit_business_dialog.dart';
import 'package:billing_baba/features/business/presentation/desktop/widgets/restore_business_dialog.dart';
import 'package:billing_baba/features/business/presentation/mobile/application/business_selection_controller.dart';
import 'package:billing_baba/features/business/presentation/mobile/widgets/business_selection_tile.dart';
import 'package:billing_baba/features/business/utils/switch_company_debug_log.dart';
import 'package:billing_baba/features/collaboration/application/account_company_access_provider.dart';
import 'package:billing_baba/features/collaboration/application/company_directory_provider.dart';
import 'package:billing_baba/features/licensing/application/account_entitlements_provider.dart';
import 'package:billing_baba/features/collaboration/application/company_session_service_provider.dart';
import 'package:billing_baba/features/collaboration/presentation/desktop/widgets/manage_company_users_dialog.dart';
import 'package:billing_baba/features/collaboration/domain/models/company_list_entry.dart';
import 'package:billing_baba/features/collaboration/domain/models/company_relationship.dart';
import 'package:billing_baba/shared/widgets/app_button.dart';
import 'package:billing_baba/shared/widgets/app_empty.dart';
import 'package:billing_baba/shared/widgets/app_error.dart';
import 'package:billing_baba/shared/widgets/app_loader.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Mobile company picker — Vyapar-style list with tap-to-select + Continue.
class MobileBusinessListPage extends ConsumerStatefulWidget {
  const MobileBusinessListPage({super.key});

  @override
  ConsumerState<MobileBusinessListPage> createState() =>
      _MobileBusinessListPageState();
}

class _MobileBusinessListPageState
    extends ConsumerState<MobileBusinessListPage> {
  @override
  void initState() {
    super.initState();
    SwitchCompanyDebugLog.lifecycle('MobileBusinessListPage', 'initState');
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(ref.read(companySessionServiceProvider.future));
    });
  }

  @override
  void dispose() {
    SwitchCompanyDebugLog.lifecycle('MobileBusinessListPage', 'dispose');
    super.dispose();
  }

  Future<void> _onRefresh() async {
    ref.invalidate(companyDirectoryProvider);
    await ref.read(companyDirectoryProvider.future);
  }

  Future<void> _onCreateBusiness() async {
    await ref.read(accountEntitlementsProvider.notifier).refresh();
    final created = await showCreateBusinessModal(context);
    if (!mounted || created != true) return;

    final auth = ref.read(authProvider);
    if (auth.status != AuthStatus.authenticated) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Business created. Select it from the list to continue.',
          ),
        ),
      );
      ref.invalidate(companyDirectoryProvider);
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Business created successfully')),
    );
    context.go(AppRoutes.home);
  }

  Future<void> _onContinue(List<CompanyListEntry> entries) async {
    final notifier = ref.read(mobileBusinessSelectionProvider.notifier);
    final selected = notifier.selectedEntry(entries);
    if (selected != null && selected.isPendingDeletion) {
      final restore = await showRestoreScheduledBusinessDialog(
        context,
        companyName: selected.name,
      );
      if (!mounted || restore != true) return;
      try {
        await ref
            .read(businessListProvider.notifier)
            .restoreScheduledBusiness(selected.id);
        ref.invalidate(companyDirectoryProvider);
      } on Object catch (error) {
        if (!mounted) return;
        final message = error is DioException
            ? ApiErrorParser.userFacingMessage(error)
            : 'Could not restore company. Please try again.';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(message)),
        );
        return;
      }
    }

    final errorMessage = await notifier.openSelectedCompany(entries);
    if (!mounted) return;

    if (errorMessage != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(errorMessage)),
      );
      return;
    }

    context.go(AppRoutes.home);
  }

  Future<void> _handleCardAction(
    CompanyListEntry entry,
    CompanyCardMenuAction action,
  ) async {
    switch (action) {
      case CompanyCardMenuAction.edit:
        final updated = await showEditBusinessModal(
          context,
          businessId: entry.id,
        );
        if (!mounted || updated != true) return;
        ref.invalidate(companyDirectoryProvider);
      case CompanyCardMenuAction.delete:
        final confirmed = await showDeleteBusinessDialog(
          context,
          companyName: entry.name,
        );
        if (!mounted || confirmed != true) return;

        final container = ProviderScope.containerOf(context, listen: false);
        try {
          await container
              .read(businessListProvider.notifier)
              .scheduleBusinessDeletion(entry.id);
          if (!context.mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                '${entry.name} scheduled for deletion in 30 days',
              ),
            ),
          );
          ref.invalidate(companyDirectoryProvider);
        } on Object catch (error) {
          if (!context.mounted) return;
          final message = error is DioException
              ? ApiErrorParser.userFacingMessage(error)
              : 'Could not delete company. Please try again.';
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(message)),
          );
        }
      case CompanyCardMenuAction.manageUsers:
        if (!context.mounted) return;
        await showManageCompanyUsersModal(context, ref, entry: entry);
      case CompanyCardMenuAction.backup:
        if (!context.mounted) return;
        unawaited(
          runCompanyCloudBackup(context: context, ref: ref, entry: entry),
        );
      case CompanyCardMenuAction.leave:
        final sessionService = await ref.read(
          companySessionServiceProvider.future,
        );
        await sessionService.leaveCompany(entry);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Left ${entry.name}')),
        );
        ref.invalidate(companyDirectoryProvider);
      case CompanyCardMenuAction.accept:
        await _acceptInvite(entry);
      case CompanyCardMenuAction.reject:
        await _rejectInvite(entry);
      case CompanyCardMenuAction.open:
        break;
      case CompanyCardMenuAction.markInactive:
      case CompanyCardMenuAction.markActive:
        break;
    }
  }

  Future<void> _acceptInvite(CompanyListEntry entry) async {
    final invitationId = entry.invitationId;
    if (invitationId == null) return;
    try {
      final sessionService = await ref.read(
        companySessionServiceProvider.future,
      );
      await sessionService.acceptInvite(invitationId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Joined ${entry.name}')),
      );
      ref.invalidate(companyDirectoryProvider);
    } on Object catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(OfflineUiMessages.messageFor(error))),
      );
    }
  }

  Future<void> _rejectInvite(CompanyListEntry entry) async {
    final invitationId = entry.invitationId;
    if (invitationId == null) return;
    try {
      final sessionService = await ref.read(
        companySessionServiceProvider.future,
      );
      await sessionService.rejectInvite(invitationId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Invitation rejected')),
      );
      ref.invalidate(companyDirectoryProvider);
    } on Object catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(OfflineUiMessages.messageFor(error))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final directoryAsync = ref.watch(companyDirectoryProvider);
    final directoryServiceAsync = ref.watch(companyDirectoryServiceProvider);
    final businesses = ref.watch(businessListProvider).asData?.value;
    final selection = ref.watch(mobileBusinessSelectionProvider);
    final phoneNumber = ref.watch(loggedInPhoneProvider);
    final canCreateBusiness =
        ref.watch(accountCompanyAccessProvider).canCreateBusiness;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Select Business'),
        centerTitle: false,
        actions: [
          if (canCreateBusiness)
            IconButton(
              tooltip: 'Create business',
              onPressed: _onCreateBusiness,
              icon: const Icon(LucideIcons.building2),
            ),
        ],
      ),
      body: directoryAsync.when(
        loading: () => const AppLoader(message: 'Loading businesses…'),
        error: (_, _) => AppError(
          message: 'Could not load businesses.',
          onRetry: () => ref.invalidate(companyDirectoryProvider),
        ),
        data: (allEntries) {
          if (allEntries.isEmpty) {
            return _EmptyState(
              onCreate: _onCreateBusiness,
              showCreateButton: canCreateBusiness,
            );
          }

          final mergedEntries = mergeDirectoryProfileFields(
            allEntries,
            businesses,
          );
          final directoryService = directoryServiceAsync.value;
          final owned = CompanyListEntry.withPendingDeletionLast(
            directoryService?.ownedCompanies(mergedEntries) ??
                mergedEntries.where((e) => e.relationship.isOwner).toList(),
          );
          final shared =
              directoryService?.sharedCompanies(mergedEntries) ??
              mergedEntries.where((e) => e.isSharedTab).toList();

          return Column(
            children: [
              Expanded(
                child: RefreshIndicator(
                  onRefresh: _onRefresh,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.lg,
                      AppSpacing.md,
                      AppSpacing.lg,
                      AppSpacing.lg,
                    ),
                    children: [
                      Text(
                        'Choose a business to manage billing and inventory.',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: AppColors.textSecondary,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      if (owned.isNotEmpty) ...[
                        const _SectionHeader(title: 'My Businesses'),
                        const SizedBox(height: AppSpacing.sm),
                        ...owned.map(
                          (entry) => Padding(
                            padding: const EdgeInsets.only(
                              bottom: AppSpacing.md,
                            ),
                            child: BusinessListCardMotion(
                              key: ValueKey(entry.id),
                              isPendingDeletion: entry.isPendingDeletion,
                              child: BusinessSelectionTile(
                                entry: entry,
                                isSelected: selection.selectedId == entry.id,
                                enabled: _isOpenable(entry),
                                onTap: () => ref
                                    .read(
                                      mobileBusinessSelectionProvider.notifier,
                                    )
                                    .select(entry.id),
                                onMenuAction: (action) =>
                                    _handleCardAction(entry, action),
                              ),
                            ),
                          ),
                        ),
                      ],
                      if (shared.isNotEmpty) ...[
                        if (owned.isNotEmpty)
                          const SizedBox(height: AppSpacing.sm),
                        const _SectionHeader(title: 'Shared with Me'),
                        const SizedBox(height: AppSpacing.sm),
                        ...shared.map(
                          (entry) => Padding(
                            padding: const EdgeInsets.only(
                              bottom: AppSpacing.md,
                            ),
                            child: BusinessListCardMotion(
                              key: ValueKey(entry.id),
                              isPendingDeletion: entry.isPendingDeletion,
                              child: BusinessSelectionTile(
                                entry: entry,
                                isSelected: selection.selectedId == entry.id,
                                enabled: _isOpenable(entry),
                                onTap: () => ref
                                    .read(
                                      mobileBusinessSelectionProvider.notifier,
                                    )
                                    .select(entry.id),
                                onMenuAction: (action) =>
                                    _handleCardAction(entry, action),
                              ),
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: AppSpacing.xxl),
                    ],
                  ),
                ),
              ),
              _BottomBar(
                phoneNumber: phoneNumber,
                canContinue: selection.canContinue,
                isLoading: selection.isOpening,
                onContinue: () => _onContinue(allEntries),
                onCreate: _onCreateBusiness,
                showCreateButton: canCreateBusiness,
                onLogout: () async {
                  await ref.read(authProvider.notifier).logout();
                  ref.read(mobileBusinessSelectionProvider.notifier).reset();
                  if (context.mounted) context.go(AppRoutes.login);
                },
              ),
            ],
          );
        },
      ),
    );
  }

  bool _isOpenable(CompanyListEntry entry) {
    return !entry.relationship.isPending && !entry.relationship.isExpired;
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: Theme.of(context).textTheme.titleSmall?.copyWith(
        fontWeight: FontWeight.w700,
        color: AppColors.textPrimary,
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.onCreate,
    required this.showCreateButton,
  });

  final VoidCallback onCreate;
  final bool showCreateButton;

  @override
  Widget build(BuildContext context) {
    return AppEmpty(
      title: 'No Business Found',
      message: showCreateButton
          ? 'Create your first business to start billing.'
          : 'Accept your invitation below to join a company.',
      action: showCreateButton
          ? AppButton(label: 'Create Business', onPressed: onCreate)
          : null,
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({
    required this.phoneNumber,
    required this.canContinue,
    required this.isLoading,
    required this.onContinue,
    required this.onCreate,
    required this.showCreateButton,
    required this.onLogout,
  });

  final String phoneNumber;
  final bool canContinue;
  final bool isLoading;
  final VoidCallback onContinue;
  final VoidCallback onCreate;
  final bool showCreateButton;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      elevation: 8,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.md,
            AppSpacing.lg,
            AppSpacing.md,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (phoneNumber.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                  child: Text(
                    'Signed in as $phoneNumber',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
              AppButton(
                label: 'Continue',
                isLoading: isLoading,
                onPressed: canContinue ? onContinue : null,
              ),
              const SizedBox(height: AppSpacing.sm),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (showCreateButton) ...[
                    TextButton(
                      onPressed: onCreate,
                      child: const Text('Create new business'),
                    ),
                    Text(
                      '·',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                  TextButton(
                    onPressed: onLogout,
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.error,
                    ),
                    child: const Text('Logout'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
