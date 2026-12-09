/**
 * Desktop Home screen that mirrors the real Flutter desktop app (apps/client):
 * dark sidebar with coloured module icons, "Add Sale / Add Purchase" actions,
 * Dashboard tabs, To Receive / To Pay, Total Sale chart, To-Do tasks and the
 * right-hand widget column. 1000×620 canvas, scaled by <Scaled>.
 */
import {
  ArrowDownLeft,
  ArrowUpRight,
  Bell,
  ChartColumn,
  ChevronDown,
  ChevronRight,
  CircleCheck,
  CloudCheck,
  Gift,
  HardDrive,
  House,
  Package,
  Phone,
  Plus,
  RefreshCw,
  Search,
  Settings,
  ShoppingCart,
  Store,
  Users,
  Wrench,
  Receipt,
  Crown,
} from 'lucide-react';
import { cn } from '@/lib/utils';
import { AreaChart } from './Shell';

const FONT = "'Inter', system-ui, -apple-system, sans-serif";

const NAV = [
  { label: 'Home', Icon: House, c: '#ffffff', active: true },
  { label: 'Parties', Icon: Users, c: '#4ade80' },
  { label: 'Items', Icon: Package, c: '#a78bfa' },
  { label: 'Sale', Icon: Receipt, c: '#f87171', caret: true },
  { label: 'POS', Icon: Store, c: '#fb923c' },
  { label: 'Purchase & Expense', Icon: ShoppingCart, c: '#34d399', caret: true },
  { label: 'Reports', Icon: ChartColumn, c: '#60a5fa' },
  { label: 'Sync & Share', Icon: RefreshCw, c: '#818cf8', caret: true },
  { label: 'Utilities', Icon: Wrench, c: '#fbbf24', caret: true },
  { label: 'Settings', Icon: Settings, c: '#a5b4fc' },
  { label: 'Drive', Icon: HardDrive, c: '#cbd5e1' },
  { label: 'Plans & Pricing', Icon: Crown, c: '#f9a8d4' },
  { label: 'Refer & Earn', Icon: Gift, c: '#fb7185' },
];

const card = 'rounded-[10px] border border-[#e8ecf1] bg-white';

