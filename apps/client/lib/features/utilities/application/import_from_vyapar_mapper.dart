import 'package:billing_baba/features/inventory/models/add_item_form_model.dart';
import 'package:billing_baba/features/inventory/models/item_model.dart';
import 'package:billing_baba/features/inventory/models/unit_model.dart';
import 'package:billing_baba/features/inventory/utils/item_tax_rate.dart';
import 'package:billing_baba/features/parties/models/add_party_result.dart';
import 'package:billing_baba/features/parties/models/party_model.dart';
import 'package:billing_baba/features/utilities/application/import_items_excel_parser.dart';
import 'package:billing_baba/features/utilities/application/import_items_excel_service.dart';
import 'package:billing_baba/features/utilities/application/import_parties_excel_parser.dart';
import 'package:billing_baba/features/utilities/application/import_parties_excel_service.dart';
import 'package:billing_baba/features/utilities/data/vyapar_backup_reader.dart';
import 'package:billing_baba/features/utilities/models/import_item_preview_row.dart';
import 'package:billing_baba/features/utilities/models/import_party_preview_row.dart';

/// Builds import preview rows for the parties in a Vyapar backup.
///
/// Runs through the Excel flow's checks (name, phone and GSTIN duplicates,
/// validation), then adds what Vyapar also holds: addresses, GST type and
/// credit limit. Only masters come across, so a party's balance today
/// becomes its opening balance as of [asOf]; with [includeBalances] false
/// every party starts at zero.
List<ImportPartyPreviewRow> buildVyaparPartyImportRows({
  required VyaparBackup backup,
  required List<PartyModel> existingParties,
  required bool includeBalances,
  required DateTime asOf,
}) {
  final parties = backup.parties;
  final rows = ImportPartiesExcelService.buildPreviewRows(
    parsedRows: [
      for (var i = 0; i < parties.length; i++)
        ParsedImportPartyExcelRow(
          sheetRowNumber: i + 1,
          partyName: parties[i].name,
          mobile: vyaparPhone(parties[i].phone),
          partyType: parties[i].partyType,
          email: parties[i].email,
          gstin: parties[i].gstin,
          state: parties[i].state,
          partyGroup: '',
          openingBalance: includeBalances
              ? parties[i].balance.toStringAsFixed(2)
              : '0.00',
        ),
    ],
    existingParties: existingParties,
  );

  return [
    for (final row in rows)
      row.importResult == null
          ? row
          : row.copyWith(
              importResult: _withVyaparDetails(
                row.importResult!,
                parties[row.sheetRowNumber - 1],
                asOf: asOf,
              ),
            ),
  ];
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

/// Vyapar keeps numbers as typed (`09876543210`, `+91 98765 43210`); the
/// importer expects the 10-digit mobile number.
String vyaparPhone(String raw) => PartyModel.normalizePhone(raw);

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
              ),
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
