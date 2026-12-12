import type {
  TallyBook,
  TallyLedger,
  TallyStockItem,
  TallyVoucher,
} from './tally.types';

/** XML 1.0 does not allow most control characters, even escaped. */
const isAllowed = (char: string) => {
  const code = char.codePointAt(0) ?? 0;
  if (code === 9 || code === 10 || code === 13) return true;
  return code >= 32 && code !== 0xfffe && code !== 0xffff;
};

const escapeXml = (value: string) =>
  [...value]
    .filter(isAllowed)
    .join('')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;');

const tag = (name: string, value: string | number) =>
  `<${name}>${escapeXml(String(value))}</${name}>`;

const optional = (name: string, value: string | null | undefined) =>
  value ? tag(name, value) : '';

const decimal = (paise: number) => (paise / 100).toFixed(2);

/** Tally writes debits as negative amounts. */
const amount = (debitPaise: number) => decimal(0 - debitPaise);

const yesNo = (value: boolean) => (value ? 'Yes' : 'No');

const nameList = (name: string) =>
  `<NAME.LIST>${tag('NAME', name)}</NAME.LIST>`;

function master(type: string, name: string, body: string): string {
  return `<${type} NAME="${escapeXml(name)}" ACTION="Create">${body}</${type}>`;
}

const unitXml = (unit: TallyBook['units'][number]) =>
  master(
    'UNIT',
    unit.symbol,
    tag('NAME', unit.symbol) +
      tag('ORIGINALNAME', unit.name) +
      tag('ISSIMPLEUNIT', 'Yes') +
      tag('DECIMALPLACES', unit.decimals),
  );

const stockGroupXml = (name: string) =>
  master('STOCKGROUP', name, nameList(name) + tag('PARENT', ''));

function stockItemXml(item: TallyStockItem): string {
  const rate = (dutyHead: string, percent: number) =>
    `<RATEDETAILS.LIST>${tag('GSTRATEDUTYHEAD', dutyHead)}${tag(
      'GSTRATE',
      percent,
    )}</RATEDETAILS.LIST>`;
  const gst =
    item.taxRate > 0
      ? '<GSTDETAILS.LIST>' +
        tag('APPLICABLEFROM', '20170701') +
        tag('TAXABILITY', 'Taxable') +
        '<STATEWISEDETAILS.LIST>' +
        rate('Central Tax', item.taxRate / 2) +
        rate('State Tax', item.taxRate / 2) +
        rate('Integrated Tax', item.taxRate) +
        '</STATEWISEDETAILS.LIST></GSTDETAILS.LIST>'
      : '';
  const hsn = item.hsn
    ? `<HSNDETAILS.LIST>${tag('APPLICABLEFROM', '20170701')}${tag(
        'HSNCODE',
        item.hsn,
      )}</HSNDETAILS.LIST>`
    : '';
  const opening = item.openingQuantity
    ? tag('OPENINGBALANCE', `${item.openingQuantity} ${item.unit}`) +
      tag('OPENINGRATE', `${decimal(item.openingRatePaise)}/${item.unit}`) +
      tag(
        'OPENINGVALUE',
        amount(Math.round(item.openingQuantity * item.openingRatePaise)),
      )
    : '';

  return master(
    'STOCKITEM',
    item.name,
    nameList(item.name) +
      tag('PARENT', item.group ?? '') +
      tag('BASEUNITS', item.unit) +
      gst +
      hsn +
      opening,
  );
}

function ledgerXml(ledger: TallyLedger): string {
  const party = ledger.parent.startsWith('Sundry ')
    ? tag('ISBILLWISEON', 'No') +
      tag('COUNTRYNAME', 'India') +
      optional('LEDSTATENAME', ledger.state) +
      optional('PARTYGSTIN', ledger.gstin) +
      (ledger.gstin ? tag('GSTREGISTRATIONTYPE', 'Regular') : '') +
      optional('LEDGERMOBILE', ledger.phone) +
      optional('EMAIL', ledger.email)
    : '';
  const duty = ledger.dutyHead
    ? tag('TAXTYPE', 'GST') + tag('GSTDUTYHEAD', ledger.dutyHead)
    : '';

  return master(
    'LEDGER',
    ledger.name,
    nameList(ledger.name) +
      tag('PARENT', ledger.parent) +
      (ledger.openingPaise
        ? tag('OPENINGBALANCE', amount(ledger.openingPaise))
        : '') +
      party +
      duty,
  );
}

