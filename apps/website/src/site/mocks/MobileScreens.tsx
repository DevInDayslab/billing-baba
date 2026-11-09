/**
 * Phone mock-ups that mirror the real Flutter mobile app (apps/client):
 *  - shell: bottom nav Home · Items · [raised POS] · Parties · Reports (mobile_bottom_navigation.dart)
 *  - Home: app header, search + scan, Business Overview / Transaction Details / Todo tabs
 *  - Parties: app bar, search toolbar, Filter/Sort chips, party cards
 *  - POS ("New sale"): search, category rail, item grid, hold/clear/add + cart bar
 *
 * Tokens come from lib/core/theme (AppColors, AppRadius, AppShadows). 390×800 canvas.
 */
import {
  ArrowLeft,
  ArrowUpDown,
  Banknote,
  Bell,
  Box,
  ChartColumn,
  ChevronDown,
  ChevronRight,
  House,
  Landmark,
  ListChecks,
  ListFilter,
  Minus,
  Package,
  PhoneIncoming,
  PhoneOutgoing,
  Plus,
  Receipt,
  RefreshCw,
  ScanBarcode,
  Search,
  Settings,
  ShoppingBag,
  ShoppingCart,
  User,
  UserPlus,
  Users,
  Wallet,
} from 'lucide-react';
import { CashRegister } from '@phosphor-icons/react';
import type { ReactNode } from 'react';
import { cn } from '@/lib/utils';
import { AreaChart } from './Shell';

const C = {
  primary: '#6338e0',
  bg: '#f8f9fb',
  surface: '#ffffff',
  text: '#212121',
  text2: '#757575',
  divider: '#e8ecf1',
  chipBorder: '#e2e8f0',
  chip: '#f0f1f5',
  tint: '#f5f1ff',
  navInactive: '#9e9e9e',
  success: '#2e7d32',
  successSoft: '#e8f5e9',
  danger: '#d32f2f',
  dangerSoft: '#ffebee',
};

const FONT = "'Inter', system-ui, -apple-system, sans-serif";
const card = 'border border-[#e2e8f0] bg-white shadow-[0_2px_10px_rgb(0_0_0/3.5%)]';

/* ───────── Frame pieces ───────── */

function Screen({ children }: { children: ReactNode }) {
  return (
    <div
      className="relative h-[800px] w-[390px] overflow-hidden text-left text-[#212121]"
      style={{ fontFamily: FONT, background: C.bg }}
    >
      {children}
    </div>
  );
}

function StatusBar({ dark }: { dark?: boolean }) {
  return (
    <div className={cn('flex h-11 shrink-0 items-end justify-between px-7 pb-1.5', dark ? 'bg-transparent' : 'bg-white')}>
      <span className="text-[15px] font-semibold tracking-tight">9:41</span>
      <span className="flex items-center gap-1.5">
        <span className="flex items-end gap-[2px]">
          {[4, 6, 8, 10].map((h) => (
            <i key={h} className="w-[3px] rounded-sm bg-[#212121]" style={{ height: h }} />
          ))}
        </span>
        <span className="relative h-[11px] w-[22px] rounded-[4px] border border-[#212121]/60 p-[1.5px]">
          <i className="block h-full w-[80%] rounded-[2px] bg-[#212121]" />
        </span>
      </span>
    </div>
  );
}

const TABS = [
  { id: 'home', label: 'Home', Icon: House },
  { id: 'items', label: 'Items', Icon: Package },
  { id: 'parties', label: 'Parties', Icon: Users },
  { id: 'reports', label: 'Reports', Icon: ChartColumn },
] as const;

type TabId = (typeof TABS)[number]['id'];

