import {
  ArrowDownRight,
  ArrowUpRight,
  Barcode,
  Bank,
  Bell,
  CheckCircle,
  DeviceMobile,
  Desktop,
  DeviceTablet,
  DownloadSimple,
  MapPin,
  Package,
  PaperPlaneTilt,
  Warning,
  WhatsappLogo,
} from '@phosphor-icons/react';
import { cn } from '@/lib/utils';
import { AppShell, AreaChart, Card, Money, SyncPill, type ShellId } from './Shell';

/* ───────── Dashboard ───────── */

export function DashboardScreen({ offline }: { offline?: boolean }) {
  return (
    <AppShell active="dashboard" offline={offline}>
      <div className="mb-3 flex items-end justify-between">
        <div>
          <div className="text-[19px] font-bold tracking-tight">Good evening, Ramesh</div>
          <div className="text-[12px] text-[#757575]">Here is how Sharma Stores is doing today</div>
        </div>
        <span className="rounded-full bg-[#f5f1ff] px-3 py-1 text-[11px] font-semibold text-[#6338e0]">Today · 6 Nov</span>
      </div>
      <div className="grid grid-cols-4 gap-3">
        {[
          { l: 'To collect', v: '₹1,42,300', d: '14 parties', c: '#6338e0', up: false },
          { l: 'To pay', v: '₹38,900', d: '5 suppliers', c: '#ef6c00', up: false },
          { l: 'Today’s sales', v: '₹24,650', d: '+12% vs yesterday', c: '#2e7d32', up: true },
          { l: 'Profit · month', v: '₹86,400', d: '+8.4%', c: '#2e7d32', up: true },
        ].map((k) => (
          <Card key={k.l} className="!p-3.5">
            <div className="text-[11px] font-medium text-[#757575]">{k.l}</div>
            <Money className="mt-1 block text-[21px] text-[#212121]">{k.v}</Money>
            <div className="mt-1 flex items-center gap-1 text-[11px] font-semibold" style={{ color: k.c }}>
              {k.up ? <ArrowUpRight weight="bold" className="size-3" /> : <ArrowDownRight weight="bold" className="size-3" />}
              {k.d}
            </div>
          </Card>
        ))}
      </div>
      <div className="mt-3 grid grid-cols-[1.45fr_1fr] gap-3">
        <Card>
          <div className="mb-1 flex items-center justify-between">
            <div className="text-[13px] font-bold">Sales this week</div>
            <div className="flex gap-1 text-[10.5px] font-semibold">
              <span className="rounded-full bg-[#6338e0] px-2 py-0.5 text-white">Week</span>
              <span className="rounded-full bg-[#f0f1f5] px-2 py-0.5 text-[#757575]">Month</span>
            </div>
          </div>
          <AreaChart points={[18, 24, 21, 33, 29, 41, 38, 52]} w={470} h={128} id="dash" />
        </Card>
        <Card>
          <div className="mb-2 flex items-center gap-1.5 text-[13px] font-bold">
            <Bell weight="fill" className="size-4 text-[#ef6c00]" /> Smart alerts
          </div>
          {[
            ['₹50,000 from Verma Traders is due today', '#d32f2f', '#ffebee'],
            ['Aashirvaad Atta 10kg is below minimum', '#ef6c00', '#fff3e0'],
            ['Follow up: Sharma Jewellers ₹5,000', '#6338e0', '#f5f1ff'],
          ].map(([t, c, bg]) => (
            <div key={t} className="mb-1.5 flex items-start gap-2 rounded-xl px-2.5 py-2 text-[11.5px] font-medium leading-snug" style={{ background: bg, color: c }}>
              <span className="mt-1 size-1.5 shrink-0 rounded-full" style={{ background: c }} />
              {t}
            </div>
          ))}
        </Card>
      </div>
      <Card className="mt-3 !p-0">
        <div className="grid grid-cols-[1.2fr_1fr_1fr_0.8fr] px-4 py-2 text-[10.5px] font-semibold uppercase tracking-wider text-[#9e9e9e]">
          <span>Recent bills</span><span>Invoice</span><span>Amount</span><span>Status</span>
        </div>
        {[
          ['Ramesh Kirana', 'INV-2041', '₹4,250', 'Paid', true],
          ['Walk-in customer', 'INV-2040', '₹1,284', 'Paid', true],
          ['Verma Traders', 'INV-2039', '₹50,000', 'Due', false],
        ].map(([n, i, a, s, ok]) => (
          <div key={i as string} className="grid grid-cols-[1.2fr_1fr_1fr_0.8fr] items-center border-t border-[#f0f1f5] px-4 py-2 text-[12px]">
            <span className="font-semibold">{n}</span>
            <span className="bb-num text-[#757575]">{i}</span>
            <Money>{a}</Money>
            <span className={cn('w-fit rounded-full px-2 py-0.5 text-[10.5px] font-bold', ok ? 'bg-[#e8f5e9] text-[#2e7d32]' : 'bg-[#ffebee] text-[#d32f2f]')}>{s}</span>
          </div>
        ))}
      </Card>
    </AppShell>
  );
}

