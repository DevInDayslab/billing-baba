import 'dart:async';

import 'package:billing_baba/core/network/api_error_parser.dart';
import 'package:billing_baba/core/network/offline_ui_messages.dart';
import 'package:billing_baba/core/router/app_routes.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/auth/application/auth_provider.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/business/application/company_list_cloud_backup.dart';
import 'package:billing_baba/features/business/application/company_list_inactive_provider.dart';
import 'package:billing_baba/shared/image/app_image_prefetcher.dart';
import 'package:billing_baba/features/business/presentation/desktop/widgets/business_card.dart';
import 'package:billing_baba/features/business/presentation/desktop/widgets/business_card_menu.dart';
import 'package:billing_baba/features/business/presentation/desktop/widgets/create_business_dialog.dart';
import 'package:billing_baba/features/business/presentation/desktop/widgets/delete_business_dialog.dart';
import 'package:billing_baba/features/business/presentation/desktop/widgets/mark_business_inactive_dialog.dart';
import 'package:billing_baba/features/business/presentation/desktop/widgets/edit_business_dialog.dart';
import 'package:billing_baba/features/business/presentation/desktop/widgets/restore_business_dialog.dart';
import 'package:billing_baba/features/business/presentation/mobile/application/business_selection_controller.dart';
import 'package:billing_baba/features/business/presentation/mobile/widgets/business_selection_tile.dart';
import 'package:billing_baba/features/business/utils/switch_company_debug_log.dart';
import 'package:billing_baba/features/collaboration/application/account_company_access.dart';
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

enum _CompanyScopeFilter {
  all,
  myCompanies,
  sharedCompanies,
  inactiveCompanies,
}

