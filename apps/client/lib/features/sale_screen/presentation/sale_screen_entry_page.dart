import 'package:billing_baba/core/routing/app_routes.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/pos/presentation/mobile/pos_page.dart';
import 'package:billing_baba/features/sale_screen/application/sale_screen_route_bootstrap.dart';
import 'package:billing_baba/features/sale_screen/presentation/sale_screen_page.dart';
import 'package:billing_baba/features/sale_screen/presentation/widgets/sale_screen_desktop_window_scope.dart';
import 'package:billing_baba/shared/widgets/adaptive_page.dart';
import 'package:billing_baba/shared/widgets/app_loader.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Platform entry for [AppRoutes.saleScreen].
///
/// Desktop keeps the keyboard-first [SaleScreenPage]. Mobile uses [MobilePosPage].
class SaleScreenEntryPage extends ConsumerStatefulWidget {
  const SaleScreenEntryPage({super.key});

  @override
  ConsumerState<SaleScreenEntryPage> createState() =>
      _SaleScreenEntryPageState();
}

class _SaleScreenEntryPageState extends ConsumerState<SaleScreenEntryPage> {
  bool _bootstrapScheduled = false;
  bool _isBootstrapping = false;
  String? _bootstrapError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _scheduleBootstrap());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _scheduleBootstrap();
  }

  void _scheduleBootstrap() {
    if (_bootstrapScheduled) return;
    final params = GoRouterState.of(context).uri.queryParameters;
    if (params.isEmpty) return;

    _bootstrapScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      _bootstrapScheduled = false;
      if (!mounted) return;

      setState(() {
        _isBootstrapping = true;
        _bootstrapError = null;
      });

      try {
        await handleSaleScreenRouteQuery(ref: ref, queryParameters: params);
        if (mounted) {
          context.go(AppRoutes.saleScreen);
        }
      } on SaleScreenRedirect catch (redirect) {
        if (mounted) {
          context.go(redirect.route);
        }
      } catch (error) {
        if (mounted) {
          setState(() {
            _bootstrapError = error is StateError
                ? error.message
                : error.toString();
          });
        }
      } finally {
        if (mounted) {
          setState(() => _isBootstrapping = false);
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_bootstrapError != null) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Could not open this bill for editing.',
                  style: Theme.of(context).textTheme.titleMedium,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  _bootstrapError!,
                  style: Theme.of(context).textTheme.bodySmall,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacing.lg),
                FilledButton(
                  onPressed: () => context.go(AppRoutes.saleInvoices),
                  child: const Text('Back to invoices'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (_isBootstrapping) {
      return const Scaffold(body: Center(child: AppLoader()));
    }

    return const AdaptivePage(
      desktop: SaleScreenDesktopWindowScope(child: SaleScreenPage()),
      mobile: MobilePosPage(),
    );
  }
}