/** Home | Items | [POS] | Parties | Reports with a raised centre action. */
function BottomNav({ active }: { active: TabId }) {
  const side = (id: TabId) => {
    const t = TABS.find((x) => x.id === id)!;
    const on = active === id;
    return (
      <div key={id} className="flex flex-1 flex-col items-center justify-center pt-[6px]" style={{ color: on ? C.primary : C.navInactive }}>
        <t.Icon size={22} strokeWidth={2} />
        <span className="mt-[2px] text-[10px] font-semibold leading-none">{t.label}</span>
        <i className="mt-[3px] block h-[2px] rounded-sm" style={{ width: on ? 18 : 0, background: on ? C.primary : 'transparent' }} />
      </div>
    );
  };
  return (
    <div className="absolute inset-x-0 bottom-0 z-20">
      <div className="relative border-t border-[#e8ecf1] bg-white shadow-[0_-1px_8px_rgb(0_0_0/4%)]" style={{ height: 58 + 24 }}>
        <div className="flex" style={{ height: 58 }}>
          {side('home')}
          {side('items')}
          <div className="flex-1" />
          {side('parties')}
          {side('reports')}
        </div>
        <div className="absolute left-1/2 -translate-x-1/2" style={{ top: -12 }}>
          <div className="flex flex-col items-center">
            <span
              className="grid size-[52px] place-items-center rounded-full text-white"
              style={{ background: C.primary, boxShadow: '0 3px 10px rgb(99 56 224 / 28%)' }}
            >
              <CashRegister weight="fill" className="size-[24px]" />
            </span>
            <span className="mt-[2px] text-[9px] font-semibold" style={{ color: C.text }}>
              POS
            </span>
          </div>
        </div>
        <i className="absolute bottom-2 left-1/2 h-[5px] w-[134px] -translate-x-1/2 rounded-full bg-[#212121]" />
      </div>
    </div>
  );
}

function Avatar({ letter, size = 44, tone = 0 }: { letter: string; size?: number; tone?: number }) {
  const tones = [
    ['#8b6ae8', '#6338e0'],
    ['#ffb74d', '#ef6c00'],
    ['#66bb6a', '#2e7d32'],
    ['#ef9a9a', '#d32f2f'],
    ['#64b5f6', '#1565c0'],
    ['#f48fb1', '#c2185b'],
  ][tone % 6];
  return (
    <span
      className="grid shrink-0 place-items-center rounded-full font-bold text-white"
      style={{ width: size, height: size, fontSize: size * 0.4, background: `linear-gradient(145deg, ${tones[0]}, ${tones[1]})` }}
    >
      {letter}
    </span>
  );
}

/* ───────── Home ───────── */

function QuickAction({ label, color, bg, Icon }: { label: string; color: string; bg: string; Icon: typeof House }) {
  return (
    <div className="flex flex-1 flex-col items-center">
      <span className="grid size-[52px] place-items-center rounded-[18px]" style={{ background: bg }}>
        <Icon size={22} color={color} strokeWidth={2} />
      </span>
      <span className="mt-[6px] text-center text-[10px] leading-[1.2] font-medium">{label}</span>
    </div>
  );
}

function MoneyCard({ title, amount, parties, pct, color, soft }: { title: string; amount: string; parties: string; pct: number; color: string; soft: string }) {
  return (
    <div className="flex-1 rounded-[20px] p-[14px]" style={{ background: soft, border: `1px solid ${color}2e` }}>
      <div className="flex items-center gap-2">
        <span className="grid size-11 place-items-center rounded-xl bg-white/70">
          <User size={24} color={color} />
        </span>
        <span className="text-[12px] font-semibold" style={{ color: C.text2 }}>
          {title}
        </span>
      </div>
      <div className="mt-[10px] text-[19px] font-extrabold tracking-[-0.3px]">{amount}</div>
      <div className="mt-[2px] text-[11px]" style={{ color: C.text2 }}>
        {parties}
      </div>
      <div className="mt-2 flex items-center gap-1">
        <span className="h-1 flex-1 overflow-hidden rounded-[3px] bg-white/65">
          <i className="block h-full rounded-[3px]" style={{ width: `${pct}%`, background: color }} />
        </span>
        <span className="text-[10px] font-semibold" style={{ color: C.text2 }}>
          {pct}%
        </span>
      </div>
    </div>
  );
}