/* ───────── POS ───────── */

const POS_ITEMS = [
  ['Aashirvaad Atta 5kg', '₹268', '#ffe7a8'],
  ['Fortune Oil 1L', '₹152', '#ffd9c7'],
  ['Tata Salt 1kg', '₹28', '#dbe9ff'],
  ['Maggi 12-pack', '₹168', '#ffe0e0'],
  ['Parle-G 800g', '₹72', '#e6f3d6'],
  ['Surf Excel 1kg', '₹210', '#d9ecff'],
  ['Amul Butter 500g', '₹285', '#fff2bf'],
  ['Tea Dust 500g', '₹190', '#ead9ff'],
];

export function PosScreen({ offline }: { offline?: boolean }) {
  return (
    <AppShell active="sales" offline={offline} cta="Hold bill">
      <div className="grid h-full grid-cols-[1.5fr_1fr] gap-4">
        <div className="flex min-w-0 flex-col">
          <div className="mb-3 flex gap-2">
            <div className="flex h-10 flex-1 items-center gap-2 rounded-xl border border-[#e2e8f0] bg-white px-3 text-[12.5px] text-[#757575]">
              <Barcode weight="bold" className="size-4 text-[#6338e0]" /> Scan barcode or type item name
              <span className="ml-auto rounded bg-[#f0f1f5] px-1.5 py-0.5 text-[10px] font-semibold">F2</span>
            </div>
          </div>
          <div className="mb-3 flex gap-1.5 text-[11.5px] font-semibold">
            {['All', 'Grocery', 'Snacks', 'Oil & ghee', 'Home care'].map((c, i) => (
              <span key={c} className={cn('rounded-full px-3 py-1.5', i === 0 ? 'bg-[#6338e0] text-white' : 'bg-[#f0f1f5] text-[#757575]')}>{c}</span>
            ))}
          </div>
          <div className="grid grid-cols-4 gap-2.5">
            {POS_ITEMS.map(([n, p, bg], i) => (
              <div key={n} className={cn('rounded-2xl border bg-white p-2.5', i === 0 ? 'border-[#6338e0] shadow-[0_0_0_3px_#ede7ff]' : 'border-[#e8ecf1]')}>
                <div className="mb-2 grid h-[58px] place-items-center rounded-xl" style={{ background: bg }}>
                  <Package weight="duotone" className="size-7 text-[#321a8f]/70" />
                </div>
                <div className="line-clamp-2 text-[11.5px] font-semibold leading-tight">{n}</div>
                <Money className="text-[13px] text-[#6338e0]">{p}</Money>
              </div>
            ))}
          </div>
        </div>
        <Card className="flex flex-col !p-0">
          <div className="flex items-center justify-between border-b border-[#f0f1f5] px-4 py-3">
            <div>
              <div className="text-[13px] font-bold">Ramesh Kirana</div>
              <div className="text-[10.5px] font-semibold text-[#6338e0]">Regular · Tier 2 pricing</div>
            </div>
            <span className="rounded-full bg-[#f5f1ff] px-2 py-1 text-[10px] font-bold text-[#6338e0]">INV-2042</span>
          </div>
          <div className="flex-1 space-y-2.5 px-4 py-3 text-[12px]">
            {[
              ['Aashirvaad Atta 5kg', '2 × ₹255', '₹510'],
              ['Fortune Oil 1L', '1 × ₹148', '₹148'],
              ['Parle-G 800g', '3 × ₹70', '₹210'],
              ['Tata Salt 1kg', '2 × ₹26', '₹52'],
            ].map(([n, q, t]) => (
              <div key={n} className="flex items-center justify-between">
                <div><div className="font-semibold">{n}</div><div className="bb-num text-[10.5px] text-[#9e9e9e]">{q}</div></div>
                <Money>{t}</Money>
              </div>
            ))}
          </div>
          <div className="space-y-1 border-t border-dashed border-[#dfe3ea] px-4 py-3 text-[11.5px] text-[#757575]">
            <div className="flex justify-between"><span>Subtotal</span><Money>₹920</Money></div>
            <div className="flex justify-between"><span>GST (CGST + SGST)</span><Money>₹46</Money></div>
            <div className="flex items-end justify-between pt-1 text-[#212121]"><span className="text-[13px] font-bold">Total</span><Money className="text-[26px]">₹966</Money></div>
          </div>
          <div className="m-3 mt-0 flex h-11 items-center justify-center gap-2 rounded-xl bg-[#6338e0] text-[13px] font-bold text-white">
            Charge ₹966 <span className="rounded bg-white/20 px-1.5 py-0.5 text-[10px]">F10</span>
          </div>
        </Card>
      </div>
    </AppShell>
  );
}

