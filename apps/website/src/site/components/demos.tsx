import { CheckCircle, Cloud, CloudSlash, Plus, Warning, WifiHigh, WifiSlash } from '@phosphor-icons/react';
import { AnimatePresence, motion } from 'motion/react';
import { useEffect, useRef, useState } from 'react';
import { cn } from '@/lib/utils';

/* ───────── Offline demo ───────── */

type Bill = { id: number; no: string; who: string; amt: number; synced: boolean };

const WHO = ['Ramesh Kirana', 'Walk-in', 'Gupta & Sons', 'Pooja Bakery', 'Mehta Stores'];
const AMT = [1284, 460, 8250, 2180, 975, 3400];

export function OfflineDemo() {
  const [online, setOnline] = useState(true);
  const [bills, setBills] = useState<Bill[]>([
    { id: 1, no: 'INV-2040', who: 'Walk-in', amt: 1284, synced: true },
    { id: 2, no: 'INV-2041', who: 'Ramesh Kirana', amt: 4250, synced: true },
  ]);
  const [syncing, setSyncing] = useState(false);
  const counter = useRef(2);
  const timer = useRef<number | undefined>(undefined);

  const pending = bills.filter((b) => !b.synced).length;

  const add = () => {
    counter.current += 1;
    const n = counter.current;
    const bill: Bill = {
      id: n,
      no: `INV-${2039 + n}`,
      who: WHO[n % WHO.length],
      amt: AMT[n % AMT.length],
      synced: online,
    };
    setBills((b) => [bill, ...b].slice(0, 5));
  };

  useEffect(() => {
    window.clearTimeout(timer.current);
    if (online && bills.some((b) => !b.synced)) {
      setSyncing(true);
      timer.current = window.setTimeout(() => {
        setBills((b) => b.map((x) => ({ ...x, synced: true })));
        setSyncing(false);
      }, 1300);
    }
    return () => window.clearTimeout(timer.current);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [online]);

  return (
    <div className="bb-glass-dark relative overflow-hidden rounded-[2rem] p-4 text-white sm:p-6">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div className="flex items-center gap-3">
          <button
            type="button"
            role="switch"
            aria-checked={online}
            aria-label="Toggle internet connection"
            onClick={() => setOnline((v) => !v)}
            className={cn(
              'relative h-11 w-[4.75rem] shrink-0 rounded-full border transition-colors',
              online ? 'border-bb-leaf/60 bg-bb-leaf/30' : 'border-white/15 bg-white/10',
            )}
          >
            <motion.span
              layout
              transition={{ type: 'spring', stiffness: 500, damping: 32 }}
              className={cn(
                'absolute top-1 grid size-9 place-items-center rounded-full bg-white text-bb-ink shadow',
                online ? 'right-1' : 'left-1',
              )}
            >
              {online ? <WifiHigh weight="bold" className="size-4" /> : <WifiSlash weight="bold" className="size-4" />}
            </motion.span>
          </button>
          <div>
            <div className="font-display text-lg font-semibold tracking-[-0.02em]">
              {online ? 'Internet on' : 'Internet off'}
            </div>
            <div className="text-[0.82rem] text-white/55">Tap the switch. Billing keeps going either way.</div>
          </div>
        </div>
        <span
          className={cn(
            'inline-flex items-center gap-1.5 rounded-full px-3 py-1.5 text-[0.8rem] font-semibold',
            !online ? 'bg-[#fff3e0] text-[#b45309]' : syncing ? 'bg-bb-v100 text-bb-v700' : 'bg-[#e8f5e9] text-[#1f7a3a]',
          )}
        >
          {!online ? (
            <>
              <CloudSlash weight="fill" className="size-4" /> Saving locally · {pending} waiting
            </>
          ) : syncing ? (
            <>
              <Cloud weight="fill" className="size-4 animate-pulse" /> Syncing {pending}…
            </>
          ) : (
            <>
              <CheckCircle weight="fill" className="size-4" /> All synced
            </>
          )}
        </span>
      </div>

      <ul className="mt-5 flex min-h-[17.5rem] flex-col gap-2.5">
        <AnimatePresence initial={false}>
          {bills.map((b) => (
            <motion.li
              key={b.id}
              layout
              initial={{ opacity: 0, y: -14, scale: 0.97 }}
              animate={{ opacity: 1, y: 0, scale: 1 }}
              exit={{ opacity: 0, scale: 0.96 }}
              transition={{ type: 'spring', stiffness: 420, damping: 32 }}
              className="flex items-center gap-3 rounded-2xl bg-white px-4 py-3 text-bb-ink"
            >
              <span className="grid size-10 place-items-center rounded-full bg-bb-v100 font-display text-sm font-bold text-bb-v700">
                {b.who[0]}
              </span>
              <div className="min-w-0 flex-1">
                <div className="truncate text-[0.95rem] font-semibold">{b.who}</div>
                <div className="bb-num text-[0.75rem] text-bb-mute">{b.no}</div>
              </div>
              <div className="bb-num text-[0.98rem] font-semibold">₹{b.amt.toLocaleString('en-IN')}</div>
              <span
                className={cn(
                  'rounded-full px-2.5 py-1 text-[0.7rem] font-bold',
                  b.synced ? 'bg-bb-leaf-soft text-bb-leaf' : 'bg-bb-marigold-soft text-[#9a6200]',
                )}
              >
                {b.synced ? 'Synced' : 'On device'}
              </span>
            </motion.li>
          ))}
        </AnimatePresence>
      </ul>

      <button
        type="button"
        onClick={add}
        className="mt-5 flex h-13 w-full items-center justify-center gap-2 rounded-2xl bg-bb-marigold py-3.5 font-display text-[1.02rem] font-semibold text-bb-ink shadow-[0_14px_28px_-14px_#ffb320] transition-transform active:scale-[0.99]"
      >
        <Plus weight="bold" className="size-5" /> Create a bill
      </button>
    </div>
  );
}

/* ───────── Smart pricing demo ───────── */

const TIERS = [
  { id: 'walk', label: 'Walk-in', price: 800 },
  { id: 'regular', label: 'Gupta & Sons', price: 770, last: 770 },
  { id: 'whole', label: 'Wholesaler', price: 700 },
] as const;

export function PriceGuardDemo() {
  const [tier, setTier] = useState<(typeof TIERS)[number]['id']>('regular');
  const [typed, setTyped] = useState(false);
  const t = TIERS.find((x) => x.id === tier)!;
  const market = 850;

  useEffect(() => setTyped(false), [tier]);

  return (
    <div className="bb-card relative overflow-hidden p-5 sm:p-7">
      <div className="flex items-center justify-between">
        <div>
          <div className="bb-eyebrow text-bb-mute">Item</div>
          <div className="font-display text-xl font-semibold tracking-[-0.03em]">Havells 1.5mm Wire · 90m</div>
        </div>
        <span className="rounded-full bg-bb-v50 px-3 py-1 text-[0.75rem] font-bold text-bb-v700">Billing now</span>
      </div>

      <div className="mt-5 flex flex-wrap gap-2">
        {TIERS.map((x) => (
          <button
            key={x.id}
            type="button"
            onClick={() => setTier(x.id)}
            className={cn(
              'min-h-11 rounded-full border px-4 py-2 text-[0.9rem] font-semibold transition-colors',
              tier === x.id
                ? 'border-bb-v600 bg-bb-v600 text-white'
                : 'border-bb-ink/10 bg-white text-bb-ink-2 hover:border-bb-v400',
            )}
          >
            {x.label}
          </button>
        ))}
      </div>

      <div className="mt-6 flex items-end gap-4">
        <motion.div
          key={t.price}
          initial={{ opacity: 0, y: 10 }}
          animate={{ opacity: 1, y: 0 }}
          className="bb-num text-6xl font-bold tracking-[-0.05em] text-bb-ink sm:text-7xl"
        >
          ₹{t.price}
        </motion.div>
        <div className="mb-2 flex flex-col text-sm">
          <span className="bb-num text-bb-mute line-through">Market ₹{market}</span>
          <span className="font-semibold text-bb-leaf">You save ₹{market - t.price}</span>
        </div>
      </div>
      <p className="mt-3 text-[0.92rem] text-bb-mute">
        The right price is applied the moment the customer is picked. Staff do not have to remember who gets what.
      </p>

      <div className="mt-6 flex flex-wrap items-center gap-3">
        <button
          type="button"
          onClick={() => setTyped(true)}
          className="rounded-full border border-bb-ink/15 bg-white px-4 py-2.5 text-[0.9rem] font-semibold transition-colors hover:border-bb-ink/40"
        >
          Staff types ₹{t.price + 50} instead
        </button>
      </div>

      <AnimatePresence>
        {typed && (
          <motion.div
            initial={{ opacity: 0, y: 16, scale: 0.97 }}
            animate={{ opacity: 1, y: 0, scale: 1 }}
            exit={{ opacity: 0 }}
            transition={{ type: 'spring', stiffness: 420, damping: 30 }}
            className="mt-4 rounded-2xl border border-[#ffd9a8] bg-[#fff8ec] p-4"
          >
            <div className="flex items-center gap-2 font-display font-semibold text-[#b45309]">
              <Warning weight="fill" className="size-5" /> Price differs from last time
            </div>
            <p className="mt-1.5 text-[0.9rem] leading-relaxed text-bb-ink-2">
              {t.label} paid <b className="bb-num">₹{t.price}</b> last time. You are billing <b className="bb-num text-bb-vermilion">₹{t.price + 50}</b>.
            </p>
            <div className="mt-3 flex gap-2">
              <button type="button" onClick={() => setTyped(false)} className="rounded-full bg-bb-v600 px-4 py-2 text-[0.85rem] font-semibold text-white">
                Match previous price
              </button>
              <button type="button" onClick={() => setTyped(false)} className="rounded-full border border-bb-ink/15 bg-white px-4 py-2 text-[0.85rem] font-semibold">
                Proceed anyway
              </button>
            </div>
          </motion.div>
        )}
      </AnimatePresence>
    </div>
  );
}
