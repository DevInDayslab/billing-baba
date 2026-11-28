import { Check, Checks, FilePdf, Microphone, Plus } from '@phosphor-icons/react';
import { useInView, useReducedMotion } from 'motion/react';
import { useEffect, useRef, useState, type ReactNode } from 'react';
import { cn } from '@/lib/utils';

/**
 * Scripted preview of the planned WhatsApp AI assistant. Nothing here talks to a
 * real service: it is an illustration of the coming-soon feature.
 */

type Msg =
  | { from: 'user' | 'bot'; kind: 'text'; text: string; time: string }
  | { from: 'user'; kind: 'bill'; text: string; time: string }
  | { from: 'bot'; kind: 'bill-result'; time: string }
  | { from: 'bot'; kind: 'choices'; text: string; choices: string[]; time: string }
  | { from: 'bot'; kind: 'chart'; text: string; time: string }
  | { from: 'bot'; kind: 'file'; name: string; meta: string; time: string }
  | { from: 'bot'; kind: 'dues'; time: string };

type Scenario = { id: string; label: string; messages: Msg[] };

export const SCENARIOS: Scenario[] = [
  {
    id: 'bill',
    label: 'Upload a bill',
    messages: [
      { from: 'user', kind: 'bill', text: 'Ye purchase bill add kar do', time: '6:42 pm' },
      { from: 'bot', kind: 'text', text: 'Bill padh liya ✅ Gupta Traders ka hai.', time: '6:42 pm' },
      { from: 'bot', kind: 'bill-result', time: '6:42 pm' },
      { from: 'bot', kind: 'choices', text: 'Stock update karke purchase entry bana dun?', choices: ['Haan, add karo', 'Edit karna hai'], time: '6:42 pm' },
      { from: 'user', kind: 'text', text: 'Haan, add karo', time: '6:43 pm' },
      { from: 'bot', kind: 'text', text: 'Ho gaya 🎉 Stock update ho gaya aur ₹18,400 Gupta Traders ke payable mein add ho gaya.', time: '6:43 pm' },
    ],
  },
  {
    id: 'report',
    label: 'Ask for a report',
    messages: [
      { from: 'user', kind: 'text', text: 'Aaj ki sale kitni hui?', time: '7:05 pm' },
      { from: 'bot', kind: 'chart', text: 'Aaj ki sale ₹24,650 hai, kal se 12% zyada. 📈', time: '7:05 pm' },
      { from: 'user', kind: 'text', text: 'October ki GST report bhej do', time: '7:06 pm' },
      { from: 'bot', kind: 'file', name: 'GST-summary-Oct-2026.pdf', meta: '2 pages · PDF', time: '7:06 pm' },
      { from: 'bot', kind: 'text', text: 'Ye lijiye. CA ko seedha forward kar sakte hain.', time: '7:06 pm' },
    ],
  },
  {
    id: 'dues',
    label: 'Check dues',
    messages: [
      { from: 'user', kind: 'text', text: 'Kis kis ka paisa baaki hai?', time: '5:18 pm' },
      { from: 'bot', kind: 'dues', time: '5:18 pm' },
      { from: 'user', kind: 'text', text: 'Verma ko reminder bhej do', time: '5:19 pm' },
      { from: 'bot', kind: 'text', text: 'Reminder bhej diya ✅ ₹50,000 ka, Verma Traders ko.', time: '5:19 pm' },
    ],
  },
];

/* ───────── Bubble parts ───────── */

