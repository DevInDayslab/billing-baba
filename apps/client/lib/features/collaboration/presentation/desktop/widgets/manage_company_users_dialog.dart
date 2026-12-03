import 'dart:async';

import 'package:billing_baba/core/network/api_error_parser.dart';
import 'package:billing_baba/core/network/offline_ui_messages.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/app_lock/application/app_lock_controller.dart';
import 'package:billing_baba/features/app_lock/application/app_lock_providers.dart';
import 'package:billing_baba/features/app_lock/presentation/company_passcode_gate.dart';
import 'package:billing_baba/features/auth/application/auth_provider.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/collaboration/application/company_session_service.dart';
import 'package:billing_baba/features/collaboration/application/company_session_service_provider.dart';
import 'package:billing_baba/features/collaboration/application/members_provider.dart';
import 'package:billing_baba/features/collaboration/domain/models/company_list_entry.dart';
import 'package:billing_baba/features/collaboration/presentation/desktop/widgets/collaboration_members_section.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _dialogMaxWidth = 960.0;
const _dialogHeight = 560.0;
const _prepareTimeout = Duration(seconds: 45);

/// Opens the team members of [entry] from the company list, behind that
/// company's passcode.
Future<void> showManageCompanyUsersModal(
  BuildContext context,
  WidgetRef ref, {
  required CompanyListEntry entry,
}) async {
  if (!context.mounted) return;
  await runProtectedCompanyAction(
    context,
    businessId: entry.id,
    companyName: entry.name,
    action: () => _loadAndShowMembers(context, ref, entry),
  );
}

Future<void> _loadAndShowMembers(
  BuildContext context,
  WidgetRef ref,
  CompanyListEntry entry,
) async {
  if (!context.mounted) return;

  final navigator = Navigator.of(context, rootNavigator: true);
  var loadingVisible = false;

  unawaited(
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      useRootNavigator: true,
      builder: (context) => const PopScope(
        canPop: false,
        child: Center(
          child: Card(
            child: Padding(
              padding: EdgeInsets.all(AppSpacing.xl),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: AppSpacing.md),
                  Text('Loading team members...'),
                ],
              ),
            ),
          ),
        ),
      ),
    ).whenComplete(() => loadingVisible = false),
  );

  // Ensure the loading route is mounted before we pop it later.
  await SchedulerBinding.instance.endOfFrame;
  loadingVisible = navigator.canPop();

  void dismissLoading() {
    if (!loadingVisible || !context.mounted) return;
    if (navigator.canPop()) {
      navigator.pop();
      loadingVisible = false;
    }
  }

  try {
    final sessionService = await ref.read(companySessionServiceProvider.future);
    await sessionService
        .prepareForMemberManagement(entry)
        // Load before showing, so another company's list never flashes.
        .then((_) => ref.read(membersProvider.notifier).reload())
        .timeout(
          _prepareTimeout,
          onTimeout: () => throw const BusinessSelectionFailed(
            'Loading team members timed out. Check your connection and try again.',
          ),
        );
  } on CompanySessionOpenBlocked catch (error) {
    dismissLoading();
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message)),
      );
    }
    return;
  } on BusinessSelectionFailed catch (error) {
    dismissLoading();
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message)),
      );
    }
    return;
  } on Object catch (error) {
    dismissLoading();
    if (context.mounted) {
      final message = error is DioException
          ? ApiErrorParser.userFacingMessage(error)
          : OfflineUiMessages.messageFor(error);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
    }
    return;
  }

  dismissLoading();

  if (!context.mounted) return;

  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    useRootNavigator: true,
    builder: (context) => _ManageCompanyUsersDialog(
      companyId: entry.id,
      companyName: entry.name,
    ),
  );
}

class _ManageCompanyUsersDialog extends ConsumerWidget {
  const _ManageCompanyUsersDialog({
    required this.companyId,
    required this.companyName,
  });

  final String companyId;
  final String companyName;

  /// Removes this dialog and anything opened from it.
  void _close(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!context.mounted) return;
      final route = ModalRoute.of(context);
      if (route == null || !route.isActive) return;
      Navigator.of(context, rootNavigator: true)
        ..popUntil((other) => other == route || other.isFirst)
        ..pop();
    });
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // The members belong to this company's session: close as soon as the app
    // leaves it or locks.
    ref
      ..listen(authProvider.select(sessionBusinessId), (_, businessId) {
        if (businessId != companyId) _close(context);
      })
      ..listen(appLockProvider.select((lock) => lock.isGating), (_, isGating) {
        if (isGating) _close(context);
      });

    final width = MediaQuery.sizeOf(context).width;
    final dialogWidth = width >= _dialogMaxWidth + AppSpacing.lg * 2
        ? _dialogMaxWidth
        : width - AppSpacing.lg * 2;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.md,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: dialogWidth,
          minHeight: _dialogHeight,
          maxHeight: MediaQuery.sizeOf(context).height * 0.85,
        ),
        child: Material(
          color: AppColors.surface,
          borderRadius: AppRadius.lgBorder,
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.lg,
                  AppSpacing.md,
                  AppSpacing.md,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Manage Users',
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textPrimary,
                                ),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            companyName,
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(color: AppColors.textSecondary),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            'Invite teammates and manage roles for this company.',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: AppColors.textSecondary),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: const CollaborationMembersSection(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
