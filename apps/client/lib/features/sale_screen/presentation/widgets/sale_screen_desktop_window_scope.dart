import 'dart:async';

import 'package:billing_baba/features/sales/application/sale_invoice_settings_provider.dart';
import 'package:billing_baba/features/sale_screen/application/sale_screen_window_presentation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Applies [SaleScreenWindowMode] while the desktop sale screen is mounted.
class SaleScreenDesktopWindowScope extends ConsumerStatefulWidget {
  const SaleScreenDesktopWindowScope({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<SaleScreenDesktopWindowScope> createState() =>
      _SaleScreenDesktopWindowScopeState();
}

class _SaleScreenDesktopWindowScopeState
    extends ConsumerState<SaleScreenDesktopWindowScope> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _applyFromSettings());
  }

  @override
  void dispose() {
    unawaited(SaleScreenWindowPresentation.restoreAfterSaleScreen());
    super.dispose();
  }

  void _applyFromSettings() {
    if (!mounted) return;
    final mode = ref.read(saleScreenWindowModeProvider);
    unawaited(SaleScreenWindowPresentation.apply(mode));
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(saleScreenWindowModeProvider, (previous, next) {
      if (previous == next) return;
      unawaited(SaleScreenWindowPresentation.apply(next));
    });

    return widget.child;
  }
}
