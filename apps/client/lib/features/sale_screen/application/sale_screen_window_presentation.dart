import 'package:billing_baba/core/platform/app_platform.dart';
import 'package:billing_baba/features/sales/models/sale_invoice_settings.dart';
import 'package:flutter/foundation.dart';
import 'package:window_manager/window_manager.dart';

/// Applies and restores the desktop window while the sale screen is open.
abstract final class SaleScreenWindowPresentation {
  static bool? _wasFullScreenBeforeEnter;
  static bool? _wasMaximizedBeforeEnter;

  static Future<void> apply(SaleScreenWindowMode mode) async {
    if (kIsWeb || !AppPlatform.current.isDesktop) return;

    try {
      await windowManager.ensureInitialized();
      _capturePreEnterStateIfNeeded();
      switch (mode) {
        case SaleScreenWindowMode.workArea:
          await windowManager.setFullScreen(false);
          if (!await windowManager.isMaximized()) {
            await windowManager.maximize();
          }
        case SaleScreenWindowMode.fullScreen:
          await windowManager.setFullScreen(true);
      }
    } on Object catch (error, stackTrace) {
      debugPrint('sale_screen_window_presentation: apply failed: $error');
      debugPrint('$stackTrace');
    }
  }

  static Future<void> restoreAfterSaleScreen() async {
    if (kIsWeb || !AppPlatform.current.isDesktop) return;
    if (_wasFullScreenBeforeEnter == null && _wasMaximizedBeforeEnter == null) {
      return;
    }

    final wasFullScreen = _wasFullScreenBeforeEnter ?? false;
    final wasMaximized = _wasMaximizedBeforeEnter ?? false;
    _wasFullScreenBeforeEnter = null;
    _wasMaximizedBeforeEnter = null;

    try {
      await windowManager.ensureInitialized();
      await windowManager.setFullScreen(false);
      if (wasMaximized) {
        await windowManager.maximize();
      } else if (wasFullScreen) {
        await windowManager.setFullScreen(true);
      }
    } on Object catch (error, stackTrace) {
      debugPrint('sale_screen_window_presentation: restore failed: $error');
      debugPrint('$stackTrace');
    }
  }

  static Future<void> _capturePreEnterStateIfNeeded() async {
    if (_wasFullScreenBeforeEnter != null) return;
    _wasFullScreenBeforeEnter = await windowManager.isFullScreen();
    _wasMaximizedBeforeEnter = await windowManager.isMaximized();
  }
}
