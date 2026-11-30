import { describe, expect, test } from 'bun:test';
import {
  documentTitleFor,
  parsePrintPrefs,
} from '../../../src/modules/generated-documents/generated-document.pdf-generator';
import {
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

describe('theme colour', () => {
  test('the saved accent is read and only valid hex is accepted', () => {
    expect(
      parsePrintPrefs({ invoice_theme: { accent: '#1e3a8a' } }).accent,
    ).toBe('#1e3a8a');
    expect(
      parsePrintPrefs({ invoice_theme: { accent: 'red; } body{display:none' } })
        .accent,
    ).toBeNull();
    expect(
      parsePrintPrefs({
        print_settings: {},
        invoice_theme: { accent: '#0f766e' },
      }).accent,
    ).toBe('#0f766e');
  });

  test('the PDF uses it on the company name, table header and rules, and nothing without it', () => {
    const themed = renderInvoiceDocumentHtml(
      model({ print: { ...DEFAULT_PRINT_PREFS, accent: '#1e3a8a' } }),
    );
    expect(themed).toContain('border-bottom: 3px solid #1e3a8a');
    expect(themed).toContain('rgba(30,58,138,0.10)');
    expect(renderInvoiceDocumentHtml(model())).not.toContain('3px solid #');
    const injected = renderInvoiceDocumentHtml(
      model({
        print: { ...DEFAULT_PRINT_PREFS, accent: 'red;}</style><script>' },
      }),
    );
    expect(injected).not.toContain('<script>');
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