export function HeroDashboardScreen() {
  return (
    <div
      className="flex h-[620px] w-[1000px] flex-col overflow-hidden bg-[#f4f5f9] text-left text-[#212121]"
      style={{ fontFamily: FONT }}
    >
      {/* Menu bar */}
      <div className="flex h-[26px] shrink-0 items-center gap-4 border-b border-[#eceef3] bg-white px-3 text-[10.5px] text-[#424242]">
        {['Billing Baba', 'Help', 'Versions', 'Edit', 'Reload'].map((m) => (
          <span key={m}>{m}</span>
        ))}
        <span className="mx-auto flex items-center gap-1.5 text-[#757575]">
          Contact support <Phone className="size-2.5 text-[#6338e0]" />
          <span className="font-medium text-[#6338e0]">Get instant support</span>
        </span>
        <span className="flex items-center gap-1 text-[#2e7d32]">
          <CloudCheck className="size-3" /> Synced
        </span>
      </div>

      <div className="flex min-h-0 flex-1">
        {/* Sidebar */}
        <aside className="flex w-[176px] shrink-0 flex-col bg-[#1c1a33] px-2 pb-2 pt-2.5 text-white">
          <div className="mb-2 flex h-7 items-center gap-1.5 rounded-lg bg-white/[0.07] px-2 text-[10px] text-white/60">
            <Search className="size-3" />
            Open Purchase
            <span className="ml-auto rounded bg-white/10 px-1 text-[8.5px] font-semibold text-white/70">Ctrl+F</span>
          </div>
          <nav className="flex flex-col gap-[1px]">
            {NAV.map(({ label, Icon, c, active, caret }) => (
              <div
                key={label}
                className={cn(
                  'flex h-[28px] items-center gap-2 whitespace-nowrap rounded-lg px-2 text-[11px] font-medium',
                  active ? 'bg-[#6338e0] text-white shadow-[0_6px_14px_-6px_#6338e0]' : 'text-white/85',
                )}
              >
                <Icon className="size-[14px]" style={{ color: c }} strokeWidth={2.2} />
                {label}
                {caret && <ChevronDown className="ml-auto size-3 text-white/50" />}
              </div>
            ))}
          </nav>
          <div className="mt-auto flex items-center gap-2 border-t border-white/10 px-1 pt-2">
            <span className="grid size-6 place-items-center overflow-hidden rounded-full bg-white">
              <img src="/brand/logo.png" alt="" className="size-full object-contain" />
            </span>
            <span className="leading-tight">
              <span className="block text-[10.5px] font-semibold">Sharma Stores</span>
              <span className="block text-[8.5px] text-white/50">Current company</span>
            </span>
            <ChevronDown className="ml-auto size-3 text-white/50" />
          </div>
        </aside>

        {/* Main */}
        <div className="flex min-w-0 flex-1 flex-col">
          <header className="flex h-[44px] shrink-0 items-center gap-2 border-b border-[#eceef3] bg-white px-3.5">
            <Search className="size-3.5 text-[#9e9e9e]" />
            <span className="text-[11px] text-[#9e9e9e]">Search anything</span>
            <span className="ml-auto flex h-7 items-center gap-1 rounded-lg bg-[#e53935] px-3 text-[11px] font-semibold text-white">
              <Plus className="size-3" strokeWidth={3} /> Add Sale
            </span>
            <span className="flex h-7 items-center gap-1 rounded-lg bg-[#6338e0] px-3 text-[11px] font-semibold text-white">
              <Plus className="size-3" strokeWidth={3} /> Add Purchase
            </span>
            <span className="grid size-7 place-items-center rounded-lg border border-[#e2e8f0] text-[#6338e0]">
              <Plus className="size-3.5" strokeWidth={2.5} />
            </span>
          </header>
          <div className="flex h-[32px] shrink-0 items-end border-b border-[#eceef3] bg-white px-3.5 text-[11px] text-[#757575]">
            {['Dashboard', 'Search Product Online', 'My Online Store', 'Messages'].map((t, i) => (
              <span
                key={t}
                className={cn(
                  'flex-1 pb-2 text-center',
                  i === 0 && 'border-b-2 border-[#e53935] font-semibold text-[#212121]',
                )}
              >
                {t}
              </span>
            ))}
            <span className="relative pb-2 pl-3">
              <Bell className="size-3.5 text-[#424242]" />
              <span className="absolute -right-1 -top-1 grid size-3 place-items-center rounded-full bg-[#6338e0] text-[7px] font-bold text-white">2</span>
            </span>
          </div>

          <div className="grid min-h-0 flex-1 grid-cols-[1fr_1fr_196px] grid-rows-[auto_1fr_auto] gap-2 p-2.5">
            {/* To receive / to pay */}
            {[
              { l: 'To Receive', v: '₹1,42,300', d: 'From 14 parties', Icon: ArrowDownLeft, fg: '#2e7d32', bg: '#e8f5e9' },
              { l: 'To Pay', v: '₹38,900', d: 'From 5 parties', Icon: ArrowUpRight, fg: '#d32f2f', bg: '#ffebee' },
            ].map(({ l, v, d, Icon, fg, bg }) => (
              <div key={l} className={cn(card, 'relative px-3.5 py-2.5')}>
                <div className="text-[10.5px] text-[#757575]">{l}</div>
                <div className="mt-0.5 text-[20px] font-bold tracking-tight">{v}</div>
                <div className="text-[10px] text-[#757575]">{d}</div>
                <span className="absolute right-3 top-3 grid size-7 place-items-center rounded-full" style={{ background: bg, color: fg }}>
                  <Icon className="size-3.5" strokeWidth={2.5} />
                </span>
              </div>
            ))}

            {/* Right widget column */}
            <div className="row-span-3 flex flex-col gap-2">
              <div className={cn(card, 'px-3 py-2.5')}>
                <div className="mb-1.5 flex items-center justify-between text-[11px] font-semibold">
                  Low Stock Items <span className="text-[9.5px] font-medium text-[#6338e0]">See more</span>
                </div>
                {[
                  ['Aashirvaad Atta 10kg', '2'],
                  ['Fortune Oil 1L', '4'],
                  ['Surf Excel 1kg', '3'],
                ].map(([n, q]) => (
                  <div key={n} className="flex items-center justify-between border-t border-[#f0f1f5] py-1.5 text-[10.5px]">
                    {n}
                    <span className="font-semibold text-[#d32f2f]">{q} left</span>
                  </div>
                ))}
              </div>
              {[
                ['Purchases', 'This month', '₹64,210'],
                ['Expenses', 'This month', '₹12,480'],
                ['Total Bank Balance', 'As of now', '₹2,18,940'],
              ].map(([t, s, v]) => (
                <div key={t} className={cn(card, 'px-3 py-2')}>
                  <div className="text-[11px] font-semibold">{t}</div>
                  <div className="text-[9.5px] text-[#757575]">{s}</div>
                  <div className="mt-0.5 text-[15px] font-bold tracking-tight">{v}</div>
                </div>
              ))}
              <div className="mt-auto flex items-center justify-center gap-1 rounded-[10px] border border-dashed border-[#d8cbff] py-1.5 text-[10px] font-medium text-[#6338e0]">
                <Plus className="size-3" /> Add widget
              </div>
            </div>

            {/* Total sale */}
            <div className={cn(card, 'flex min-h-0 flex-col px-3.5 py-2.5')}>
              <div className="flex items-center justify-between">
                <span className="text-[12px] font-semibold">Total Sale</span>
                <span className="flex items-center gap-1 rounded-full bg-[#f4f5f9] px-2 py-0.5 text-[9.5px] text-[#616161]">
                  This Month <ChevronDown className="size-2.5" />
                </span>
              </div>
              <div className="mt-0.5 flex items-baseline gap-2">
                <span className="text-[19px] font-bold tracking-tight">₹4,86,250</span>
                <span className="text-[9.5px] font-semibold text-[#2e7d32]">↑ 18% vs Nov</span>
              </div>
              <div className="mt-auto">
                <AreaChart points={[12, 18, 15, 24, 21, 30, 27, 36, 33, 44, 40, 52]} w={300} h={150} id="hero-sale" />
                <div className="mt-1 flex justify-between text-[8.5px] text-[#9e9e9e]">
                  {['1 Dec', '5 Dec', '9 Dec', '13 Dec', '17 Dec', '21 Dec', '25 Dec'].map((d) => (
                    <span key={d}>{d}</span>
                  ))}
                </div>
              </div>
            </div>

            {/* To-do */}
            <div className={cn(card, 'flex min-h-0 flex-col px-3.5 py-2.5')}>
              <div className="text-[12px] font-semibold">To-Do Tasks</div>
              <div className="text-[9.5px] text-[#757575]">
                3 pending <span className="font-semibold text-[#d32f2f]">· 1 overdue</span>
              </div>
              <div className="mt-1.5 flex gap-1 text-[9px]">
                {['All', 'Today', 'Overdue', 'Pending', 'Done'].map((t, i) => (
                  <span key={t} className={cn('rounded-full px-2 py-0.5', i === 0 ? 'bg-[#ede7ff] font-semibold text-[#6338e0]' : 'bg-[#f4f5f9] text-[#616161]')}>
                    {t}
                  </span>
                ))}
              </div>
              <div className="mt-2 flex flex-col gap-1.5">
                {[
                  ['Collect ₹50,000 from Verma Traders', 'Overdue', true, false],
                  ['Reorder Aashirvaad Atta', 'Today', false, false],
                  ['File GSTR-1 for November', '11 Dec', false, false],
                  ['Send rate list to Ramesh Kirana', 'Done', false, true],
                ].map(([t, d, late, done]) => (
                  <div key={t as string} className="flex items-center gap-2 rounded-lg bg-[#f8f9fb] px-2 py-1.5">
                    {done ? (
                      <CircleCheck className="size-3.5 shrink-0 text-[#2e7d32]" />
                    ) : (
                      <span className={cn('size-3 shrink-0 rounded-[3px] border-[1.5px]', late ? 'border-[#d32f2f]' : 'border-[#bdbdbd]')} />
                    )}
                    <span className={cn('truncate text-[10px] font-medium', done && 'text-[#9e9e9e] line-through')}>{t}</span>
                    <span className={cn('ml-auto shrink-0 text-[9px] font-semibold', late ? 'text-[#d32f2f]' : 'text-[#9e9e9e]')}>{d}</span>
                  </div>
                ))}
              </div>
            </div>

            {/* Most used reports */}
            <div className={cn(card, 'col-span-2 px-3.5 py-2')}>
              <div className="mb-1.5 flex items-center justify-between text-[10.5px] text-[#757575]">
                Most Used Reports <span className="font-medium text-[#6338e0]">View all</span>
              </div>
              <div className="grid grid-cols-4 gap-1.5">
                {['Sale Report', 'All Transactions', 'Daybook', 'Party Statement'].map((r) => (
                  <span key={r} className="flex items-center justify-between rounded-lg border border-[#e8ecf1] px-2 py-1.5 text-[10px] font-semibold">
                    {r}
                    <ChevronRight className="size-3 text-[#6338e0]" />
                  </span>
                ))}
              </div>
            </div>
          </div>
        </div>
      </div>
    </div>
  );
}
