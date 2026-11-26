import 'dart:async';

import 'package:billing_baba/core/config/app_config.dart';
import 'package:billing_baba/core/routing/app_navigator_key.dart';
import 'package:billing_baba/core/routing/app_router.dart';
import 'package:billing_baba/features/app_update/application/update_controller.dart';
import 'package:billing_baba/features/app_update/application/update_state.dart';
import 'package:billing_baba/features/app_update/application/update_ui_policy.dart';
import 'package:billing_baba/features/app_update/presentation/update_dialog.dart';
import 'package:billing_baba/features/app_update/presentation/update_notice_dialog.dart';
import 'package:billing_baba/features/auth/application/auth_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Checks for updates on launch and periodically, signed in or not, and prompts
/// with [UpdateNoticeDialog] followed by [UpdateDialog].
class AppUpdateCoordinator extends ConsumerStatefulWidget {
  const AppUpdateCoordinator({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<AppUpdateCoordinator> createState() =>
      _AppUpdateCoordinatorState();
}

class _AppUpdateCoordinatorState extends ConsumerState<AppUpdateCoordinator> {
  Timer? _periodicTimer;
  GoRouter? _router;
  bool _prompting = false;

  @override
  void initState() {
    super.initState();
    // Deferred: providers must not be modified while the tree is building.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !AppConfig.updateManifestConfigured) return;
      unawaited(_checkAndPrompt());
      _periodicTimer = Timer.periodic(const Duration(hours: 6), (_) {
        unawaited(_checkAndPrompt());
      });
    });
  }

  @override
  void dispose() {
    _periodicTimer?.cancel();
    _router?.routerDelegate.removeListener(_promptAfterFrame);
    super.dispose();
  }

  Future<void> _checkAndPrompt() async {
    if (_prompting || isUpdateDialogOpen) return;
    await ref.read(updateControllerProvider.notifier).checkAutomatically();
    if (!mounted) return;
    await _promptIfPending();
  }

  bool get _canShow {
    final router = _router;
    if (router == null) return false;
    return canShowUpdateUi(
      location: router.routerDelegate.currentConfiguration.uri.path,
      authStatus: ref.read(authProvider).status,
    );
  }

  Future<void> _promptIfPending() async {
    if (_prompting || isUpdateDialogOpen || !_canShow) return;

    final state = ref.read(updateControllerProvider);
    final forced = state.isForced;
    final controller = ref.read(updateControllerProvider.notifier);
    // A forced update that is already past the notice resumes in its dialog.
    final resumeForced =
        forced &&
        state.updateInfo != null &&
        state.status != UpdateStatus.updateAvailable;

    if (!resumeForced) {
      if (state.status != UpdateStatus.updateAvailable) return;
      if (!forced &&
          (controller.optionalDismissedThisSession ||
              controller.optionalDialogShownThisSession)) {
        return;
      }
    }

    final context = rootNavigatorKey.currentContext;
    if (context == null) return;

    _prompting = true;
    var repeat = false;
    try {
      if (!resumeForced) {
        final accepted = await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (_) => UpdateNoticeDialog(isForced: forced),
        );
        if (!mounted) return;
        if (accepted == null) {
          // A route change discarded the notice before the user answered.
          repeat = true;
          return;
        }
        if (!accepted) {
          controller.dismissOptional();
          return;
        }
        if (!forced) controller.markOptionalDialogShown();
      }
      await showUpdateDialog(isForced: forced);
      // A forced update cannot be left, however its dialog was closed.
      repeat = forced;
    } finally {
      _prompting = false;
      if (repeat && mounted) _promptAfterFrame();
    }
  }

  void _promptAfterFrame() {
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        if (mounted) unawaited(_promptIfPending());
      })
      ..ensureVisualUpdate();
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(appRouterProvider);
    if (!identical(router, _router)) {
      _router?.routerDelegate.removeListener(_promptAfterFrame);
      // The delegate can notify mid-build, so the listener only schedules work.
      router.routerDelegate.addListener(_promptAfterFrame);
      _router = router;
    }
    ref.listen(authProvider, (_, _) => _promptAfterFrame());

    return widget.child;
  }
}
