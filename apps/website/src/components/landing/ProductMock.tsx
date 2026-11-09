import { Barcode, CloudOff, Printer, Search, Share2 } from "lucide-react";

const CATALOG = [
  { name: "Whole Wheat Atta", unit: "5 kg", mrp: 285, price: 265, stock: "42 bag" },
  { name: "Toor Dal", unit: "1 kg", mrp: 180, price: 168, stock: "18 kg" },
  { name: "Sunflower Oil", unit: "1 L", mrp: 155, price: 142, stock: "6 btl", low: true },
  { name: "Basmati Rice", unit: "5 kg", mrp: 575, price: 540, stock: "23 bag" },
  { name: "Assam Tea", unit: "500 g", mrp: 260, price: 245, stock: "31 pkt" },
  { name: "Iodised Salt", unit: "1 kg", mrp: 28, price: 26, stock: "96 pkt" },
  { name: "Bath Soap", unit: "4×100 g", mrp: 196, price: 180, stock: "4 pk", low: true },
  { name: "Poha", unit: "500 g", mrp: 42, price: 38, stock: "27 pkt" },
];

const CART = [
  { name: "Whole Wheat Atta 5 kg", qty: 2, rate: 265 },
  { name: "Toor Dal 1 kg", qty: 1, rate: 168 },
  { name: "Sunflower Oil 1 L", qty: 3, rate: 142 },
  { name: "Basmati Rice 5 kg", qty: 1, rate: 540 },
];

const inr = (n: number, digits = 0) =>
  n.toLocaleString("en-IN", { minimumFractionDigits: digits, maximumFractionDigits: digits });

