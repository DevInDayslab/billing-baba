/**
 * The "BillingBaba bills" layouts: classic boxed tax invoice, quotation with item photos and retail
 * GST bill. Ports of the app's templates (apps/client `print/templates/billing_baba`), fed by the
 * same data as the GST commercial template.
 */
import {
  appAmountWords,
  type CommercialData,
  type CommercialLayout,
  lineDetailsHtml,
} from './commercial-template.renderer';
import { templateLayoutFrom, zoomCss } from './template-layout';

export const BILLINGBABA_TEMPLATE_IDS = [
  'classicTax',
  'photoQuotation',
  'retailGst',
] as const;

export type BillingBabaTemplateId = (typeof BILLINGBABA_TEMPLATE_IDS)[number];

export const isBillingBabaTemplate = (
  id: string,
): id is BillingBabaTemplateId =>
  (BILLINGBABA_TEMPLATE_IDS as readonly string[]).includes(id);

const esc = (v: string) =>
  v
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;');

const num = (v: string | null | undefined) => Number.parseFloat(v ?? '') || 0;

const money = (n: number) =>
  n.toLocaleString('en-IN', {
    minimumFractionDigits: 2,
    maximumFractionDigits: 2,
  });

const rupees = (n: number) => `₹ ${money(n)}`;

const qty = (n: number) => (Number.isInteger(n) ? String(n) : n.toFixed(2));

const percent = (n: number) => String(Number(n.toFixed(2)));

const fmtDate = (iso: string) => {
  const d = new Date(iso);
  return Number.isNaN(d.getTime())
    ? esc(iso)
    : d
        .toLocaleDateString('en-GB', {
          timeZone: 'Asia/Kolkata',
          day: '2-digit',
          month: 'short',
          year: 'numeric',
        })
        .replace(/ /g, '-');
};

const titleCase = (v: string) =>
  v.toLowerCase().replace(/\b\w/g, (c) => c.toUpperCase());

/** Characters 3–12 of a GSTIN are the holder's PAN. */
export const panFromGstin = (gstin: string | null | undefined) => {
  const v = (gstin ?? '').trim();
  return v.length === 15 ? v.slice(2, 12).toUpperCase() : null;
};

/** Figures derived from a saved line; works for tax-inclusive and tax-exclusive prices. */
export function billLine(l: CommercialData['lines'][number]) {
  const quantity = num(l.quantity);
  const cgst = num(l.cgst);
  const sgst = num(l.sgst);
  const igst = num(l.igst);
  const total = num(l.amount);
  const tax = cgst + sgst + igst;
  const taxable = total - tax;
  const gross = quantity * num(l.rate);
  const discount = num(l.discount);
  const discountPercent =
    gross > 0 ? Math.min(100, Math.max(0, (discount / gross) * 100)) : 0;
  const net = quantity * (1 - discountPercent / 100);
  return {
    ...l,
    quantity,
    cgst,
    sgst,
    igst,
    tax,
    taxable,
    total,
    gross,
    discountPercent,
    taxRate: num(l.taxRate),
    preTaxRate: net > 0 ? taxable / net : num(l.rate),
    taxOnTop: tax > 0 && Math.abs(total - (gross - discount)) > 0.5,
  };
}

type Line = ReturnType<typeof billLine>;

type TaxRow = {
  hsn: string;
  rate: number;
  taxable: number;
  cgst: number;
  sgst: number;
  igst: number;
};

export function taxRows(lines: Line[], byHsn: boolean): TaxRow[] {
  const rows = new Map<string, TaxRow>();
  for (const l of lines) {
    if (l.tax <= 0) continue;
    const hsn = byHsn ? (l.hsn ?? '').trim() : '';
    const key = `${hsn}|${l.taxRate}`;
    const row = rows.get(key) ?? {
      hsn,
      rate: l.taxRate,
      taxable: 0,
      cgst: 0,
      sgst: 0,
      igst: 0,
    };
    row.taxable += l.taxable;
    row.cgst += l.cgst;
    row.sgst += l.sgst;
    row.igst += l.igst;
    rows.set(key, row);
  }
  return [...rows.values()];
}

