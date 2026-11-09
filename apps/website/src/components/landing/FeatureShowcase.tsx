import * as TabsPrimitive from "@radix-ui/react-tabs";
import {
  Barcode,
  CloudOff,
  IndianRupee,
  Link2,
  Package,
  Printer,
  ReceiptText,
  Search,
  Share2,
  TrendingUp,
  Users,
} from "lucide-react";

import { Chip, MockWindow, SampleNote, inr } from "./mock-ui";

/* ------------------------------------------------------------------ POS */

const TILES = [
  { name: "Atta 5 kg", price: 265, picked: true },
  { name: "Toor Dal 1 kg", price: 168, picked: true },
  { name: "Sunflower Oil 1 L", price: 142, picked: true },
  { name: "Bath Soap 4×100 g", price: 180, picked: true },
  { name: "Basmati 5 kg", price: 540 },
  { name: "Assam Tea 500 g", price: 245 },
  { name: "Sugar 1 kg", price: 46 },
  { name: "Salt 1 kg", price: 26 },
  { name: "Poha 500 g", price: 38 },
];

const POS_LINES = [
  { name: "Whole Wheat Atta 5 kg", hsn: "1101", gst: 5, qty: 2, rate: 265 },
  { name: "Toor Dal 1 kg", hsn: "0713", gst: 5, qty: 1, rate: 168 },
  { name: "Sunflower Oil 1 L", hsn: "1512", gst: 5, qty: 2, rate: 142 },
  { name: "Bath Soap 4×100 g", hsn: "3401", gst: 18, qty: 1, rate: 180 },
];

