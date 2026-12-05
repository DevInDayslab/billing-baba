import 'package:billing_baba/features/inventory/models/add_item_form_model.dart';
import 'package:billing_baba/features/inventory/models/item_model.dart';
import 'package:billing_baba/features/inventory/models/unit_model.dart';
import 'package:billing_baba/features/inventory/utils/item_tax_rate.dart';
import 'package:billing_baba/features/parties/models/add_party_result.dart';
import 'package:billing_baba/features/parties/models/party_model.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_dropdown_options.dart';
import 'package:billing_baba/features/utilities/application/import_items_excel_parser.dart';
import 'package:billing_baba/features/utilities/application/import_items_excel_service.dart';
import 'package:billing_baba/features/utilities/application/import_parties_excel_parser.dart';
import 'package:billing_baba/features/utilities/application/import_parties_excel_service.dart';
import 'package:billing_baba/features/utilities/data/vyapar_backup_reader.dart';
import 'package:billing_baba/features/utilities/models/import_item_preview_row.dart';
import 'package:billing_baba/features/utilities/models/import_party_preview_row.dart';
import 'package:billing_baba/shared/utils/gstin_verification_autofill.dart';

/// Builds import preview rows for the parties in a Vyapar backup.
///
/// Runs through the Excel flow's checks (name, phone and GSTIN duplicates,
/// validation), then adds what Vyapar also holds: addresses, GST type and
/// credit limit. Only masters come across, so a party's balance in the
/// backup becomes its opening balance as of [asOf] (when the backup was
/// taken); with [includeBalances] false every party starts at zero.
///
/// A party's state decides whether its invoices carry IGST or CGST + SGST,
/// so it is never left to a default: see [vyaparPartyState].
///
/// Vyapar has no party groups, so every party goes into [partyGroup] (the
/// company's "General" group, as for a party added by hand).
List<ImportPartyPreviewRow> buildVyaparPartyImportRows({
  required VyaparBackup backup,
  required List<PartyModel> existingParties,
  required bool includeBalances,
  required DateTime asOf,
  String? businessState,
  String partyGroup = '',
}) {
  final parties = backup.parties;
  // Vyapar lets two parties share a phone; the app does not. The later one
  // comes across without it rather than being left out.
  final seenPhones = <String>{};
  final phones = [
    for (final party in parties)
      switch (vyaparPhone(party.phone)) {
        final phone when phone.isNotEmpty && seenPhones.add(phone) => phone,
        _ => '',
      },
  ];
  final rows = ImportPartiesExcelService.buildPreviewRows(
    parsedRows: [
      for (var i = 0; i < parties.length; i++)
        ParsedImportPartyExcelRow(
          sheetRowNumber: i + 1,
          partyName: parties[i].name,
          mobile: phones[i],
          partyType: parties[i].partyType,
          email: parties[i].email,
          gstin: parties[i].gstin,
          state: vyaparPartyState(
            parties[i],
            businessState: businessState,
          ),
          partyGroup: partyGroup,
          openingBalance: includeBalances
              ? parties[i].balance.toStringAsFixed(2)
              : '0.00',
        ),
    ],
    existingParties: existingParties,
  );

  return [
    for (final row in rows)
      if (row.importResult == null)
        row
      else
        row.copyWith(
          importResult: _withVyaparDetails(
            row.importResult!,
            parties[row.sheetRowNumber - 1],
            asOf: asOf,
          ),
          issueMessage:
              phones[row.sheetRowNumber - 1].isEmpty &&
                  vyaparPhone(parties[row.sheetRowNumber - 1].phone).isNotEmpty
              ? '${vyaparPhone(parties[row.sheetRowNumber - 1].phone)} is '
                    'used by another party; imported without it'
              : _droppedPhoneNote(parties[row.sheetRowNumber - 1]),
        ),
  ];
}

/// Said on the row when the party comes across without the number Vyapar
/// holds, so it can be added by hand.
String? _droppedPhoneNote(VyaparParty party) {
  final raw = party.phone.trim();
  if (raw.isEmpty || vyaparPhone(raw).isNotEmpty) return null;
  return '$raw is not a mobile number; imported without it';
}

