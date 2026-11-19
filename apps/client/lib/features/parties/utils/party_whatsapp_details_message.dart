import 'package:billing_baba/features/parties/models/party_model.dart';
import 'package:billing_baba/features/settings/models/reminder_settings.dart';
import 'package:intl/intl.dart';

/// Builds a shareable WhatsApp message with party ledger / contact details.
class PartyWhatsAppDetailsMessage {
  const PartyWhatsAppDetailsMessage._();

  static String build({
    required PartyModel party,
    required String businessName,
    required double receivable,
    required double payable,
    required ReminderSettings shareSettings,
  }) {
    final lines = <String>[
      if (businessName.trim().isNotEmpty) businessName.trim(),
      'Party details',
      '─────────────',
      'Name: ${party.name}',
    ];

    if (shareSettings.partyShareIncludePhone) {
      final phone = party.phone.trim();
      if (phone.isNotEmpty) {
        lines.add('Phone: $phone');
      }
      if (party.email.trim().isNotEmpty) {
        lines.add('Email: ${party.email.trim()}');
      }
    }

    if (party.gstin.trim().isNotEmpty) {
      lines.add('GSTIN: ${party.gstin.trim()}');
    }

    if (shareSettings.partyShareIncludeCreditLimit &&
        party.hasCustomCreditLimit &&
        party.creditLimit.trim().isNotEmpty) {
      lines.add('Credit limit: ${party.creditLimit.trim()}');
    }

    if (shareSettings.partyShareIncludeBalance) {
      if (receivable > 0) {
        lines.add('To receive: ${PartyModel.displayOutstanding(receivable)}');
      }
      if (payable > 0) {
        lines.add('To pay: ${PartyModel.displayOutstanding(payable)}');
      }
      if (receivable <= 0 && payable <= 0) {
        lines.add('Balance: Settled');
      }
    }

    if (party.billingAddress.trim().isNotEmpty) {
      lines.add('Billing address: ${party.billingAddress.trim()}');
    }

  final asOf = DateFormat('dd MMM yyyy, hh:mm a').format(DateTime.now());
    lines.add('');
    lines.add('As of $asOf');

    return lines.join('\n');
  }
}