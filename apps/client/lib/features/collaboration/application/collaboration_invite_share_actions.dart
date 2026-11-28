import 'package:billing_baba/features/collaboration/application/collaboration_service_types.dart';
import 'package:billing_baba/features/collaboration/domain/models/invitation.dart';
import 'package:billing_baba/features/collaboration/domain/models/role.dart';
import 'package:billing_baba/shared/utils/platform_file_output.dart';
import 'package:billing_baba/shared/utils/validators.dart';
import 'package:billing_baba/shared/utils/whatsapp_launcher.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

/// Local WhatsApp / share-sheet invite sharing (not Twilio).
abstract final class CollaborationInviteShareActions {
  static var _shareInProgress = false;

  static bool canShareInvitation(Invitation invitation) {
    return invitation.status.isActive && !invitation.isExpired;
  }

  static bool hasShareablePhone(String phoneOrEmail) {
    return waMeDigitsForContact(phoneOrEmail) != null;
  }

  @visibleForTesting
  static String? waMeDigitsForContact(String phoneOrEmail) {
    if (!isPhoneContact(phoneOrEmail)) return null;
    final normalized = Validators.normalizeIndianPhone(phoneOrEmail.trim());
    if (normalized == null) return null;
    final digits = WhatsAppLauncher.digitsForWaMe(normalized);
    if (digits == null || digits.isEmpty) return null;
    return digits;
  }

  @visibleForTesting
  static String buildInviteMessage({
    required String businessName,
    required Invitation invitation,
  }) {
    final link = invitation.inviteLink;
    return [
      "You've been invited to collaborate on ${businessName.trim()}.",
      '',
      'Role: ${invitation.role.displayLabel}',
      '',
      'Accept your invitation here:',
      link,
    ].join('\n');
  }

  static Future<void> shareViaWhatsApp(
    BuildContext context, {
    required String businessName,
    required Invitation invitation,
  }) async {
    if (!canShareInvitation(invitation)) return;
    if (_shareInProgress) return;
    _shareInProgress = true;
    try {
      final message = buildInviteMessage(
        businessName: businessName,
        invitation: invitation,
      );
      final waMeDigits = waMeDigitsForContact(invitation.phoneOrEmail);

      // Local share only — not gated on WhatsAppSettings (Twilio). On create/reinvite
      // the API may already have sent from the platform number when a phone is set.
      var opened = await WhatsAppLauncher.openChat(
        message: message,
        waMePhoneDigits: waMeDigits,
      );

      if (!opened && PlatformFileOutput.isMobile) {
        try {
          await SharePlus.instance.share(ShareParams(text: message));
          opened = true;
        } on Object {
          // Share sheet may be unavailable.
        }
      }

      if (!opened && PlatformFileOutput.isDesktop) {
        try {
          await SharePlus.instance.share(ShareParams(text: message));
          opened = true;
        } on Object {
          // Share sheet may be unavailable on desktop sandboxes.
        }
      }

      if (!context.mounted) return;
      await finishShareAttempt(
        context,
        invitation: invitation,
        opened: opened,
      );
    } finally {
      _shareInProgress = false;
    }
  }

  @visibleForTesting
  static Future<void> finishShareAttempt(
    BuildContext context, {
    required Invitation invitation,
    required bool opened,
  }) async {
    if (!context.mounted) return;
    if (!opened) {
      await copyInviteLink(context, invitation: invitation);
    }
  }

  static Future<void> copyInviteLink(
    BuildContext context, {
    required Invitation invitation,
  }) async {
    if (!canShareInvitation(invitation)) return;
    await Clipboard.setData(ClipboardData(text: invitation.inviteLink));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Link copied')),
    );
  }

  @visibleForTesting
  static void resetShareInProgressForTest() {
    _shareInProgress = false;
  }
}
