import 'dart:async';

import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/collaboration/application/company_access_provider.dart';
import 'package:billing_baba/features/collaboration/application/invitations_provider.dart';
import 'package:billing_baba/features/collaboration/application/members_provider.dart';
import 'package:billing_baba/features/collaboration/application/sync_share_live_sync_service.dart';
import 'package:billing_baba/features/collaboration/application/sync_share_refresh_provider.dart';
import 'package:billing_baba/features/collaboration/domain/models/business_member.dart';
import 'package:billing_baba/features/collaboration/domain/models/member_status.dart';
import 'package:billing_baba/features/collaboration/domain/models/permission_action.dart';
import 'package:billing_baba/features/collaboration/domain/models/permission_module.dart';
import 'package:billing_baba/features/collaboration/permissions/permission_gate.dart';
import 'package:billing_baba/features/collaboration/presentation/desktop/widgets/collaboration_action_helper.dart';
import 'package:billing_baba/features/collaboration/presentation/desktop/widgets/delete_member_dialog.dart';
import 'package:billing_baba/features/collaboration/presentation/desktop/widgets/member_form_dialog.dart';
import 'package:billing_baba/features/collaboration/presentation/desktop/widgets/members_table.dart';
import 'package:billing_baba/features/collaboration/presentation/widgets/collaboration_invite_share_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class CollaborationMembersSection extends ConsumerWidget {
  const CollaborationMembersSection({
    this.showTitle = true,
    this.expand = true,
    super.key,
  });

  final bool showTitle;
  final bool expand;

  void _silentRefresh(WidgetRef ref) {
    unawaited(
      ref
          .read(syncShareRefreshProvider.notifier)
          .refresh(
            manual: true,
            trigger: SyncShareRefreshTrigger.manual,
          ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final membersAsync = ref.watch(membersProvider);

    final table = MembersTable(
      membersAsync: membersAsync,
      onRefresh: () => _silentRefresh(ref),
      onInvite: () => showAddMemberDialog(context, ref),
      onEdit: (member) => showEditMemberDialog(context, ref, member),
      onDelete: (member) => _confirmDelete(context, ref, member),
      onReinvite: (member) => _reinvite(context, ref, member),
      onRoleChange: (member, newRole) => runCollaborationAction(
        context,
        () => ref.read(membersProvider.notifier).changeRole(member.id, newRole),
        successMessage: 'Role updated',
      ),
    );

    final children = <Widget>[
      if (showTitle) ...[
        Row(
          children: [
            const Text(
              'Members',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
            const Spacer(),
            PermissionGate(
              module: PermissionModule.syncSettings,
              action: PermissionAction.share,
              child: FilledButton.icon(
                onPressed: () => showAddMemberDialog(context, ref),
                icon: const Icon(Icons.person_add_outlined, size: 18),
                label: const Text('Invite User'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
      ],
      if (expand) Expanded(child: table) else table,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    BusinessMember member,
  ) async {
    final isPending = member.status == MemberStatus.pending;
    final confirmed = isPending
        ? await showCancelInvitationDialog(
            context,
            memberName: member.fullName,
          )
        : await showDeleteMemberDialog(
            context,
            memberName: member.fullName,
          );
    if (confirmed != true || !context.mounted) return;

    if (isPending && member.invitationId != null) {
      await runCollaborationAction(
        context,
        () =>
            ref.read(invitationsProvider.notifier).cancel(member.invitationId!),
        successMessage: 'Invitation cancelled for ${member.fullName}',
      );
      return;
    }

    await runCollaborationAction(
      context,
      () => ref.read(membersProvider.notifier).removeMember(member.id),
      successMessage: '${member.fullName} removed successfully',
    );
  }

  Future<void> _reinvite(
    BuildContext context,
    WidgetRef ref,
    BusinessMember member,
  ) async {
    final invitationId = member.invitationId;
    if (invitationId == null) return;

    await runCollaborationAction(
      context,
      () async {
        final invitation = await ref
            .read(invitationsProvider.notifier)
            .reinvite(invitationId);
        if (!context.mounted) return;
        final businessName =
            ref.read(companyAccessProvider).value?.businessName ??
            'your business';
        await showCollaborationInviteShareDialog(
          context: context,
          invitation: invitation,
          businessName: businessName,
          memberName: member.fullName,
        );
      },
      successMessage: 'Invitation resent to ${member.fullName}',
    );
  }
}
