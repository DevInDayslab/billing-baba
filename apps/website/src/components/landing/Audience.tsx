import { Building2, KeyRound, Link2, Store, Truck, Users, Wrench } from "lucide-react";
import type { ReactNode } from "react";

import { Chip, inr } from "./mock-ui";

function Crop({ title, aside, children }: { title: string; aside?: ReactNode; children: ReactNode }) {
  return (
    <div className="overflow-hidden rounded-lg border border-border bg-card shadow-soft transition-[box-shadow,transform] duration-200 group-hover:-translate-y-0.5 group-hover:shadow-lift">
      <div className="flex items-center justify-between gap-3 border-b border-border bg-paper-deep px-4 py-2 text-xs">
        <span className="font-medium text-muted-foreground">{title}</span>
        {aside}
      </div>
      {children}
    </div>
  );
}

const RECENT = [
  { inv: "INV-2039", who: "Walk-in", amt: 312, mode: "UPI" },
  { inv: "INV-2040", who: "Walk-in", amt: 96, mode: "Cash" },
  { inv: "INV-2041", who: "Ramesh Kirana", amt: 1664, mode: "Credit", due: true },
  { inv: "INV-2042", who: "Walk-in", amt: 1162, mode: "UPI + Cash" },
];

const DUES = [
  { name: "Hotel Annapurna", area: "MG Road", amt: 7940, days: 18 },
  { name: "Ramesh Kirana", area: "Ward 4", amt: 4250, days: 9 },
  { name: "Meena Stores", area: "Sadar Bazaar", amt: 2180, days: 4 },
];

const SERVICE = [
  { name: "Service visit · AC split 1.5 t", code: "SAC 9987", amt: 500 },
  { name: "Gas top-up", code: "SAC 9987", amt: 1800 },
  { name: "Run capacitor 35 µF", code: "HSN 8532", amt: 350 },
];

const SCENARIOS = [
  {
    icon: Store,
    who: "Shop owners",
    line: "A kirana, medical or garment counter that bills all day and can’t stop when the network does.",
    detail: "Quick bills for walk-ins, credit for regulars, and stock that tracks itself.",
    crop: (
      <Crop title="Counter 1 · last bills" aside={<Chip tone="due">Offline</Chip>}>
        <ul className="divide-y divide-border/70 text-[0.76rem]">
          {RECENT.map((r) => (
            <li key={r.inv} className="grid grid-cols-[4.5rem_1fr_auto] items-baseline gap-3 px-4 py-2">
              <span className="tabular text-muted-foreground">{r.inv}</span>
              <span className="truncate text-foreground">
                {r.who} <span className="text-muted-foreground">· {r.mode}</span>
              </span>
              <span className={`tabular ${r.due ? "font-medium text-due" : "text-foreground"}`}>
                ₹{inr(r.amt)}
              </span>
            </li>
          ))}
        </ul>
      </Crop>
    ),
  },
  {
    icon: Truck,
    who: "Distributors",
    line: "A wholesaler supplying shops on credit, who needs to know exactly who owes what before the next round.",
    detail: "Party ledgers, part payments and dues that show on the next invoice.",
    crop: (
      <Crop title="To collect · oldest first" aside={<Chip tone="due">₹{inr(14370)}</Chip>}>
        <ul className="divide-y divide-border/70 text-[0.76rem]">
          {DUES.map((d) => (
            <li key={d.name} className="grid grid-cols-[1fr_auto_auto] items-baseline gap-4 px-4 py-2.5">
              <span className="min-w-0 truncate">
                <span className="font-medium text-foreground">{d.name}</span>
                <span className="text-muted-foreground"> · {d.area}</span>
              </span>
              <span className="tabular text-muted-foreground">{d.days} days</span>
              <span className="tabular font-medium text-due">₹{inr(d.amt)}</span>
            </li>
          ))}
        </ul>
      </Crop>
    ),
  },
  {
    icon: Wrench,
    who: "Service businesses",
    line: "A repair, salon or AC-service business that bills for labour and parts on the same invoice.",
    detail: "Service and item lines together, with the right GST, shared as a link.",
    crop: (
      <Crop
        title="INV-0318 · Verma Residence"
        aside={
          <span className="inline-flex items-center gap-1 text-xs text-primary">
            <Link2 className="size-3.5" aria-hidden="true" />
            Link shared
          </span>
        }
      >
        <ul className="divide-y divide-border/70 text-[0.76rem]">
          {SERVICE.map((s) => (
            <li key={s.name} className="flex items-baseline justify-between gap-3 px-4 py-2">
              <span className="min-w-0 truncate">
                <span className="text-foreground">{s.name}</span>
                <span className="tabular text-muted-foreground"> · {s.code}</span>
              </span>
              <span className="tabular text-foreground">₹{inr(s.amt)}</span>
            </li>
          ))}
          <li className="flex items-baseline justify-between bg-muted/60 px-4 py-2">
            <span className="text-muted-foreground">Total incl. GST 18%</span>
            <span className="tabular font-medium text-foreground">₹{inr(2650)}</span>
          </li>
        </ul>
      </Crop>
    ),
  },
];

const TRUST = [
  {
    icon: KeyRound,
    title: "Everyone signs in",
    body: "Each person has their own sign-in, so you know which account made a bill.",
  },
  {
    icon: Users,
    title: "Invite your team",
    body: "Send staff or a partner an invitation link. No shared passwords.",
  },
  {
    icon: Building2,
    title: "Data stays in your business",
    body: "Items, parties and bills belong to your business account and its devices.",
  },
  {
    icon: Link2,
    title: "Share an invoice, not your books",
    body: "An invoice link opens that one invoice for your customer. Nothing else.",
  },
];

export function AudienceList() {
  return (
    <ul className="mt-12 border-t border-border">
      {SCENARIOS.map((s) => (
        <li
          key={s.who}
          className="group grid gap-6 border-b border-border py-8 lg:grid-cols-12 lg:items-center lg:gap-10 lg:py-10"
        >
          <div className="lg:col-span-5">
            <p className="flex items-center gap-2 text-eyebrow text-primary">
              <s.icon className="size-4" strokeWidth={1.75} aria-hidden="true" />
              {s.who}
            </p>
            <p className="mt-3 font-display text-[1.35rem] leading-snug text-foreground [font-variation-settings:'opsz'_48]">
              {s.line}
            </p>
            <p className="mt-3 leading-relaxed text-muted-foreground">{s.detail}</p>
          </div>
          <div className="lg:col-span-6 lg:col-start-7">{s.crop}</div>
        </li>
      ))}
    </ul>
  );
}

export function TrustStrip() {
  return (
    <div className="mt-16">
      <p className="text-eyebrow text-muted-foreground">Built for daily counter work</p>
      <ul className="mt-5 grid gap-px overflow-hidden rounded-lg border border-border bg-border sm:grid-cols-2 lg:grid-cols-4">
        {TRUST.map((t) => (
          <li key={t.title} className="bg-card p-5">
            <t.icon className="size-5 text-primary" aria-hidden="true" strokeWidth={1.75} />
            <h3 className="mt-4 text-[0.98rem] font-semibold text-foreground">{t.title}</h3>
            <p className="mt-1.5 text-sm leading-relaxed text-muted-foreground">{t.body}</p>
          </li>
        ))}
      </ul>
    </div>
  );
}