function AssetCard({ title, amount, trend, color, soft, Icon }: { title: string; amount: string; trend: string; color: string; soft: string; Icon: typeof Box }) {
  return (
    <div className="w-[150px] shrink-0 rounded-[20px] p-3" style={{ background: soft }}>
      <span className="grid size-9 place-items-center rounded-xl bg-white/75">
        <Icon size={20} color={color} />
      </span>
      <div className="mt-2 text-[11px] font-semibold" style={{ color: C.text2 }}>
        {title}
      </div>
      <div className="text-[16px] font-extrabold tracking-[-0.3px]">{amount}</div>
      <div className="mt-0.5 text-[10px] font-semibold" style={{ color }}>
        {trend}
      </div>
    </div>
  );
}

export function MobileDashboard() {
  return (
    <Screen>
      <StatusBar />
      {/* MobileAppHeader */}
      <div className="flex items-center bg-white pb-1 pl-4 pr-2 pt-1">
        <Avatar letter="R" size={44} />
        <div className="ml-2 min-w-0 flex-1">
          <div className="text-[12px] leading-[1.2]" style={{ color: C.text2 }}>
            Welcome, Ramesh 👋
          </div>
          <div className="flex items-center">
            <span className="truncate text-[15px] font-bold leading-[1.2]">Sharma Stores</span>
            <ChevronDown size={20} />
          </div>
        </div>
        <span className="grid h-9 w-8 place-items-center">
          <RefreshCw size={22} />
        </span>
        <span className="relative grid h-9 w-8 place-items-center">
          <Bell size={22} />
          <i className="absolute right-[3px] top-[4px] grid size-[15px] place-items-center rounded-full bg-[#d32f2f] text-[9px] font-bold not-italic text-white">2</i>
        </span>
        <span className="grid h-9 w-8 place-items-center">
          <Settings size={22} />
        </span>
      </div>

      {/* Search + scan */}
      <div className="flex items-center gap-2 px-4 pb-1 pt-2">
        <div className={cn('flex h-[46px] flex-1 items-center gap-2 rounded-[18px] px-3', card)}>
          <Search size={24} color={C.primary} />
          <span className="text-[12.5px]" style={{ color: 'rgb(117 117 117 / 55%)' }}>
            Search party
          </span>
        </div>
        <span className="grid size-[46px] place-items-center rounded-[18px] text-white" style={{ background: C.primary }}>
          <ScanBarcode size={22} />
        </span>
      </div>

      {/* MobileHomeTabBar */}
      <div className="px-4 pb-2 pt-1">
        <div className={cn('relative grid grid-cols-3 overflow-hidden rounded-[20px]', card)}>
          {[
            { Icon: ChartColumn, label: ['Business', 'Overview'], on: true },
            { Icon: Receipt, label: ['Transaction', 'Details'], on: false },
            { Icon: ListChecks, label: ['Todo'], on: false },
          ].map((s, i) => (
            <div
              key={i}
              className={cn('relative flex flex-col items-center px-1 pb-[14px] pt-[10px]', i > 0 && 'border-l border-[#e8ecf1]')}
              style={{ background: s.on ? C.tint : undefined, color: s.on ? C.primary : C.text2 }}
            >
              <s.Icon size={20} />
              <span className="mt-[5px] text-center text-[10.5px] font-semibold leading-[1.15]">
                {s.label.map((l) => (
                  <span key={l} className="block">
                    {l}
                  </span>
                ))}
              </span>
              {s.on && <i className="absolute bottom-[6px] h-[2.5px] w-12 rounded-sm" style={{ background: C.primary }} />}
            </div>
          ))}
        </div>
      </div>

      {/* Overview content */}
      <div className="absolute inset-x-0 overflow-hidden" style={{ top: 252, bottom: 0 }}>
        {/* Quick actions */}
        <div className="px-4 pt-3">
          <div className="flex items-center">
            <span className="flex-1 text-[15px] font-bold">Quick Actions</span>
            <span className="text-[12px] font-semibold" style={{ color: C.primary }}>
              More
            </span>
          </div>
          <div className="mt-3 flex gap-1">
            <QuickAction label="New Sale" color="#43a047" bg="#e8f5e9" Icon={ShoppingCart} />
            <QuickAction label="New Purchase" color="#1e88e5" bg="#e3f2fd" Icon={ShoppingBag} />
            <QuickAction label="Receive" color="#6338e0" bg="#f3eeff" Icon={PhoneIncoming} />
            <QuickAction label="Pay" color="#e53935" bg="#ffebee" Icon={PhoneOutgoing} />
            <QuickAction label="Expenses" color="#fb8c00" bg="#fff3e0" Icon={Wallet} />
          </div>
        </div>

        {/* Today's Business carousel */}
        <div className="px-4 pt-3">
          <div className={cn('rounded-[20px] px-4 pb-2 pt-3', card)}>
            <div className="flex items-center">
              <span className="flex-1 text-[15px] font-bold">Today’s Business</span>
              <span className="flex items-center rounded-full bg-[#f0f1f5] py-1 pl-2 pr-1 text-[11px] font-semibold">
                Today
                <ChevronDown size={16} color="rgb(117 117 117 / 70%)" />
              </span>
            </div>
            <div className="mt-3 flex h-[140px] gap-2">
              <div className="flex flex-[10] flex-col justify-center">
                <span className="grid size-12 place-items-center rounded-full" style={{ background: C.tint }}>
                  <ChartColumn size={24} color={C.primary} />
                </span>
                <span className="mt-2 text-[12px] font-medium" style={{ color: C.text2 }}>
                  Total Sales
                </span>
                <span className="mt-[2px] text-[24px] font-extrabold leading-[1.05] tracking-[-0.5px]">₹24,650</span>
                <span className="mt-[2px] text-[10.5px] font-semibold" style={{ color: C.success }}>
                  ▲ 12.0% vs yesterday
                </span>
              </div>
              <div className="flex flex-[14] items-center">
                <AreaChart points={[22, 28, 24, 36, 31, 44, 40, 56]} w={190} h={110} id="home-trend" minimal />
              </div>
            </div>
            <div className="mt-2 flex justify-center gap-[6px] pb-1">
              <i className="h-[5px] w-[18px] rounded-[3px]" style={{ background: C.primary }} />
              <i className="h-[5px] w-[5px] rounded-[3px]" style={{ background: C.chipBorder }} />
              <i className="h-[5px] w-[5px] rounded-[3px]" style={{ background: C.chipBorder }} />
            </div>
          </div>
        </div>

        {/* Money */}
        <div className="px-4 pt-3">
          <div className="flex items-center">
            <span className="flex-1 text-[15px] font-bold">Money</span>
            <ChevronRight size={20} color="rgb(117 117 117 / 40%)" />
          </div>
          <div className="mt-2 flex gap-2">
            <MoneyCard title="To Receive" amount="₹1,42,300" parties="14 Parties" pct={79} color={C.success} soft={C.successSoft} />
            <MoneyCard title="To Pay" amount="₹38,900" parties="5 Parties" pct={21} color={C.danger} soft={C.dangerSoft} />
          </div>
        </div>

        {/* Financial assets */}
        <div className="pl-4 pt-4">
          <div className="flex items-center pr-4">
            <span className="flex-1 text-[15px] font-bold">Financial Assets</span>
            <span className="text-[12px] font-semibold" style={{ color: C.primary }}>
              View All &gt;
            </span>
          </div>
          <div className="mt-2 flex gap-2">
            <AssetCard title="Stock Value" amount="₹18,20,400" trend="▲ ₹24,650 today" color={C.primary} soft="#f5f1ff" Icon={Box} />
            <AssetCard title="Cash in Hand" amount="₹64,300" trend="▲ ₹24,650 today" color={C.success} soft="#eef7ef" Icon={Banknote} />
            <AssetCard title="Bank / UPI Payments" amount="₹38,900" trend="▼ ₹4,200 today" color="#1976d2" soft="#eef4fb" Icon={Landmark} />
          </div>
        </div>
      </div>
      <BottomNav active="home" />
    </Screen>
  );
}

