import 'dart:math' as math;

import 'package:billing_baba/features/export/models/export_column.dart';
import 'package:billing_baba/features/export/models/export_row.dart';
import 'package:billing_baba/features/export/models/export_sheet.dart';
import 'package:billing_baba/features/parties/models/party_group_entry.dart';
import 'package:billing_baba/features/parties/models/party_model.dart';
import 'package:billing_baba/features/parties/utils/party_group_registry.dart';

/// Sections the export dialog groups fields under.
enum PartyExportSection {
  basic('Basic'),
  contact('Contact'),
  tax('Tax'),
  address('Address'),
  balances('Balances'),
  other('Other');

  const PartyExportSection(this.label);
  final String label;
}

/// Columns the user can choose from when exporting parties.
enum PartyExportField {
  name('Party Name', PartyExportSection.basic),
  alias('Alias', PartyExportSection.basic, defaultSelected: false),
  group('Group', PartyExportSection.basic),
  type('Type', PartyExportSection.basic),
  status('Status', PartyExportSection.basic),
  phone('Phone', PartyExportSection.contact),
  additionalPhones(
    'Additional Phones',
    PartyExportSection.contact,
    defaultSelected: false,
  ),
  email('Email', PartyExportSection.contact),
  gstin('GSTIN', PartyExportSection.tax),
  gstType('GST Type', PartyExportSection.tax, defaultSelected: false),
  billingAddress('Billing Address', PartyExportSection.address),
  city('City', PartyExportSection.address),
  state('State', PartyExportSection.address),
  pincode('Pincode', PartyExportSection.address, defaultSelected: false),
  shippingAddress(
    'Shipping Address',
    PartyExportSection.address,
    defaultSelected: false,
  ),
  toReceive(
    'To Receive',
    PartyExportSection.balances,
    cellType: ExportCellType.currency,
  ),
  toPay(
    'To Pay',
    PartyExportSection.balances,
    cellType: ExportCellType.currency,
  ),
  openingBalance(
    'Opening Balance',
    PartyExportSection.balances,
    cellType: ExportCellType.currency,
    defaultSelected: false,
  ),
  creditLimit(
    'Credit Limit',
    PartyExportSection.balances,
    defaultSelected: false,
  ),
  notes('Notes', PartyExportSection.other, defaultSelected: false),
  createdAt(
    'Created On',
    PartyExportSection.other,
    cellType: ExportCellType.date,
    defaultSelected: false,
  );

  const PartyExportField(
    this.label,
    this.section, {
    this.cellType = ExportCellType.text,
    this.defaultSelected = true,
  });

  final String label;
  final PartyExportSection section;
  final ExportCellType cellType;
  final bool defaultSelected;

  static Set<PartyExportField> get defaults => {
    for (final f in values)
      if (f.defaultSelected) f,
  };

  Object? valueFor(PartyModel party, List<PartyGroupEntry> registry) {
    return switch (this) {
      name => party.name,
      alias => party.alias,
      group => formatPartyGroupSelectionLabel(registry, party.partyGroup),
      type => party.partyTypeLabel,
      status => party.statusLabel,
      phone => party.phone,
      additionalPhones => party.additionalPhones.join(', '),
      email => party.email,
      gstin => party.gstin,
      gstType => party.gstType,
      billingAddress => _firstNonEmpty(party.billingAddress, party.addressLine),
      city => party.city,
      state => party.state,
      pincode => party.pincode,
      shippingAddress => _firstNonEmpty(
        party.shippingAddress,
        party.shippingAddressLine,
      ),
      toReceive => math.max(party.balance, 0.0),
      toPay => math.max(-party.balance, 0.0),
      openingBalance => party.openingBalance,
      creditLimit =>
        party.hasCustomCreditLimit ? party.creditLimit : 'No Limit',
      notes => party.notes,
      createdAt => party.createdAt,
    };
  }
}

String _firstNonEmpty(String a, String b) => a.trim().isNotEmpty ? a : b;

ExportSheet buildPartyExportSheet({
  required List<PartyModel> parties,
  required List<PartyGroupEntry> registry,
  required Set<PartyExportField> fields,
}) {
  // Keep the canonical column order regardless of selection order.
  final ordered = [
    for (final field in PartyExportField.values)
      if (fields.contains(field)) field,
  ];
  return ExportSheet(
    name: 'Parties',
    columns: [
      for (final field in ordered)
        ExportColumn(header: field.label, type: field.cellType),
    ],
    rows: [
      for (final party in parties)
        ExportRow([
          for (final field in ordered) field.valueFor(party, registry),
        ]),
    ],
  );
}

String partyExportFilename(String groupLabel) {
  final safe = groupLabel.replaceAll(RegExp(r'[^\w\-]+'), '_');
  return safe.isEmpty ? 'Party_Group' : 'Party_Group_$safe';
}

const allPartiesExportFilename = 'Parties';
