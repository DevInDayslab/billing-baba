import { ArrowUpRight, CaretDown, Check, Sparkle } from '@phosphor-icons/react';
import { AnimatePresence, motion } from 'motion/react';
import { useState } from 'react';
import { Link } from 'react-router-dom';
import { cn } from '@/lib/utils';
import {
  FAQS,
  PLATFORMS,
  PRICING,
  finalPrice,
  inr,
  perMonth,
  type Faq,
} from '../data';
import { DesktopWindow, FloatChip, PhoneFrame } from '../mocks';
import { DashboardScreen, MobileInvoice } from '../mocks/Screens';
import { PrimaryDownload, isDirectFile, usePlatformTarget } from './DownloadCta';
import { DownloadButton } from './DownloadModal';
import { PlatformIcon } from './icons';
import { Btn, Reveal, Tile } from './ui';

/* ───────── Platform cards ───────── */

function PlatformCard({ id, index }: { id: (typeof PLATFORMS)[number]['id']; index: number }) {
  const t = usePlatformTarget(id);
  const p = t.platform;
  return (
    <Reveal delay={index * 0.07}>
      <div className="bb-card group relative flex h-full flex-col gap-4 overflow-hidden p-4 transition-transform sm:gap-5 sm:p-6 duration-300 hover:-translate-y-1">
        <div
          aria-hidden
          className="absolute -right-12 -top-12 size-44 rounded-full opacity-20 blur-3xl transition-opacity group-hover:opacity-40"
          style={{ background: p.tone }}
        />
        <Tile tone={p.tone} shadow={p.shadow} size={60}>
          <PlatformIcon id={p.id} className="size-8" />
        </Tile>
        <div>
          <div className="bb-eyebrow text-bb-mute">{p.kind}</div>
          <h3 className="bb-h3 mt-1">{p.name}</h3>
          <p className="mt-2 text-[0.95rem] leading-relaxed text-bb-mute max-sm:hidden">{p.requirement}</p>
        </div>
        <div className="mt-auto flex flex-col gap-2">
          {isDirectFile(id, t) ? (
            <DownloadButton href={t.href} name={`Billing Baba for ${p.name}`} className="w-full">
              Download
            </DownloadButton>
          ) : t.internal ? (
            <Btn to={t.href} variant={t.ready ? 'violet' : 'ink'} arrow={false} className="w-full">
              {t.ready ? 'Download' : 'Get details'}
            </Btn>
          ) : (
            <Btn href={t.href} variant="violet" arrow={false} className="w-full">
              Download
            </Btn>
          )}
          <Link
            to={t.page}
            className="flex min-h-11 items-center justify-center text-[0.88rem] font-medium text-bb-mute underline-offset-4 hover:text-bb-v700 hover:underline max-sm:hidden"
          >
            Install guide{t.version ? ` · v${t.version}` : ''}
          </Link>
        </div>
      </div>
    </Reveal>
  );
}

export function PlatformGrid() {
  return (
    <div className="grid grid-cols-2 gap-3 sm:gap-4 lg:grid-cols-4">
      {PLATFORMS.map((p, i) => (
        <PlatformCard key={p.id} id={p.id} index={i} />
      ))}
    </div>
  );
}

/* ───────── Pricing cards ───────── */

export function PricingCards({ compact }: { compact?: boolean }) {
  return (
    <div className={cn('grid gap-3 sm:grid-cols-2 sm:gap-4 lg:grid-cols-4', compact && 'grid-cols-2')}>
      {PRICING.map((t, i) => (
        <Reveal key={t.months} delay={i * 0.07}>
          <div
            className={cn(
              'relative flex h-full flex-col rounded-[1.75rem] p-6',
              compact && 'max-sm:rounded-3xl max-sm:p-4',
              t.highlight
                ? 'bb-mesh-dusk text-white shadow-[0_40px_80px_-40px_rgb(99_56_224/80%)] ring-1 ring-white/10'
                : 'bb-card',
            )}
          >
            {t.note && (
              <span className={cn('absolute -top-3 left-6 inline-flex items-center gap-1 rounded-full bg-bb-marigold px-3 py-1 text-[0.72rem] font-bold uppercase tracking-wider text-bb-ink', compact && 'max-sm:left-auto max-sm:right-3 max-sm:-top-2.5 max-sm:px-2 max-sm:text-[0.6rem]')}>
                <Sparkle weight="fill" className="size-3" /> {t.note}
              </span>
            )}
            <div className={cn('font-display text-lg font-semibold tracking-[-0.02em]', !t.highlight && 'text-bb-ink')}>
              {t.label}
            </div>
            <div className="mt-5 flex items-baseline gap-2">
              <span className={cn('bb-num text-[2.9rem] font-bold leading-none tracking-[-0.05em]', compact && 'max-sm:text-[1.7rem]')}>{inr(finalPrice(t))}</span>
            </div>
            <div className={cn('mt-2 flex items-center gap-2 text-[0.88rem]', t.highlight ? 'text-white/60' : 'text-bb-mute')}>
              {t.discountPct > 0 ? (
                <>
                  <span className="bb-num line-through">{inr(t.original)}</span>
                  <span
                    className={cn(
                      'rounded-full px-2 py-0.5 text-[0.72rem] font-bold',
                      t.highlight ? 'bg-bb-marigold text-bb-ink' : 'bg-bb-leaf-soft text-bb-leaf',
                    )}
                  >
                    {t.discountPct}% off
                  </span>
                </>
              ) : (
                <span>Pay month to month</span>
              )}
            </div>
            <div
              className={cn(
                'mt-5 rounded-xl px-3.5 py-3 text-[0.88rem]',
                compact && 'max-sm:hidden',
                t.highlight ? 'bg-white/8 text-white/80' : 'bg-bb-paper text-bb-ink-2',
              )}
            >
              That works out to <b className="bb-num">{inr(perMonth(t))}</b> a month.
            </div>
            {!compact && (
              <ul className={cn('mt-5 flex flex-col gap-2.5 text-[0.9rem]', t.highlight ? 'text-white/85' : 'text-bb-ink-2')}>
                {['Billing, POS, inventory and GST reports', 'Cloud sync and backup', 'Email support'].map((x) => (
                  <li key={x} className="flex items-start gap-2.5">
                    <Check weight="bold" className={cn('mt-0.5 size-4 shrink-0', t.highlight ? 'text-bb-marigold' : 'text-bb-v600')} />
                    {x}
                  </li>
                ))}
              </ul>
            )}
            <div className="mt-auto pt-6">
              <Btn to="/download" variant={t.highlight ? 'marigold' : 'ink'} className="w-full">
                <span className={cn(compact && 'max-sm:hidden')}>Start with {t.label.toLowerCase()}</span>
                {compact && <span className="sm:hidden">Choose</span>}
              </Btn>
            </div>
          </div>
        </Reveal>
      ))}
    </div>
  );
}