/* ───────── Invoice ───────── */

export function InvoiceScreen() {
  return (
    <AppShell active="sales" cta="Share">
      <div className="mx-auto flex h-full w-[560px] flex-col overflow-hidden rounded-xl border border-[#e8ecf1] bg-white p-5 shadow-[0_20px_40px_-24px_rgb(50_26_143/40%)]">
        <div className="flex items-start justify-between">
          <div>
            <div className="text-[15px] font-bold">Sharma General Store</div>
            <div className="text-[10.5px] text-[#757575]">Station Road, Jaipur · GSTIN 08AAAPS1234F1Z5</div>
          </div>
          <div className="text-right">
            <div className="text-[15px] font-extrabold tracking-wide text-[#6338e0]">TAX INVOICE</div>
            <div className="bb-num text-[10.5px] text-[#757575]">INV-2041 · 06 Nov 2026</div>
          </div>
        </div>
        <div className="mt-3 rounded-lg bg-[#f8f9fb] px-3 py-2 text-[11px]">
          <span className="text-[#757575]">Billed to </span><b>Ramesh Kirana</b> · Rajasthan (08)
        </div>
        <table className="mt-3 w-full text-[11px]">
          <thead>
            <tr className="border-b border-[#e8ecf1] text-left text-[9.5px] uppercase tracking-wider text-[#9e9e9e]">
              <th className="py-1.5 font-semibold">Item</th><th className="font-semibold">HSN</th><th className="text-right font-semibold">Qty</th><th className="text-right font-semibold">Rate</th><th className="text-right font-semibold">Amount</th>
            </tr>
          </thead>
          <tbody className="bb-num">
            {[
              ['Aashirvaad Atta 5kg', '1101', '10', '₹255', '₹2,550'],
              ['Fortune Oil 1L', '1512', '6', '₹148', '₹888'],
              ['Surf Excel 1kg', '3402', '4', '₹198', '₹792'],
            ].map((r) => (
              <tr key={r[0]} className="border-b border-[#f0f1f5]">
                <td className="py-1.5 font-sans font-semibold">{r[0]}</td><td className="text-[#757575]">{r[1]}</td>
                <td className="text-right">{r[2]}</td><td className="text-right">{r[3]}</td><td className="text-right font-semibold">{r[4]}</td>
              </tr>
            ))}
          </tbody>
        </table>
        <div className="mt-3 ml-auto w-[230px] space-y-1 text-[11px]">
          <div className="flex justify-between text-[#757575]"><span>Taxable value</span><Money>₹4,230</Money></div>
          <div className="flex justify-between text-[#757575]"><span>CGST 2.5% / 9%</span><Money>₹10</Money></div>
          <div className="flex justify-between text-[#757575]"><span>SGST 2.5% / 9%</span><Money>₹10</Money></div>
          <div className="flex justify-between border-t border-[#e8ecf1] pt-1.5 text-[14px] font-bold"><span>Total</span><Money>₹4,250</Money></div>
        </div>
        <div className="relative mt-auto flex items-end justify-between pt-3 text-[10px] text-[#9e9e9e]">
          <div className="max-w-[260px] leading-snug">Goods once sold will not be taken back. Thank you for shopping with us.</div>
          <span className="bb-stamp -rotate-[10deg] text-[26px]">Paid</span>
        </div>
      </div>
    </AppShell>
  );
}

/* ───────── Parties ───────── */

