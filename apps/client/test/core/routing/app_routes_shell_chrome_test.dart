import 'package:billing_baba/core/routing/app_routes.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AppRoutes.shouldHideShellChrome', () {
    test('sale screen work area keeps shell chrome', () {
      expect(
        AppRoutes.shouldHideShellChrome(
          AppRoutes.saleScreen,
          saleScreenUsesFullWindow: false,
        ),
        isFalse,
      );
    });

    test('sale screen full window mode hides shell chrome', () {
      expect(
        AppRoutes.shouldHideShellChrome(
          AppRoutes.saleScreen,
          saleScreenUsesFullWindow: true,
        ),
        isTrue,
      );
    });

    test('classic add sale still hides shell chrome', () {
      expect(
        AppRoutes.shouldHideShellChrome(
          AppRoutes.addSale,
          saleScreenUsesFullWindow: false,
        ),
        isTrue,
      );
    });

    test('add payment-in keeps shell chrome on desktop', () {
      expect(
        AppRoutes.shouldHideShellChrome(
          AppRoutes.addPaymentIn,
          saleScreenUsesFullWindow: true,
        ),
        isFalse,
      );
    });
  });
}
