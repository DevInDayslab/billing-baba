import 'dart:async';

import 'package:billing_baba/core/network/api_error_parser.dart';
import 'package:billing_baba/core/network/business_selection_retry_guard.dart';
import 'package:billing_baba/core/network/offline_ui_messages.dart';
import 'package:billing_baba/core/providers/business_scope_invalidation.dart';
import 'package:billing_baba/core/router/app_routes.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/app_lock/presentation/company_passcode_gate.dart';
import 'package:billing_baba/features/auth/application/auth_provider.dart';
import 'package:billing_baba/features/auth/presentation/shared/delete_account_flow.dart';
import 'package:billing_baba/features/business/application/business_profile_sync.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/business/application/company_list_backup_provider.dart';
import 'package:billing_baba/features/business/application/company_list_cloud_backup.dart';
import 'package:billing_baba/features/business/application/company_list_inactive_provider.dart';
import 'package:billing_baba/features/business/application/company_list_local_stats_provider.dart';
import 'package:billing_baba/features/business/application/company_list_sync_provider.dart';
import 'package:billing_baba/features/business/models/business_model.dart';
import 'package:billing_baba/features/business/presentation/desktop/widgets/business_card.dart';
import 'package:billing_baba/features/business/presentation/desktop/widgets/business_card_menu.dart';
import 'package:billing_baba/features/business/presentation/desktop/widgets/create_business_dialog.dart';
import 'package:billing_baba/features/business/presentation/desktop/widgets/delete_business_dialog.dart';
import 'package:billing_baba/features/business/presentation/desktop/widgets/edit_business_dialog.dart';
import 'package:billing_baba/features/business/presentation/desktop/widgets/mark_business_inactive_dialog.dart';
import 'package:billing_baba/features/business/presentation/desktop/widgets/restore_business_dialog.dart';
import 'package:billing_baba/features/business/utils/business_open_debug_log.dart';
import 'package:billing_baba/features/business/utils/switch_company_debug_log.dart';
import 'package:billing_baba/features/collaboration/application/account_company_access_provider.dart';
import 'package:billing_baba/features/collaboration/application/company_directory_provider.dart';
import 'package:billing_baba/features/licensing/application/account_entitlements_provider.dart';
import 'package:billing_baba/features/collaboration/application/company_session_provider.dart';
import 'package:billing_baba/features/collaboration/application/company_session_service.dart';
import 'package:billing_baba/features/collaboration/application/company_session_service_provider.dart';
import 'package:billing_baba/features/collaboration/domain/models/company_list_entry.dart';
import 'package:billing_baba/features/collaboration/domain/models/company_relationship.dart';
import 'package:billing_baba/features/collaboration/presentation/desktop/widgets/manage_company_users_dialog.dart';
import 'package:billing_baba/shared/image/app_image_prefetcher.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class DesktopBusinessListPage extends ConsumerStatefulWidget {
  const DesktopBusinessListPage({super.key});

  @override
  ConsumerState<DesktopBusinessListPage> createState() =>
      _BusinessListPageState();
}

/// Preview card id removed — shared companies come from [companyDirectoryProvider].

enum _CompanyScopeFilter {
  all,
  myCompanies,
  sharedCompanies,
  inactiveCompanies,
}

class _BusinessListPageState extends ConsumerState<DesktopBusinessListPage> {
  static const _headerColor = Color(0xFF1A1A2E);
  static const _maxContentWidth = 1040.0;
  static const _supportEmail = 'support@billingbaba.com';
  static const _supportPhone = '9584558455';

