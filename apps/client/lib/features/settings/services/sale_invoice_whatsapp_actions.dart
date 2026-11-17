import 'dart:async';

import 'package:billing_baba/features/collaboration/application/permission_service_provider.dart';
import 'package:billing_baba/features/collaboration/domain/models/permission_module.dart';
import 'package:billing_baba/features/parties/models/party_model.dart';
import 'package:billing_baba/features/sales/application/sales_service.dart';
import 'package:billing_baba/features/settings/application/notifications_remote_provider.dart';
import 'package:billing_baba/features/settings/application/whatsapp_settings_provider.dart';
import 'package:billing_baba/features/settings/data/notifications_remote_data_source.dart';
import 'package:billing_baba/features/settings/repositories/notifications_repository.dart';
import 'package:billing_baba/shared/utils/validators.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum SaleInvoiceWhatsAppOutcomeKind {
  success,
  dedupedConfirmResend,
  sessionWindow,
  needPhone,
  previewGenerationFailed,
  pdfGenerationFailed,
  offline,
  blockedDraft,
  blockedWhatsAppDisabled,
  blockedPermission,
  genericError,
}

class SaleInvoiceWhatsAppOutcome {
  const SaleInvoiceWhatsAppOutcome({
    required this.kind,
    this.message,
    this.shareUrl,
    this.dispatch,
  });

  final SaleInvoiceWhatsAppOutcomeKind kind;
  final String? message;
  final String? shareUrl;
  final NotifyDispatchResult? dispatch;
}

/// Manual invoice WhatsApp send (share link + Twilio notify). Not gated by auto-send.
abstract final class SaleInvoiceWhatsAppActions {
  static Future<SaleInvoiceWhatsAppOutcome?> sendInvoiceNow(
    BuildContext context,
    WidgetRef ref, {
    required String documentId,
    required bool isDraft,
    String? partyPhone,
    String? phoneOverride,
    bool resend = false,
  }) async {
    if (isDraft) {
      return const SaleInvoiceWhatsAppOutcome(
        kind: SaleInvoiceWhatsAppOutcomeKind.blockedDraft,
        message: 'Finalize the invoice before sending on WhatsApp',
      );
    }

    final permissions = ref.read(permissionServiceProvider);
    if (!permissions.canShare(PermissionModule.sale)) {
      return const SaleInvoiceWhatsAppOutcome(
        kind: SaleInvoiceWhatsAppOutcomeKind.blockedPermission,
        message: 'You do not have permission to share sale invoices',
      );
    }

    final enabled = await _ensureWhatsAppEnabled(context, ref);
    if (!enabled) {
      return const SaleInvoiceWhatsAppOutcome(
        kind: SaleInvoiceWhatsAppOutcomeKind.blockedWhatsAppDisabled,
        message: 'Enable WhatsApp Messaging in Settings first',
      );
    }

    var phone = _normalizePhone(phoneOverride ?? partyPhone);
    if (phone == null) {
      if (!context.mounted) return null;
      phone = await _promptPhone(context);
      if (phone == null) return null;
    }

    return _withLoading(context, () async {
      final repo = await ref.read(notificationsRepositoryProvider.future);
      await repo.shareSalesDocument(documentId);
      final dispatch = await repo.notifySalesDocument(
        documentId,
        phone: phone,
        resend: resend,
      );
      return classifyDispatch(dispatch);
    });
  }

