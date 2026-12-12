import { describe, expect, test } from 'bun:test';
import { buildTallyBook } from '../../../src/modules/tally-export/build-tally-book';
import { toTallyXml } from '../../../src/modules/tally-export/tally-xml';
import { cash, item, party, sale, snapshot } from './snapshot';

const xml = toTallyXml(
  buildTallyBook(
    snapshot({
      accounts: [cash],
      parties: [
        party({
          name: 'R & D <Stores>\u0004',
          openingBalance: '25',
          gstin: '27ABCDE1234F1Z5',
          stateCode: '27',
        }),
      ],
      items: [item()],
      documents: [sale()],
      stockMovements: [
        { itemId: 'i1', type: 'opening', quantity: '10', date: '2026-04-01' },
      ],
    }),
    { from: null, to: null },
  ),
);

const block = (tag: string) =>
  xml.match(new RegExp(`<${tag}[ >][\\s\\S]*?</${tag}>`))?.[0] ?? '';

describe('toTallyXml', () => {
  test('is an import request for TallyPrime', () => {
    expect(xml).toStartWith('<?xml version="1.0" encoding="UTF-8"?>');
    expect(xml).toContain('<TALLYREQUEST>Import Data</TALLYREQUEST>');
  });

  test('escapes names and drops control characters', () => {
    expect(xml).toContain('<NAME>R &amp; D &lt;Stores&gt;</NAME>');
    expect(xml).not.toContain('\u0004');
  });

  test('writes a debit opening balance as negative, as Tally does', () => {
    const ledger = block('LEDGER');
    expect(xml).toContain('<OPENINGBALANCE>-500.00</OPENINGBALANCE>');
    expect(xml).toContain('<OPENINGBALANCE>-25.00</OPENINGBALANCE>');
    expect(xml).toContain('<PARTYGSTIN>27ABCDE1234F1Z5</PARTYGSTIN>');
    expect(xml).toContain('<LEDSTATENAME>Maharashtra</LEDSTATENAME>');
    expect(ledger).toContain('<PARENT>');
  });

  test('writes units, stock groups and items before the vouchers', () => {
    const at = (tag: string) => xml.indexOf(tag);
    expect(at('<UNIT NAME="pcs"')).toBeGreaterThan(0);
    expect(at('<STOCKGROUP NAME="Toiletries"')).toBeGreaterThan(at('<UNIT '));
    expect(at('<STOCKITEM NAME="Soap"')).toBeGreaterThan(at('<STOCKGROUP '));
    expect(at('<VOUCHER ')).toBeGreaterThan(at('<STOCKITEM '));
    expect(block('STOCKITEM')).toContain(
      '<OPENINGBALANCE>10 pcs</OPENINGBALANCE>',
    );
    expect(block('STOCKITEM')).toContain(
      '<OPENINGVALUE>-400.00</OPENINGVALUE>',
    );
  });

  test('gives each voucher a stable id so a second import updates it', () => {
    expect(xml).toContain('<VOUCHER REMOTEID="bb-d1" VCHTYPE="Sales"');
    expect(xml).toContain('<GUID>bb-d1</GUID>');
    expect(xml).toContain('<DATE>20260510</DATE>');
  });

  test('writes an item invoice with party, items and taxes', () => {
    const voucher = block('VOUCHER');
    expect(voucher).toContain('<ISINVOICE>Yes</ISINVOICE>');
    expect(voucher).toContain('<ISDEEMEDPOSITIVE>Yes</ISDEEMEDPOSITIVE>');
    expect(voucher).toContain('<AMOUNT>-118.00</AMOUNT>');
    expect(voucher).toContain('<STOCKITEMNAME>Soap</STOCKITEMNAME>');
    expect(voucher).toContain('<RATE>50.00/pcs</RATE>');
    expect(voucher).toContain('<BILLEDQTY>2 pcs</BILLEDQTY>');
    expect(voucher).toContain('ACCOUNTINGALLOCATIONS.LIST');
    expect(voucher).toContain('<LEDGERNAME>Output CGST</LEDGERNAME>');
  });
});
