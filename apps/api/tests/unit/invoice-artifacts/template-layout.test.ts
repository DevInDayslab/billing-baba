import { describe, expect, test } from 'bun:test';
import { SERVER_DEFAULT_PRINT } from '../../../src/modules/invoice-artifacts/app-template.renderer';
import {
  type CommercialData,
  renderCommercial,
} from '../../../src/modules/invoice-artifacts/commercial-template.renderer';
import { renderInvoiceDocumentHtml } from '../../../src/modules/invoice-artifacts/invoice-document.pdf-renderer';
import { templateLayoutFrom } from '../../../src/modules/invoice-artifacts/template-layout';

const custom = templateLayoutFrom({
  ...SERVER_DEFAULT_PRINT,
  orientation: 'landscape',
  invoiceTextSize: 'large',
  companyTextSize: 'small',
  printCompanyName: false,
  printCompanyLogo: false,
  printAddress: false,
  printPhone: false,
  printGstin: false,
  termsAndConditions: 'No returns after 7 days.',
});

const commercial: CommercialData = {
  title: 'TAX INVOICE',
  numberLabel: 'Invoice No',
  partyHeading: 'Bill To',
  emptyPartyLabel: 'Walk-in Customer',
  isGst: true,
  footerNote: null,
  watermark: null,
  status: 'finalized',
  company: {
    name: 'Zylo Hardware',
    address: '12 Qutub Market',
    state: null,
    pincode: null,
    gstin: '07AAAAA0000A1Z5',
    phone: '9811111111',
    email: null,
    logoSrc: 'data:image/png;base64,AAAA',
    signatureSrc: null,
  },
  documentNumber: 'INV1',
  supplierInvoiceNumber: null,
  date: '2026-11-30',
  dueDate: null,
  party: null,
  lines: [],
  subtotal: '0',
  discountTotal: '0',
  cgst: '0',
  sgst: '0',
  igst: '0',
  total: '0',
  notes: null,
};

describe('print settings on the A4 templates', () => {
  test('defaults keep the templates as they are', () => {
    const d = templateLayoutFrom(SERVER_DEFAULT_PRINT);
    expect(d).toMatchObject({
      landscape: false,
      bodyZoom: 1,
      companyZoom: 1,
      showCompanyName: true,
      showLogo: true,
      showAddress: true,
      showPhone: true,
      showGstin: true,
    });
    expect(templateLayoutFrom(undefined).bodyZoom).toBe(1);
  });

  test('GST commercial follows orientation, sizes, toggles and terms', () => {
    const plain = renderCommercial(commercial, '').html;
    expect(plain).toContain('size: A4 portrait');
    expect(plain).toContain('Zylo Hardware');

    const { html } = renderCommercial({ ...commercial, layout: custom }, '');
    expect(html).toContain('size: A4 landscape');
    expect(html).toContain('zoom: 1.15');
    expect(html).not.toContain('Zylo Hardware');
    expect(html).not.toContain('12 Qutub Market');
    expect(html).not.toContain('9811111111');
    expect(html).not.toContain('07AAAAA0000A1Z5');
    expect(html).not.toContain('class="logo"');
    expect(html).toContain('No returns after 7 days.');
  });

  test('Modern follows orientation and sizes', () => {
    const html = renderInvoiceDocumentHtml({
      companyName: 'Zylo Hardware',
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
      lines: [],
      subtotal: '0',
      discountTotal: '0',
      taxAmount: '0',
      totalAmount: '0',
      paidAmount: '0',
      dueAmount: '0',
      notes: null,
      loyalty: null,
      qrDataUrl: null,
      qrAmount: null,
      qrUpiId: null,
      qrMerchant: null,
      layout: custom,
    });
    expect(html).toContain('size: A4 landscape');
    expect(html).toContain('zoom: 1.15');
  });
});
