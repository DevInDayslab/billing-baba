/**
 * Port of the app's A4 commercial document template (A4CommercialDocumentTemplate): company header,
 * document block, party card, items table with HSN/SAC and GST columns for GST documents, totals with
 * CGST/SGST/IGST, amount in words, notes, quotation notice, signature, footer with page numbers.
 */
import { BRAND_LOGO_DATA_URI } from './brand-logo';
import {
  type TemplateLayout,
  templateLayoutFrom,
  zoomCss,
} from './template-layout';

export type CommercialData = {
  title: string; // e.g. TAX INVOICE
  numberLabel: string; // Invoice No
  partyHeading: string; // Bill To / Supplier / Ship To
  emptyPartyLabel: string;
  isGst: boolean;
  footerNote: string | null;
  watermark: 'DRAFT' | 'CANCELLED' | 'CONVERTED' | null;
  status: string; // draft | finalized | cancelled | converted
  company: {
    name: string;
    address: string | null;
    state: string | null;
    pincode: string | null;
    gstin: string | null;
    phone: string | null;
    email: string | null;
    logoSrc: string | null;
    signatureSrc: string | null;
  };
  documentNumber: string;
  supplierInvoiceNumber: string | null;
  date: string;
  dueDate: string | null;
  party: {
    name: string;
    gstin: string | null;
    state: string | null;
    phone: string | null;
    email: string | null;
  } | null;
  /** Print settings from the app (orientation, sizes, company block, terms). */
  layout?: TemplateLayout;
  lines: {
    name: string;
    details?: string | null;
    hsn: string | null;
    quantity: string;
    unit: string;
    rate: string;
    discount: string;
    taxRate: string;
    amount: string;
    /** Line tax and item fields, used by the "BillingBaba bills" layouts. */
    cgst?: string;
    sgst?: string;
    igst?: string;
    code?: string | null;
    mrp?: string | null;
    imageSrc?: string | null;
  }[];
  /** Received and balance, when the document tracks payments. */
  paidAmount?: string | null;
  dueAmount?: string | null;
  subtotal: string;
  discountTotal: string;
  cgst: string;
  sgst: string;
  igst: string;
  total: string;
  notes: string | null;
  qr?: { dataUrl: string; amount: string; upiId: string | null } | null;
};

export type CommercialLayout = {
  html: string;
  footerTemplate: string;
};

export const STATE_NAMES: Record<string, string> = {
  '01': 'Jammu and Kashmir',
  '02': 'Himachal Pradesh',
  '03': 'Punjab',
  '04': 'Chandigarh',
  '05': 'Uttarakhand',
  '06': 'Haryana',
  '07': 'Delhi',
  '08': 'Rajasthan',
  '09': 'Uttar Pradesh',
  '10': 'Bihar',
  '11': 'Sikkim',
  '12': 'Arunachal Pradesh',
  '13': 'Nagaland',
  '14': 'Manipur',
  '15': 'Mizoram',
  '16': 'Tripura',
  '17': 'Meghalaya',
  '18': 'Assam',
  '19': 'West Bengal',
  '20': 'Jharkhand',
  '21': 'Odisha',
  '22': 'Chhattisgarh',
  '23': 'Madhya Pradesh',
  '24': 'Gujarat',
  '26': 'Dadra and Nagar Haveli and Daman and Diu',
  '27': 'Maharashtra',
  '29': 'Karnataka',
  '30': 'Goa',
  '31': 'Lakshadweep',
  '32': 'Kerala',
  '33': 'Tamil Nadu',
  '34': 'Puducherry',
  '35': 'Andaman and Nicobar Islands',
  '36': 'Telangana',
  '37': 'Andhra Pradesh',
  '38': 'Ladakh',
};

const esc = (v: string) =>
  v
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;');

const money = (v: string) => {
  const n = Number.parseFloat(v);
  if (!Number.isFinite(n)) return esc(v);
  return `₹${n.toLocaleString('en-IN', { minimumFractionDigits: 2, maximumFractionDigits: 2 })}`;
};

