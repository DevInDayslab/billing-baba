import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/collaboration/application/collaboration_invite_share_actions.dart';
import 'package:billing_baba/features/collaboration/domain/models/invitation.dart';
import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

class CollaborationInviteSharePanel extends StatefulWidget {
  const CollaborationInviteSharePanel({
    required this.invitation,
    required this.businessName,
    required this.memberName,
    this.onDone,
    super.key,
  });

  final Invitation invitation;
  final String businessName;
  final String memberName;
  final VoidCallback? onDone;

  @override
  State<CollaborationInviteSharePanel> createState() =>
      _CollaborationInviteSharePanelState();
}

class _CollaborationInviteSharePanelState
    extends State<CollaborationInviteSharePanel> {
  var _sharing = false;

  bool get _canShare =>
      CollaborationInviteShareActions.canShareInvitation(widget.invitation);

  bool get _showPhoneHelper =>
      CollaborationInviteShareActions.hasShareablePhone(
        widget.invitation.phoneOrEmail,
      );

  Future<void> _shareWhatsApp() async {
    if (!_canShare || _sharing) return;
    setState(() => _sharing = true);
    try {
      await CollaborationInviteShareActions.shareViaWhatsApp(
        context,
        businessName: widget.businessName,
        invitation: widget.invitation,
      );
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  Future<void> _copyLink() async {
    if (!_canShare || _sharing) return;
    await CollaborationInviteShareActions.copyInviteLink(
      context,
      invitation: widget.invitation,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Invitation sent to ${widget.memberName}',
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        const Text(
          'You can share the invite link on WhatsApp or copy it.',
          style: TextStyle(
            fontSize: 13,
            color: AppColors.textSecondary,
          ),
        ),
        if (_showPhoneHelper) ...[
          const SizedBox(height: AppSpacing.sm),
          const Text(
            'Invite already sent on WhatsApp to this number. Share again?',
            style: TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.lg),
        FilledButton.icon(
          onPressed: _canShare && !_sharing ? _shareWhatsApp : null,
          icon: _sharing
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const FaIcon(FontAwesomeIcons.whatsapp, size: 18),
          label: const Text('Share via WhatsApp'),
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        OutlinedButton.icon(
          onPressed: _canShare && !_sharing ? _copyLink : null,
          icon: const Icon(Icons.link, size: 18),
          label: const Text('Copy link'),
        ),
        const SizedBox(height: AppSpacing.md),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: _sharing ? null : widget.onDone,
            child: const Text('Done'),
          ),
        ),
      ],
    );
  }
}

Future<void> showCollaborationInviteShareDialog({
  required BuildContext context,
  required Invitation invitation,
  required String businessName,
  required String memberName,
}) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Material(
          color: AppColors.surface,
          borderRadius: AppRadius.lgBorder,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: CollaborationInviteSharePanel(
              invitation: invitation,
              businessName: businessName,
              memberName: memberName,
              onDone: () => Navigator.of(dialogContext).pop(),
            ),
          ),
        ),
      ),
    ),
  );
}