function PosMock() {
  const total = POS_LINES.reduce((s, l) => s + l.qty * l.rate, 0);
  const slabs = [5, 18].map((rate) => {
    const gross = POS_LINES.filter((l) => l.gst === rate).reduce((s, l) => s + l.qty * l.rate, 0);
    const taxable = gross / (1 + rate / 100);
    return { rate, taxable, half: (gross - taxable) / 2 };
  });
  const upi = 1000;

  return (
    <MockWindow
      label="Billing screen with quick-pick items, a GST bill with HSN-wise tax and a split payment"
      title="Counter 1 · New bill"
      status={
        <Chip tone="due">
          <CloudOff className="size-3.5" aria-hidden="true" />
          Offline · saving on device
        </Chip>
      }
    >
      <div className="grid md:grid-cols-[1fr_1.15fr]">
        <div className="hidden border-r border-border p-4 sm:block">
          <div className="flex items-center gap-2">
            <div className="flex h-9 flex-1 items-center gap-2 rounded-md border border-input bg-background px-3 text-xs text-muted-foreground">
              <Search className="size-3.5" aria-hidden="true" />
              Search or scan
            </div>
            <span className="grid size-9 place-items-center rounded-md border border-input text-muted-foreground">
              <Barcode className="size-4" aria-hidden="true" />
            </span>
          </div>
          <p className="text-eyebrow mt-4 text-[0.65rem] text-muted-foreground">Quick pick</p>
          <ul className="mt-2 grid grid-cols-3 gap-1.5">
            {TILES.map((t) => (
              <li
                key={t.name}
                className={`rounded-md border px-2.5 py-2 ${t.picked ? "border-primary/40 bg-accent" : "border-border bg-background"}`}
              >
                <span className="block truncate text-[0.72rem] font-medium text-foreground">{t.name}</span>
                <span className="tabular text-[0.7rem] text-muted-foreground">₹{t.price}</span>
              </li>
            ))}
          </ul>
          <div className="mt-4 rounded-md border border-dashed border-border px-3 py-2.5 text-[0.72rem] text-muted-foreground">
            Customer: <span className="font-medium text-foreground">Walk-in</span> · Your GSTIN
            printed on the invoice
          </div>
        </div>

        <div className="flex flex-col">
          <div className="flex items-center justify-between border-b border-border px-4 py-3 text-xs">
            <span className="font-semibold text-foreground">INV-2042</span>
            <span className="tabular text-muted-foreground">06 Nov · 6:47 pm</span>
          </div>
          <table className="w-full text-left text-[0.75rem]">
            <thead>
              <tr className="text-eyebrow text-[0.62rem] text-muted-foreground">
                <th className="px-4 py-2 font-medium">Item</th>
                <th className="px-2 py-2 text-right font-medium">Qty</th>
                <th className="px-4 py-2 text-right font-medium">Amount</th>
              </tr>
            </thead>
            <tbody>
              {POS_LINES.map((l) => (
                <tr key={l.name} className="border-t border-border/70">
                  <td className="px-4 py-2">
                    <span className="block text-foreground">{l.name}</span>
                    <span className="tabular text-[0.68rem] text-muted-foreground">
                      HSN {l.hsn} · GST {l.gst}%
                    </span>
                  </td>
                  <td className="tabular px-2 py-2 text-right text-muted-foreground">
                    {l.qty} × {l.rate}
                  </td>
                  <td className="tabular px-4 py-2 text-right text-foreground">{inr(l.qty * l.rate)}</td>
                </tr>
              ))}
            </tbody>
          </table>

          <table className="tabular mt-auto w-full border-t border-border bg-muted/60 text-[0.68rem] text-muted-foreground">
            <thead>
              <tr>
                <th className="px-4 pt-2.5 pb-1 text-left font-medium">GST slab</th>
                <th className="px-2 pt-2.5 pb-1 text-right font-medium">Taxable</th>
                <th className="px-2 pt-2.5 pb-1 text-right font-medium">CGST</th>
                <th className="px-4 pt-2.5 pb-1 text-right font-medium">SGST</th>
              </tr>
            </thead>
            <tbody>
              {slabs.map((s) => (
                <tr key={s.rate}>
                  <td className="px-4 py-0.5">{s.rate}%</td>
                  <td className="px-2 py-0.5 text-right">{inr(s.taxable, 2)}</td>
                  <td className="px-2 py-0.5 text-right">{inr(s.half, 2)}</td>
                  <td className="px-4 py-0.5 text-right">{inr(s.half, 2)}</td>
                </tr>
              ))}
              <tr>
                <td colSpan={4} className="px-4 pt-2 pb-3">
                  <span className="flex items-baseline justify-between text-foreground">
                    <span className="font-sans text-sm font-semibold">Total</span>
                    <span className="text-lg font-medium">₹{inr(total, 2)}</span>
                  </span>
                </td>
              </tr>
            </tbody>
          </table>

          <div className="space-y-2 border-t border-border px-4 py-3 text-xs">
            <div className="flex justify-between">
              <span className="text-muted-foreground">UPI</span>
              <span className="tabular text-foreground">₹{inr(upi)}</span>
            </div>
            <div className="flex justify-between">
              <span className="text-muted-foreground">Cash</span>
              <span className="tabular text-foreground">₹{inr(total - upi)}</span>
            </div>
            <div className="flex gap-1.5 pt-1">
              <span className="flex h-9 flex-1 items-center justify-center gap-2 rounded-md bg-primary text-xs font-medium text-primary-foreground">
                <Printer className="size-3.5" aria-hidden="true" />
                Save & print
              </span>
              <span className="flex h-9 items-center gap-1.5 rounded-md border border-input px-3 text-muted-foreground">
                <Share2 className="size-3.5" aria-hidden="true" />
                Link
              </span>
            </div>
          </div>
        </div>
      </div>
    </MockWindow>
  );
}

/* ------------------------------------------------------------ Inventory */