/* ───────── Parties ───────── */

const PARTIES: [string, string, string, string, 'pos' | 'neg' | 'zero', number][] = [
  ['Verma Traders', '+91 98290 12345', '₹50,000', 'Customer', 'pos', 0],
  ['Gupta & Sons', '+91 98765 43210', '₹12,450', 'Customer & Supplier', 'pos', 2],
  ['Om Suppliers', '+91 99283 77102', '₹18,900', 'Supplier', 'neg', 1],
  ['Sharma Jewellers', '+91 97840 22190', '₹5,000', 'Customer', 'pos', 4],
  ['Pooja Bakery', '+91 91160 55873', '₹2,180', 'Customer', 'pos', 5],
  ['Mehta Stores', '+91 94141 30066', '₹0', 'Customer', 'zero', 3],
];

export function MobileParties() {
  return (
    <Screen>
      <StatusBar />
      {/* MobileAppBar(title: Parties) */}
      <div className="flex h-14 items-center bg-white pl-4 pr-2">
        <span className="flex-1 text-[20px] font-semibold">Parties</span>
        <span className="grid size-10 place-items-center">
          <UserPlus size={22} />
        </span>
      </div>

      {/* PartyListToolbar */}
      <div className="px-4 pb-2 pt-3">
        <div className="flex items-center gap-2">
          <div className="flex h-12 flex-1 items-center gap-2 rounded-[16px] border border-[#e8eaed] bg-white px-3">
            <Search size={20} color={C.text2} />
            <span className="text-[13px]" style={{ color: C.text2 }}>
              Search party name, phone, GSTIN
            </span>
          </div>
          <span className="grid size-12 place-items-center rounded-[16px] border border-[#e8eaed] bg-white">
            <UserPlus size={20} />
          </span>
        </div>
        <div className="mt-2 flex gap-2">
          {[
            ['Filter', ListFilter],
            ['Sort', ArrowUpDown],
          ].map(([l, I]) => {
            const Icon = I as typeof ListFilter;
            return (
              <span key={l as string} className="flex items-center gap-1 rounded-[16px] border border-[#e8eaed] bg-white px-3 py-2 text-[13px] font-semibold">
                <Icon size={20} color={C.text2} />
                {l as string}
              </span>
            );
          })}
        </div>
      </div>

      {/* Party cards */}
      <div className="absolute inset-x-0 space-y-2 overflow-hidden px-4" style={{ top: 220, bottom: 0 }}>
        {PARTIES.map(([name, phone, amt, type, sign, tone]) => (
          <div key={name} className="flex items-center gap-3 rounded-[16px] border border-[#e8eaed] bg-white px-4 py-3 shadow-[0_1px_6px_rgb(0_0_0/4%)]">
            <Avatar letter={name[0]} size={44} tone={tone} />
            <div className="min-w-0 flex-1">
              <div className="flex items-center gap-2">
                <span className="truncate text-[16px] font-semibold">{name}</span>
                <i className="size-2 shrink-0 rounded-full bg-[#43a047]" />
              </div>
              <div className="mt-1 text-[12px]" style={{ color: C.text2 }}>
                {phone}
              </div>
            </div>
            <div className="text-right">
              <div className="text-[14px] font-bold" style={{ color: sign === 'pos' ? C.success : sign === 'neg' ? C.danger : C.text2 }}>
                {amt}
              </div>
              <div className="mt-1 text-[11px]" style={{ color: C.text2 }}>
                {type}
              </div>
            </div>
          </div>
        ))}
      </div>
      <BottomNav active="parties" />
    </Screen>
  );
}

