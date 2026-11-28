import 'package:billing_baba/features/collaboration/application/collaboration_init_provider.dart';
import 'package:billing_baba/features/collaboration/application/company_session_provider.dart';
import 'package:billing_baba/features/collaboration/application/members_provider.dart';
import 'package:billing_baba/features/collaboration/domain/models/business_member.dart';
import 'package:billing_baba/features/collaboration/domain/models/company_relationship.dart';
import 'package:billing_baba/features/collaboration/domain/models/company_session.dart';
import 'package:billing_baba/features/collaboration/domain/models/member_status.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

String rackShelfEmployeeLabel(BusinessMember member) {
  final name = member.fullName.trim();
  if (name.isNotEmpty) return name;
  return member.id.trim();
}

List<String> assignableRackShelfEmployeeLabels(List<BusinessMember> members) {
  final labels =
      members
          .where((member) => member.isOwner || member.status.isJoined)
          .map(rackShelfEmployeeLabel)
          .where((label) => label.isNotEmpty)
          .toSet()
          .toList()
        ..sort();
  return labels;
}

String? rackShelfDefaultEmployeeLabelFromSession(CompanySession session) {
  final name = session.currentUserName.trim();
  if (name.isNotEmpty) return name;
  final id = session.currentUserId.trim();
  if (id.isNotEmpty) return id;
  final phone = session.currentUserPhone.trim();
  return phone.isEmpty ? null : phone;
}

String? resolveRackShelfDefaultEmployeeLabel(
  CompanySession session,
  List<BusinessMember> members,
) {
  final currentMember = members
      .where((member) => member.isCurrentUser)
      .firstOrNull;
  if (currentMember != null) {
    return rackShelfEmployeeLabel(currentMember);
  }

  final name = session.currentUserName.trim();
  if (name.isNotEmpty) {
    final byName = members
        .where((member) => member.fullName.trim() == name)
        .firstOrNull;
    if (byName != null) return rackShelfEmployeeLabel(byName);
    return name;
  }

  return rackShelfDefaultEmployeeLabelFromSession(session);
}

final rackShelfStaffEmployeeLabelsProvider = FutureProvider<List<String>>((
  ref,
) async {
  ref.watch(collaborationInitProvider);
  final members = await ref.watch(membersProvider.future);
  return assignableRackShelfEmployeeLabels(members);
});

final rackShelfDefaultEmployeeLabelProvider = Provider<String?>((ref) {
  ref.watch(collaborationInitProvider);
  final session = ref.watch(companySessionProvider);
  if (session == null) return null;

  final membersAsync = ref.watch(membersProvider);
  return membersAsync.maybeWhen(
    data: (members) => resolveRackShelfDefaultEmployeeLabel(session, members),
    orElse: () => rackShelfDefaultEmployeeLabelFromSession(session),
  );
});

final rackShelfCanPickStaffProvider = Provider<bool>((ref) {
  final session = ref.watch(companySessionProvider);
  if (session == null) return false;
  return session.isOwner ||
      session.relationship == CompanyRelationship.secondaryAdmin;
});