export function PartiesScreen() {
  return (
    <AppShell active="parties" cta="Add party">
      <div className="grid h-full grid-cols-[0.9fr_1.4fr] gap-4">
        <Card className="!p-2">
          {[
            ['Verma Traders', '₹50,000', 'Due', true],
            ['Sharma Jewellers', '₹5,000', 'Due', true],
            ['Ramesh Kirana', '₹0', 'Settled', false],
            ['Gupta & Sons', '₹12,450', 'Due', true],
            ['Mehta Stores', '₹0', 'Settled', false],
            ['Pooja Bakery', '₹2,180', 'Due', true],
          ].map(([n, a, s, due], i) => (
            <div key={n as string} className={cn('flex items-center gap-2.5 rounded-xl px-2.5 py-2', i === 3 && 'bg-[#f5f1ff]')}>
              <span className="grid size-8 place-items-center rounded-full bg-[#ede7ff] text-[12px] font-bold text-[#6338e0]">{(n as string)[0]}</span>
              <div className="min-w-0 flex-1">
                <div className="truncate text-[12px] font-semibold">{n}</div>
                <div className="text-[10px] text-[#9e9e9e]">Customer</div>
              </div>
              <div className="text-right">
                <Money className={cn('block text-[12px]', due ? 'text-[#d32f2f]' : 'text-[#2e7d32]')}>{a}</Money>
                <div className="text-[9.5px] text-[#9e9e9e]">{s}</div>
              </div>
            </div>
          ))}
        </Card>
        <Card className="flex flex-col">
          <div className="flex items-center gap-3">
            <span className="grid size-11 place-items-center rounded-full bg-[#ede7ff] text-[16px] font-bold text-[#6338e0]">G</span>
            <div>
              <div className="text-[15px] font-bold">Gupta &amp; Sons</div>
              <div className="text-[11px] text-[#757575]">Connected since 2022 · Wholesaler · VIP</div>
            </div>
            <span className="ml-auto flex h-9 items-center gap-1.5 rounded-xl bg-[#25d366] px-3 text-[11.5px] font-bold text-white">
              <WhatsappLogo weight="fill" className="size-4" /> Send reminder
            </span>
          </div>
          <div className="mt-4 grid grid-cols-3 gap-2.5">
            {[['Outstanding', '₹12,450', '#d32f2f'], ['Credit limit', '₹50,000', '#212121'], ['Lifetime value', '₹6.8L', '#6338e0']].map(([l, v, c]) => (
              <div key={l} className="rounded-xl bg-[#f8f9fb] p-3">
                <div className="text-[10.5px] text-[#757575]">{l}</div>
                <Money className="text-[17px]" >
                  <span style={{ color: c }}>{v}</span>
                </Money>
              </div>
            ))}
          </div>
          <div className="mt-3">
            <div className="mb-1 flex justify-between text-[10.5px] font-semibold text-[#757575]"><span>Credit used</span><span>25%</span></div>
            <div className="h-2 rounded-full bg-[#eceff4]"><div className="h-2 w-1/4 rounded-full bg-gradient-to-r from-[#6338e0] to-[#8b6ae8]" /></div>
          </div>
          <div className="mt-4 space-y-1.5 text-[11.5px]">
            {[['INV-2031', '28 Oct', '+₹8,200', true], ['Payment received', '30 Oct', '−₹4,000', false], ['INV-2038', '04 Nov', '+₹8,250', true]].map(([a, b, c, up]) => (
              <div key={a as string} className="flex items-center justify-between rounded-lg border border-[#f0f1f5] px-3 py-2">
                <div><div className="font-semibold">{a}</div><div className="text-[10px] text-[#9e9e9e]">{b}</div></div>
                <Money className={up ? 'text-[#d32f2f]' : 'text-[#2e7d32]'}>{c}</Money>
              </div>
            ))}
          </div>
        </Card>
      </div>
    </AppShell>
  );
}

/* ───────── GST ───────── */