type Ctx = {
  data: CommercialData;
  lines: Line[];
  title: string;
  /** Challans can be printed without prices; the server always has them. */
  logo: string;
  company: (nameSize: number, showPan?: boolean) => string;
  party: string;
  terms: string | null;
  notes: string | null;
  signatory: string;
  itemText: (l: Line) => string;
};

function classicTax(x: Ctx): { css: string; body: string } {
  const { data, lines } = x;
  const total = num(data.total);
  const sum = (pick: (l: Line) => number) =>
    lines.reduce((n, l) => n + pick(l), 0);
  const adjustment = total - sum((l) => l.taxable) - sum((l) => l.tax);
  const rows = taxRows(lines, true);
  const igstOnly = rows.every((r) => r.cgst === 0 && r.sgst === 0);

  const details: [string, string][] = [
    [data.numberLabel, esc(data.documentNumber)],
    ['Dated', fmtDate(data.date)],
  ];
  if (data.supplierInvoiceNumber)
    details.push(['Supplier Invoice No', esc(data.supplierInvoiceNumber)]);
  if (data.dueDate) details.push(['Due Date', fmtDate(data.dueDate)]);

  const extraRow = (label: string, value: number) =>
    Math.abs(value) >= 0.005
      ? `<tr><td></td><td class="r b">${label}</td><td></td><td></td><td></td><td></td><td></td><td class="r b">${money(value)}</td></tr>`
      : '';

  const summaryCells = (r: TaxRow, isTotal: boolean) => {
    const b = isTotal ? ' b' : '';
    const rate = (v: number) => (isTotal ? '' : `${percent(v)}%`);
    const tax = r.cgst + r.sgst + r.igst;
    return `<td class="r${b}">${isTotal ? 'Total' : esc(r.hsn)}</td><td class="r${b}">${money(r.taxable)}</td>${
      igstOnly
        ? `<td class="r">${rate(r.rate)}</td><td class="r${b}">${money(r.igst)}</td>`
        : `<td class="r">${rate(r.rate / 2)}</td><td class="r${b}">${money(r.cgst)}</td><td class="r">${rate(r.rate / 2)}</td><td class="r${b}">${money(r.sgst)}</td>`
    }<td class="r${b}">${money(tax)}</td>`;
  };
  const grand = rows.reduce<TaxRow>(
    (a, r) => {
      a.taxable += r.taxable;
      a.cgst += r.cgst;
      a.sgst += r.sgst;
      a.igst += r.igst;
      return a;
    },
    { hsn: '', rate: 0, taxable: 0, cgst: 0, sgst: 0, igst: 0 },
  );
  const pan = panFromGstin(data.company.gstin);
  const layout = data.layout ?? templateLayoutFrom(null);

  const body = `<h1>${esc(titleCase(x.title))}</h1>
  <div class="head">
    <div class="who">
      <div class="blk">${x.logo}${x.company(11)}</div>
      <div class="blk"><div class="muted s">${esc(data.partyHeading)}</div>${x.party}</div>
    </div>
    <div class="details">${details.map(([k, v]) => `<div class="d"><div class="muted s">${esc(k)}</div><div class="b">${v}</div></div>`).join('')}</div>
  </div>
  <table class="items"><colgroup><col style="width:5%"/><col/><col style="width:11%"/><col style="width:10%"/><col style="width:11%"/><col style="width:6%"/><col style="width:7%"/><col style="width:14%"/></colgroup>
    <thead><tr><th>Sl</th><th>Description of Goods</th><th>HSN/SAC</th><th>Quantity</th><th>Rate</th><th>per</th><th>Disc %</th><th>Amount</th></tr></thead>
    <tbody>${lines
      .map(
        (l, i) =>
          `<tr><td class="c">${i + 1}</td><td>${x.itemText(l)}</td><td>${esc(l.hsn ?? '')}</td><td class="r b">${qty(l.quantity)} ${esc(l.unit)}</td><td class="r">${money(l.preTaxRate)}</td><td>${esc(l.unit)}</td><td class="r">${l.discountPercent > 0 ? percent(l.discountPercent) : ''}</td><td class="r b">${money(l.taxable)}</td></tr>`,
      )
      .join('')}
    ${extraRow(
      'CGST',
      sum((l) => l.cgst),
    )}${extraRow(
      'SGST',
      sum((l) => l.sgst),
    )}${extraRow(
      'IGST',
      sum((l) => l.igst),
    )}${extraRow('Round Off', adjustment)}
    <tr class="total"><td></td><td class="r b">Total</td><td></td><td class="r b">${qty(sum((l) => l.quantity))}</td><td></td><td></td><td></td><td class="r b">${rupees(total)}</td></tr></tbody></table>
  <div class="box"><div class="row"><span>Amount Chargeable (in words)</span><span>E. &amp; O.E</span></div><div class="b">${esc(appAmountWords(data.total))}</div></div>
  ${
    rows.length
      ? `<table class="sum"><thead><tr><th>HSN/SAC</th><th>Taxable Value</th>${igstOnly ? '<th>IGST Rate</th><th>IGST Amount</th>' : '<th>CGST Rate</th><th>CGST Amount</th><th>SGST Rate</th><th>SGST Amount</th>'}<th>Total Tax</th></tr></thead><tbody>${rows.map((r) => `<tr>${summaryCells(r, false)}</tr>`).join('')}<tr class="total">${summaryCells(grand, true)}</tr></tbody></table>
  <div class="box b">Tax Amount (in words): ${esc(appAmountWords((grand.cgst + grand.sgst + grand.igst).toFixed(2)))}</div>`
      : ''
  }
  <div class="box row end keep"><div class="grow">
    ${layout.showGstin && pan ? `<div class="b">Company's PAN: ${esc(pan)}</div>` : ''}
    ${x.notes ? `<div class="pre">Remarks: ${esc(x.notes)}</div>` : ''}
    ${x.terms ? `<div class="b">Terms and Conditions</div><div class="pre">${esc(x.terms)}</div>` : ''}
    ${data.footerNote ? `<div class="muted">${esc(data.footerNote)}</div>` : ''}
  </div>${x.signatory}</div>
  <div class="c s">This is a computer generated document</div>`;

  const css = `
    h1 { text-align: center; font-size: 13pt; margin: 0 0 6pt; }
    .head { display: flex; border: 0.6pt solid #333; }
    .who { width: 50%; border-right: 0.6pt solid #333; }
    .blk { padding: 5pt; } .blk + .blk { border-top: 0.6pt solid #333; }
    .details { width: 50%; display: flex; flex-wrap: wrap; align-content: flex-start; }
    .d { width: 50%; padding: 3pt 5pt 5pt; border-bottom: 0.6pt solid #333; }
    .d:nth-child(odd) { border-right: 0.6pt solid #333; }
    table { width: 100%; border-collapse: collapse; border: 0.6pt solid #333; border-top: 0; }
    th, td { border-left: 0.6pt solid #333; border-right: 0.6pt solid #333; padding: 4pt; vertical-align: top; }
    th { font-weight: 600; border-bottom: 0.6pt solid #333; font-size: 8pt; }
    tr.total td { border-top: 0.6pt solid #333; }
    .box { border: 0.6pt solid #333; border-top: 0; padding: 5pt; }`;
  return { css, body };
}

function photoQuotation(x: Ctx): { css: string; body: string } {
  const { data, lines } = x;
  const showTax = lines.some((l) => l.taxOnTop);
  const heading =
    data.title === 'QUOTATION' ? 'Quotation Items' : titleCase(x.title);
  const body = `<div class="row top"><div>${x.logo}</div><div class="r"><div>${fmtDate(data.date)}</div>${x.company(13)}</div></div>
  <hr/>
  <div class="row end"><div><div class="b">To.</div>${x.party}</div><div class="b">${esc(data.numberLabel)}: ${esc(data.documentNumber)}</div></div>
  <hr class="thick"/>
  <h1>${esc(heading)}</h1>
  <table><thead><tr><th>SN</th><th>Image</th><th>Name</th><th>Code</th><th>MRP</th><th>Qty</th><th>Price</th><th>Disc %</th>${showTax ? '<th>Tax</th>' : ''}<th>Final Price</th></tr></thead>
  <tbody>${lines
    .map(
      (l, i) =>
        `<tr><td class="c b">${i + 1}</td><td class="c photo">${l.imageSrc ? `<img src="${l.imageSrc}" alt=""/>` : '<span class="muted s">No image</span>'}</td><td>${x.itemText(l)}</td><td class="c">${esc(l.code || '—')}</td><td class="c">${num(l.mrp) > 0 ? money(num(l.mrp)) : '—'}</td><td class="c">${qty(l.quantity)}</td><td class="c">${money(l.gross)}</td><td class="c">${percent(l.discountPercent)}</td>${showTax ? `<td class="c">${money(l.tax)}</td>` : ''}<td class="c">${money(l.total)}</td></tr>`,
    )
    .join('')}</tbody></table>
  <div class="final">Final Price : ${rupees(num(data.total))}</div>
  ${x.notes ? `<p class="pre">${esc(x.notes)}</p>` : ''}
  ${data.footerNote ? `<p>* ${esc(data.footerNote)}</p>` : ''}
  ${x.terms ? `<h3>TERMS &amp; CONDITION :</h3><div class="pre">${esc(x.terms)}</div>` : ''}
  <h2>Thank You.</h2>
  <div class="row keep right">${x.signatory}</div>`;
  const css = `
    hr { border: 0; border-top: 0.6pt solid #333; margin: 8pt 0; }
    hr.thick { border-top-width: 1.4pt; }
    h1 { text-align: center; font-size: 16pt; margin: 4pt 0 10pt; }
    h2 { text-align: center; font-size: 12pt; } h3 { font-size: 11pt; margin: 10pt 0 2pt; }
    table { width: 100%; border-collapse: collapse; }
    th, td { border: 0.6pt solid #333; padding: 4pt; vertical-align: middle; }
    th { background: #ededed; font-weight: 700; }
    .photo { width: 52pt; height: 48pt; } .photo img { max-width: 46pt; max-height: 42pt; object-fit: contain; }
    .final { border: 0.6pt solid #333; border-top: 0; padding: 7pt; text-align: right; font-size: 12pt; font-weight: 700; }`;
  return { css, body };
}

function retailGst(x: Ctx): { css: string; body: string } {
  const { data, lines } = x;
  const total = num(data.total);
  const sum = (pick: (l: Line) => number) =>
    lines.reduce((n, l) => n + pick(l), 0);
  const rows = taxRows(lines, false);
  const taxable = sum((l) => l.taxable);
  const tax = sum((l) => l.tax);
  const adjustment = total - taxable - tax;
  const isInvoice =
    data.title === 'TAX INVOICE' || data.title === 'BILL OF SUPPLY';
  const row = (label: string, value: number, strong = false) =>
    `<div class="row t${strong ? ' strong' : ''}"><span>${label}</span><span>${rupees(value)}</span></div>`;

  const body = `<div class="b">${esc(x.title)}${isInvoice ? ' <span class="orig">ORIGINAL FOR RECIPIENT</span>' : ''}</div>
  <div class="brand">${x.logo}<div>${x.company(19, true)}</div></div>
  <div class="band"><span><b>${esc(data.numberLabel)}:</b> ${esc(data.documentNumber)}</span>${data.supplierInvoiceNumber ? `<span><b>Supplier Inv.:</b> ${esc(data.supplierInvoiceNumber)}</span>` : ''}<span><b>Date:</b> ${fmtDate(data.date)}</span></div>
  <div class="b up">${esc(data.partyHeading)}</div>${x.party}
  <table><colgroup><col/><col style="width:11%"/><col style="width:11%"/><col style="width:13%"/><col style="width:13%"/><col style="width:15%"/></colgroup>
  <thead><tr><th class="l">ITEMS</th><th class="l">HSN</th><th>QTY.</th><th>RATE</th><th>${tax > 0 ? 'TAX' : ''}</th><th>AMOUNT</th></tr></thead>
  <tbody>${lines
    .map(
      (l) =>
        `<tr><td>${x.itemText(l)}</td><td>${esc(l.hsn ?? '')}</td><td class="r">${qty(l.quantity)} ${esc(l.unit)}</td><td class="r">${money(l.preTaxRate)}</td><td class="r">${l.tax > 0 ? `${money(l.tax)}<br/>(${percent(l.taxRate)}%)` : ''}</td><td class="r">${money(l.total)}</td></tr>`,
    )
    .join('')}
  <tr class="sub"><td>SUBTOTAL</td><td></td><td class="r">${qty(sum((l) => l.quantity))}</td><td></td><td class="r">${tax > 0 ? rupees(tax) : ''}</td><td class="r">${rupees(sum((l) => l.total))}</td></tr></tbody></table>
  <div class="row top keep close">
    <div class="grow">
      ${data.qr ? `<div class="b">PAYMENT QR CODE</div><div class="qr"><img src="${data.qr.dataUrl}" width="72" height="72" alt="UPI QR"/><div>UPI ID:<br/>${esc(data.qr.upiId ?? '')}</div></div>` : ''}
      ${x.notes ? `<p class="pre">${esc(x.notes)}</p>` : ''}
      ${x.terms ? `<div class="b">TERMS AND CONDITIONS</div><div class="pre">${esc(x.terms)}</div>` : ''}
      ${data.footerNote ? `<div class="muted">${esc(data.footerNote)}</div>` : ''}
    </div>
    <div class="totals">
      ${rows.length ? row('TAXABLE AMOUNT', taxable) : ''}
      ${rows
        .map(
          (r) =>
            `${r.cgst > 0 ? row(`CGST @${percent(r.rate / 2)}%`, r.cgst) : ''}${r.sgst > 0 ? row(`SGST @${percent(r.rate / 2)}%`, r.sgst) : ''}${r.igst > 0 ? row(`IGST @${percent(r.rate)}%`, r.igst) : ''}`,
        )
        .join('')}
      ${Math.abs(adjustment) >= 0.005 ? row('Round Off', adjustment) : ''}
      <hr/>${row('TOTAL AMOUNT', total, true)}<hr/>
      ${data.paidAmount != null ? row('Received Amount', num(data.paidAmount)) : ''}
      ${data.dueAmount != null ? row('Balance', num(data.dueAmount), true) : ''}
      <div class="r words"><b>Total Amount (in words)</b><br/>${esc(appAmountWords(data.total))}</div>
    </div>
  </div>
  <div class="sigwrap keep">${x.signatory}</div>`;
  const css = `
    .orig { border: 0.6pt solid #555; color: #555; font-weight: 400; font-size: 8pt; padding: 1pt 5pt; margin-left: 8pt; }
    .brand { display: flex; gap: 16pt; margin: 14pt 0 10pt; align-items: flex-start; }
    .band { border-top: 5pt solid #333; background: #ededed; padding: 9pt; display: flex; justify-content: space-between; margin-bottom: 8pt; font-size: 9.5pt; }
    .up { text-transform: uppercase; }
    table { width: 100%; border-collapse: collapse; margin-top: 10pt; border-bottom: 1pt solid #333; }
    th { border-top: 1pt solid #333; border-bottom: 1pt solid #333; padding: 4pt; text-align: right; } th.l { text-align: left; }
    td { padding: 4pt; border-bottom: 0.6pt solid #ddd; vertical-align: top; }
    tr.sub td { border-top: 1pt solid #333; font-weight: 700; }
    .close { gap: 24pt; margin-top: 10pt; }
    .qr { display: flex; gap: 8pt; align-items: center; margin: 4pt 0 8pt; }
    .totals { width: 210pt; }
    .totals hr { border: 0; border-top: 0.6pt solid #999; }
    .t { padding: 1.5pt 0; } .t.strong { font-weight: 700; font-size: 10pt; }
    .words { margin-top: 6pt; }
    .sigwrap { margin-top: 14pt; width: 200pt; } .sigwrap .sig { text-align: left; }`;
  return { css, body };
}

const LAYOUTS = { classicTax, photoQuotation, retailGst };

export function renderBillingBaba(
  templateId: BillingBabaTemplateId,
  data: CommercialData,
  fontFaceCss: string,
): CommercialLayout {
  const L = data.layout ?? templateLayoutFrom(null);
  const c = data.company;
  const location = [c.state, c.pincode].filter(Boolean).join(' - ');
  const line = (text: string | null | undefined, cls = '') =>
    text?.trim() ? `<div class="${cls}">${esc(text.trim())}</div>` : '';
  const title =
    data.title === 'TAX INVOICE' && !data.isGst ? 'INVOICE' : data.title;

  const party = data.party
    ? [
        `<div class="b">${esc(data.party.name)}</div>`,
        line(data.party.gstin && `GSTIN: ${data.party.gstin}`),
        line(data.party.state && `State: ${data.party.state}`),
        line(data.party.phone && `Mobile: ${data.party.phone}`),
        line(data.party.email && `E-Mail: ${data.party.email}`),
      ].join('')
    : `<div class="b">${esc(data.emptyPartyLabel)}</div>`;

  const ctx: Ctx = {
    data,
    lines: data.lines.map(billLine),
    title,
    logo:
      L.showLogo && c.logoSrc
        ? `<img class="logo" src="${c.logoSrc}" alt=""/>`
        : '',
    company: (nameSize, showPan = false) => {
      const pan = panFromGstin(c.gstin);
      return `<div style="zoom:${zoomCss(L.companyZoom / L.bodyZoom)}">${
        L.showCompanyName
          ? `<div class="b" style="font-size:${nameSize}pt">${esc(c.name)}</div>`
          : ''
      }${L.showAddress ? line(c.address) + line(location) : ''}${
        L.showPhone ? line(c.phone && `Mobile: ${c.phone}`) : ''
      }${line(c.email && `E-Mail: ${c.email}`)}${
        L.showGstin ? line(c.gstin && `GSTIN: ${c.gstin}`, 'b') : ''
      }${showPan && L.showGstin ? line(pan && `PAN: ${pan}`) : ''}</div>`;
    },
    party,
    terms: L.terms,
    notes: data.notes?.trim() || null,
    signatory: `<div class="sig"><div class="b">for ${esc(c.name)}</div><div class="img">${c.signatureSrc ? `<img src="${c.signatureSrc}" alt=""/>` : ''}</div><div>Authorised Signatory</div></div>`,
    itemText: (l) =>
      `<span class="b">${esc(l.name)}</span>${lineDetailsHtml(l.details)}`,
  };

  const { css, body } = LAYOUTS[templateId](ctx);
  const html = `<!DOCTYPE html><html lang="en"><head><meta charset="utf-8" /><title>${esc(title)} ${esc(data.documentNumber)}</title><style>
    ${fontFaceCss}
    * { box-sizing: border-box; }
    html, body { margin: 0; padding: 0; background: #fff; }
    body { padding: 0 28pt; font-family: 'BB Inter', 'BB Noto Sans', Arial, sans-serif; font-size: 8.5pt; color: #000; line-height: 1.3; }
    p { margin: 4pt 0; }
    @page { size: A4 ${L.landscape ? 'landscape' : 'portrait'}; margin: 10mm 0 14mm 0; }
    thead { display: table-header-group; } tr, .keep { break-inside: avoid; }
    .b { font-weight: 700; } .c { text-align: center; } .r { text-align: right; }
    .s { font-size: 7.5pt; } .muted { color: #555; } .pre { white-space: pre-line; }
    .row { display: flex; justify-content: space-between; gap: 12pt; } .row.end { align-items: flex-end; } .row.top { align-items: flex-start; } .row.right { justify-content: flex-end; }
    .grow { flex: 1; }
    .logo { max-width: 130pt; max-height: 62pt; object-fit: contain; }
    .sig { text-align: right; } .sig .img { height: 46pt; } .sig .img img { max-height: 46pt; max-width: 120pt; }
    .wm { position: fixed; top: 38%; left: 0; width: 100%; text-align: center; transform: rotate(-26deg); font-size: 80pt; font-weight: 700; color: rgba(158,158,158,0.10); z-index: -1; }
    ${css}
  </style></head><body>
    ${data.watermark ? `<div class="wm">${data.watermark}</div>` : ''}
    <div style="zoom:${zoomCss(L.bodyZoom)}">${body}</div>
  </body></html>`;

  const footerTemplate = `<div style="width:100%;padding:0 28pt;box-sizing:border-box;font-size:7pt;font-family:Arial,sans-serif;color:#555;display:flex;justify-content:space-between"><span>Powered by Billing Baba</span><span>Page <span class="pageNumber"></span> of <span class="totalPages"></span></span></div>`;
  return { html, footerTemplate };
}