function voucherXml(voucher: TallyVoucher): string {
  const invoice = voucher.inventory.length > 0;
  const view = invoice ? 'Invoice Voucher View' : 'Accounting Voucher View';
  const list = invoice ? 'LEDGERENTRIES.LIST' : 'ALLLEDGERENTRIES.LIST';
  const id = `bb-${voucher.id}`;
  const date = voucher.date.replaceAll('-', '');

  const entries = voucher.entries.map(
    (entry) =>
      `<${list}>` +
      tag('LEDGERNAME', entry.ledger) +
      tag('ISDEEMEDPOSITIVE', yesNo(entry.paise > 0)) +
      tag('ISPARTYLEDGER', yesNo(entry.ledger === voucher.party)) +
      tag('AMOUNT', amount(entry.paise)) +
      `</${list}>`,
  );
  const inventory = voucher.inventory.map((line) => {
    const quantity = `${line.quantity} ${line.unit}`;
    const rate = line.quantity
      ? Math.abs(line.paise) / line.quantity
      : Math.abs(line.paise);
    const deemed = tag('ISDEEMEDPOSITIVE', yesNo(line.paise > 0));
    return (
      '<ALLINVENTORYENTRIES.LIST>' +
      tag('STOCKITEMNAME', line.item) +
      deemed +
      tag('RATE', `${decimal(rate)}/${line.unit}`) +
      tag('AMOUNT', amount(line.paise)) +
      tag('ACTUALQTY', quantity) +
      tag('BILLEDQTY', quantity) +
      '<ACCOUNTINGALLOCATIONS.LIST>' +
      tag('LEDGERNAME', line.ledger) +
      deemed +
      tag('AMOUNT', amount(line.paise)) +
      '</ACCOUNTINGALLOCATIONS.LIST></ALLINVENTORYENTRIES.LIST>'
    );
  });

  return (
    `<VOUCHER REMOTEID="${escapeXml(id)}" VCHTYPE="${voucher.type}" ACTION="Create" OBJVIEW="${view}">` +
    tag('GUID', id) +
    tag('DATE', date) +
    tag('EFFECTIVEDATE', date) +
    tag('VOUCHERTYPENAME', voucher.type) +
    optional('VOUCHERNUMBER', voucher.number) +
    optional('REFERENCE', voucher.reference) +
    optional('PARTYLEDGERNAME', voucher.party) +
    tag('PERSISTEDVIEW', view) +
    tag('ISINVOICE', yesNo(invoice)) +
    optional('NARRATION', voucher.narration) +
    entries.join('') +
    inventory.join('') +
    '</VOUCHER>'
  );
}

/** One file for TallyPrime's Import Data: masters first, then vouchers. */
export function toTallyXml(book: TallyBook): string {
  const messages = [
    ...book.units.map(unitXml),
    ...book.stockGroups.map(stockGroupXml),
    ...book.stockItems.map(stockItemXml),
    ...book.ledgers.map(ledgerXml),
    ...book.vouchers.map(voucherXml),
  ];

  return [
    '<?xml version="1.0" encoding="UTF-8"?>',
    '<ENVELOPE>',
    '<HEADER><TALLYREQUEST>Import Data</TALLYREQUEST></HEADER>',
    '<BODY><IMPORTDATA>',
    '<REQUESTDESC><REPORTNAME>All Masters</REPORTNAME></REQUESTDESC>',
    '<REQUESTDATA>',
    ...messages.map(
      (m) => `<TALLYMESSAGE xmlns:UDF="TallyUDF">${m}</TALLYMESSAGE>`,
    ),
    '</REQUESTDATA>',
    '</IMPORTDATA></BODY>',
    '</ENVELOPE>',
  ].join('\n');
}