export function ProductMock() {
  const total = CART.reduce((s, l) => s + l.qty * l.rate, 0);
  const taxable = total / 1.05;
  const halfTax = (total - taxable) / 2;

  return (
    <figure
      aria-label="Billing Baba point-of-sale screen showing an item list and a bill in progress"
      className="overflow-hidden rounded-xl border border-border bg-card shadow-frame"
    >
      {/* Window bar */}
      <div className="flex items-center justify-between gap-4 border-b border-border bg-paper-deep px-4 py-2.5">
        <div className="flex min-w-0 items-center gap-3">
          <span className="hidden gap-1.5 sm:flex" aria-hidden="true">
            <span className="size-2.5 rounded-full bg-border" />
            <span className="size-2.5 rounded-full bg-border" />
            <span className="size-2.5 rounded-full bg-border" />
          </span>
          <span className="truncate text-xs font-medium text-muted-foreground">
            Sharma General Store · Counter 1
          </span>
        </div>
        <span className="inline-flex shrink-0 items-center gap-1.5 whitespace-nowrap rounded-full border border-due/25 bg-due-soft px-2.5 py-1 text-[0.7rem] font-medium text-due">
          <CloudOff className="size-3.5" aria-hidden="true" />
          Offline · 3 to sync
        </span>
      </div>

      <div className="grid md:grid-cols-[1.25fr_1fr]">
        {/* Item list */}
        <div className="hidden flex-col border-r border-border md:flex">
          <div className="flex items-center gap-2 border-b border-border px-4 py-3">
            <div className="flex h-9 flex-1 items-center gap-2 rounded-md border border-input bg-background px-3 text-sm text-muted-foreground">
              <Search className="size-4" aria-hidden="true" />
              Search item or scan barcode
            </div>
            <span className="grid size-9 place-items-center rounded-md border border-input text-muted-foreground">
              <Barcode className="size-4" aria-hidden="true" />
            </span>
          </div>
          <table className="w-full text-left text-[0.8rem]">
            <thead>
              <tr className="text-eyebrow text-[0.65rem] text-muted-foreground">
                <th className="px-4 py-2 font-medium">Item</th>
                <th className="px-2 py-2 text-right font-medium">MRP</th>
                <th className="px-2 py-2 text-right font-medium">Sale</th>
                <th className="px-4 py-2 text-right font-medium">Stock</th>
              </tr>
            </thead>
            <tbody>
              {CATALOG.map((item, i) => (
                <tr
                  key={item.name}
                  className={i === 2 ? "bg-accent/60" : "border-t border-border/70"}
                >
                  <td className="px-4 py-2.5">
                    <span className="font-medium text-foreground">{item.name}</span>
                    <span className="ml-1.5 text-muted-foreground">{item.unit}</span>
                  </td>
                  <td className="tabular px-2 py-2.5 text-right text-muted-foreground line-through decoration-border">
                    {item.mrp}
                  </td>
                  <td className="tabular px-2 py-2.5 text-right text-foreground">{item.price}</td>
                  <td
                    className={`tabular px-4 py-2.5 text-right ${item.low ? "font-medium text-due" : "text-muted-foreground"}`}
                  >
                    {item.stock}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
          <dl className="mt-auto grid grid-cols-3 border-t border-border bg-muted/60 text-[0.72rem]">
            {[
              { k: "Today’s bills", v: "38" },
              { k: "Sales", v: "₹24,180" },
              { k: "To collect", v: "₹11,640", due: true },
            ].map((s, i) => (
              <div key={s.k} className={`px-4 py-3 ${i > 0 ? "border-l border-border" : ""}`}>
                <dt className="text-muted-foreground">{s.k}</dt>
                <dd className={`tabular mt-0.5 text-sm font-medium ${s.due ? "text-due" : "text-foreground"}`}>
                  {s.v}
                </dd>
              </div>
            ))}
          </dl>
        </div>

        {/* Bill */}
        <div className="flex flex-col bg-card">
          <div className="flex items-start justify-between border-b border-border px-4 py-3">
            <div>
              <p className="text-sm font-semibold text-foreground">Ramesh Kirana</p>
              <p className="text-xs text-muted-foreground">
                Previous due <span className="tabular font-medium text-due">₹4,250</span>
              </p>
            </div>
            <p className="tabular text-right text-xs text-muted-foreground">
              INV-2041
              <br />
              06 Nov, 6:42 pm
            </p>
          </div>

          <ul className="flex-1 divide-y divide-border/70 px-4 text-[0.8rem]">
            {CART.map((line) => (
              <li key={line.name} className="flex items-baseline justify-between gap-3 py-2.5">
                <span className="min-w-0">
                  <span className="block truncate text-foreground">{line.name}</span>
                  <span className="tabular text-[0.72rem] text-muted-foreground">
                    {line.qty} × {line.rate}
                  </span>
                </span>
                <span className="tabular text-foreground">{inr(line.qty * line.rate)}</span>
              </li>
            ))}
          </ul>

          <dl className="tabular space-y-1 border-t border-border bg-muted/60 px-4 py-3 text-[0.72rem] text-muted-foreground">
            <div className="flex justify-between">
              <dt>Taxable value</dt>
              <dd>{inr(taxable, 2)}</dd>
            </div>
            <div className="flex justify-between">
              <dt>CGST 2.5%</dt>
              <dd>{inr(halfTax, 2)}</dd>
            </div>
            <div className="flex justify-between">
              <dt>SGST 2.5%</dt>
              <dd>{inr(halfTax, 2)}</dd>
            </div>
            <div className="flex items-baseline justify-between pt-2 text-foreground">
              <dt className="font-sans text-sm font-semibold">Total</dt>
              <dd className="text-xl font-medium">₹{inr(total, 2)}</dd>
            </div>
          </dl>

          <div className="space-y-2 border-t border-border px-4 py-3">
            <div className="grid grid-cols-3 gap-1.5 text-center text-xs font-medium">
              <span className="rounded-md border border-input py-2 text-muted-foreground">Cash</span>
              <span className="rounded-md border border-primary bg-accent py-2 text-accent-foreground">
                UPI
              </span>
              <span className="rounded-md border border-input py-2 text-muted-foreground">Credit</span>
            </div>
            <div className="flex gap-1.5">
              <span className="flex h-10 flex-1 items-center justify-center gap-2 rounded-md bg-primary text-sm font-medium text-primary-foreground">
                <Printer className="size-4" aria-hidden="true" />
                Save & print
              </span>
              <span className="grid size-10 place-items-center rounded-md border border-input text-muted-foreground">
                <Share2 className="size-4" aria-hidden="true" />
              </span>
            </div>
          </div>
        </div>
      </div>
    </figure>
  );
}
