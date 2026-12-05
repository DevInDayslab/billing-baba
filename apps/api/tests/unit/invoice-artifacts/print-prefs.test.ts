import { describe, expect, test } from 'bun:test';
import {
  documentTitleFor,
  parsePrintPrefs,
} from '../../../src/modules/generated-documents/generated-document.pdf-generator';
import {
  appMoney,
  parseAppPrintSettings,
  renderAppInvoice,
  SERVER_DEFAULT_PRINT,
} from '../../../src/modules/invoice-artifacts/app-template.renderer';
import {
  amountInWords,
  DEFAULT_PRINT_PREFS,
  type InvoiceDocumentModel,
  renderInvoiceDocumentHtml,
} from '../../../src/modules/invoice-artifacts/invoice-document.pdf-renderer';

const model = (
  over: Partial<InvoiceDocumentModel> = {},
): InvoiceDocumentModel => ({
  companyName: 'Demo Hardware',
  companyAddress: '12 Main Market',
  companyPhone: '9811111111',
  companyEmail: null,
  companyGstin: '07AAAAA0000A1Z5',
  logoSrc: 'data:image/png;base64,AAAA',
  invoiceNumber: 'EST5',
  invoiceDate: '30 Nov 2026',
  paymentStatus: 'unpaid',
  customerName: 'Veer Singh',
  customerPhone: null,
  customerEmail: null,
  customerGstin: null,
  lines: [],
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
  ...over,
});

describe('amount in words', () => {
  test('Indian grouping, paise and zero', () => {
    expect(amountInWords('58')).toBe('Rupees Fifty Eight Only');
    expect(amountInWords('12345.50')).toBe(
      'Rupees Twelve Thousand Three Hundred Forty Five and Fifty Paise Only',
    );
    expect(amountInWords('250000')).toBe('Rupees Two Lakh Fifty Thousand Only');
    expect(amountInWords('12500000')).toBe(
      'Rupees One Crore Twenty Five Lakh Only',
    );
    expect(amountInWords('0')).toBe('Rupees Zero Only');
    expect(amountInWords('abc')).toBe('');
  });
});