const STOCK = [
  { name: "Whole Wheat Atta 5 kg", hsn: "1101", gst: 5, buy: 238, sell: 265, qty: 42, unit: "bag" },
  { name: "Toor Dal 1 kg", hsn: "0713", gst: 5, buy: 152, sell: 168, qty: 18, unit: "kg" },
  { name: "Sunflower Oil 1 L", hsn: "1512", gst: 5, buy: 128, sell: 142, qty: 6, unit: "btl", low: true, active: true },
  { name: "Basmati Rice 5 kg", hsn: "1006", gst: 5, buy: 450, sell: 540, qty: 23, unit: "bag" },
  { name: "Bath Soap 4×100 g", hsn: "3401", gst: 18, buy: 158, sell: 180, qty: 4, unit: "pk", low: true },
  { name: "Assam Tea 500 g", hsn: "0902", gst: 5, buy: 200, sell: 245, qty: 31, unit: "pkt" },
  { name: "Sugar 1 kg", hsn: "1701", gst: 5, buy: 41, sell: 46, qty: 0, unit: "kg", out: true },
];

const MOVES = [
  { date: "06 Nov", ref: "Sale · INV-2041", change: -3, bal: 6 },
  { date: "05 Nov", ref: "Sale · INV-2033", change: -4, bal: 9 },
  { date: "04 Nov", ref: "Return · CN-014", change: 1, bal: 13 },
  { date: "02 Nov", ref: "Purchase · PUR-118", change: 12, bal: 12 },
];

