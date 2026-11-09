import { Check, CloudOff, CloudUpload, Monitor, ShieldCheck, Smartphone } from "lucide-react";
import type { ReactNode } from "react";

type Step = {
  icon: typeof Monitor;
  device: string;
  title: string;
  body: string;
  snippet: ReactNode;
};

const STEPS: Step[] = [
  {
    icon: Monitor,
    device: "Counter PC",
    title: "Saved on the device",
    body: "Each bill, payment and stock change is written locally the moment you tap save.",
    snippet: (
      <>
        <div className="flex items-center justify-between">
          <span className="text-ink-muted">Counter 1</span>
          <span className="inline-flex items-center gap-1 rounded-full border border-ink-border px-2 py-0.5 text-[0.66rem] text-ink-muted">
            <CloudOff className="size-3" aria-hidden="true" />
            Offline
          </span>
        </div>
        <ul className="mt-2.5 space-y-1.5">
          {["INV-2041 · ₹1,664", "INV-2042 · ₹1,162", "Payment · ₹1,500"].map((r) => (
            <li key={r} className="flex items-center justify-between gap-2">
              <span className="tabular">{r}</span>
              <Check className="size-3.5 text-ink-muted" aria-label="saved" />
            </li>
          ))}
        </ul>
      </>
    ),
  },
  {
    icon: CloudUpload,
    device: "Sync queue",
    title: "Synced in the background",
    body: "When a connection is available, waiting changes upload on their own. Nobody has to press a button.",
    snippet: (
      <ul className="space-y-1.5">
        <li className="grid grid-cols-[3.5rem_1fr] gap-2">
          <span className="tabular text-ink-muted">6:51 pm</span>
          <span>3 changes waiting</span>
        </li>
        <li className="grid grid-cols-[3.5rem_1fr] gap-2">
          <span className="tabular text-ink-muted">6:58 pm</span>
          <span>Connection restored</span>
        </li>
        <li className="grid grid-cols-[3.5rem_1fr] gap-2 font-medium">
          <span className="tabular text-ink-muted">6:58 pm</span>
          <span>3 of 3 synced</span>
        </li>
      </ul>
    ),
  },
  {
    icon: ShieldCheck,
    device: "Cloud backup",
    title: "Backed up to your business",
    body: "Your data is kept under your business account, so a lost phone or a new PC doesn’t mean lost books.",
    snippet: (
      <dl className="space-y-1.5">
        <div className="flex justify-between gap-2">
          <dt className="text-ink-muted">Business</dt>
          <dd className="truncate">Sharma General Store</dd>
        </div>
        <div className="flex justify-between gap-2">
          <dt className="text-ink-muted">Last backup</dt>
          <dd className="tabular">06 Nov, 6:58 pm</dd>
        </div>
        <div className="flex justify-between gap-2">
          <dt className="text-ink-muted">Devices</dt>
          <dd className="tabular">3 linked</dd>
        </div>
      </dl>
    ),
  },
  {
    icon: Smartphone,
    device: "Owner’s phone",
    title: "Same books everywhere",
    body: "The counter PC, a tablet and your own phone all see the same items, parties and bills.",
    snippet: (
      <>
        <p className="text-ink-muted">Today · all counters</p>
        <p className="tabular mt-1 text-xl font-medium text-ink-foreground">₹24,180</p>
        <p className="mt-1.5 text-ink-muted">
          <span className="tabular">38</span> bills · updated <span className="tabular">6:58 pm</span>
        </p>
      </>
    ),
  },
];

export function SyncStory() {
  return (
    <ol className="mt-14 grid gap-6 lg:grid-cols-4 lg:grid-rows-[repeat(5,auto)]">
      {STEPS.map((s, i) => (
        <li
          key={s.title}
          className="relative pl-14 lg:row-span-5 lg:grid lg:grid-rows-subgrid lg:gap-y-0 lg:pl-0"
        >
          {/* Connector: vertical on small screens, horizontal on large */}
          {i < STEPS.length - 1 && (
            <>
              <span
                aria-hidden="true"
                className="absolute top-10 -bottom-6 left-[1.2rem] w-px bg-ink-border lg:hidden"
              />
              <span
                aria-hidden="true"
                className="absolute top-5 left-12 -right-6 hidden h-px bg-ink-border lg:block"
              />
            </>
          )}
          <span className="absolute top-0 left-0 grid size-10 place-items-center rounded-full border border-ink-border bg-ink-raised text-ink-foreground lg:static lg:justify-self-start">
            <s.icon className="size-4.5" strokeWidth={1.75} aria-hidden="true" />
          </span>
          <p className="tabular mt-0 text-xs text-ink-muted lg:mt-5">
            Step {i + 1} · {s.device}
          </p>
          <h3 className="text-h3 mt-2 text-ink-foreground">{s.title}</h3>
          <p className="mt-2 text-[0.95rem] leading-relaxed text-ink-muted">{s.body}</p>
          <div className="mt-5 rounded-lg border border-ink-border bg-ink-raised p-4 text-[0.78rem] text-ink-foreground">
            {s.snippet}
          </div>
        </li>
      ))}
    </ol>
  );
}
