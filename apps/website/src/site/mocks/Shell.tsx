import {
  Bank,
  Package,
  CaretDown,
  ChartLineUp,
  CloudCheck,
  CloudSlash,
  GearSix,
  House,
  MagnifyingGlass,
  Plus,
  Receipt,
  ShoppingBag,
  UsersThree,
} from '@phosphor-icons/react';
import type { ReactNode } from 'react';
import { cn } from '@/lib/utils';

const NAV = [
  { id: 'dashboard', label: 'Dashboard', Icon: House },
  { id: 'sales', label: 'Sales', Icon: Receipt },
  { id: 'purchases', label: 'Purchases', Icon: ShoppingBag },
  { id: 'parties', label: 'Parties', Icon: UsersThree },
  { id: 'items', label: 'Items', Icon: Package },
  { id: 'reports', label: 'Reports', Icon: ChartLineUp },
  { id: 'bank', label: 'Banking', Icon: Bank },
] as const;

export type ShellId = (typeof NAV)[number]['id'];

export function SyncPill({ offline, className }: { offline?: boolean; className?: string }) {
  return (
    <span
      className={cn(
        'inline-flex items-center gap-1.5 rounded-full px-2.5 py-1 text-[11px] font-semibold',
        offline ? 'bg-[#fff3e0] text-[#b45309]' : 'bg-[#e8f5e9] text-[#1f7a3a]',
        className,
      )}
    >
      {offline ? <CloudSlash weight="fill" className="size-3.5" /> : <CloudCheck weight="fill" className="size-3.5" />}
      {offline ? 'Offline · saving locally' : 'Synced · 2 sec ago'}
    </span>
  );
}

/** 1000×620 app window body: dark sidebar, top bar, content slot. */
export function AppShell({
  active,
  children,
  offline,
  cta = 'New invoice',
}: {
  active: ShellId;
  children: ReactNode;
  offline?: boolean;
  cta?: string;
}) {
  return (
    <div className="flex h-[620px] w-[1000px] bg-[#f8f9fb] font-sans text-left text-[#212121]">
      <aside className="flex w-[188px] shrink-0 flex-col bg-[#1b1240] px-3 py-4 text-white">
        <div className="mb-5 flex items-center gap-2 px-1.5">
          <span className="grid size-8 place-items-center overflow-hidden rounded-lg bg-white">
            <img src="/brand/logo.png" alt="" className="size-full scale-110 object-contain" />
          </span>
          <div className="leading-tight">
            <div className="text-[13px] font-bold tracking-tight">Sharma Stores</div>
            <div className="flex items-center gap-1 text-[10px] text-white/50">
              Counter 1 <CaretDown className="size-2.5" />
            </div>
          </div>
        </div>
        <nav className="flex flex-col gap-0.5">
          {NAV.map(({ id, label, Icon }) => (
            <div
              key={id}
              className={cn(
                'flex items-center gap-2.5 rounded-xl px-2.5 py-2 text-[12.5px] font-medium',
                id === active ? 'bg-[#6338e0] text-white shadow-[0_8px_16px_-8px_#6338e0]' : 'text-white/60',
              )}
            >
              <Icon weight={id === active ? 'fill' : 'regular'} className="size-4" />
              {label}
            </div>
          ))}
        </nav>
        <div className="mt-auto flex items-center gap-2.5 rounded-xl px-2.5 py-2 text-[12.5px] text-white/50">
          <GearSix className="size-4" />
          Settings
        </div>
      </aside>
      <div className="flex min-w-0 flex-1 flex-col">
        <header className="flex h-14 shrink-0 items-center gap-3 border-b border-[#e8ecf1] bg-white px-5">
          <div className="flex h-9 flex-1 items-center gap-2 rounded-xl bg-[#f0f1f5] px-3 text-[12px] text-[#757575]">
            <MagnifyingGlass className="size-4" />
            Search invoices, parties, items…
            <span className="ml-auto rounded-md bg-white px-1.5 py-0.5 text-[10px] font-semibold text-[#757575]">Ctrl K</span>
          </div>
          <SyncPill offline={offline} />
          <span className="flex h-9 items-center gap-1.5 rounded-xl bg-[#6338e0] px-3.5 text-[12px] font-semibold text-white">
            <Plus weight="bold" className="size-3.5" />
            {cta}
          </span>
        </header>
        <div className="min-h-0 flex-1 overflow-hidden p-5">{children}</div>
      </div>
    </div>
  );
}