  _CompanyScopeFilter _scopeFilter = _CompanyScopeFilter.all;
  final _searchController = TextEditingController();
  final _searchFocusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    SwitchCompanyDebugLog.lifecycle(
      'BusinessListPage',
      'initState',
      'scopeFilter=$_scopeFilter',
    );
    // Transition overlay is owned by switchToBusinessSelection — do not clear
    // it here when directory first resolves (that caused a companies flash
    // before a second directory reload finished).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(ref.read(companySessionServiceProvider.future));
    });
  }

  @override
  void dispose() {
    SwitchCompanyDebugLog.lifecycle('BusinessListPage', 'dispose');
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  List<CompanyListEntry> _filterEntries(List<CompanyListEntry> entries) {
    final query = _searchController.text.trim().toLowerCase();
    if (query.isEmpty) return entries;
    return entries.where((entry) {
      final name = entry.name.toLowerCase();
      final gstin = entry.gstin?.toLowerCase() ?? '';
      final owner = entry.ownerName?.toLowerCase() ?? '';
      return name.contains(query) ||
          gstin.contains(query) ||
          owner.contains(query);
    }).toList();
  }

  /// Owned rows follow the business list once it has refreshed, so a company
  /// added or deleted on another device shows up without a directory reload.
  List<CompanyListEntry> _dropRemovedOwnedCompanies(
    List<CompanyListEntry> entries,
    List<BusinessModel>? businesses,
  ) {
    if (businesses == null) return entries;
    final ids = businesses.map((business) => business.id).toSet();
    final kept = entries
        .where(
          (entry) => !entry.relationship.isOwner || ids.contains(entry.id),
        )
        .toList();
    final known = kept.map((entry) => entry.id).toSet();
    final added = businesses
        .where((business) => !known.contains(business.id))
        .map(CompanyListEntry.fromBusinessModel)
        .map(
          (entry) => entry.copyWith(relationship: CompanyRelationship.owner),
        );
    return [...kept, ...added];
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
    if (_scopeFilter == _CompanyScopeFilter.myCompanies) {
      return owned;
    }
    if (_scopeFilter == _CompanyScopeFilter.sharedCompanies) {
      return shared;
    }
    return CompanyListEntry.withPendingDeletionLast([...owned, ...shared]);
  }

  List<CompanyListEntry> _enrichWithLocalStats(
    List<CompanyListEntry> entries,
    Map<String, CompanyListLocalStats> statsById,
  ) {
    if (statsById.isEmpty) return entries;
    return entries.map((entry) {
      final stats = statsById[entry.id];
      if (stats == null) return entry;
      return entry.copyWith(
        createdAt: entry.createdAt ?? stats.createdAt,
        salesLastWeek: entry.salesLastWeek ?? stats.salesLastWeek,
        lastSaleAt: stats.lastTransactionAt ?? entry.lastSaleAt,
      );
    }).toList();
  }

  List<CompanyListEntry> _applySyncOverrides(
    List<CompanyListEntry> entries,
    Map<String, SyncStatus> overrides,
  ) {
    if (overrides.isEmpty) return entries;
    return entries.map((entry) {
      final override = overrides[entry.id];
      if (override == null) return entry;
      return entry.copyWith(syncStatus: override);
    }).toList();
  }

  Future<void> _toggleCompanySync(CompanyListEntry entry) async {
    await ref.read(companyListSyncOverridesProvider.notifier).toggle(entry);
  }

  Future<void> _openCreateBusiness() async {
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
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Business created successfully')),
    );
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
        final passcode = await confirmCompanyPasscode(
          context,
          businessId: entry.id,
          companyName: entry.name,
        );
        if (!mounted || passcode == CompanyPasscodeResult.denied) return;
        final confirmed = await showDeleteBusinessDialog(
          context,
          companyName: entry.name,
        );
        if (!mounted || confirmed != true) return;

        final container = ProviderScope.containerOf(context, listen: false);
        final messenger = ScaffoldMessenger.of(context);
        try {
          final deletion = container
              .read(businessListProvider.notifier)
              .scheduleBusinessDeletion(entry.id);
          messenger.showSnackBar(
            SnackBar(
              content: Text(
                '${entry.name} scheduled for deletion in 30 days',
              ),
            ),
          );
          await deletion;
          if (!context.mounted) return;
          ref.invalidate(companyDirectoryProvider);
        } on Object catch (error) {
          if (!context.mounted) return;
          final message = error is DioException
              ? ApiErrorParser.userFacingMessage(error)
              : 'Could not delete company. Please try again.';
          messenger
            ..hideCurrentSnackBar()
            ..showSnackBar(SnackBar(content: Text(message)));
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
        await _openCompanyEntry(entry);
      case CompanyCardMenuAction.markInactive:
        final confirmed = await showMarkBusinessInactiveDialog(
          context,
          companyName: entry.name,
        );
        if (!mounted || confirmed != true) return;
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

  Future<void> _openCompanyEntry(CompanyListEntry entry) async {
    final container = ProviderScope.containerOf(context, listen: false);
    if (container.read(businessSessionLoadingProvider) != null) return;

    if (entry.isPendingDeletion) {
      final restore = await showRestoreScheduledBusinessDialog(
        context,
        companyName: entry.name,
      );
      if (!mounted || restore != true) return;
      try {
        await container
            .read(businessListProvider.notifier)
            .restoreScheduledBusiness(entry.id);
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

    final messenger = ScaffoldMessenger.maybeOf(context);

    try {
      // Same as mobile: clear a stuck connectivity block so Open can re-scope
      // the JWT after logout / a prior failed attempt.
      BusinessSelectionRetryGuard.reset();
      BusinessOpenDebugLog.step('ui', 'calling openCompany');
      final sessionService = await container.read(
        companySessionServiceProvider.future,
      );
      await sessionService.openCompany(entry);
      BusinessOpenDebugLog.step('ui', 'openCompany returned — navigating home');

      final auth = container.read(authProvider);
      final session = container.read(companySessionProvider);
      if (session == null || !authHasBusinessScope(auth)) {
        throw const BusinessSelectionFailed(
          'Could not open company. Please try again.',
        );
      }

      if (!mounted) return;
      context.go(AppRoutes.home);
      BusinessOpenDebugLog.step('ui', 'navigation dispatched');

      WidgetsBinding.instance.addPostFrameCallback((_) {
        container.invalidate(companyDirectoryProvider);
      });
    } on CompanySessionOpenBlocked catch (error) {
      BusinessOpenDebugLog.step('ui', 'blocked: ${error.message}');
      messenger?.showSnackBar(SnackBar(content: Text(error.message)));
    } on BusinessSelectionFailed catch (error) {
      BusinessOpenDebugLog.step('ui', 'failed: ${error.message}');
      messenger?.showSnackBar(SnackBar(content: Text(error.message)));
    } on Object catch (error) {
      BusinessOpenDebugLog.step('ui', 'failed: $error');
      final message = error is DioException
          ? ApiErrorParser.userFacingMessage(error)
          : 'Could not open company. Please try again.';
      messenger?.showSnackBar(SnackBar(content: Text(message)));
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
    final businesses = ref.watch(businessListProvider).asData?.value;
    final localStats = ref.watch(companyListLocalStatsProvider).value ?? {};
    final syncOverrides =
        ref.watch(companyListSyncOverridesProvider).value ?? {};
    final inactiveIds = ref.watch(companyListInactiveProvider).value ?? {};
    final canCreateBusiness = ref
        .watch(accountCompanyAccessProvider)
        .canCreateBusiness;

    SwitchCompanyDebugLog.lifecycle(
      'BusinessListPage',
      'build',
      'directory=${directoryAsync.runtimeType} '
          'transition=${ref.read(businessSelectionTransitionProvider)}',
    );

    return Scaffold(
      backgroundColor: AppColors.background,
      body: directoryAsync.when(
        loading: () => const ColoredBox(
          color: AppColors.surface,
          child: Center(child: CircularProgressIndicator()),
        ),
        error: (error, _) => _ErrorState(
          onRetry: () => ref.invalidate(companyDirectoryProvider),
        ),
        data: (allEntries) {
          if (allEntries.isEmpty) {
            return Column(
              children: [
                Expanded(
                  child: _EmptyBusinessState(
                    onCreate: _openCreateBusiness,
                    showCreateButton: canCreateBusiness,
                  ),
                ),
                _BottomBar(
                  supportPhone: _supportPhone,
                  supportEmail: _supportEmail,
                ),
              ],
            );
          }

          final mergedEntries = _applySyncOverrides(
            _enrichWithLocalStats(
              _applyInactiveFlags(
                mergeDirectoryProfileFields(
                  _dropRemovedOwnedCompanies(allEntries, businesses),
                  businesses,
                ),
                inactiveIds,
              ),
              localStats,
            ),
            syncOverrides,
          );
          final visibleEntries = _sortForDisplay(
            _applyScopeFilter(_filterEntries(mergedEntries)),
          );

          return Column(
            children: [
              _Header(
                searchController: _searchController,
                searchFocusNode: _searchFocusNode,
                scopeFilter: _scopeFilter,
                onScopeFilterChanged: (filter) =>
                    setState(() => _scopeFilter = filter),
                onSearchChanged: () => setState(() {}),
                onCreate: _openCreateBusiness,
                showCreateButton: canCreateBusiness,
              ),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: () async {
                    ref.invalidate(companyDirectoryProvider);
                    ref.invalidate(companyListLocalStatsProvider);
                    await ref.read(companyDirectoryProvider.future);
                  },
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: _maxContentWidth,
                      ),
                      child: _CompanyListBody(
                        entries: visibleEntries,
                        onAction: _handleCardAction,
                        onOpen: _openCompanyEntry,
                        onSyncToggle: _toggleCompanySync,
                      ),
                    ),
                  ),
                ),
              ),
              _BottomBar(
                supportPhone: _supportPhone,
                supportEmail: _supportEmail,
              ),
            ],
          );
        },
      ),
    );
  }
}

