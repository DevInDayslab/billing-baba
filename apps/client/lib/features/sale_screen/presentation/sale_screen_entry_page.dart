import 'package:billing_baba/features/pos/presentation/mobile/pos_page.dart';
import 'package:billing_baba/features/sale_screen/presentation/sale_screen_page.dart';
import 'package:billing_baba/shared/widgets/adaptive_page.dart';
import 'package:flutter/widgets.dart';

/// Platform entry for [AppRoutes.saleScreen].
///
/// Desktop keeps the keyboard-first [SaleScreenPage]. Mobile uses [MobilePosPage].
class SaleScreenEntryPage extends StatelessWidget {
  const SaleScreenEntryPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const AdaptivePage(
      desktop: SaleScreenPage(),
      mobile: MobilePosPage(),
    );
  }
}
