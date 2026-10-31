import 'package:billing_baba/core/router/app_routes.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/payment_in_dialog.dart';
import 'package:billing_baba/features/sales/presentation/mobile/add_payment_in_page.dart';
import 'package:billing_baba/shared/widgets/adaptive_page.dart';
import 'package:billing_baba/shared/widgets/app_loader.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class AddPaymentInPage extends StatelessWidget {
  const AddPaymentInPage({
    super.key,
    this.paymentId,
    this.initialPartyId,
    this.initialPartyName,
  });

  final String? paymentId;
  final String? initialPartyId;
  final String? initialPartyName;

  @override
  Widget build(BuildContext context) {
    return AdaptivePage(
      desktop: DesktopAddPaymentInRoutePage(
        paymentId: paymentId,
        initialPartyId: initialPartyId,
        initialPartyName: initialPartyName,
      ),
      mobile: MobileAddPaymentInPage(
        paymentId: paymentId,
        initialPartyId: initialPartyId,
        initialPartyName: initialPartyName,
      ),
    );
  }
}

/// Desktop uses the Payment-In modal on the list page; this route reuses it for
/// deep links and `context.push` without entering POS or a chromeless shell.
class DesktopAddPaymentInRoutePage extends StatefulWidget {
  const DesktopAddPaymentInRoutePage({
    super.key,
    this.paymentId,
    this.initialPartyId,
    this.initialPartyName,
  });

  final String? paymentId;
  final String? initialPartyId;
  final String? initialPartyName;

  @override
  State<DesktopAddPaymentInRoutePage> createState() =>
      _DesktopAddPaymentInRoutePageState();
}

class _DesktopAddPaymentInRoutePageState
    extends State<DesktopAddPaymentInRoutePage> {
  var _opened = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _openForm());
  }

  Future<void> _openForm() async {
    if (!mounted || _opened) return;
    _opened = true;

    await showPaymentInDialog(
      context,
      paymentId: widget.paymentId,
      initialPartyId: widget.initialPartyId,
      initialPartyName: widget.initialPartyName,
    );

    if (!mounted) return;
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.salePaymentIn);
    }
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(body: Center(child: AppLoader()));
  }
}