function Bubble({ from, children, time, tight }: { from: 'user' | 'bot'; children: ReactNode; time: string; tight?: boolean }) {
  const mine = from === 'user';
  return (
    <div className={cn('flex animate-rise', mine ? 'justify-end' : 'justify-start')}>
      <div
        className={cn(
          'relative max-w-[84%] rounded-2xl px-3 py-2 text-[0.92rem] leading-snug text-[#111b21] shadow-[0_1px_1px_rgb(11_20_26/13%)]',
          mine ? 'rounded-tr-md bg-[#d9fdd3]' : 'rounded-tl-md bg-white',
          tight && 'p-1.5',
        )}
      >
        {children}
        <span className={cn('mt-0.5 flex items-center justify-end gap-1 text-[0.66rem] text-[#667781]', tight && 'px-1.5 pb-0.5')}>
          {time}
          {mine && <Checks weight="bold" className="size-3.5 text-[#53bdeb]" />}
        </span>
      </div>
    </div>
  );
}

function BillPhoto() {
  return (
    <div className="w-44 -rotate-1 rounded-lg bg-[#fffdf5] p-3 shadow-[inset_0_0_0_1px_rgb(0_0_0/8%)]">
      <div className="font-display text-[0.7rem] font-bold tracking-wide text-[#3a3a3a]">GUPTA TRADERS</div>
      <div className="mt-0.5 text-[0.55rem] text-[#8a8a8a]">Bill No. 5521 · 06/11/26</div>
      <div className="mt-2 space-y-1.5">
        {[78, 64, 86, 58, 72].map((w, i) => (
          <div key={i} className="flex items-center justify-between gap-2">
            <span className="h-1.5 rounded bg-[#c9c3b3]" style={{ width: `${w}%` }} />
            <span className="h-1.5 w-6 rounded bg-[#b9b3a3]" />
          </div>
        ))}
      </div>
      <div className="mt-2.5 flex items-center justify-between border-t border-dashed border-[#c9c3b3] pt-1.5">
        <span className="text-[0.55rem] text-[#8a8a8a]">TOTAL</span>
        <span className="bb-num text-[0.78rem] font-bold text-[#3a3a3a]">₹18,400</span>
      </div>
    </div>
  );
}

function BillResult() {
  const rows = [
    ['Aashirvaad Atta 10kg', '20 × ₹412', '₹8,240'],
    ['Fortune Oil 1L', '36 × ₹146', '₹5,256'],
    ['Tata Salt 1kg', '60 × ₹24', '₹1,440'],
  ];
  return (
    <div className="w-[15.5rem]">
      <div className="flex items-center justify-between text-[0.74rem] font-semibold text-[#667781]">
        <span>Purchase bill · 12 items</span>
        <span className="bb-num text-[#111b21]">₹18,400</span>
      </div>
      <div className="mt-2 space-y-1.5">
        {rows.map(([n, q, t]) => (
          <div key={n} className="flex items-center justify-between gap-2 rounded-lg bg-[#f0f2f5] px-2.5 py-1.5 text-[0.78rem]">
            <span className="min-w-0">
              <span className="block truncate font-semibold">{n}</span>
              <span className="bb-num text-[0.68rem] text-[#667781]">{q}</span>
            </span>
            <span className="bb-num font-semibold">{t}</span>
          </div>
        ))}
        <div className="px-1 text-[0.72rem] text-[#667781]">+ 9 more items, HSN codes filled in</div>
      </div>
    </div>
  );
}

function MiniChart() {
  const bars = [34, 46, 40, 62, 55, 78, 92];
  return (
    <div className="mt-2 flex h-16 items-end gap-1.5 rounded-lg bg-[#f0f2f5] p-2">
      {bars.map((b, i) => (
        <div key={i} className={cn('flex-1 rounded-sm', i === bars.length - 1 ? 'bg-[#25d366]' : 'bg-[#b8e5c8]')} style={{ height: `${b}%` }} />
      ))}
    </div>
  );
}

