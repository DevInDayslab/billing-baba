import { describe, expect, test } from 'bun:test';
import {
  appAmountWords,
  type CommercialData,
  renderCommercial,
} from '../../../src/modules/invoice-artifacts/commercial-template.renderer';

const base: CommercialData = {
  title: 'TAX INVOICE',
  numberLabel: 'Invoice No',
  partyHeading: 'Bill To',
  emptyPartyLabel: 'Walk-in Customer',
  isGst: true,
  footerNote: null,
  watermark: null,
  status: 'finalized',
  company: {
    name: 'Demo Hardware',
    address: '12 Main Market',
    state: 'Delhi',
    pincode: '110005',
    gstin: '07AAAAA0000A1Z5',
    phone: '9811111111',
    email: null,
    logoSrc: null,
    signatureSrc: null,
  },
  documentNumber: 'INV5',
  supplierInvoiceNumber: null,
  date: '2026-11-30',
  dueDate: null,
  party: {
    name: 'Veer Singh',
    gstin: null,
    state: 'Delhi',
    phone: '9810000011',
    email: null,
  },
  lines: [
    {
      name: 'Steel Pipe',
      hsn: '73063090',
      quantity: '10',
      unit: 'pcs',
      rate: '500',
      discount: '0',
      taxRate: '18',
      amount: '5900',
    },
  ],
  subtotal: '5000',
  discountTotal: '0',
  cgst: '450',
  sgst: '450',
  igst: '0',
  total: '5900',
  notes: null,
};

describe('commercial (GST) template', () => {
  test('GST document: HSN/SAC and GST columns, CGST/SGST/IGST, amount in words', () => {
    const { html, footerTemplate } = renderCommercial(base, '');
    expect(html).toContain('HSN/SAC');
    expect(html).toContain('GST %');
    expect(html).toContain('73063090');
    expect(html).toContain('CGST');
    expect(html).toContain('Five Thousand Nine Hundred Rupees Only');
    expect(html).toContain('Authorized Signatory');
    expect(html).toContain('Finalized');
    expect(footerTemplate).toContain('Page <span class="pageNumber">');
    expect(footerTemplate).toContain('Powered by Billing Baba');
  });

  test('non-GST document has no GST columns or tax rows; quotation shows the notice; cancelled is watermarked', () => {
    const { html } = renderCommercial(
      {
        ...base,
        isGst: false,
        title: 'QUOTATION',
        numberLabel: 'Quotation No',
        footerNote: 'This is a quotation and not a tax invoice.',
        status: 'cancelled',
        watermark: 'CANCELLED',
      },
      '',
    );
    expect(html).not.toContain('HSN/SAC');
    expect(html).not.toContain('CGST');
    expect(html).toContain('Quotation No');
    expect(html).toContain('This is a quotation and not a tax invoice.');
    expect(html).toContain('CANCELLED');
  });

  test('purchase bill: supplier heading, supplier invoice number and due date', () => {
    const { html } = renderCommercial(
      {
        ...base,
        title: 'PURCHASE BILL',
        numberLabel: 'Bill No',
        partyHeading: 'Supplier',
        supplierInvoiceNumber: 'ST-2231',
        dueDate: '2026-12-15',
      },
      '',
    );
    expect(html).toContain('PURCHASE BILL');
    expect(html).toContain('Supplier Inv.');
    expect(html).toContain('ST-2231');
    expect(html).toContain('Due Date');
  });

  test('the UPI scan-to-pay block appears when a QR is given', () => {
    const { html } = renderCommercial(
      {
        ...base,
        qr: {
          dataUrl: 'data:image/png;base64,AAAA',
          amount: '5900',
          upiId: 'shop@oksbi',
        },
      },
      '',
    );
    expect(html).toContain('Scan to pay');
    expect(html).toContain('shop@oksbi');
    expect(renderCommercial(base, '').html).not.toContain('Scan to pay');
  });

  test('text is escaped and amount words match the app', () => {
    const { html } = renderCommercial(
      {
        ...base,
        party: {
          name: '<img src=x>',
          gstin: null,
          state: null,
          phone: null,
          email: null,
        },
      },
      '',
    );
    expect(html).not.toContain('<img src=x>');
    expect(appAmountWords('80')).toBe('Eighty Rupees Only');
    expect(appAmountWords('1.5')).toBe('One Rupee and Fifty Paise Only');
    expect(appAmountWords('0')).toBe('Zero Rupees Only');
  });
});
