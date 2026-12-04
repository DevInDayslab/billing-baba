import { describe, expect, test } from 'bun:test';
import {
  renderAppInvoice,
  SERVER_DEFAULT_PRINT,
} from '../../../src/modules/invoice-artifacts/app-template.renderer';
import {
  type CommercialData,
  renderCommercial,
} from '../../../src/modules/invoice-artifacts/commercial-template.renderer';
import { renderInvoiceDocumentHtml } from '../../../src/modules/invoice-artifacts/invoice-document.pdf-renderer';

const DETAILS = 'Batch: B7 · Exp: 2027-03';
const count = (html: string, s: string) => html.split(s).length - 1;

const commercial = (details: string | null): CommercialData => ({
  title: 'TAX INVOICE',
  numberLabel: 'Invoice No',
  partyHeading: 'Bill To',
  emptyPartyLabel: 'Walk-in Customer',
  isGst: true,
  footerNote: null,
  watermark: null,
  status: 'finalized',
  company: {
    name: 'Demo',
    address: null,
    state: null,
    pincode: null,
    gstin: null,
    phone: null,
    email: null,
    logoSrc: null,
    signatureSrc: null,
  },
  documentNumber: 'INV1',
  supplierInvoiceNumber: null,
  date: '2026-11-30',
  dueDate: null,
  party: null,
  lines: [
    {
      name: 'Paracetamol',
      details,
      hsn: '3004',
      quantity: '2',
      unit: 'pcs',
      rate: '50',
      discount: '0',
      taxRate: '0',
      amount: '100',
    },
  ],
  subtotal: '100',
  discountTotal: '0',
  cgst: '0',
  sgst: '0',
  igst: '0',
  total: '100',
  notes: null,
});

const appData = (details: string | null) => ({
  title: 'TAX INVOICE',
  partyHeading: 'Bill To',
  companyName: 'Demo',
  companyAddress: null,
  companyPhone: null,
  companyGstin: null,
  logoSrc: null,
  invoiceNumber: 'INV1',
  invoiceDate: '2026-11-30',
  customerName: null,
  lines: [
    { name: 'Paracetamol', details, quantity: '2', rate: '50', amount: '100' },
  ],
  subtotal: '100',
  tax: '0',
  total: '100',
});

const modern = (details: string | null) =>
  renderInvoiceDocumentHtml({
    companyName: 'Demo',
    companyAddress: null,
    companyPhone: null,
    companyEmail: null,
    companyGstin: null,
    logoSrc: null,
    invoiceNumber: 'INV1',
    invoiceDate: '30 Nov 2026',
    paymentStatus: 'unpaid',
    customerName: null,
    customerPhone: null,
    customerEmail: null,
    customerGstin: null,
    lines: [
      {
        itemName: 'Paracetamol',
        details,
        quantity: '2',
        unit: 'pcs',
        unitPrice: '50',
        lineTotal: '100',
        taxAmount: '0',
        discountAmount: '0',
      },
    ],
    subtotal: '100',
    discountTotal: '0',
    taxAmount: '0',
    totalAmount: '100',
    paidAmount: '0',
    dueAmount: '100',
    notes: null,
    loyalty: null,
    qrDataUrl: null,
    qrAmount: null,
    qrUpiId: null,
    qrMerchant: null,
  });

describe('line details under the item name', () => {
  test('modern template', () => {
    expect(count(modern(DETAILS), DETAILS)).toBe(1);
    expect(modern(null)).not.toContain('class="item-details"');
  });

  test('GST commercial template', () => {
    const { html } = renderCommercial(commercial(DETAILS), '');
    expect(count(html, DETAILS)).toBe(1);
    expect(renderCommercial(commercial(null), '').html).not.toContain(
      'class="line-details"',
    );
  });

  test('app A4 and thermal layouts', () => {
    const a4 = renderAppInvoice(appData(DETAILS), SERVER_DEFAULT_PRINT, '');
    expect(count(a4.html, DETAILS)).toBe(1);
    const thermal = renderAppInvoice(
      appData(DETAILS),
      { ...SERVER_DEFAULT_PRINT, printerType: 'thermal' },
      '',
    );
    expect(count(thermal.html, DETAILS)).toBe(1);
    expect(
      renderAppInvoice(appData(null), SERVER_DEFAULT_PRINT, '').html,
    ).not.toContain('class="line-details"');
  });

  test('details are escaped', () => {
    const html = modern('Size: <b>XL</b>');
    expect(html).toContain('Size: &lt;b&gt;XL&lt;/b&gt;');
  });
});