  static Future<void> handleOutcome(
    BuildContext context,
    WidgetRef ref, {
    required String documentId,
    required bool isDraft,
    String? partyPhone,
    required SaleInvoiceWhatsAppOutcome outcome,
  }) async {
    switch (outcome.kind) {
      case SaleInvoiceWhatsAppOutcomeKind.success:
        _snack(context, 'Invoice sent on WhatsApp');
      case SaleInvoiceWhatsAppOutcomeKind.blockedDraft:
      case SaleInvoiceWhatsAppOutcomeKind.blockedWhatsAppDisabled:
      case SaleInvoiceWhatsAppOutcomeKind.blockedPermission:
      case SaleInvoiceWhatsAppOutcomeKind.sessionWindow:
      case SaleInvoiceWhatsAppOutcomeKind.genericError:
        if (outcome.message != null) {
          _snack(context, outcome.message!);
        }
      case SaleInvoiceWhatsAppOutcomeKind.offline:
        _snack(
          context,
          'You\'re offline, connect to internet to send',
        );
      case SaleInvoiceWhatsAppOutcomeKind.needPhone:
        final retry = await sendInvoiceNow(
          context,
          ref,
          documentId: documentId,
          isDraft: isDraft,
          partyPhone: partyPhone,
        );
        if (retry != null && context.mounted) {
          await handleOutcome(
            context,
            ref,
            documentId: documentId,
            isDraft: isDraft,
            partyPhone: partyPhone,
            outcome: retry,
          );
        }
      case SaleInvoiceWhatsAppOutcomeKind.dedupedConfirmResend:
        final confirm = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Already sent recently'),
            content: const Text('Send again on WhatsApp?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Send again'),
              ),
            ],
          ),
        );
        if (confirm != true || !context.mounted) return;
        final resendResult = await sendInvoiceNow(
          context,
          ref,
          documentId: documentId,
          isDraft: isDraft,
          partyPhone: partyPhone,
          resend: true,
        );
        if (resendResult != null && context.mounted) {
          await handleOutcome(
            context,
            ref,
            documentId: documentId,
            isDraft: isDraft,
            partyPhone: partyPhone,
            outcome: resendResult,
          );
        }
      case SaleInvoiceWhatsAppOutcomeKind.previewGenerationFailed:
      case SaleInvoiceWhatsAppOutcomeKind.pdfGenerationFailed:
        _snack(
          context,
          outcome.message ??
              'Could not prepare the invoice for WhatsApp',
        );
        if (outcome.shareUrl != null && outcome.shareUrl!.isNotEmpty) {
          await _offerCopyShareUrl(context, outcome.shareUrl!);
        }
    }
  }

  /// Maps API dispatch payload to UI outcomes (unit-tested).
  static SaleInvoiceWhatsAppOutcome classifyDispatch(NotifyDispatchResult result) {
    if (result.deduped) {
      return SaleInvoiceWhatsAppOutcome(
        kind: SaleInvoiceWhatsAppOutcomeKind.dedupedConfirmResend,
        dispatch: result,
        shareUrl: result.shareUrl,
      );
    }

    if (result.notified) {
      return SaleInvoiceWhatsAppOutcome(
        kind: SaleInvoiceWhatsAppOutcomeKind.success,
        dispatch: result,
        shareUrl: result.shareUrl,
      );
    }

    final code = result.errorCode;
    final message = result.errorMessage;
    switch (code) {
      case 'SESSION_WINDOW':
        return SaleInvoiceWhatsAppOutcome(
          kind: SaleInvoiceWhatsAppOutcomeKind.sessionWindow,
          message:
              message ??
              'WhatsApp session expired. Ask the party to message your '
                  'WhatsApp number, then retry.',
          dispatch: result,
          shareUrl: result.shareUrl,
        );
      case 'INVALID_PHONE':
      case 'PHONE_REQUIRED':
        return SaleInvoiceWhatsAppOutcome(
          kind: SaleInvoiceWhatsAppOutcomeKind.needPhone,
          message: message ?? 'Enter a valid 10-digit mobile number',
          dispatch: result,
          shareUrl: result.shareUrl,
        );
      case 'PREVIEW_GENERATION_FAILED':
        return SaleInvoiceWhatsAppOutcome(
          kind: SaleInvoiceWhatsAppOutcomeKind.previewGenerationFailed,
          message: message ?? 'Invoice preview could not be generated',
          dispatch: result,
          shareUrl: result.shareUrl,
        );
      case 'PDF_GENERATION_FAILED':
        return SaleInvoiceWhatsAppOutcome(
          kind: SaleInvoiceWhatsAppOutcomeKind.pdfGenerationFailed,
          message: message ?? 'Invoice PDF could not be generated',
          dispatch: result,
          shareUrl: result.shareUrl,
        );
      default:
        return SaleInvoiceWhatsAppOutcome(
          kind: SaleInvoiceWhatsAppOutcomeKind.genericError,
          message: message ?? 'Unable to send invoice on WhatsApp',
          dispatch: result,
          shareUrl: result.shareUrl,
        );
    }
  }

  static SaleInvoiceWhatsAppOutcome classifyException(Object error) {
    if (error is NotificationOfflineException) {
      return const SaleInvoiceWhatsAppOutcome(
        kind: SaleInvoiceWhatsAppOutcomeKind.offline,
      );
    }
    if (error is NotificationDispatchException) {
      final code = error.code;
      if (code == 'SESSION_WINDOW') {
        return SaleInvoiceWhatsAppOutcome(
          kind: SaleInvoiceWhatsAppOutcomeKind.sessionWindow,
          message: error.message,
        );
      }
      if (code == 'INVALID_PHONE' || code == 'PHONE_REQUIRED') {
        return SaleInvoiceWhatsAppOutcome(
          kind: SaleInvoiceWhatsAppOutcomeKind.needPhone,
          message: error.message,
        );
      }
      return SaleInvoiceWhatsAppOutcome(
        kind: SaleInvoiceWhatsAppOutcomeKind.genericError,
        message: error.message,
      );
    }
    return SaleInvoiceWhatsAppOutcome(
      kind: SaleInvoiceWhatsAppOutcomeKind.genericError,
      message: NotificationsRepository.messageFor(error),
    );
  }

  static String? resolvePartyPhone({String? formPhone, String? partyPhone}) {
    return _normalizePhone(formPhone) ?? _normalizePhone(partyPhone);
  }

  static Future<bool> resolveIsDraft(WidgetRef ref, String documentId) async {
    try {
      final sales = await ref.read(salesServiceProvider.future);
      final doc = await sales.repository.getDocument(documentId);
      return doc.status == 'draft';
    } on Object {
      return true;
    }
  }

  static String? _normalizePhone(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final normalized =
        Validators.normalizeIndianPhone(raw) ??
        PartyModel.normalizePhone(raw);
    return normalized.length == 10 ? normalized : null;
  }

  static Future<bool> _ensureWhatsAppEnabled(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final settings = await ref.read(whatsAppSettingsProvider.future);
    return settings.enabled;
  }

  static Future<String?> _promptPhone(BuildContext context) async {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('WhatsApp number'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.phone,
          maxLength: 10,
          decoration: const InputDecoration(
            labelText: 'Party mobile',
            hintText: '10-digit number',
            counterText: '',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final normalized = _normalizePhone(controller.text.trim());
              if (normalized == null) {
                ScaffoldMessenger.of(ctx).showSnackBar(
                  const SnackBar(
                    content: Text('Enter a valid 10-digit mobile number'),
                  ),
                );
                return;
              }
              Navigator.pop(ctx, normalized);
            },
            child: const Text('Continue'),
          ),
        ],
      ),
    );
  }

  static Future<SaleInvoiceWhatsAppOutcome?> _withLoading(
    BuildContext context,
    Future<SaleInvoiceWhatsAppOutcome> Function() action,
  ) async {
    unawaited(
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => const PopScope(
          canPop: false,
          child: Center(child: CircularProgressIndicator()),
        ),
      ),
    );

    try {
      return await action();
    } on Object catch (e) {
      return classifyException(e);
    } finally {
      if (context.mounted) {
        Navigator.of(context, rootNavigator: true).pop();
      }
    }
  }

  static Future<void> _offerCopyShareUrl(
    BuildContext context,
    String shareUrl,
  ) async {
    final copy = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Copy invoice link?'),
        content: const Text(
          'WhatsApp could not attach the preview. You can copy the public '
          'invoice link and share it manually.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Dismiss'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Copy link'),
          ),
        ],
      ),
    );
    if (copy != true) return;
    await Clipboard.setData(ClipboardData(text: shareUrl));
    if (context.mounted) {
      _snack(context, 'Invoice link copied');
    }
  }

  static void _snack(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}