/* ───────── POS: "New sale" (bottom nav is hidden on this screen in the app) ───────── */

const POS_ITEMS: [string, string, string, number, boolean][] = [
  ['Aashirvaad Atta 5kg', 'Stock: 42 pcs', '₹268.00', 2, false],
  ['Fortune Oil 1L', 'Stock: 120 pcs', '₹152.00', 1, false],
  ['Tata Salt 1kg', 'Stock: 300 pcs', '₹28.00', 0, false],
  ['Maggi 12-pack', 'Out of stock', '₹168.00', 0, true],
];

function PosItem({ name, stock, price, qty, out }: { name: string; stock: string; price: string; qty: number; out: boolean }) {
  return (
    <div className="flex flex-col overflow-hidden rounded-xl bg-white" style={{ opacity: out ? 0.55 : 1, height: 226 }}>
      <div className="grid aspect-[1.3] place-items-center" style={{ background: 'rgb(99 56 224 / 8%)' }}>
        <Package size={28} color="rgb(99 56 224 / 60%)" />
      </div>
      <div className="flex flex-1 flex-col px-2 py-1">
        <div className="line-clamp-2 text-[14px] font-medium leading-[1.3]">{name}</div>
        <div className="mt-[2px] text-[12px]" style={{ color: out ? C.danger : C.text2 }}>
          {stock}
        </div>
        <div className="mt-auto text-[12px] font-semibold" style={{ color: C.text2 }}>
          {price}
        </div>
        <div className="mb-1 mt-1 flex justify-end">
          {out ? (
            <span className="h-8" />
          ) : qty === 0 ? (
            <span className="grid size-8 place-items-center rounded-full" style={{ background: 'rgb(99 56 224 / 8%)' }}>
              <Plus size={20} color={C.primary} />
            </span>
          ) : (
            <span className="flex h-8 items-center rounded-full px-1" style={{ background: 'rgb(99 56 224 / 8%)' }}>
              <Minus size={16} color={C.primary} />
              <span className="w-6 text-center text-[13px] font-semibold" style={{ color: C.primary }}>
                {qty}
              </span>
              <Plus size={16} color={C.primary} />
            </span>
          )}
        </div>
      </div>
    </div>
  );
}

