import 'dart:convert';

import 'package:billing_baba/features/auth/models/auth_session.dart';
import 'package:billing_baba/features/auth/models/auth_user.dart';
import 'package:billing_baba/features/auth/models/business_summary.dart';
import 'package:billing_baba/features/collaboration/application/company_session_seeder.dart';
import 'package:billing_baba/features/collaboration/domain/models/company_list_entry.dart';
import 'package:billing_baba/features/collaboration/domain/models/company_relationship.dart';
import 'package:billing_baba/features/collaboration/domain/models/permission_module.dart';
import 'package:billing_baba/features/collaboration/domain/models/role.dart';
import 'package:billing_baba/features/collaboration/application/permission_service.dart';
import 'package:billing_baba/features/business/models/business_model.dart'
    as business;
import 'package:flutter_test/flutter_test.dart';

String _token({required String businessId, String role = 'owner'}) {
  final payload = base64Url.encode(
    utf8.encode(
      '{"business_id":"$businessId","role":"$role","account_id":"acct-1"}',
    ),
  );
  return 'header.$payload.signature';
}

void main() {
  group('CompanySessionSeeder', () {
    test('builds owner session for owner membership', () {
      final session = AuthSession(
        accessToken: _token(businessId: 'own-1', role: 'owner'),
        refreshToken: 'r',
        expiresIn: 900,
        user: const AuthUser(id: 'u1', phone: '91', role: 'owner'),
        businesses: const [
          BusinessSummary(id: 'own-1', name: 'My Co', role: 'owner'),
        ],
      );

      final companySession = CompanySessionSeeder.buildSessionFromAuth(
        session: session,
        userId: 'u1',
        userName: 'Owner',
        userPhone: '91',
      );

      expect(companySession, isNotNull);
      expect(companySession!.isOwner, isTrue);
      expect(companySession.hasFullAccess, isTrue);
    });

    test('builds shared biller session from directory role', () {
      final session = AuthSession(
        accessToken: _token(businessId: 'sh-1', role: 'staff'),
        refreshToken: 'r',
        expiresIn: 900,
        user: const AuthUser(id: 'u2', phone: '92', role: 'staff'),
        businesses: const [
          BusinessSummary(id: 'sh-1', name: 'Shared Co', role: 'staff'),
        ],
      );

      const directory = [
        CompanyListEntry(
          id: 'sh-1',
          name: 'Shared Co',
          relationship: CompanyRelationship.member,
          role: Role.biller,
          syncStatus: business.SyncStatus.on,
          source: CompanyListSource.collaborationApi,
        ),
      ];

      final companySession = CompanySessionSeeder.buildSessionFromAuth(
        session: session,
        userId: 'u2',
        userName: 'Biller',
        userPhone: '92',
        directory: directory,
      );

      expect(companySession, isNotNull);
      expect(companySession!.isOwner, isFalse);
      expect(companySession.role, Role.biller);

      final permissions = PermissionService(companySession);
      expect(permissions.canView(PermissionModule.party), isTrue);
      expect(permissions.canView(PermissionModule.syncSettings), isFalse);
    });
  });
}