/* ───────── FAQ ───────── */

function FaqItem({ item, open, onToggle }: { item: Faq; open: boolean; onToggle: () => void }) {
  return (
    <div className="border-b border-bb-ink/10 last:border-0">
      <button
        type="button"
        aria-expanded={open}
        onClick={onToggle}
        className="flex w-full items-center justify-between gap-6 py-5 text-left"
      >
        <span className="font-display text-[1.15rem] font-semibold tracking-[-0.025em] text-bb-ink sm:text-[1.3rem]">
          {item.q}
        </span>
        <span
          className={cn(
            'grid size-9 shrink-0 place-items-center rounded-full transition-colors',
            open ? 'bg-bb-v600 text-white' : 'bg-bb-paper text-bb-ink',
          )}
        >
          <CaretDown weight="bold" className={cn('size-4 transition-transform', open && 'rotate-180')} />
        </span>
      </button>
      <AnimatePresence initial={false}>
        {open && (
          <motion.div
            initial={{ height: 0, opacity: 0 }}
            animate={{ height: 'auto', opacity: 1 }}
            exit={{ height: 0, opacity: 0 }}
            transition={{ duration: 0.28, ease: [0.2, 0.7, 0.2, 1] }}
            className="overflow-hidden"
          >
            <p className="max-w-3xl pb-6 text-[1.02rem] leading-relaxed text-bb-mute">{item.a}</p>
          </motion.div>
        )}
      </AnimatePresence>
    </div>
  );
}

export function FaqList({ items = FAQS, mobileLimit }: { items?: Faq[]; mobileLimit?: number }) {
  const [open, setOpen] = useState<number | null>(0);
  return (
    <div className="bb-sheet px-5 py-2 sm:px-10">
      {items.map((f, i) => (
        <div key={f.q} className={mobileLimit !== undefined && i >= mobileLimit ? 'max-sm:hidden' : undefined}>
          <FaqItem item={f} open={open === i} onToggle={() => setOpen(open === i ? null : i)} />
        </div>
      ))}
    </div>
  );
}

/* ───────── Final CTA ───────── */

export function FinalCta({
  title = 'Your counter deserves better than a calculator.',
  lede = 'Download Billing Baba, add your items and send your first GST invoice today.',
}: {
  title?: string;
  lede?: string;
}) {
  return (
    <section className="px-3 sm:px-5">
      <div className="bb-mesh-violet bb-grain relative mx-auto max-w-[88rem] overflow-hidden rounded-[2rem] text-white sm:rounded-[2.75rem]">
        <div className="bb-container relative z-10 grid grid-cols-1 items-center gap-10 py-16 lg:grid-cols-[1.05fr_1fr] lg:py-24">
          <div className="flex flex-col items-start gap-6">
            <h2 className="bb-h2 text-balance">{title}</h2>
            <p className="max-w-lg text-lg text-white/80 max-sm:hidden">{lede}</p>
            <div className="flex flex-wrap items-center gap-3">
              <PrimaryDownload variant="white" className="max-sm:w-full" />
              <Btn to="/download" variant="ink" size="lg" className="max-sm:w-full">
                All platforms
              </Btn>
            </div>
            <div className="flex flex-wrap gap-2">
              {PLATFORMS.map((p) => (
                <Link
                  key={p.id}
                  to={`/download/${p.slug}`}
                  className="bb-glass-dark inline-flex items-center gap-2 rounded-full px-3.5 py-2 text-sm font-medium text-white/90 transition-colors hover:bg-white/15"
                >
                  <PlatformIcon id={p.id} className="size-4" />
                  {p.short}
                  <ArrowUpRight weight="bold" className="size-3 opacity-60" />
                </Link>
              ))}
            </div>
          </div>
          <div className="relative mx-auto w-full max-w-[34rem] max-sm:hidden lg:max-w-none">
            <div className="relative pr-[16%] pb-[10%]">
              <DesktopWindow>
                <DashboardScreen />
              </DesktopWindow>
              <div className="absolute -bottom-2 right-0 w-[30%] min-w-[7rem]">
                <PhoneFrame dark>
                  <MobileInvoice />
                </PhoneFrame>
              </div>
              <FloatChip className="-left-2 top-[8%] sm:-left-6" rotate={-3}>
                <span className="size-2 rounded-full bg-bb-leaf" /> Synced · 2 sec ago
              </FloatChip>
            </div>
          </div>
        </div>
      </div>
    </section>
  );
}