export function MobilePos() {
  const cats = ['All', 'Grocery', 'Snacks', 'Oil & Ghee', 'Home Care', '+ Add'];
  return (
    <Screen>
      <StatusBar />
      <div className="flex h-14 items-center bg-white pl-1 pr-2">
        <span className="grid size-11 place-items-center">
          <ArrowLeft size={22} />
        </span>
        <span className="flex-1 text-[20px] font-semibold">New sale</span>
        <span className="grid size-10 place-items-center">
          <Settings size={22} />
        </span>
      </div>
      <div className="px-4 py-2">
        <div className="flex h-12 items-center gap-2 rounded-[16px] border border-[#e8eaed] bg-white px-3">
          <Search size={20} color={C.text2} />
          <span className="text-[13px]" style={{ color: C.text2 }}>
            Search item or code
          </span>
        </div>
      </div>

      <div className="absolute inset-x-0 flex" style={{ top: 44 + 56 + 64, bottom: 138 }}>
        <div className="w-20 shrink-0 overflow-hidden">
          {cats.map((c, i) => (
            <div
              key={c}
              className="px-1 py-3 text-center text-[12px] leading-[1.25]"
              style={{ background: i === 0 ? 'rgb(99 56 224 / 8%)' : undefined, color: i === 0 ? C.primary : C.text, fontWeight: i === 0 ? 500 : 400 }}
            >
              {c}
            </div>
          ))}
        </div>
        <div className="grid flex-1 grid-cols-2 content-start gap-3 overflow-hidden pl-1 pr-4 pt-3">
          {POS_ITEMS.map(([n, s, p, q, o]) => (
            <PosItem key={n} name={n} stock={s} price={p} qty={q} out={o} />
          ))}
        </div>
      </div>

      {/* PosBottomBar */}
      <div className="absolute inset-x-0 bottom-0 bg-white px-4 pb-6 pt-2 shadow-[0_-1px_8px_rgb(0_0_0/6%)]">
        <div className="flex gap-2">
          {['Hold bill', 'Clear', 'Add new item'].map((l) => (
            <span key={l} className="flex h-10 flex-1 items-center justify-center rounded-xl border border-[#d9dde3] text-[12px] font-medium">
              {l}
            </span>
          ))}
        </div>
        <div className="mt-2 flex h-[52px] gap-2">
          <span className="grid size-[52px] place-items-center rounded-xl" style={{ background: C.bg }}>
            <ScanBarcode size={24} color={C.text2} />
          </span>
          <span className="flex flex-1 items-center justify-between rounded-xl px-4 text-[14px] font-medium text-white" style={{ background: C.primary }}>
            <span>3 items · ₹688.00</span>
            <span className="font-semibold">Go to cart →</span>
          </span>
        </div>
        <i className="absolute bottom-2 left-1/2 block h-[5px] w-[134px] -translate-x-1/2 rounded-full bg-[#212121]" />
      </div>
    </Screen>
  );
}

/** Kept for callers that used the old invoice phone: the POS screen is the app's centre action. */
export const MobileInvoice = MobilePos;