class _MobileBusinessListPageState
    extends ConsumerState<MobileBusinessListPage> {
  _CompanyScopeFilter _scopeFilter = _CompanyScopeFilter.all;
  @override
  void initState() {
    super.initState();
    SwitchCompanyDebugLog.lifecycle('MobileBusinessListPage', 'initState');
  }

  @override
  void dispose() {
    SwitchCompanyDebugLog.lifecycle('MobileBusinessListPage', 'dispose');
    super.dispose();
  }

  Future<void> _onRefresh() async {
    await ref.read(mobileBusinessPickerProvider.notifier).refresh();
    ref.invalidate(companyDirectoryProvider);
  }

  void _reloadCompanies() {
    ref.invalidate(companyDirectoryProvider);
    unawaited(ref.read(mobileBusinessPickerProvider.notifier).refresh());
  }

  Future<void> _onDeleteAccount() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete account'),
        content: const Text(
          'This permanently deletes your account and all businesses. '
          "You can't undo this.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('Delete account'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      await ref.read(authProvider.notifier).deleteAccount();
      ref.read(mobileBusinessSelectionProvider.notifier).reset();
      if (!mounted) return;
      context.go(AppRoutes.login);
    } on Object catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(OfflineUiMessages.messageFor(error))),
      );
    }
  }

  Future<void> _onLogout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Logout'),
        content: const Text('Are you sure you want to logout?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Logout'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    await ref.read(authProvider.notifier).logout();
    ref.read(mobileBusinessSelectionProvider.notifier).reset();
    if (mounted) context.go(AppRoutes.login);
  }

  Future<void> _onCreateBusiness() async {
    // Entitlements are already in memory from login. Refresh in the background
    // so the dialog is not blocked on /me (the form watches the provider).
    unawaited(ref.read(accountEntitlementsProvider.notifier).refresh());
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
      _reloadCompanies();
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
        _reloadCompanies();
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
        _reloadCompanies();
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
          _reloadCompanies();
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
        _reloadCompanies();
      case CompanyCardMenuAction.accept:
        await _acceptInvite(entry);
      case CompanyCardMenuAction.reject:
        await _rejectInvite(entry);
      case CompanyCardMenuAction.open:
        break;
      case CompanyCardMenuAction.markInactive:
        final inactiveConfirmed = await showMarkBusinessInactiveDialog(
          context,
          companyName: entry.name,
        );
        if (!mounted || inactiveConfirmed != true) return;
        await ref
            .read(companyListInactiveProvider.notifier)
            .markInactive(entry.id);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${entry.name} marked as inactive')),
        );
      case CompanyCardMenuAction.markActive:
        await ref
            .read(companyListInactiveProvider.notifier)
            .markActive(entry.id);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${entry.name} marked as active')),
        );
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
      _reloadCompanies();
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
      _reloadCompanies();
    } on Object catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(OfflineUiMessages.messageFor(error))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final directoryAsync = ref.watch(mobileBusinessPickerProvider);
    final selection = ref.watch(mobileBusinessSelectionProvider);
    final session = ref.watch(authProvider).session;
    final hasPendingInvites =
        directoryAsync.asData?.value.any(
          (entry) => entry.relationship == CompanyRelationship.pendingInvite,
        ) ??
        false;
    final accountLicensed =
        ref.watch(accountEntitlementsProvider)?.licensed ?? false;
    final canCreateBusiness = AccountCompanyAccess.canCreateBusiness(
      session: session,
      hasPendingInvites: hasPendingInvites,
      accountLicensed: accountLicensed,
    );

    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          automaticallyImplyLeading: false,
          titleSpacing: AppSpacing.lg,
          title: const Text('Select Business'),
          centerTitle: false,
          actions: [
            if (canCreateBusiness)
              _HeaderIconButton(
                tooltip: 'Create business',
                onPressed: _onCreateBusiness,
                icon: LucideIcons.plus,
                iconColor: AppColors.primary,
                backgroundColor: AppColors.tabActiveTint,
              ),
            PopupMenuButton<String>(
              tooltip: 'Account options',
              icon: Icon(
                LucideIcons.ellipsisVertical,
                color: AppColors.textPrimary,
                size: 22,
              ),
              color: AppColors.surface,
              shape: RoundedRectangleBorder(borderRadius: AppRadius.mdBorder),
              onSelected: (value) {
                if (value == 'delete_account') {
                  unawaited(_onDeleteAccount());
                }
              },
              itemBuilder: (context) => [
                PopupMenuItem<String>(
                  value: 'delete_account',
                  child: Text(
                    'Delete account',
                    style: TextStyle(color: AppColors.error),
                  ),
                ),
              ],
            ),
            _HeaderIconButton(
              tooltip: 'Logout',
              onPressed: _onLogout,
              icon: LucideIcons.logOut,
              iconColor: AppColors.textPrimary,
              backgroundColor: AppColors.iconBackground,
            ),
            const SizedBox(width: AppSpacing.sm),
          ],
        ),
        body: directoryAsync.when(
          skipLoadingOnReload: true,
          skipLoadingOnRefresh: true,
          loading: () => const AppLoader(message: 'Loading businesses…'),
          error: (_, _) => AppError(
            message: 'Could not load businesses.',
            onRetry: () => ref.invalidate(mobileBusinessPickerProvider),
          ),
          data: (allEntries) {
            if (allEntries.isEmpty) {
              return _EmptyState(
                onCreate: _onCreateBusiness,
                showCreateButton: canCreateBusiness,
              );
            }

            final inactiveIds =
                ref.watch(companyListInactiveProvider).value ?? {};
            final flagged = _applyInactiveFlags(allEntries, inactiveIds);
            final visible = _sortForDisplay(_applyScopeFilter(flagged));
            final showSections = _scopeFilter == _CompanyScopeFilter.all;
            final owned = showSections
                ? visible.where((entry) => entry.relationship.isOwner).toList()
                : const <CompanyListEntry>[];
            final shared = showSections
                ? visible.where((entry) => entry.isSharedTab).toList()
                : const <CompanyListEntry>[];

            _prefetchLogos(visible);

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
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(
                                color: AppColors.textSecondary,
                                height: 1.4,
                              ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        _CompanyScopeFilterChips(
                          selected: _scopeFilter,
                          onSelected: (filter) =>
                              setState(() => _scopeFilter = filter),
                        ),
                        const SizedBox(height: AppSpacing.lg),
                        if (visible.isEmpty)
                          const Padding(
                            padding: EdgeInsets.symmetric(
                              vertical: AppSpacing.xl,
                            ),
                            child: Text('No companies in this view.'),
                          )
                        else if (showSections) ...[
                          if (owned.isNotEmpty) ...[
                            const _SectionHeader(title: 'My Businesses'),
                            const SizedBox(height: AppSpacing.sm),
                            ...owned.map(_companyTile),
                          ],
                          if (shared.isNotEmpty) ...[
                            if (owned.isNotEmpty)
                              const SizedBox(height: AppSpacing.sm),
                            const _SectionHeader(title: 'Shared with Me'),
                            const SizedBox(height: AppSpacing.sm),
                            ...shared.map(_companyTile),
                          ],
                        ] else
                          ...visible.map(_companyTile),
                        const SizedBox(height: AppSpacing.xxl),
                      ],
                    ),
                  ),
                ),
                _BottomBar(
                  canContinue: selection.canContinue,
                  isLoading: selection.isOpening,
                  onContinue: () => _onContinue(allEntries),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  bool _isOpenable(CompanyListEntry entry) {
    return !entry.relationship.isPending && !entry.relationship.isExpired;
  }

  List<CompanyListEntry> _applyInactiveFlags(
    List<CompanyListEntry> entries,
    Set<String> inactiveIds,
  ) {
    if (inactiveIds.isEmpty) return entries;
    return entries
        .map(
          (entry) => entry.copyWith(
            isMarkedInactive: inactiveIds.contains(entry.id),
          ),
        )
        .toList();
  }

  List<CompanyListEntry> _applyScopeFilter(List<CompanyListEntry> entries) {
    return switch (_scopeFilter) {
      _CompanyScopeFilter.all => entries,
      _CompanyScopeFilter.inactiveCompanies =>
        entries.where((entry) => entry.isInactiveListingEntry).toList(),
      _CompanyScopeFilter.myCompanies =>
        entries.where((entry) => entry.relationship.isOwner).toList(),
      _CompanyScopeFilter.sharedCompanies =>
        entries.where((entry) => entry.isSharedTab).toList(),
    };
  }

  List<CompanyListEntry> _sortForDisplay(List<CompanyListEntry> entries) {
    if (_scopeFilter == _CompanyScopeFilter.inactiveCompanies) {
      final markedInactive = entries
          .where((entry) => entry.isMarkedInactive)
          .toList();
      final pendingDeletion = entries
          .where((entry) => entry.isPendingDeletion)
          .toList();
      return [...markedInactive, ...pendingDeletion];
    }
    final owned = entries.where((entry) => entry.relationship.isOwner).toList();
    final shared = entries.where((entry) => entry.isSharedTab).toList();
    if (_scopeFilter == _CompanyScopeFilter.myCompanies) return owned;
    if (_scopeFilter == _CompanyScopeFilter.sharedCompanies) return shared;
    return CompanyListEntry.withPendingDeletionLast([...owned, ...shared]);
  }

  void _prefetchLogos(List<CompanyListEntry> entries) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || entries.isEmpty) return;
      ref
          .read(appImagePrefetcherProvider)
          .prefetchItemsWindow(
            items: entries,
            firstVisibleIndex: 0,
            lastVisibleIndex: entries.length > 15 ? 14 : entries.length - 1,
            urlExtractor: (entry) => entry.logoUrl,
            lookahead: 20,
          );
    });
  }

  Widget _companyTile(CompanyListEntry entry) {
    final selection = ref.watch(mobileBusinessSelectionProvider);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: BusinessListCardMotion(
        key: ValueKey(entry.id),
        isPendingDeletion: entry.isPendingDeletion,
        child: BusinessSelectionTile(
          entry: entry,
          isSelected: selection.selectedId == entry.id,
          enabled: _isOpenable(entry),
          menuListing: _scopeFilter == _CompanyScopeFilter.inactiveCompanies
              ? CompanyCardMenuListing.inactiveTab
              : CompanyCardMenuListing.activeTabs,
          onTap: () => ref
              .read(mobileBusinessSelectionProvider.notifier)
              .select(entry.id),
          onMenuAction: (action) => _handleCardAction(entry, action),
        ),
      ),
    );
  }
}