const ONES = [
  '',
  'One',
  'Two',
  'Three',
  'Four',
  'Five',
  'Six',
  'Seven',
  'Eight',
  'Nine',
  'Ten',
  'Eleven',
  'Twelve',
  'Thirteen',
  'Fourteen',
  'Fifteen',
  'Sixteen',
  'Seventeen',
  'Eighteen',
  'Nineteen',
];
const TENS = [
  '',
  '',
  'Twenty',
  'Thirty',
  'Forty',
  'Fifty',
  'Sixty',
  'Seventy',
  'Eighty',
  'Ninety',
];

function whole(n: number): string {
  if (n === 0) return '';
  if (n < 20) return ONES[n] as string;
  if (n < 100)
    return `${TENS[Math.floor(n / 10)]}${n % 10 ? ` ${ONES[n % 10]}` : ''}`.trim();
  if (n < 1000)
    return `${ONES[Math.floor(n / 100)]} Hundred${n % 100 ? ` ${whole(n % 100)}` : ''}`.trim();
  if (n < 100000)
    return `${whole(Math.floor(n / 1000))} Thousand${n % 1000 ? ` ${whole(n % 1000)}` : ''}`.trim();
  if (n < 10000000)
    return `${whole(Math.floor(n / 100000))} Lakh${n % 100000 ? ` ${whole(n % 100000)}` : ''}`.trim();
  return `${whole(Math.floor(n / 10000000))} Crore${n % 10000000 ? ` ${whole(n % 10000000)}` : ''}`.trim();
}

/** Same wording as the app: "Eighty Rupees and Fifty Paise Only". */
/** Serial / batch / expiry line printed small under the item name; nothing when empty. */
export function lineDetailsHtml(details: string | null | undefined): string {
  return details
    ? `<div class="line-details" style="font-size:0.85em;font-weight:400;color:#555">${esc(details)}</div>`
    : '';
}

export function appAmountWords(value: string): string {
  const n = Number.parseFloat(value) || 0;
  if (n === 0) return 'Zero Rupees Only';
  const rupees = Math.floor(n);
  const paise = Math.round((n - rupees) * 100);
  let out = '';
  const rw = whole(rupees);
  if (rw) out += `${rw} Rupee${rupees === 1 ? '' : 's'}`;
  if (paise > 0) out += `${out ? ' and ' : ''}${whole(paise)} Paise`;
  return `${out} Only`;
}

const STATUS: Record<string, [string, string, string]> = {
  draft: ['Draft', '#FFF3E0', '#E65100'],
  finalized: ['Finalized', '#E8F5E9', '#2E7D32'],
  cancelled: ['Cancelled', '#FFEBEE', '#C62828'],
  converted: ['Converted', '#E3F2FD', '#1565C0'],
  open: ['Open', '#E8F5E9', '#2E7D32'],
  closed: ['Closed', '#F5F5F5', '#616161'],
};

const compactQty = (v: string) => {
  const n = Number.parseFloat(v);
  if (!Number.isFinite(n)) return esc(v);
  return Number.isInteger(n) ? String(n) : n.toFixed(2);
};
const compactUnit = (v: string) =>
  v.trim().length <= 6 ? v.trim() : v.trim().slice(0, 5);
const compactCode = (v: string | null) => {
  const t = (v ?? '').trim();
  if (!t) return '—';
  return t.length <= 10 ? t : `${t.slice(0, 9)}…`;
};
const fmtDate = (iso: string) => {
  const d = new Date(iso);
  return Number.isNaN(d.getTime())
    ? esc(iso)
    : d.toLocaleDateString('en-GB', {
        timeZone: 'Asia/Kolkata',
        day: '2-digit',
        month: 'short',
        year: 'numeric',
      });
};