/** 390×800 phone body with status area + bottom tab bar. */
export function PhoneShell({
  title,
  children,
  tab = 0,
  offline,
}: {
  title: string;
  children: ReactNode;
  tab?: number;
  offline?: boolean;
}) {
  const tabs = [
    { Icon: House, label: 'Home' },
    { Icon: Receipt, label: 'Sales' },
    { Icon: UsersThree, label: 'Parties' },
    { Icon: Package, label: 'Items' },
  ];
  return (
    <div className="relative flex h-[800px] w-[390px] flex-col bg-[#f8f9fb] font-sans text-[#212121]">
      <div className="h-12 shrink-0 bg-white" />
      <div className="flex items-center justify-between bg-white px-5 pb-3">
        <div className="text-[22px] font-bold tracking-tight">{title}</div>
        <SyncPill offline={offline} />
      </div>
      <div className="min-h-0 flex-1 overflow-hidden px-4 pt-3">{children}</div>
      <div className="flex h-[84px] shrink-0 items-start justify-around border-t border-[#e8ecf1] bg-white pt-2.5">
        {tabs.map(({ Icon, label }, i) => (
          <div
            key={label}
            className={cn('flex flex-col items-center gap-1 text-[10.5px] font-medium', i === tab ? 'text-[#6338e0]' : 'text-[#9e9e9e]')}
          >
            <span className={cn('grid h-7 w-12 place-items-center rounded-full', i === tab && 'bg-[#f5f1ff]')}>
              <Icon weight={i === tab ? 'fill' : 'regular'} className="size-5" />
            </span>
            {label}
          </div>
        ))}
      </div>
    </div>
  );
}

export function Card({ children, className }: { children: ReactNode; className?: string }) {
  return (
    <div className={cn('rounded-[18px] border border-[#e8ecf1] bg-white p-4 shadow-[0_2px_10px_rgb(0_0_0/3.5%)]', className)}>
      {children}
    </div>
  );
}

export function Money({ children, className }: { children: ReactNode; className?: string }) {
  return <span className={cn('bb-num font-semibold', className)}>{children}</span>;
}

/** Smooth area chart used in dashboards. */
export function AreaChart({
  points,
  w = 420,
  h = 150,
  id = 'a',
  minimal,
}: {
  points: number[];
  w?: number;
  h?: number;
  id?: string;
  /** Hide grid lines and end marker (the app's compact trend chart). */
  minimal?: boolean;
}) {
  const max = Math.max(...points);
  const min = Math.min(...points) * 0.8;
  const step = w / (points.length - 1);
  const xy = points.map((p, i) => [i * step, h - ((p - min) / (max - min)) * (h - 16) - 8] as const);
  let d = `M ${xy[0][0]} ${xy[0][1]}`;
  for (let i = 1; i < xy.length; i++) {
    const [x0, y0] = xy[i - 1];
    const [x1, y1] = xy[i];
    const cx = (x0 + x1) / 2;
    d += ` C ${cx} ${y0}, ${cx} ${y1}, ${x1} ${y1}`;
  }
  const last = xy[xy.length - 1];
  return (
    <svg viewBox={`0 0 ${w} ${h}`} className="w-full" style={{ height: h }}>
      <defs>
        <linearGradient id={`g-${id}`} x1="0" y1="0" x2="0" y2="1">
          <stop offset="0" stopColor="#6c3ce9" stopOpacity=".28" />
          <stop offset="1" stopColor="#6c3ce9" stopOpacity="0" />
        </linearGradient>
        <linearGradient id={`l-${id}`} x1="0" y1="0" x2="1" y2="0">
          <stop offset="0" stopColor="#6338e0" />
          <stop offset="1" stopColor="#8b6ae8" />
        </linearGradient>
      </defs>
      {!minimal && [0.25, 0.5, 0.75].map((t) => (
        <line key={t} x1="0" x2={w} y1={h * t} y2={h * t} stroke="#eceff4" strokeDasharray="3 5" />
      ))}
      <path d={`${d} L ${w} ${h} L 0 ${h} Z`} fill={`url(#g-${id})`} />
      <path d={d} fill="none" stroke={`url(#l-${id})`} strokeWidth="3" strokeLinecap="round" />
      {!minimal && <circle cx={last[0]} cy={last[1]} r="5" fill="#fff" stroke="#6338e0" strokeWidth="3" />}
    </svg>
  );
}