function Dues() {
  return (
    <div className="w-[15.5rem] space-y-1.5">
      <div className="text-[0.74rem] font-semibold text-[#667781]">Baaki paisa · ₹1,42,300 · 14 parties</div>
      {[
        ['Verma Traders', '₹50,000'],
        ['Gupta & Sons', '₹12,450'],
        ['Sharma Jewellers', '₹5,000'],
      ].map(([n, a]) => (
        <div key={n} className="flex items-center justify-between rounded-lg bg-[#f0f2f5] px-2.5 py-1.5 text-[0.8rem]">
          <span className="font-semibold">{n}</span>
          <span className="bb-num font-semibold text-[#d32f2f]">{a}</span>
        </div>
      ))}
    </div>
  );
}

function renderMsg(m: Msg) {
  switch (m.kind) {
    case 'text':
      return (
        <Bubble from={m.from} time={m.time}>
          {m.text}
        </Bubble>
      );
    case 'bill':
      return (
        <Bubble from="user" time={m.time} tight>
          <BillPhoto />
          <span className="block px-1.5 pt-1.5 text-[0.9rem]">{m.text}</span>
        </Bubble>
      );
    case 'bill-result':
      return (
        <Bubble from="bot" time={m.time}>
          <BillResult />
        </Bubble>
      );
    case 'choices':
      return (
        <div className="animate-rise space-y-1.5">
          <Bubble from="bot" time={m.time}>
            {m.text}
          </Bubble>
          <div className="flex max-w-[84%] flex-col gap-1.5">
            {m.choices.map((c) => (
              <span key={c} className="rounded-xl bg-white py-2 text-center text-[0.88rem] font-semibold text-[#027eb5] shadow-[0_1px_1px_rgb(11_20_26/13%)]">
                {c}
              </span>
            ))}
          </div>
        </div>
      );
    case 'chart':
      return (
        <Bubble from="bot" time={m.time}>
          <div className="w-[13.5rem]">
            {m.text}
            <MiniChart />
          </div>
        </Bubble>
      );
    case 'file':
      return (
        <Bubble from="bot" time={m.time}>
          <div className="flex w-[14rem] items-center gap-3 rounded-lg bg-[#f0f2f5] p-2.5">
            <span className="grid size-10 place-items-center rounded-lg bg-[#e8432c] text-white">
              <FilePdf weight="fill" className="size-6" />
            </span>
            <span className="min-w-0">
              <span className="block truncate text-[0.82rem] font-semibold">{m.name}</span>
              <span className="text-[0.7rem] text-[#667781]">{m.meta}</span>
            </span>
          </div>
        </Bubble>
      );
    case 'dues':
      return (
        <Bubble from="bot" time={m.time}>
          <Dues />
        </Bubble>
      );
  }
}

function Typing() {
  return (
    <div className="flex">
      <div className="flex items-center gap-1 rounded-2xl rounded-tl-md bg-white px-3.5 py-3 shadow-[0_1px_1px_rgb(11_20_26/13%)]">
        {[0, 1, 2].map((d) => (
          <span key={d} className="size-1.5 animate-pulse rounded-full bg-[#8696a0]" style={{ animationDelay: `${d * 0.18}s` }} />
        ))}
      </div>
    </div>
  );
}

/* ───────── Demo ───────── */