function InventoryMock() {
  const value = STOCK.reduce((s, i) => s + i.buy * i.qty, 0);
  return (
    <MockWindow
      label="Inventory table with HSN, GST, purchase and sale prices, stock levels and a stock movement panel"
      title="Items · Sharma General Store"
      status={<Chip>Stock value ₹{inr(value)}</Chip>}
    >
      <div className="grid xl:grid-cols-[minmax(0,1fr)_15rem]">
        <div className="min-w-0 xl:border-r xl:border-border">
          <div className="flex flex-wrap items-center gap-1.5 border-b border-border px-4 py-3 text-[0.7rem]">
            <span className="rounded-full bg-primary px-2.5 py-1 font-medium text-primary-foreground">
              All items
            </span>
            <span className="rounded-full border border-due/25 bg-due-soft px-2.5 py-1 font-medium text-due">
              Low stock · 2
            </span>
            <span className="rounded-full border border-border px-2.5 py-1 text-muted-foreground">
              Out of stock · 1
            </span>
          </div>
          <div className="overflow-x-auto">
            <table className="w-full min-w-[27rem] text-left text-[0.74rem]">
              <thead>
                <tr className="text-eyebrow text-[0.62rem] text-muted-foreground">
                  <th className="px-3 py-2 font-medium">Item</th>
                  <th className="px-1.5 py-2 font-medium">HSN</th>
                  <th className="px-1.5 py-2 text-right font-medium">GST</th>
                  <th className="px-1.5 py-2 text-right font-medium">Buy</th>
                  <th className="px-1.5 py-2 text-right font-medium">Sell</th>
                  <th className="px-3 py-2 text-right font-medium">Stock</th>
                </tr>
              </thead>
              <tbody>
                {STOCK.map((i) => (
                  <tr
                    key={i.name}
                    className={`border-t border-border/70 ${i.active ? "bg-accent/60" : ""}`}
                  >
                    <td className="px-3 py-2 font-medium text-foreground">{i.name}</td>
                    <td className="tabular px-1.5 py-2 text-muted-foreground">{i.hsn}</td>
                    <td className="tabular px-1.5 py-2 text-right text-muted-foreground">{i.gst}%</td>
                    <td className="tabular px-1.5 py-2 text-right text-muted-foreground">{i.buy}</td>
                    <td className="tabular px-1.5 py-2 text-right text-foreground">{i.sell}</td>
                    <td
                      className={`tabular px-3 py-2 text-right ${i.low || i.out ? "font-medium text-due" : "text-foreground"}`}
                    >
                      {i.out ? "Out" : `${i.qty} ${i.unit}`}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </div>

        <aside className="hidden border-t border-border bg-muted/40 p-4 sm:block xl:border-t-0">
          <p className="text-sm font-semibold text-foreground">Sunflower Oil 1 L</p>
          <p className="mt-0.5 text-xs text-muted-foreground">
            Below reorder level of <span className="tabular">10</span>
          </p>
          <div className="mt-3 grid grid-cols-2 gap-2 text-xs">
            <div className="rounded-md border border-border bg-card px-3 py-2">
              <span className="block text-muted-foreground">In stock</span>
              <span className="tabular text-base font-medium text-due">6 btl</span>
            </div>
            <div className="rounded-md border border-border bg-card px-3 py-2">
              <span className="block text-muted-foreground">Margin / unit</span>
              <span className="tabular text-base font-medium text-foreground">₹14</span>
            </div>
          </div>
          <p className="text-eyebrow mt-4 text-[0.62rem] text-muted-foreground">Stock movement</p>
          <ul className="mt-2 divide-y divide-border/70 text-[0.72rem]">
            {MOVES.map((m) => (
              <li key={m.ref} className="grid grid-cols-[2.9rem_1fr_auto] gap-1.5 py-2">
                <span className="tabular text-muted-foreground">{m.date}</span>
                <span className="truncate text-foreground">{m.ref}</span>
                <span className="tabular text-right">
                  <span className={m.change < 0 ? "text-due" : "text-primary"}>
                    {m.change > 0 ? `+${m.change}` : `−${Math.abs(m.change)}`}
                  </span>
                  <span className="ml-2 text-muted-foreground">{m.bal}</span>
                </span>
              </li>
            ))}
          </ul>
        </aside>
      </div>
    </MockWindow>
  );
}

/* -------------------------------------------------------------- Parties */

const PARTIES = [
  { name: "Ramesh Kirana", kind: "Customer", amt: 4250, collect: true, active: true },
  { name: "Hotel Annapurna", kind: "Customer", amt: 7940, collect: true },
  { name: "Meena Stores", kind: "Customer", amt: 2180, collect: true },
  { name: "Gupta Traders", kind: "Supplier", amt: 12600, collect: false },
  { name: "Patel Dairy", kind: "Supplier", amt: 3400, collect: false },
];

const LEDGER = [
  { date: "28 Oct", entry: "Opening balance", dr: 0, cr: 0, bal: 1200 },
  { date: "01 Nov", entry: "Invoice · INV-1987", dr: 2850, cr: 0, bal: 4050 },
  { date: "03 Nov", entry: "Payment · UPI", dr: 0, cr: 1500, bal: 2550 },
  { date: "05 Nov", entry: "Invoice · INV-2030", dr: 1700, cr: 0, bal: 4250 },
];

function PartiesMock() {
  return (
    <MockWindow
      label="Parties list with amounts to collect and pay, and a customer ledger with running balance"
      title="Parties · Customers & suppliers"
      status={<Chip tone="due">To collect ₹{inr(14370)}</Chip>}
    >
      <div className="grid md:grid-cols-[0.9fr_1.4fr]">
        <ul className="hidden divide-y divide-border/70 border-r border-border text-[0.76rem] md:block">
          {PARTIES.map((p) => (
            <li
              key={p.name}
              className={`flex items-center justify-between gap-3 px-4 py-3 ${p.active ? "bg-accent/60" : ""}`}
            >
              <span className="min-w-0">
                <span className="block truncate font-medium text-foreground">{p.name}</span>
                <span className="text-[0.68rem] text-muted-foreground">{p.kind}</span>
              </span>
              <span className="text-right">
                <span className={`tabular block font-medium ${p.collect ? "text-due" : "text-foreground"}`}>
                  ₹{inr(p.amt)}
                </span>
                <span className="text-[0.66rem] text-muted-foreground">
                  {p.collect ? "to collect" : "to pay"}
                </span>
              </span>
            </li>
          ))}
        </ul>

        <div className="flex flex-col">
          <div className="flex items-start justify-between gap-3 border-b border-border px-4 py-3">
            <div>
              <p className="text-sm font-semibold text-foreground">Ramesh Kirana</p>
              <p className="text-xs text-muted-foreground">Customer · Ward 4, Indore</p>
            </div>
            <div className="text-right">
              <p className="text-[0.68rem] text-muted-foreground">Balance due</p>
              <p className="tabular text-lg font-medium text-due">₹4,250</p>
            </div>
          </div>
          <table className="w-full text-left text-[0.74rem]">
            <thead>
              <tr className="text-eyebrow text-[0.62rem] text-muted-foreground">
                <th className="px-4 py-2 font-medium">Date</th>
                <th className="px-2 py-2 font-medium">Entry</th>
                <th className="px-2 py-2 text-right font-medium">Debit</th>
                <th className="px-2 py-2 text-right font-medium">Credit</th>
                <th className="px-4 py-2 text-right font-medium">Balance</th>
              </tr>
            </thead>
            <tbody>
              {LEDGER.map((r) => (
                <tr key={r.entry} className="border-t border-border/70">
                  <td className="tabular px-4 py-2 text-muted-foreground">{r.date}</td>
                  <td className="px-2 py-2 text-foreground">{r.entry}</td>
                  <td className="tabular px-2 py-2 text-right text-foreground">{r.dr ? inr(r.dr) : "—"}</td>
                  <td className="tabular px-2 py-2 text-right text-primary">{r.cr ? inr(r.cr) : "—"}</td>
                  <td className="tabular px-4 py-2 text-right font-medium text-foreground">{inr(r.bal)}</td>
                </tr>
              ))}
            </tbody>
          </table>
          <div className="mt-auto flex flex-wrap gap-1.5 border-t border-border px-4 py-3 text-xs font-medium">
            <span className="flex h-9 flex-1 items-center justify-center gap-1.5 rounded-md bg-primary text-primary-foreground">
              <IndianRupee className="size-3.5" aria-hidden="true" />
              Record payment
            </span>
            <span className="flex h-9 flex-1 items-center justify-center gap-1.5 rounded-md border border-input text-muted-foreground">
              <Link2 className="size-3.5" aria-hidden="true" />
              Send invoice link
            </span>
          </div>
        </div>
      </div>
    </MockWindow>
  );
}

/* -------------------------------------------------------------- Reports */

const MODES = [
  { mode: "Cash", amt: 4820, cls: "bg-chart-5" },
  { mode: "UPI", amt: 6960, cls: "bg-chart-1" },
  { mode: "Card", amt: 760, cls: "bg-chart-2" },
  { mode: "Credit", amt: 11640, cls: "bg-chart-3" },
];

const WEEK = [
  { d: "Sat", v: 18420 },
  { d: "Sun", v: 26900 },
  { d: "Mon", v: 21300 },
  { d: "Tue", v: 16750 },
  { d: "Wed", v: 19880 },
  { d: "Thu", v: 22410 },
  { d: "Fri", v: 24180, today: true },
];

const TOP = [
  { name: "Basmati Rice 5 kg", sold: 14, margin: 1260 },
  { name: "Whole Wheat Atta 5 kg", sold: 32, margin: 864 },
  { name: "Assam Tea 500 g", sold: 11, margin: 495 },
];

function ReportsMock() {
  const total = MODES.reduce((s, m) => s + m.amt, 0);
  const max = Math.max(...WEEK.map((w) => w.v));
  return (
    <MockWindow
      label="Day-end report with sales, collections, payment-mode split, weekly sales and item margins"
      title="Reports · Today, 06 Nov"
      status={<Chip tone="ok">Synced 6:58 pm</Chip>}
    >
      <dl className="grid grid-cols-2 border-b border-border text-xs sm:grid-cols-4">
        {[
          { k: "Sales", v: `₹${inr(total)}` },
          { k: "Collected", v: `₹${inr(total - 11640)}` },
          { k: "On credit", v: "₹11,640", due: true },
          { k: "Bills", v: "38" },
        ].map((s, i) => (
          <div
            key={s.k}
            className={`px-4 py-3 ${i % 2 ? "border-l border-border" : ""} ${i > 1 ? "border-t border-border sm:border-t-0" : ""} ${i === 2 ? "sm:border-l" : ""}`}
          >
            <dt className="text-muted-foreground">{s.k}</dt>
            <dd className={`tabular mt-0.5 text-lg font-medium ${s.due ? "text-due" : "text-foreground"}`}>
              {s.v}
            </dd>
          </div>
        ))}
      </dl>

      <div className="grid md:grid-cols-2">
        <div className="border-b border-border p-4 md:border-r md:border-b-0">
          <p className="text-eyebrow text-[0.62rem] text-muted-foreground">Payment modes</p>
          <div className="mt-3 flex h-2.5 overflow-hidden rounded-full" aria-hidden="true">
            {MODES.map((m) => (
              <span key={m.mode} className={m.cls} style={{ width: `${(m.amt / total) * 100}%` }} />
            ))}
          </div>
          <ul className="mt-3 grid grid-cols-2 gap-x-4 gap-y-1.5 text-[0.72rem]">
            {MODES.map((m) => (
              <li key={m.mode} className="flex items-center justify-between gap-2">
                <span className="flex items-center gap-1.5 text-muted-foreground">
                  <span className={`size-2 rounded-sm ${m.cls}`} aria-hidden="true" />
                  {m.mode}
                </span>
                <span className="tabular text-foreground">₹{inr(m.amt)}</span>
              </li>
            ))}
          </ul>

          <p className="text-eyebrow mt-5 text-[0.62rem] text-muted-foreground">Last 7 days</p>
          <div className="mt-3 flex h-24 items-end gap-2" aria-hidden="true">
            {WEEK.map((w) => (
              <div key={w.d} className="flex flex-1 flex-col items-center gap-1.5">
                <span
                  className={`w-full rounded-sm ${w.today ? "bg-primary" : "bg-chart-2/45"}`}
                  style={{ height: `${(w.v / max) * 76}px` }}
                />
                <span className={`text-[0.62rem] ${w.today ? "font-medium text-foreground" : "text-muted-foreground"}`}>
                  {w.d}
                </span>
              </div>
            ))}
          </div>
        </div>

        <div className="p-4">
          <p className="text-eyebrow text-[0.62rem] text-muted-foreground">Top margins · this week</p>
          <table className="mt-2 w-full text-left text-[0.74rem]">
            <thead>
              <tr className="text-muted-foreground">
                <th className="py-1.5 font-normal">Item</th>
                <th className="py-1.5 text-right font-normal">Sold</th>
                <th className="py-1.5 text-right font-normal">Margin</th>
              </tr>
            </thead>
            <tbody>
              {TOP.map((t) => (
                <tr key={t.name} className="border-t border-border/70">
                  <td className="py-2 text-foreground">{t.name}</td>
                  <td className="tabular py-2 text-right text-muted-foreground">{t.sold}</td>
                  <td className="tabular py-2 text-right text-foreground">₹{inr(t.margin)}</td>
                </tr>
              ))}
            </tbody>
          </table>
          <div className="mt-4 rounded-md border border-due/25 bg-due-soft px-3 py-2.5 text-[0.72rem] text-due">
            <span className="font-medium">Slow moving:</span> Poha 500 g — no sale in 21 days
          </div>
        </div>
      </div>
    </MockWindow>
  );
}

/* ------------------------------------------------------------- Showcase */

const TABS = [
  {
    id: "pos",
    icon: ReceiptText,
    title: "POS & billing",
    summary: "A counter screen built for speed, not menus.",
    points: [
      "Add items by search, barcode scan or quick-pick tiles",
      "GST invoices with GSTIN, HSN codes and slab-wise CGST/SGST or IGST",
      "Split one bill across cash, UPI, card or credit",
      "Print on thermal or A4, or share the invoice as a link",
    ],
    Mock: PosMock,
  },
  {
    id: "inventory",
    icon: Package,
    title: "Inventory",
    summary: "Know what’s on the shelf without a stock count.",
    points: [
      "Units like pcs, kg, litre and box, with MRP, buy and sell price",
      "Every sale, purchase and return moves stock on its own",
      "Low-stock and out-of-stock flags before a customer asks",
      "A movement history for each item, bill by bill",
    ],
    Mock: InventoryMock,
  },
  {
    id: "parties",
    icon: Users,
    title: "Parties & credit",
    summary: "Every customer and supplier, with a clear balance.",
    points: [
      "Customer and supplier ledgers with a running balance",
      "Previous dues shown right on the next bill",
      "Record full or part payments against open invoices",
      "Send a party their invoice link to settle up",
    ],
    Mock: PartiesMock,
  },
  {
    id: "reports",
    icon: TrendingUp,
    title: "Reports",
    summary: "The day’s numbers before you pull the shutter.",
    points: [
      "Daily sales, collections and payment-mode totals",
      "Item-wise margins from purchase and sale price",
      "Stock value and slow-moving items",
      "Who owes you, and how much, at a glance",
    ],
    Mock: ReportsMock,
  },
];

export function FeatureShowcase() {
  return (
    <TabsPrimitive.Root defaultValue="pos" className="mt-12">
      <TabsPrimitive.List
        aria-label="Product areas"
        className="scrollbar-none -mx-5 flex snap-x gap-2 overflow-x-auto px-5 sm:mx-0 sm:grid sm:grid-cols-2 sm:px-0 lg:grid-cols-4"
      >
        {TABS.map((t, i) => (
          <TabsPrimitive.Trigger
            key={t.id}
            value={t.id}
            className="group relative min-w-[15rem] snap-start cursor-pointer rounded-lg border border-border bg-card p-4 text-left transition-[border-color,box-shadow,background-color] duration-200 hover:border-primary/40 hover:shadow-lift focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring focus-visible:ring-offset-2 focus-visible:ring-offset-background data-[state=active]:border-primary data-[state=active]:bg-accent/50 data-[state=active]:shadow-lift sm:min-w-0"
          >
            <span className="flex items-center justify-between">
              <t.icon
                className="size-5 text-muted-foreground transition-colors duration-200 group-hover:text-primary group-data-[state=active]:text-primary"
                strokeWidth={1.75}
                aria-hidden="true"
              />
              <span className="tabular text-xs text-muted-foreground">0{i + 1}</span>
            </span>
            <span className="text-h3 mt-4 block text-foreground">{t.title}</span>
            <span className="mt-1 block text-sm leading-snug text-muted-foreground">{t.summary}</span>
            <span
              aria-hidden="true"
              className="absolute inset-x-4 -bottom-px h-0.5 scale-x-0 rounded-full bg-primary transition-transform duration-200 group-data-[state=active]:scale-x-100"
            />
          </TabsPrimitive.Trigger>
        ))}
      </TabsPrimitive.List>

      {TABS.map((t) => (
        <TabsPrimitive.Content
          key={t.id}
          value={t.id}
          className="mt-6 rounded-2xl border border-border bg-paper-deep p-4 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring sm:p-6 lg:p-8 data-[state=active]:animate-in data-[state=active]:fade-in-0 data-[state=active]:duration-200"
        >
          <div className="grid gap-8 lg:grid-cols-12 lg:gap-10">
            <div className="lg:col-span-4 lg:pt-2">
              <h3 className="font-display text-[1.6rem] leading-tight text-foreground [font-variation-settings:'opsz'_72]">
                {t.summary}
              </h3>
              <ul className="mt-6 divide-y divide-border border-y border-border">
                {t.points.map((pt) => (
                  <li key={pt} className="flex gap-3 py-3 text-[0.95rem] leading-relaxed text-foreground">
                    <span aria-hidden="true" className="mt-[0.75em] h-px w-3 shrink-0 bg-primary" />
                    {pt}
                  </li>
                ))}
              </ul>
              <SampleNote className="mt-4" />
            </div>
            <div className="min-w-0 lg:col-span-8">
              <t.Mock />
            </div>
          </div>
        </TabsPrimitive.Content>
      ))}
    </TabsPrimitive.Root>
  );
}
