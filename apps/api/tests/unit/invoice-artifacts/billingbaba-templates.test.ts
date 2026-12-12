import { describe, expect, test } from 'bun:test';
import {
  BILLINGBABA_TEMPLATE_IDS,
  billLine,
  panFromGstin,
  renderBillingBaba,
  taxRows,
} from '../../../src/modules/invoice-artifacts/billingbaba-templates.renderer';
import type { CommercialData } from '../../../src/modules/invoice-artifacts/commercial-template.renderer';
import { parseInvoiceTemplateId } from '../../../src/modules/invoice-artifacts/invoice-document.pdf-renderer';

const line = (rate: string): CommercialData['lines'][number] => ({
  name: 'Basin <Mixer>',
  hsn: '8481',
  quantity: '2',
  unit: 'pcs',
  rate,
  discount: '0',
  taxRate: '18',
  amount: '118',
  cgst: '9',
  sgst: '9',
  igst: '0',
  code: 'G5814A1',
  mrp: '80',
  imageSrc: null,
});

const data: CommercialData = {
  title: 'TAX INVOICE',
  numberLabel: 'Invoice No',
  partyHeading: 'Bill To',
  emptyPartyLabel: 'Walk-in Customer',
  isGst: true,
  footerNote: null,
  watermark: null,
  status: 'finalized',
  company: {
    name: 'Demo Store',
    address: '12 Main Market',
    state: 'Delhi',
    pincode: '110001',
    gstin: '07AAAAA0000A1Z5',
    phone: '9811111111',
    email: null,
    logoSrc: null,
    signatureSrc: null,
  },
  documentNumber: 'INV-7',
  supplierInvoiceNumber: null,
  date: '2026-12-04',
  dueDate: null,
  party: null,
  lines: [line('50'), line('50')],
  subtotal: '200',
  discountTotal: '0',
  cgst: '18',
  sgst: '18',
  igst: '0',
  total: '236',
  notes: null,
  paidAmount: '36',
  dueAmount: '200',
};

describe('BillingBaba bill templates', () => {
  test('every layout prints the item, total and business, escaped', () => {
    for (const id of BILLINGBABA_TEMPLATE_IDS) {
      const { html } = renderBillingBaba(id, data, '');
      expect(html).toContain('Basin &lt;Mixer&gt;');
      expect(html).toContain('236.00');
      expect(html).toContain('Demo Store');
    }
  });

  test('retail bill shows received and balance', () => {
    const { html } = renderBillingBaba('retailGst', data, '');
    expect(html).toContain('Received Amount');
    expect(html).toContain('₹ 200.00');
  });

  test('pre-tax rate matches for inclusive and added-on tax', () => {
    expect(billLine(line('50')).preTaxRate).toBe(50);
    expect(billLine(line('59')).preTaxRate).toBe(50);
    expect(billLine(line('50')).taxOnTop).toBe(true);
    expect(billLine(line('59')).taxOnTop).toBe(false);
  });

  test('tax rows group by HSN and rate', () => {
    const [row, ...rest] = taxRows(data.lines.map(billLine), true);
    expect(rest).toEqual([]);
    expect(row?.taxable).toBe(200);
  });

  test('PAN and template id parsing', () => {
    expect(panFromGstin('07AAAAA0000A1Z5')).toBe('AAAAA0000A');
    expect(parseInvoiceTemplateId('retailGst')).toBe('retailGst');
    expect(parseInvoiceTemplateId('nope')).toBe('standard');
  });
});