export function WhatsAppDemo({ className, dark }: { className?: string; dark?: boolean }) {
  const [scenarioId, setScenarioId] = useState(SCENARIOS[0].id);
  const [count, setCount] = useState(0);
  const reduce = useReducedMotion();
  const wrap = useRef<HTMLDivElement>(null);
  const list = useRef<HTMLDivElement>(null);
  const seen = useInView(wrap, { once: true, margin: '-15% 0px' });
  const scenario = SCENARIOS.find((s) => s.id === scenarioId)!;
  const msgs = scenario.messages;

  useEffect(() => setCount(0), [scenarioId]);

  useEffect(() => {
    if (!seen || count >= msgs.length) return;
    const next = msgs[count];
    const delay = reduce ? 0 : count === 0 ? 700 : next.from === 'bot' ? 1500 : 900;
    const t = window.setTimeout(() => setCount((c) => c + 1), delay);
    return () => window.clearTimeout(t);
  }, [seen, count, msgs, reduce]);

  useEffect(() => {
    list.current?.scrollTo({ top: list.current.scrollHeight, behavior: reduce ? 'auto' : 'smooth' });
  }, [count, reduce]);

  const typing = seen && count < msgs.length && msgs[count].from === 'bot';

  return (
    <div ref={wrap} className={cn('flex flex-col gap-4', className)}>
      <div className="flex flex-wrap justify-center gap-2" role="tablist" aria-label="Try a conversation">
        {SCENARIOS.map((s) => (
          <button
            key={s.id}
            type="button"
            role="tab"
            aria-selected={s.id === scenarioId}
            onClick={() => setScenarioId(s.id)}
            className={cn(
              'min-h-11 rounded-full border px-4 py-2 font-display text-[0.95rem] font-semibold tracking-[-0.02em] transition-colors',
              s.id === scenarioId
                ? 'border-transparent bg-[#25d366] text-[#06301a]'
                : dark
                  ? 'border-white/15 bg-white/5 text-white/80 hover:bg-white/10'
                  : 'border-bb-ink/10 bg-white text-bb-ink-2 hover:border-[#25d366]',
            )}
          >
            {s.label}
          </button>
        ))}
      </div>

      <div className="mx-auto w-full max-w-[24rem] overflow-hidden rounded-[2rem] bg-[#efeae2] shadow-[0_0_0_6px_rgb(21_17_43/90%),0_50px_80px_-30px_rgb(24_162_74/55%)]">
        {/* header */}
        <div className="flex items-center gap-3 bg-[#008069] px-4 pb-3 pt-4 text-white">
          <span className="grid size-10 place-items-center overflow-hidden rounded-full bg-white">
            <img src="/brand/logo.png" alt="" className="size-full scale-110 object-contain" width={40} height={40} />
          </span>
          <div className="leading-tight">
            <div className="font-display text-[1.02rem] font-semibold tracking-[-0.02em]">Billing Baba AI</div>
            <div className="text-[0.74rem] text-white/80">{typing ? 'typing…' : 'online'}</div>
          </div>
          <span className="ml-auto rounded-full bg-white/20 px-2.5 py-1 text-[0.66rem] font-bold uppercase tracking-wider">Preview</span>
        </div>

        {/* messages */}
        <div
          ref={list}
          className="scrollbar-none flex h-[27rem] flex-col gap-2 overflow-y-auto px-3 py-4 [background-image:radial-gradient(rgb(11_20_26/5%)_1px,transparent_1px)] [background-size:14px_14px]"
          aria-live="polite"
        >
          <div className="mx-auto mb-1 rounded-lg bg-[#fff5c4] px-3 py-1 text-center text-[0.7rem] text-[#54656f]">
            Your messages stay between you and your business
          </div>
          {msgs.slice(0, count).map((m, i) => (
            <div key={`${scenarioId}-${i}`}>{renderMsg(m)}</div>
          ))}
          {typing && <Typing />}
        </div>

        {/* composer */}
        <div className="flex items-center gap-2 bg-[#f0f2f5] px-3 py-2.5">
          <span className="grid size-9 place-items-center rounded-full text-[#54656f]">
            <Plus weight="bold" className="size-5" />
          </span>
          <span className="flex-1 rounded-full bg-white px-4 py-2 text-[0.86rem] text-[#8696a0]">Message</span>
          <span className="grid size-9 place-items-center rounded-full bg-[#008069] text-white">
            <Microphone weight="fill" className="size-5" />
          </span>
        </div>
      </div>

      <p className="flex items-center justify-center gap-2 text-center text-[0.82rem]" style={{ color: dark ? 'rgb(255 255 255 / 55%)' : undefined }}>
        <Check weight="bold" className="size-3.5" />
        A preview of what’s coming. Not live yet.
      </p>
    </div>
  );
}