class _CompanyScopeFilterChips extends StatelessWidget {
  const _CompanyScopeFilterChips({
    required this.selected,
    required this.onSelected,
  });

  final _CompanyScopeFilter selected;
  final ValueChanged<_CompanyScopeFilter> onSelected;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _ScopeChip(
            label: 'All',
            isSelected: selected == _CompanyScopeFilter.all,
            onTap: () => onSelected(_CompanyScopeFilter.all),
          ),
          const SizedBox(width: AppSpacing.sm),
          _ScopeChip(
            label: 'My Companies',
            isSelected: selected == _CompanyScopeFilter.myCompanies,
            onTap: () => onSelected(_CompanyScopeFilter.myCompanies),
          ),
          const SizedBox(width: AppSpacing.sm),
          _ScopeChip(
            label: 'Shared Companies',
            isSelected: selected == _CompanyScopeFilter.sharedCompanies,
            onTap: () => onSelected(_CompanyScopeFilter.sharedCompanies),
          ),
          const SizedBox(width: AppSpacing.sm),
          _ScopeChip(
            label: 'Inactive Companies',
            isSelected: selected == _CompanyScopeFilter.inactiveCompanies,
            onTap: () => onSelected(_CompanyScopeFilter.inactiveCompanies),
          ),
        ],
      ),
    );
  }
}

class _ScopeChip extends StatelessWidget {
  const _ScopeChip({
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppRadius.mdBorder,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
          decoration: BoxDecoration(
            color: isSelected ? AppColors.primary : AppColors.surface,
            borderRadius: AppRadius.mdBorder,
            border: Border.all(
              color: isSelected ? AppColors.primary : const Color(0xFFE8EAED),
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: isSelected ? Colors.white : AppColors.textPrimary,
              fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
              fontSize: 13,
            ),
          ),
        ),
      ),
    );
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

class _HeaderIconButton extends StatelessWidget {
  const _HeaderIconButton({
    required this.tooltip,
    required this.onPressed,
    required this.icon,
    required this.iconColor,
    required this.backgroundColor,
  });

  final String tooltip;
  final VoidCallback onPressed;
  final IconData icon;
  final Color iconColor;
  final Color backgroundColor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: AppSpacing.xs),
      child: Tooltip(
        message: tooltip,
        child: Material(
          color: backgroundColor,
          borderRadius: AppRadius.buttonBorder,
          child: InkWell(
            onTap: onPressed,
            borderRadius: AppRadius.buttonBorder,
            child: SizedBox(
              width: 44,
              height: 44,
              child: Icon(icon, color: iconColor, size: 22),
            ),
          ),
        ),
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
    required this.canContinue,
    required this.isLoading,
    required this.onContinue,
  });

  final bool canContinue;
  final bool isLoading;
  final VoidCallback onContinue;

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
              AppButton(
                label: 'Continue',
                isLoading: isLoading,
                onPressed: canContinue ? onContinue : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