class _EmptyBusinessState extends StatelessWidget {
  const _EmptyBusinessState({
    required this.onCreate,
    required this.showCreateButton,
  });

  final VoidCallback onCreate;
  final bool showCreateButton;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 120,
                height: 120,
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.08),
                  borderRadius: AppRadius.lgBorder,
                ),
                child: Icon(
                  Icons.storefront_outlined,
                  size: 56,
                  color: AppColors.primary.withValues(alpha: 0.85),
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              Text(
                'No Business Found',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                showCreateButton
                    ? 'Create your first business to start billing.'
                    : 'Accept your invitation below to join a company.',
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                  color: AppColors.textSecondary,
                ),
                textAlign: TextAlign.center,
              ),
              if (showCreateButton) ...[
                const SizedBox(height: AppSpacing.xl),
                FilledButton(
                  onPressed: onCreate,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    minimumSize: const Size(220, 48),
                    shape: RoundedRectangleBorder(
                      borderRadius: AppRadius.mdBorder,
                    ),
                  ),
                  child: const Text('Create Business'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.cloud_off_outlined,
            size: 48,
            color: AppColors.error,
          ),
          const SizedBox(height: AppSpacing.md),
          const Text('Could not load businesses'),
          const SizedBox(height: AppSpacing.md),
          FilledButton(onPressed: onRetry, child: const Text('Try again')),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.searchController,
    required this.searchFocusNode,
    required this.scopeFilter,
    required this.onScopeFilterChanged,
    required this.onSearchChanged,
    required this.onCreate,
    required this.showCreateButton,
  });

  final TextEditingController searchController;
  final FocusNode searchFocusNode;
  final _CompanyScopeFilter scopeFilter;
  final ValueChanged<_CompanyScopeFilter> onScopeFilterChanged;
  final VoidCallback onSearchChanged;
  final VoidCallback onCreate;
  final bool showCreateButton;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: _BusinessListPageState._headerColor,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: _BusinessListPageState._maxContentWidth,
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.lg,
              AppSpacing.lg,
              AppSpacing.lg,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Company List',
                            style: Theme.of(context).textTheme.headlineSmall
                                ?.copyWith(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.3,
                                ),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            'Manage all your businesses from one place.',
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(
                                  color: Colors.white.withValues(alpha: 0.7),
                                ),
                          ),
                        ],
                      ),
                    ),
                    if (showCreateButton) ...[
                      const SizedBox(width: AppSpacing.md),
                      FilledButton.icon(
                        onPressed: onCreate,
                        icon: const Icon(
                          Icons.add,
                          size: 18,
                          color: Colors.white,
                        ),
                        label: const Text(
                          'Create Business',
                          style: TextStyle(color: Colors.white),
                        ),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.error,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.md,
                            vertical: AppSpacing.sm + 2,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: AppRadius.mdBorder,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: AppSpacing.lg),
                ValueListenableBuilder<TextEditingValue>(
                  valueListenable: searchController,
                  builder: (context, value, _) {
                    return TextField(
                      controller: searchController,
                      focusNode: searchFocusNode,
                      onChanged: (_) => onSearchChanged(),
                      style: const TextStyle(color: Colors.white, fontSize: 14),
                      decoration: InputDecoration(
                        hintText: 'Search companies by name, GSTIN or owner...',
                        hintStyle: TextStyle(
                          color: Colors.white.withValues(alpha: 0.55),
                          fontSize: 14,
                        ),
                        prefixIcon: Icon(
                          Icons.search,
                          color: Colors.white.withValues(alpha: 0.75),
                          size: 22,
                        ),
                        suffixIcon: value.text.isNotEmpty
                            ? IconButton(
                                icon: Icon(
                                  Icons.close,
                                  color: Colors.white.withValues(alpha: 0.7),
                                  size: 20,
                                ),
                                onPressed: () {
                                  searchController.clear();
                                  onSearchChanged();
                                },
                              )
                            : null,
                        filled: true,
                        fillColor: Colors.white.withValues(alpha: 0.1),
                        hoverColor: Colors.white.withValues(alpha: 0.02),
                        border: OutlineInputBorder(
                          borderRadius: AppRadius.mdBorder,
                          borderSide: BorderSide.none,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: AppRadius.mdBorder,
                          borderSide: BorderSide(
                            color: Colors.white.withValues(alpha: 0.08),
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: AppRadius.mdBorder,
                          borderSide: BorderSide(
                            color: Colors.white.withValues(alpha: 0.45),
                            width: 1.5,
                          ),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.md,
                          vertical: AppSpacing.sm + 2,
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: AppSpacing.md),
                _CompanyScopeFilterChips(
                  selected: scopeFilter,
                  onSelected: onScopeFilterChanged,
                ),
              ],
            ),
          ),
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
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.xs,
      children: [
        _ScopeChip(
          label: 'All',
          isSelected: selected == _CompanyScopeFilter.all,
          onTap: () => onSelected(_CompanyScopeFilter.all),
        ),
        _ScopeChip(
          label: 'My Companies',
          isSelected: selected == _CompanyScopeFilter.myCompanies,
          onTap: () => onSelected(_CompanyScopeFilter.myCompanies),
        ),
        _ScopeChip(
          label: 'Shared Companies',
          isSelected: selected == _CompanyScopeFilter.sharedCompanies,
          onTap: () => onSelected(_CompanyScopeFilter.sharedCompanies),
        ),
        _ScopeChip(
          label: 'Inactive Companies',
          isSelected: selected == _CompanyScopeFilter.inactiveCompanies,
          onTap: () => onSelected(_CompanyScopeFilter.inactiveCompanies),
        ),
      ],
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
            color: isSelected
                ? Colors.white
                : Colors.white.withValues(alpha: 0.1),
            borderRadius: AppRadius.mdBorder,
            border: Border.all(
              color: isSelected
                  ? Colors.white
                  : Colors.white.withValues(alpha: 0.22),
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: isSelected
                  ? _BusinessListPageState._headerColor
                  : Colors.white.withValues(alpha: 0.92),
              fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
              fontSize: 13,
            ),
          ),
        ),
      ),
    );
  }
}