AddPartyResult _withVyaparDetails(
  AddPartyResult base,
  VyaparParty party, {
  required DateTime asOf,
}) {
  final creditLimit = party.creditLimit;
  return AddPartyResult(
    partyName: base.partyName,
    partyType: base.partyType,
    phone: base.phone,
    email: base.email,
    gstin: base.gstin,
    gstType: base.gstin.isEmpty
        ? 'Unregistered/Consumer'
        : 'Registered Business - Regular',
    state: base.state,
    partyGroup: base.partyGroup,
    billingAddress: party.billingAddress,
    shippingAddress: party.shippingAddress,
    openingBalance: base.openingBalance,
    openingBalanceAsOfDate: asOf,
    hasCustomCreditLimit: creditLimit != null && creditLimit > 0,
    creditLimit: creditLimit != null && creditLimit > 0
        ? creditLimit.toStringAsFixed(2)
        : '',
  );
}

/// The party's state, in the app's spelling. The GSTIN decides for a
/// registered party (its first two digits are the state); otherwise the
/// state Vyapar holds; otherwise the business's own state (most parties are
/// local). Empty only if none of these is known.
String vyaparPartyState(VyaparParty party, {String? businessState}) {
  final fromGstin = GstinVerificationAutofill.resolveIndianStateName(
    verificationState: '',
    gstin: party.gstin,
  );
  if (fromGstin != null) return fromGstin;

  final fromVyapar = GstinVerificationAutofill.resolveIndianStateName(
    // Vyapar writes "Andaman & Nicobar Islands"; the app says "and".
    verificationState: party.state.replaceAll('&', 'and'),
    gstin: '',
  );
  if (fromVyapar != null) return fromVyapar;

  final own = businessState?.trim() ?? '';
  return SaleDropdownOptions.indianStates.contains(own) ? own : '';
}

/// Vyapar keeps numbers as typed (`09876543210`, `+91 98765 43210`); the
/// importer expects the 10-digit mobile number.
///
/// Only a leading `0` or `91` is dropped. Anything else that is not a
/// 10-digit mobile (a landline with its STD code, a foreign number, a typo
/// with an extra digit) gives '' rather than its last 10 digits, which would
/// be someone else's number.
String vyaparPhone(String raw) {
  final digits = raw.replaceAll(RegExp(r'\D'), '');
  final mobile = switch (digits.length) {
    10 => digits,
    11 when digits.startsWith('0') => digits.substring(1),
    12 when digits.startsWith('91') => digits.substring(2),
    13 when digits.startsWith('091') => digits.substring(3),
    _ => '',
  };
  return RegExp(r'^[6-9]\d{9}$').hasMatch(mobile) ? mobile : '';
}

/// Builds import preview rows for the items in a Vyapar backup.
///
/// Uses the Excel flow's name-duplicate and unit matching, then adds item
/// code, MRP, description, GST rate and whether the sale price includes tax.
/// Stock in hand today becomes opening stock when [includeStock] is true.
List<ImportItemPreviewRow> buildVyaparItemImportRows({
  required VyaparBackup backup,
  required List<InventoryItem> existingItems,
  required List<InventoryUnit> units,
  required bool includeStock,
  DateTime? asOf,
}) {
  final items = backup.items;
  final rows = ImportItemsExcelService.buildPreviewRows(
    parsedRows: [
      for (var i = 0; i < items.length; i++)
        ParsedImportExcelRow(
          sheetRowNumber: i + 1,
          itemName: items[i].name,
          type: items[i].isService ? 'service' : 'product',
          salePrice: _amount(items[i].salePrice),
          purchasePrice: _amount(items[i].purchasePrice),
          taxRate: items[i].taxPercent == null
              ? ''
              : _amount(items[i].taxPercent!),
          unit: items[i].unit,
          hsnSac: items[i].hsnSac,
          openingQty: includeStock && items[i].stock > 0
              ? _amount(items[i].stock)
              : '',
        ),
    ],
    existingItems: existingItems,
    units: units,
  );

  return [
    for (final row in rows)
      row.importForm == null
          ? row
          : row.copyWith(
              importForm: _withVyaparItemDetails(
                row.importForm!,
                items[row.sheetRowNumber - 1],
              ).copyWith(asOfDate: asOf),
            ),
  ];
}

AddItemFormState _withVyaparItemDetails(
  AddItemFormState form,
  VyaparItem item,
) {
  return form.copyWith(
    itemCode: item.code,
    mrp: item.mrp,
    description: item.description,
    taxRate: ItemTaxRate.labelForPercent(item.taxPercent),
    salePriceTaxMode: item.salePriceIncludesTax
        ? PriceTaxMode.withTax
        : PriceTaxMode.withoutTax,
    purchasePriceTaxMode: item.purchasePriceIncludesTax
        ? PriceTaxMode.withTax
        : PriceTaxMode.withoutTax,
  );
}

String _amount(double value) =>
    value == value.roundToDouble() ? value.toInt().toString() : '$value';
