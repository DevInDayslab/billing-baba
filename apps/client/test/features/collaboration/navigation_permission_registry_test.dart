import 'package:billing_baba/core/routing/app_routes.dart';
import 'package:billing_baba/features/business/models/business_model.dart'
    as business;
import 'package:billing_baba/features/collaboration/application/navigation_permission_registry.dart';
import 'package:billing_baba/features/collaboration/application/permission_service.dart';
import 'package:billing_baba/features/collaboration/domain/models/company_list_entry.dart';
import 'package:billing_baba/features/collaboration/domain/models/company_relationship.dart';
import 'package:billing_baba/features/collaboration/domain/models/company_session.dart';
import 'package:billing_baba/features/collaboration/domain/models/role.dart';
import 'package:billing_baba/features/collaboration/domain/role_permission_registry.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('NavigationPermissionRegistry', () {
    test('shows standard nav when company session is not seeded yet', () {
      final service = PermissionService(null);

      expect(
        NavigationPermissionRegistry.isVisible(AppRoutes.home, service),
        isTrue,
      );
      expect(
        NavigationPermissionRegistry.isVisible(AppRoutes.parties, service),
        isTrue,
      );
      expect(
        NavigationPermissionRegistry.isVisible(AppRoutes.saleInvoices, service),
        isTrue,
      );
      expect(
        NavigationPermissionRegistry.isPurchaseNavVisible(service),
        isTrue,
      );
    });

    test('hides owner-only routes when session is not seeded', () {
      final service = PermissionService(null);

      expect(
        NavigationPermissionRegistry.isVisible(AppRoutes.utilities, service),
        isFalse,
      );
      expect(
        NavigationPermissionRegistry.isVisible(AppRoutes.developer, service),
        isFalse,
      );
      expect(
        NavigationPermissionRegistry.isVisible(AppRoutes.plansPricing, service),
        isFalse,
      );
    });
    test('hides utilities for biller shared session', () {
      const entry = CompanyListEntry(
        id: 'sh-1',
        name: 'Shared',
        relationship: CompanyRelationship.member,
        role: Role.biller,
        syncStatus: business.SyncStatus.on,
        source: CompanyListSource.collaborationApi,
      );
      final session = CompanySession.shared(
        entry: entry,
        userId: 'u1',
        userName: 'Biller',
        userPhone: '91',
        preset: RolePermissionRegistry.presetFor(Role.biller),
      );
      final service = PermissionService(session);

      expect(
        NavigationPermissionRegistry.isVisible(AppRoutes.utilities, service),
        isFalse,
      );
    });
  });
}
