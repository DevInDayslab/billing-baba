import 'dart:async';
import 'dart:math' as math;

import 'package:billing_baba/core/routing/app_routes.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/inventory/presentation/shared/add_item_settings_flow.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

const _panelBorder = Color(0xFFE0E0E0);

/// Slide-in item settings while adding or editing an item (desktop).
Future<void> showItemSettingsSidePanel({
  required BuildContext context,
  bool closeHostOnMoreSettings = false,
}) {
  final hostContext = context;

  return showGeneralDialog<void>(
    context: context,
    useRootNavigator: true,
    barrierDismissible: true,
    barrierLabel: 'Item settings',
    barrierColor: Colors.black.withValues(alpha: 0.35),
    transitionDuration: const Duration(milliseconds: 260),
    pageBuilder: (dialogContext, _, _) {
      return Align(
        alignment: Alignment.centerRight,
        child: _ItemSettingsSidePanel(
          onClose: () => Navigator.of(dialogContext).pop(),
          onMoreSettings: () {
            final router = GoRouter.of(hostContext);
            Navigator.of(dialogContext).pop();
            if (closeHostOnMoreSettings) {
              Navigator.of(hostContext).pop();
            }
            unawaited(router.push(AppRoutes.itemsSettings));
          },
        ),
      );
    },
    transitionBuilder: (context, animation, _, child) {
      final offset = Tween<Offset>(
        begin: const Offset(1, 0),
        end: Offset.zero,
      ).animate(CurvedAnimation(parent: animation, curve: Curves.easeOutCubic));

      return SlideTransition(position: offset, child: child);
    },
  );
}

class _ItemSettingsSidePanel extends StatelessWidget {
  const _ItemSettingsSidePanel({
    required this.onClose,
    required this.onMoreSettings,
  });

  final VoidCallback onClose;
  final VoidCallback onMoreSettings;

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final panelWidth = math.min(420.0, math.max(300.0, screenWidth * 0.36));

    return RepaintBoundary(
      child: Material(
        color: AppColors.surface,
        clipBehavior: Clip.antiAlias,
        elevation: 12,
        shadowColor: Colors.black26,
        child: SafeArea(
          child: SizedBox(
            width: panelWidth,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Divider(height: 1, color: _panelBorder),
                Expanded(
                  child: AddItemSettingsFlow(
                    layout: AddItemSettingsLayout.desktop,
                    onClose: onClose,
                    onMoreSettings: onMoreSettings,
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