class _CompanyListBody extends ConsumerWidget {
  const _CompanyListBody({
    required this.entries,
    required this.onAction,
    required this.onOpen,
    required this.onSyncToggle,
  });

  final List<CompanyListEntry> entries;
  final void Function(CompanyListEntry, CompanyCardMenuAction) onAction;
  final Future<void> Function(CompanyListEntry) onOpen;
  final Future<void> Function(CompanyListEntry) onSyncToggle;

  static CompanyCardMenuListing _menuListingFor(CompanyListEntry entry) {
    return entry.isInactiveListingEntry
        ? CompanyCardMenuListing.inactiveTab
        : CompanyCardMenuListing.activeTabs;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final backupByCompany = ref.watch(companyListBackupProvider);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _prefetchBusinessLogos(ref, entries);
    });

    if (entries.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.xl,
        ),
        children: const [
          SizedBox(height: 80),
          Center(
            child: Text(
              'No companies match your search or filters',
              style: TextStyle(color: AppColors.textSecondary),
            ),
          ),
        ],
      );
    }

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.xl,
      ),
      children: [
        Text(
          'Select a company to continue billing and inventory management.',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: AppColors.textSecondary,
            height: 1.4,
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        ...entries.map(
          (entry) => Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            child: BusinessListCardMotion(
              key: ValueKey(entry.id),
              isPendingDeletion: entry.isPendingDeletion,
              child: BusinessCard(
                entry: entry,
                menuListing: _menuListingFor(entry),
                backupUi: backupByCompany[entry.id],
                onOpen: () => onOpen(entry),
                onAccept:
                    entry.relationship.isPending &&
                        !entry.relationship.isExpired
                    ? () => onAction(entry, CompanyCardMenuAction.accept)
                    : null,
                onReject: entry.relationship.isPending
                    ? () => onAction(entry, CompanyCardMenuAction.reject)
                    : null,
                onSyncToggle: () => onSyncToggle(entry),
                onMenuAction: (action) => onAction(entry, action),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

void _prefetchBusinessLogos(WidgetRef ref, List<CompanyListEntry> entries) {
  if (entries.isEmpty) return;

  ref
      .read(appImagePrefetcherProvider)
      .prefetchItemsWindow(
        items: entries,
        firstVisibleIndex: 0,
        lastVisibleIndex: entries.length > 15 ? 14 : entries.length - 1,
        urlExtractor: (entry) => entry.logoUrl,
        lookahead: 20,
      );
}

class _BottomBar extends ConsumerWidget {
  const _BottomBar({
    required this.supportPhone,
    required this.supportEmail,
  });

  final String supportPhone;
  final String supportEmail;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final captionStyle = Theme.of(context).textTheme.bodySmall?.copyWith(
      color: AppColors.textSecondary,
      fontSize: 12,
    );

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Colors.grey.shade200)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: _BusinessListPageState._maxContentWidth,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: AppSpacing.sm + 4,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Wrap(
                    spacing: AppSpacing.lg,
                    runSpacing: AppSpacing.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _FooterContactItem(
                        icon: Icons.phone_outlined,
                        label: supportPhone,
                        style: captionStyle,
                      ),
                      _FooterContactItem(
                        icon: Icons.email_outlined,
                        label: supportEmail,
                        style: captionStyle,
                      ),
                    ],
                  ),
                ),
                TextButton(
                  onPressed: () => DeleteAccountFlow.start(context, ref),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.textSecondary,
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm,
                      vertical: AppSpacing.xs,
                    ),
                  ),
                  child: Text(
                    'Delete account',
                    style: captionStyle?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                TextButton(
                  onPressed: () async {
                    await ref.read(authProvider.notifier).logout();
                    if (context.mounted) context.go(AppRoutes.login);
                  },
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.error,
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm,
                      vertical: AppSpacing.xs,
                    ),
                  ),
                  child: Text(
                    'Logout',
                    style: captionStyle?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: AppColors.error,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FooterContactItem extends StatelessWidget {
  const _FooterContactItem({
    required this.icon,
    required this.label,
    required this.style,
  });

  final IconData icon;
  final String label;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: AppColors.textSecondary),
        const SizedBox(width: AppSpacing.xs),
        Text(label, style: style),
      ],
    );
  }
}