export function GstScreen() {
  const rows = [
    ['5%', '₹1,24,500', '₹6,225'],
    ['12%', '₹86,200', '₹10,344'],
    ['18%', '₹2,41,800', '₹43,524'],
    ['28%', '₹32,000', '₹8,960'],
  ];
  return (
    <AppShell active="reports" cta="Export for CA">
      <div className="mb-3 flex items-end justify-between">
        <div>
          <div className="text-[19px] font-bold tracking-tight">GST summary</div>
          <div className="text-[12px] text-[#757575]">October 2026 · Sharma General Store</div>
        </div>
        <div className="flex gap-1.5 text-[11px] font-semibold">
          {['Sales', 'Purchases', 'Net'].map((t, i) => (
            <span key={t} className={cn('rounded-full px-3 py-1.5', i === 0 ? 'bg-[#6338e0] text-white' : 'bg-[#f0f1f5] text-[#757575]')}>{t}</span>
          ))}
        </div>
      </div>
      <div className="grid grid-cols-3 gap-3">
        {[['Taxable value', '₹4,84,500', '#212121'], ['Tax collected', '₹69,053', '#6338e0'], ['Input credit', '₹31,420', '#2e7d32']].map(([l, v, c]) => (
          <Card key={l} className="!p-3.5">
            <div className="text-[11px] text-[#757575]">{l}</div>
            <Money className="text-[22px]"><span style={{ color: c }}>{v}</span></Money>
          </Card>
        ))}
      </div>
      <Card className="mt-3 !p-0">
        <div className="grid grid-cols-[0.6fr_1fr_1fr_1.4fr] px-4 py-2 text-[10.5px] font-semibold uppercase tracking-wider text-[#9e9e9e]">
          <span>Rate</span><span>Taxable</span><span>Tax</span><span>Share</span>
        </div>
        {rows.map(([r, t, x], i) => (
          <div key={r} className="grid grid-cols-[0.6fr_1fr_1fr_1.4fr] items-center border-t border-[#f0f1f5] px-4 py-2.5 text-[12px]">
            <span className="w-fit rounded-md bg-[#f5f1ff] px-2 py-0.5 font-bold text-[#6338e0]">{r}</span>
            <Money>{t}</Money><Money>{x}</Money>
            <div className="h-2 rounded-full bg-[#eceff4]"><div className="h-2 rounded-full bg-gradient-to-r from-[#6338e0] to-[#8b6ae8]" style={{ width: `${[26, 18, 50, 7][i]}%` }} /></div>
          </div>
        ))}
      </Card>
      <div className="mt-3 flex items-center gap-2 rounded-xl bg-[#e8f5e9] px-3.5 py-2.5 text-[12px] font-semibold text-[#1f7a3a]">
        <CheckCircle weight="fill" className="size-4" /> Every figure traces back to an invoice. Ready to share with your accountant.
      </div>
    </AppShell>
  );
}

/* ───────── Reports ───────── */

export function ReportsScreen() {
  const bars = [42, 58, 51, 74, 66, 88, 79, 96, 84, 110, 98, 124];
  return (
    <AppShell active="reports" cta="Export">
      <div className="grid h-full grid-cols-[1.5fr_1fr] gap-3">
        <div className="flex flex-col gap-3">
          <Card className="flex-1">
            <div className="flex items-center justify-between">
              <div className="text-[13px] font-bold">Profit &amp; loss · 2026</div>
              <div className="flex gap-3 text-[10.5px] font-semibold text-[#757575]">
                <span className="flex items-center gap-1"><i className="size-2 rounded-full bg-[#6338e0]" />Sales</span>
                <span className="flex items-center gap-1"><i className="size-2 rounded-full bg-[#ffb320]" />Expenses</span>
              </div>
            </div>
            <div className="mt-3 flex h-[170px] items-end gap-2">
              {bars.map((b, i) => (
                <div key={i} className="flex flex-1 items-end gap-[3px]">
                  <div className="w-full rounded-t-md bg-gradient-to-t from-[#6338e0] to-[#8b6ae8]" style={{ height: b * 1.3 }} />
                  <div className="w-full rounded-t-md bg-[#ffb320]" style={{ height: b * 0.62 }} />
                </div>
              ))}
            </div>
            <div className="mt-1 flex justify-between text-[9.5px] text-[#9e9e9e]">
              {['J', 'F', 'M', 'A', 'M', 'J', 'J', 'A', 'S', 'O', 'N', 'D'].map((m, i) => <span key={i} className="flex-1 text-center">{m}</span>)}
            </div>
          </Card>
          <div className="grid grid-cols-3 gap-3">
            {[['Net profit', '₹9.4L', '#2e7d32'], ['Stock value', '₹18.2L', '#6338e0'], ['Cash in hand', '₹64,300', '#212121']].map(([l, v, c]) => (
              <Card key={l} className="!p-3"><div className="text-[10.5px] text-[#757575]">{l}</div><Money className="text-[19px]"><span style={{ color: c }}>{v}</span></Money></Card>
            ))}
          </div>
        </div>
        <Card className="!p-0">
          <div className="border-b border-[#f0f1f5] px-4 py-3 text-[13px] font-bold">Day book · today</div>
          {[
            ['10:12', 'Sale · INV-2036', '+₹1,420'],
            ['11:40', 'Payment · Gupta & Sons', '+₹4,000'],
            ['12:05', 'Expense · Electricity', '−₹2,300'],
            ['13:22', 'Sale · INV-2037', '+₹860'],
            ['15:48', 'Purchase · PB-118', '−₹18,400'],
            ['17:30', 'Sale · INV-2041', '+₹4,250'],
          ].map(([t, n, a]) => (
            <div key={t} className="flex items-center gap-3 border-b border-[#f6f7fa] px-4 py-2.5 text-[11.5px]">
              <span className="bb-num w-10 text-[#9e9e9e]">{t}</span>
              <span className="flex-1 truncate font-medium">{n}</span>
              <Money className={a.startsWith('+') ? 'text-[#2e7d32]' : 'text-[#d32f2f]'}>{a}</Money>
            </div>
          ))}
        </Card>
      </div>
    </AppShell>
  );
}

