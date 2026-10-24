import 'dart:async';

import 'package:billing_baba/core/routing/app_routes.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/inventory/presentation/shared/add_item_settings_flow.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// Field toggles shown from the Add Item screen settings gear.
Future<void> showMobileAddItemSettingsSheet(BuildContext context) {
  final hostContext = context;

  return showGeneralDialog<void>(
    context: context,
    useRootNavigator: true,
    barrierLabel: 'Dismiss',
    barrierColor: Colors.black.withValues(alpha: 0.45),
    transitionDuration: const Duration(milliseconds: 250),
    pageBuilder: (dialogContext, _, _) {
      return GestureDetector(
        onTap: () => Navigator.of(dialogContext).pop(),
        behavior: HitTestBehavior.opaque,
        child: Material(
          color: Colors.transparent,
          child: Align(
            alignment: Alignment.centerRight,
            child: GestureDetector(
              onTap: () {},
              child: _AddItemSettingsPanel(
                dialogContext: dialogContext,
                hostContext: hostContext,
              ),
            ),
          ),
        ),
      );
    },
    transitionBuilder: (context, animation, _, child) {
      return SlideTransition(
        position: Tween<Offset>(begin: const Offset(1, 0), end: Offset.zero)
            .animate(
              CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
            ),
        child: child,
      );
    },
  );
}

class _AddItemSettingsPanel extends StatelessWidget {
  const _AddItemSettingsPanel({
    required this.dialogContext,
    required this.hostContext,
  });

  final BuildContext dialogContext;
  final BuildContext hostContext;

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final panelWidth = screenWidth * 0.88;

    return Material(
      color: AppColors.surface,
      elevation: 16,
      shadowColor: Colors.black.withValues(alpha: 0.15),
      child: SizedBox(
        width: panelWidth,
        height: MediaQuery.sizeOf(context).height,
        child: SafeArea(
          child: AddItemSettingsFlow(
            layout: AddItemSettingsLayout.mobile,
            onClose: () => Navigator.of(dialogContext).pop(),
            onMoreSettings: () {
              final router = GoRouter.of(hostContext);
              Navigator.of(dialogContext).pop();
              Navigator.of(hostContext).pop();
              unawaited(router.push(AppRoutes.itemsSettings));
            },
          ),
        ),
      ),
    );
  }
}