describe("the app's own print layout", () => {
  const data = {
    title: 'QUOTATION',
    partyHeading: 'Bill To',
    companyName: 'Demo Hardware',
    companyAddress: '12 Main Market',
    companyPhone: '9811111111',
    companyGstin: '07AAAAA0000A1Z5',
    logoSrc: null,
    invoiceNumber: 'EST5',
    invoiceDate: '2026-11-30T10:00:00Z',
    customerName: 'Veer Singh',
    lines: [
      { name: 'Steel Pipe', quantity: '10', rate: '500', amount: '5000' },
    ],
    subtotal: '5000',
    tax: '0',
    total: '5000',
  };

  test('settings are read from what the app syncs; missing ones mean a normal A4 page', () => {
    expect(parseAppPrintSettings(null).printerType).toBe('regular');
    const s = parseAppPrintSettings({
      print_settings: {
        printerType: 'thermal',
        thermalPageSize: 'four_inch',
        invoiceTextSize: 'large',
        printGstin: false,
        termsAndConditions: 'No returns.',
      },
    });
    expect(s).toMatchObject({
      printerType: 'thermal',
      thermalPageSize: 'four_inch',
      invoiceTextSize: 'large',
      printGstin: false,
      termsAndConditions: 'No returns.',
    });
    expect(
      parseAppPrintSettings({ print_settings: { printerType: 'weird' } })
        .printerType,
    ).toBe('regular');
  });

  test('regular A4: the app layout, with Rs amounts, toggles and terms', () => {
    const out = renderAppInvoice(
      data,
      {
        ...SERVER_DEFAULT_PRINT,
        printGstin: false,
        termsAndConditions: 'No returns.',
      },
      '',
    );
    expect(out.width).toBe('210mm');
    expect(out.html).toContain('QUOTATION');
    expect(out.html).toContain('Bill To');
    expect(out.html).toContain('₹5,000.00');
    expect(out.footerTemplate).toContain('totalPages');
    expect(out.html).toContain('Grand Total');
    expect(out.html).toContain('No returns.');
    expect(out.html).not.toContain('GSTIN:');
    const landscape = renderAppInvoice(
      data,
      { ...SERVER_DEFAULT_PRINT, orientation: 'landscape' },
      '',
    );
    expect(landscape.width).toBe('297mm');
  });

  test('thermal receipt: roll width by paper size and the receipt wording', () => {
    const two = renderAppInvoice(
      data,
      {
        ...SERVER_DEFAULT_PRINT,
        printerType: 'thermal',
        thermalPageSize: 'two_inch',
      },
      '',
    );
    const four = renderAppInvoice(
      data,
      {
        ...SERVER_DEFAULT_PRINT,
        printerType: 'thermal',
        thermalPageSize: 'four_inch',
      },
      '',
    );
    expect(two.width).toBe('62mm');
    expect(four.width).toBe('92mm');
    expect(two.html).toContain('Total Amount');
    expect(two.html).toContain('BILL TO:');
    expect(Number.parseInt(two.height, 10)).toBeGreaterThanOrEqual(100);
  });

  test('text from the data is escaped', () => {
    const out = renderAppInvoice(
      { ...data, customerName: '<script>x</script>' },
      SERVER_DEFAULT_PRINT,
      '',
    );
    expect(out.html).not.toContain('<script>x');
  });

  test('the UPI scan-to-pay block is printed when a QR is given (and not otherwise)', () => {
    const withQr = renderAppInvoice(
      {
        ...data,
        qr: {
          dataUrl: 'data:image/png;base64,AAAA',
          amount: '80',
          upiId: 'shop@oksbi',
        },
      },
      SERVER_DEFAULT_PRINT,
      '',
    );
    expect(withQr.html).toContain('Scan to pay');
    expect(withQr.html).toContain('shop@oksbi');
    expect(renderAppInvoice(data, SERVER_DEFAULT_PRINT, '').html).not.toContain(
      'Scan to pay',
    );
  });

  test('the page footer carries "Powered by Billing Baba" with the logo, and the signature image is printed', () => {
    const out = renderAppInvoice(
      { ...data, signatureSrc: 'data:image/png;base64,AAAA' },
      SERVER_DEFAULT_PRINT,
      '',
    );
    expect(out.footerTemplate).toContain('Powered by Billing Baba');
    expect(out.footerTemplate).toContain('data:image/png;base64,');
    expect(out.footerTemplate).toContain('opacity:0.5');
    expect(out.html).toContain('data:image/png;base64,AAAA');
  });

  test('amounts use Indian grouping', () => {
    expect(appMoney('1234567.5')).toBe('Rs 12,34,567.50');
  });
});

describe('print settings from the app', () => {
  test('defaults when the app never saved print settings', () => {
    expect(parsePrintPrefs(null)).toEqual(DEFAULT_PRINT_PREFS);
  });

  test('reads the toggles and terms the app syncs', () => {
    const p = parsePrintPrefs({
      print_settings: {
        printCompanyLogo: false,
        printGstin: false,
        printTermsAndConditions: true,
        termsAndConditions: 'Goods once sold will not be taken back.',
      },
    });
    expect(p.showLogo).toBe(false);
    expect(p.showGstin).toBe(false);
    expect(p.showPhone).toBe(true);
    expect(p.terms).toBe('Goods once sold will not be taken back.');
    expect(
      parsePrintPrefs({ print_settings: { printTermsAndConditions: false } })
        .terms,
    ).toBeNull();
  });

  test('the PDF follows them: hidden logo, GSTIN and phone are not printed, terms are', () => {
    const html = renderInvoiceDocumentHtml(
      model({
        print: {
          ...DEFAULT_PRINT_PREFS,
          showLogo: false,
          showGstin: false,
          showPhone: false,
          terms: 'No returns after 7 days.',
        },
      }),
    );
    expect(html).not.toContain('class="logo"');
    expect(html).not.toContain('GSTIN:');
    expect(html).not.toContain('Phone:');
    expect(html).toContain('No returns after 7 days.');
    const shown = renderInvoiceDocumentHtml(model());
    expect(shown).toContain('class="logo"');
    expect(shown).toContain('GSTIN: 07AAAAA0000A1Z5');
  });

  test('a quotation says Quotation, not Tax Invoice', () => {
    expect(documentTitleFor('estimate')).toBe('Quotation');
    expect(documentTitleFor('delivery_challan')).toBe('Delivery Challan');
    expect(documentTitleFor('bill_of_supply')).toBe('Bill of Supply');
    const html = renderInvoiceDocumentHtml(
      model({ documentTitle: 'Quotation' }),
    );
    expect(html).toContain('>Quotation<');
    expect(html).not.toContain('>Tax Invoice<');
  });
});