/* ───────── Inventory ───────── */

export function InventoryScreen() {
  const items = [
    ['Aashirvaad Atta 10kg', '1101', '14 bags', 'Rack 2 · Shelf 1', 'low'],
    ['Fortune Oil 1L', '1512', '120 pcs', 'Rack 4 · Shelf 2', 'ok'],
    ['Maggi 12-pack', '1902', '38 boxes', 'Rack 1 · Shelf 3', 'ok'],
    ['Surf Excel 1kg', '3402', '9 pcs', 'Rack 6 · Shelf 1', 'low'],
    ['Parle-G 800g', '1905', '210 pcs', 'Rack 1 · Shelf 1', 'ok'],
  ];
  return (
    <AppShell active="items" cta="Add item">
      <div className="mb-3 flex items-center gap-2">
        <div className="text-[19px] font-bold tracking-tight">Items</div>
        <span className="rounded-full bg-[#f5f1ff] px-2.5 py-1 text-[11px] font-bold text-[#6338e0]">2,418 items</span>
        <span className="ml-auto flex h-8 items-center gap-1.5 rounded-lg border border-[#e2e8f0] bg-white px-3 text-[11.5px] font-semibold"><DownloadSimple className="size-3.5" />Import from Excel</span>
      </div>
      <Card className="!p-0">
        <div className="grid grid-cols-[1.6fr_0.5fr_0.9fr_1.2fr_0.7fr] px-4 py-2 text-[10.5px] font-semibold uppercase tracking-wider text-[#9e9e9e]">
          <span>Item</span><span>HSN</span><span>Stock</span><span>Location</span><span>Status</span>
        </div>
        {items.map(([n, h, s, l, st]) => (
          <div key={n} className="grid grid-cols-[1.6fr_0.5fr_0.9fr_1.2fr_0.7fr] items-center border-t border-[#f0f1f5] px-4 py-2.5 text-[12px]">
            <span className="flex items-center gap-2 font-semibold"><span className="grid size-7 place-items-center rounded-lg bg-[#f3f4f8]"><Package weight="duotone" className="size-4 text-[#6338e0]" /></span>{n}</span>
            <span className="bb-num text-[#757575]">{h}</span>
            <Money>{s}</Money>
            <span className="flex items-center gap-1 text-[#757575]"><MapPin weight="fill" className="size-3 text-[#9e9e9e]" />{l}</span>
            <span className={cn('w-fit rounded-full px-2 py-0.5 text-[10.5px] font-bold', st === 'low' ? 'bg-[#fff3e0] text-[#ef6c00]' : 'bg-[#e8f5e9] text-[#2e7d32]')}>{st === 'low' ? 'Low stock' : 'In stock'}</span>
          </div>
        ))}
      </Card>
      <div className="mt-3 flex items-center gap-2 rounded-xl bg-[#f5f1ff] px-3.5 py-2.5 text-[12px] font-semibold text-[#4a27c0]">
        <Warning weight="fill" className="size-4" /> Unit conversion: 1 Box = 12 pieces. Buy in boxes, sell in pieces.
      </div>
    </AppShell>
  );
}

/* ───────── Sync ───────── */