export function renderCommercial(
  data: CommercialData,
  fontFaceCss: string,
): CommercialLayout {
  const gst = data.isGst;
  const fractions = gst
    ? [0.04, 0.34, 0.1, 0.07, 0.06, 0.1, 0.1, 0.07, 0.12]
    : [0.05, 0.42, 0.08, 0.08, 0.12, 0.1, 0.15];
  const cols = fractions
    .map((f) => `<col style="width:${(f * 100).toFixed(2)}%" />`)
    .join('');
  const head = [
    ['#', 'c'],
    ['Description', 'l'],
    ...(gst ? [['HSN/SAC', 'c']] : []),
    ['Qty', 'c'],
    ['Unit', 'c'],
    ['Rate', 'r'],
    ['Discount', 'r'],
    ...(gst ? [['GST %', 'r']] : []),
    ['Amount', 'r'],
  ]
    .map(([t, a]) => `<th class="${a}">${t}</th>`)
    .join('');
  const rows = data.lines
    .map(
      (l, i) => `<tr>
      <td class="c">${i + 1}</td>
      <td class="l desc">${esc(l.name)}${lineDetailsHtml(l.details)}</td>
      ${gst ? `<td class="c">${esc(compactCode(l.hsn))}</td>` : ''}
      <td class="c">${compactQty(l.quantity)}</td>
      <td class="c">${esc(compactUnit(l.unit))}</td>
      <td class="r">${money(l.rate)}</td>
      <td class="r">${money(l.discount)}</td>
      ${gst ? `<td class="r">${esc(l.taxRate)}%</td>` : ''}
      <td class="r">${money(l.amount)}</td></tr>`,
    )
    .join('');

  const c = data.company;
  const L = data.layout ?? templateLayoutFrom(null);
  const labeled = (label: string, value: string) =>
    `<p class="pl"><span class="muted">${label}: </span>${esc(value)}</p>`;
  const location = [c.state, c.pincode].filter(Boolean).join(' - ');
  const [badgeText, badgeBg, badgeFg] = STATUS[data.status] ?? [
    data.status,
    '#F5F5F5',
    '#424242',
  ];
  const partyLines = data.party
    ? [
        `<p class="pl b">${esc(data.party.name)}</p>`,
        data.party.gstin ? labeled('GSTIN', data.party.gstin) : '',
        data.party.state ? labeled('State', data.party.state) : '',
        data.party.phone ? labeled('Phone', data.party.phone) : '',
        data.party.email ? labeled('Email', data.party.email) : '',
      ].join('')
    : `<p class="pl b">${esc(data.emptyPartyLabel)}</p>`;

  const totalRow = (label: string, value: string, strong = false) =>
    `<div class="tr${strong ? ' strong' : ''}"><span class="tl">${label}</span><span class="tv">${money(value)}</span></div>`;

  // Landscape pages are short: words, notes and terms sit beside the totals
  // and signature, and zero rows are left out, so a short bill fits one page.
  const amountRow = (label: string, value: string) =>
    L.landscape && Number(value) === 0 ? '' : totalRow(label, value);
  const totalsHtml = `<div class="totals">
        ${totalRow('Subtotal', data.subtotal)}
        ${amountRow('Discount', data.discountTotal)}
        ${gst ? `${amountRow('CGST', data.cgst)}${amountRow('SGST', data.sgst)}${amountRow('IGST', data.igst)}` : ''}
        <div class="div"></div>
        ${totalRow('Grand Total', data.total, true)}
      </div>`;
  const closingNotes = `<div style="margin-top:4pt"><p style="font-size:9pt">Amount in Words</p><p style="margin-top:2pt">${esc(appAmountWords(data.total))}</p></div>
      ${data.notes?.trim() ? `<div class="box"><h5>Notes</h5><p style="white-space:pre-line">${esc(data.notes.trim())}</p></div>` : ''}
      ${L.terms ? `<div class="box" style="margin-top:12pt"><h5>Terms &amp; Conditions</h5><p style="white-space:pre-line">${esc(L.terms)}</p></div>` : ''}
      ${data.qr ? `<div class="box" style="display:flex;gap:12pt;align-items:center;margin-top:12pt"><img src="${data.qr.dataUrl}" width="96" height="96" alt="UPI QR" /><div><h5>Scan to pay</h5><p style="font-size:11pt;font-weight:700">${money(data.qr.amount)}</p>${data.qr.upiId ? `<p>UPI: ${esc(data.qr.upiId)}</p>` : ''}</div></div>` : ''}
      ${data.footerNote ? `<div class="box" style="margin-top:12pt"><h5>Important</h5><p>${esc(data.footerNote)}</p></div>` : ''}`;
  const signatureHtml = `<div class="sig"><div class="img">${data.company.signatureSrc ? `<img src="${data.company.signatureSrc}" alt="" />` : ''}</div><div class="line">Authorized Signatory</div></div>`;

  const html = `<!DOCTYPE html><html lang="en"><head><meta charset="utf-8" /><title>${esc(data.title)} ${esc(data.documentNumber)}</title><style>
    ${fontFaceCss}
    * { box-sizing: border-box; }
    html, body { margin: 0; padding: 0; background: #fff; }
    body { padding: 0 40pt; }
    body { font-family: 'BB Inter', 'BB Noto Sans', Arial, sans-serif; font-weight: 600; font-size: 9pt; color: #000; line-height: 1.3; }
    p { margin: 0; }
    @page { size: A4 ${L.landscape ? 'landscape' : 'portrait'}; margin: 16mm 0 18mm 0; }
    .z { zoom: ${zoomCss(L.bodyZoom)}; }
    .b { font-weight: 700; } .muted { color: #616161; }
    .head { display: flex; justify-content: space-between; gap: 16pt; align-items: flex-start; }
    .brand { display: flex; gap: 12pt; align-items: flex-start; flex: 1; }
    .logo { width: 56pt; height: 56pt; object-fit: contain; }
    .cname { font-size: 18pt; font-weight: 700; }
    .cl { margin-top: 4pt; color: #616161; } .cl2 { margin-top: 2pt; color: #616161; }
    .pl { margin: 0 0 2pt 0; }
    .doc { width: 210pt; text-align: right; }
    .dtitle { font-size: 19pt; font-weight: 700; color: #1565c0; }
    .meta { display: flex; margin: 8pt 0 0 0; }
    .meta + .meta { margin-top: 3pt; }
    .meta .k { width: 72pt; text-align: left; font-size: 8.5pt; color: #616161; }
    .meta .v { flex: 1; text-align: right; }
    .badge { display: inline-block; margin-top: 4pt; padding: 3pt 10pt; border-radius: 12pt; font-size: 8pt; font-weight: 700; background: ${badgeBg}; color: ${badgeFg}; }
    .card { margin-top: 16pt; border: 0.5pt solid #e0e0e0; border-radius: 4pt; padding: 12pt; }
    .card h4 { margin: 0 0 8pt 0; font-size: 10.5pt; font-weight: 600; }
    table { width: 100%; border-collapse: collapse; table-layout: fixed; margin-top: 12pt; border: 0.5pt solid #e0e0e0; }
    thead { display: table-header-group; }
    th { background: #f5f5f5; font-size: 8.5pt; padding: 5pt 3pt; border-bottom: 0.5pt solid #e0e0e0; font-weight: 600; white-space: nowrap; overflow: hidden; }
    td { padding: 4pt 3pt; border-bottom: 0.5pt solid #e0e0e0; vertical-align: middle; font-size: 9pt; }
    tr { break-inside: avoid; }
    .c { text-align: center; } .r { text-align: right; } .l { text-align: left; }
    td.desc { word-break: break-word; }
    .close { break-inside: avoid; }
    .close.split { display: flex; gap: 24pt; align-items: flex-start; }
    .close.split .cl-left { flex: 1; } .close.split .cl-right { width: 250pt; }
    .close.split .totals { width: auto; margin: 12pt 0 4pt 0; }
    .close.split .sig { margin-top: 4pt; }
    .landscape .card { margin-top: 8pt; }
    .totals { margin: 12pt 0 8pt auto; width: 240pt; }
    .tr { display: flex; padding: 3pt 0; }
    .tr .tl { flex: 1; text-align: right; } .tr .tv { width: 72pt; margin-left: 12pt; text-align: right; }
    .tr.strong { font-size: 11pt; font-weight: 700; }
    .div { border-top: 0.5pt solid #e0e0e0; margin: 3pt 0; }
    .box { margin-top: 8pt; border: 0.5pt solid #e0e0e0; border-radius: 4pt; padding: 6pt 10pt; }
    .box h5 { margin: 0 0 2pt 0; font-size: 9pt; font-weight: 600; }
    .sig { margin: 24pt 0 8pt auto; width: 180pt; text-align: center; }
    .sig .img { height: 56pt; width: 160pt; margin: 0 auto; } .sig img { max-height: 56pt; max-width: 160pt; }
    .sig .line { width: 160pt; margin: 4pt auto 0 auto; border-top: 0.5pt solid #e0e0e0; padding-top: 6pt; font-size: 8pt; color: #616161; }
    .wm { position: fixed; top: 38%; left: 0; width: 100%; text-align: center; transform: rotate(-26deg); font-size: 80pt; font-weight: 700; color: rgba(158,158,158,0.10); z-index: -1; }
  </style></head><body>
    ${data.watermark ? `<div class="wm">${data.watermark}</div>` : ''}
    <div class="z${L.landscape ? ' landscape' : ''}">
    <div class="head">
      <div class="brand" style="zoom: ${zoomCss(L.companyZoom / L.bodyZoom)}">
        ${L.showLogo && c.logoSrc ? `<img class="logo" src="${c.logoSrc}" alt="" />` : ''}
        <div style="flex:1">
          ${L.showCompanyName ? `<p class="cname">${esc(c.name)}</p>` : ''}
          ${L.showAddress && c.address?.trim() ? `<p class="cl">${esc(c.address.trim())}</p>` : ''}
          ${L.showAddress && location ? `<p class="cl2">${esc(location)}</p>` : ''}
          ${L.showGstin && c.gstin ? labeled('GSTIN', c.gstin) : ''}${L.showPhone && c.phone ? labeled('Phone', c.phone) : ''}${c.email ? labeled('Email', c.email) : ''}
        </div>
      </div>
      <div class="doc">
        <p class="dtitle">${esc(data.title)}</p>
        <div class="meta"><span class="k">${esc(data.numberLabel)}</span><span class="v">${esc(data.documentNumber)}</span></div>
        ${data.supplierInvoiceNumber ? `<div class="meta"><span class="k">Supplier Inv.</span><span class="v">${esc(data.supplierInvoiceNumber)}</span></div>` : ''}
        <div class="meta"><span class="k">Date</span><span class="v">${fmtDate(data.date)}</span></div>
        ${data.dueDate ? `<div class="meta"><span class="k">Due Date</span><span class="v">${fmtDate(data.dueDate)}</span></div>` : ''}
        <span class="badge">${esc(badgeText)}</span>
      </div>
    </div>
    <div class="card"><h4>${esc(data.partyHeading)}</h4>${partyLines}</div>
    <table><colgroup>${cols}</colgroup><thead><tr>${head}</tr></thead><tbody>${rows}</tbody></table>
    ${
      L.landscape
        ? `<div class="close split"><div class="cl-left">${closingNotes}</div><div class="cl-right">${totalsHtml}${signatureHtml}</div></div>`
        : `<div class="close">${totalsHtml}${closingNotes}${signatureHtml}</div>`
    }
    </div>
  </body></html>`;

  const footerTemplate = `<div style="width:100%;padding:0 40pt;box-sizing:border-box;font-size:8pt;font-family:Arial,sans-serif;display:flex;justify-content:space-between;align-items:flex-end">
      <div style="flex:1"><div style="color:#000">Thank you for your business.</div><div style="color:#616161;font-size:7.5pt;margin-top:2px">This is a computer-generated document.</div></div>
      <div style="color:#616161;padding-bottom:1px"><span style="display:inline-flex;align-items:center;gap:4px;opacity:0.5"><img src="${BRAND_LOGO_DATA_URI}" style="width:12px;height:12px" /><span>Powered by Billing Baba</span></span></div>
      <div style="flex:1;text-align:right;color:#616161">Page <span class="pageNumber"></span> of <span class="totalPages"></span></div></div>`;
  return { html, footerTemplate };
}
