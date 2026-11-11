import 'package:billing_baba/core/routing/app_routes.dart';
import 'package:billing_baba/core/shell/shell_system_back_scope.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('isMobileBottomNavRoot', () {
    test('matches primary bottom-nav tab routes', () {
      expect(isMobileBottomNavRoot(AppRoutes.home), isTrue);
      expect(isMobileBottomNavRoot(AppRoutes.items), isTrue);
      expect(isMobileBottomNavRoot(AppRoutes.partyDetails), isTrue);
      expect(isMobileBottomNavRoot(AppRoutes.reports), isTrue);
      expect(isMobileBottomNavRoot(AppRoutes.saleScreen), isTrue);
    });

    test('rejects nested routes under tabs', () {
      expect(isMobileBottomNavRoot(AppRoutes.itemsDetail), isFalse);
      expect(isMobileBottomNavRoot(AppRoutes.reportsSales), isFalse);
      expect(isMobileBottomNavRoot(AppRoutes.settingsMenu), isFalse);
    });
  });

  group('mobileCoarseBackParent', () {
    test('returns tab root for nested go routes', () {
      expect(mobileCoarseBackParent(AppRoutes.reportsSales), AppRoutes.reports);
      expect(mobileCoarseBackParent(AppRoutes.itemsDetail), AppRoutes.items);
      expect(
        mobileCoarseBackParent(AppRoutes.partyGroups),
        AppRoutes.partyDetails,
      );
    });

    test('returns null at tab root or settings', () {
      expect(mobileCoarseBackParent(AppRoutes.reports), isNull);
      expect(mobileCoarseBackParent(AppRoutes.settingsGeneral), isNull);
    });
  });
}