export function SyncScreen({ offline = true }: { offline?: boolean }) {
  const devices = [
    { n: 'Counter PC', k: 'Windows', I: Desktop, s: offline ? 'Offline · 3 bills waiting' : 'Synced', off: offline },
    { n: 'Ramesh’s phone', k: 'Android', I: DeviceMobile, s: 'Synced', off: false },
    { n: 'Godown tablet', k: 'iPad', I: DeviceTablet, s: 'Synced', off: false },
  ];
  return (
    <AppShell active="dashboard" offline={offline}>
      <div className="mb-3 text-[19px] font-bold tracking-tight">Devices &amp; sync</div>
      <Card className="mb-3 flex items-center gap-4 !p-5">
        <span className={cn('grid size-14 place-items-center rounded-2xl', offline ? 'bg-[#fff3e0]' : 'bg-[#e8f5e9]')}>
          {offline ? <Warning weight="fill" className="size-7 text-[#ef6c00]" /> : <CheckCircle weight="fill" className="size-7 text-[#2e7d32]" />}
        </span>
        <div>
          <div className="text-[16px] font-bold">{offline ? 'Working offline' : 'Everything is up to date'}</div>
          <div className="text-[12px] text-[#757575]">{offline ? 'Bills are saved safely on this device and will sync when you reconnect.' : 'All devices are in sync with your cloud backup.'}</div>
        </div>
      </Card>
      <div className="space-y-2.5">
        {devices.map(({ n, k, I, s, off }) => (
          <Card key={n} className="flex items-center gap-3 !p-3.5">
            <span className="grid size-10 place-items-center rounded-xl bg-[#f5f1ff]"><I weight="duotone" className="size-5 text-[#6338e0]" /></span>
            <div className="flex-1"><div className="text-[13px] font-bold">{n}</div><div className="text-[11px] text-[#757575]">{k}</div></div>
            <SyncPill offline={off} className="!text-[11px]" />
            <span className="hidden" />
            <span className="text-[11px] font-medium text-[#757575]">{s}</span>
          </Card>
        ))}
      </div>
    </AppShell>
  );
}

/* ───────── Smart pricing ───────── */

export function PricingScreen() {
  return (
    <AppShell active="items" cta="Save price">
      <div className="grid h-full grid-cols-[1fr_1fr] gap-4">
        <Card>
          <div className="text-[11px] font-semibold text-[#757575]">Item</div>
          <div className="text-[17px] font-bold">Havells 1.5mm Wire 90m</div>
          <div className="mt-3 space-y-2">
            {[
              ['Market price', '₹850', '#9e9e9e', false],
              ['Tier 1 · Walk-in', '₹800', '#212121', false],
              ['Tier 2 · Regular', '₹770', '#6338e0', true],
              ['Tier 3 · Wholesale', '₹700', '#212121', false],
            ].map(([l, v, c, hl]) => (
              <div key={l as string} className={cn('flex items-center justify-between rounded-xl border px-3.5 py-2.5 text-[12.5px]', hl ? 'border-[#6338e0] bg-[#f5f1ff]' : 'border-[#e8ecf1]')}>
                <span className="font-semibold">{l}</span>
                <Money className="text-[15px]"><span style={{ color: c as string }}>{v}</span></Money>
              </div>
            ))}
          </div>
          <div className="mt-3 rounded-xl bg-[#f8f9fb] p-3">
            <div className="mb-1 text-[10.5px] font-semibold text-[#757575]">Price history</div>
            <AreaChart points={[690, 700, 700, 720, 740, 760, 770]} w={340} h={70} id="ph" />
          </div>
        </Card>
        <div className="flex flex-col justify-center">
          <div className="rounded-[20px] border border-[#ffe0b2] bg-white p-5 shadow-[0_30px_60px_-30px_rgb(239_108_0/55%)]">
            <div className="mb-2 flex items-center gap-2 text-[14px] font-bold text-[#ef6c00]"><Warning weight="fill" className="size-5" />Price changed for this customer</div>
            <p className="text-[12.5px] leading-relaxed text-[#424242]">
              <b>Gupta &amp; Sons</b> previously paid <Money className="text-[#212121]">₹75</Money> for this item on 12 Jan. Current price is <Money className="text-[#d32f2f]">₹80</Money>.
            </p>
            <div className="mt-4 flex gap-2">
              <span className="flex h-10 flex-1 items-center justify-center rounded-xl bg-[#6338e0] text-[12.5px] font-bold text-white">Match previous price</span>
              <span className="flex h-10 flex-1 items-center justify-center rounded-xl border border-[#e2e8f0] text-[12.5px] font-bold">Proceed anyway</span>
            </div>
          </div>
        </div>
      </div>
    </AppShell>
  );
}

/* ───────── Team ───────── */

export function TeamScreen() {
  return (
    <AppShell active="dashboard" cta="Invite">
      <div className="grid h-full grid-cols-[1.3fr_1fr] gap-4">
        <Card>
          <div className="mb-3 text-[14px] font-bold">Today’s to-do</div>
          {[
            ['Follow up with Sharma for ₹5,000', 'High', true],
            ['Dispatch evening deliveries', 'Medium', false],
            ['Reorder Aashirvaad Atta', 'Medium', false],
            ['Collect cheque from Verma Traders', 'High', false],
          ].map(([t, p, done]) => (
            <div key={t as string} className="mb-2 flex items-center gap-3 rounded-xl border border-[#f0f1f5] px-3 py-2.5 text-[12px]">
              <CheckCircle weight={done ? 'fill' : 'regular'} className={cn('size-5', done ? 'text-[#2e7d32]' : 'text-[#c9ced8]')} />
              <span className={cn('flex-1 font-medium', done && 'text-[#9e9e9e] line-through')}>{t}</span>
              <span className={cn('rounded-full px-2 py-0.5 text-[10px] font-bold', p === 'High' ? 'bg-[#ffebee] text-[#d32f2f]' : 'bg-[#fff3e0] text-[#ef6c00]')}>{p}</span>
            </div>
          ))}
        </Card>
        <Card>
          <div className="mb-3 text-[14px] font-bold">Team</div>
          {[['Ramesh Sharma', 'Owner'], ['Anita Verma', 'Cashier'], ['Kunal Gupta', 'Stock manager']].map(([n, r]) => (
            <div key={n} className="mb-2 flex items-center gap-2.5 text-[12px]">
              <span className="grid size-8 place-items-center rounded-full bg-[#ede7ff] text-[12px] font-bold text-[#6338e0]">{n[0]}</span>
              <div className="flex-1"><div className="font-semibold">{n}</div><div className="text-[10.5px] text-[#9e9e9e]">{r}</div></div>
            </div>
          ))}
          <div className="mt-3 flex h-10 items-center justify-center gap-2 rounded-xl border border-dashed border-[#c9b8ff] bg-[#f5f1ff] text-[12px] font-bold text-[#6338e0]">
            <PaperPlaneTilt weight="fill" className="size-4" /> Send invite link
          </div>
        </Card>
      </div>
    </AppShell>
  );
}

/* ───────── Bank ───────── */

export function BankScreen() {
  return (
    <AppShell active="bank" cta="Add account">
      <div className="grid grid-cols-3 gap-3">
        {[['HDFC Current', '₹3,42,180', '#6338e0'], ['SBI Savings', '₹1,18,900', '#2f7cf6'], ['Cash in hand', '₹64,300', '#1f8a4c']].map(([n, v, c]) => (
          <div key={n} className="rounded-[18px] p-4 text-white" style={{ background: `linear-gradient(150deg, ${c}, #1b1240)` }}>
            <Bank weight="duotone" className="size-6 opacity-80" />
            <div className="mt-3 text-[11px] opacity-70">{n}</div>
            <Money className="text-[22px]">{v}</Money>
          </div>
        ))}
      </div>
      <Card className="mt-3 !p-0">
        <div className="px-4 py-3 text-[13px] font-bold">Recent statement</div>
        {[
          ['06 Nov', 'UPI · Ramesh Kirana', '+₹4,250'],
          ['05 Nov', 'Rent · Station Road', '−₹22,000'],
          ['05 Nov', 'NEFT · Gupta & Sons', '+₹8,250'],
          ['04 Nov', 'Electricity bill', '−₹2,300'],
          ['03 Nov', 'Loan EMI', '−₹9,800'],
        ].map(([d, n, a]) => (
          <div key={n} className="flex items-center gap-3 border-t border-[#f0f1f5] px-4 py-2.5 text-[12px]">
            <span className="bb-num w-14 text-[#9e9e9e]">{d}</span><span className="flex-1 font-medium">{n}</span>
            <Money className={a.startsWith('+') ? 'text-[#2e7d32]' : 'text-[#d32f2f]'}>{a}</Money>
          </div>
        ))}
      </Card>
    </AppShell>
  );
}

/* ───────── Mobile screens (mirror the Flutter app, see MobileScreens.tsx) ───────── */

export { MobileDashboard, MobileInvoice, MobileParties, MobilePos } from './MobileScreens';

export { SyncPill };
export type { ShellId };
