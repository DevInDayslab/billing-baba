import {
  ArrowUpRight,
  Barcode,
  CheckCircle,
  Sparkle,
  Receipt,
  Star,
  WhatsappLogo,
  WifiSlash,
} from '@phosphor-icons/react';
import { AnimatePresence, motion } from 'motion/react';
import { useState } from 'react';
import { Link } from 'react-router-dom';
import { cn } from '@/lib/utils';
import { PrimaryDownload } from '../components/DownloadCta';
import { FeatureIcon, PlatformIcon } from '../components/icons';
import { OfflineDemo, PriceGuardDemo } from '../components/demos';
import { WhatsAppDemo } from '../components/WhatsAppDemo';
import { FaqList, FinalCta, PlatformGrid, PricingCards } from '../components/sections';
import { Btn, Eyebrow, Marquee, Reveal, SectionHead, Tile } from '../components/ui';
import { FEATURES, INDUSTRIES, PLATFORMS, aiNotifyHref } from '../data';
import { DesktopWindow, FloatChip, PhoneFrame, Scaled } from '../mocks';
import { SCREENS } from '../mocks';
import {
  DashboardScreen,
  MobileDashboard,
  MobileParties,
  PosScreen,
} from '../mocks/Screens';

/* ───────── Hero ───────── */

/** Glossy floating object that orbits the headline. */
function Orbit({
  className,
  rotate,
  delay = 0,
  children,
}: {
  className?: string;
  rotate: number;
  delay?: number;
  children: React.ReactNode;
}) {
  return (
    <div
      aria-hidden
      className={cn('absolute z-10 hidden animate-float xl:block', className)}
      style={{ ['--r' as string]: `${rotate}deg`, animationDelay: `${delay}s` }}
    >
      {children}
    </div>
  );
}

/** Big vector rupee sign, cropped by the panel edge. No font dependency. */
function RupeeMark({ className }: { className?: string }) {
  return (
    <svg aria-hidden viewBox="0 0 100 100" fill="none" className={className}>
      <defs>
        <linearGradient id="rupee-grad" x1="0" y1="0" x2="0" y2="1">
          <stop offset="0" stopColor="#5ac8fa" />
          <stop offset="0.5" stopColor="#6b8cff" />
          <stop offset="1" stopColor="#6338e0" />
        </linearGradient>
      </defs>
      <path
        d="M24 16H78M24 35H78M31 16H47C65 16 72 28 72 35C72 49 59 55 45 55H31L70 92"
        stroke="url(#rupee-grad)"
        strokeWidth="11"
        strokeLinecap="round"
        strokeLinejoin="round"
      />
    </svg>
  );
}

function GlassNote({
  icon,
  title,
  sub,
  className,
  rotate,
  delay,
}: {
  icon: React.ReactNode;
  title: string;
  sub: string;
  className?: string;
  rotate: number;
  delay?: number;
}) {
  return (
    <div
      className={cn(
        'bb-glass relative z-10 flex w-[min(21rem,94%)] animate-float items-center gap-3.5 rounded-[1.4rem] p-3.5 pr-5 [--r:calc(var(--r-d)*0.35)] lg:absolute lg:w-[min(21rem,88%)] lg:[--r:var(--r-d)]',
        className,
      )}
      style={{ ['--r-d' as string]: `${rotate}deg`, animationDelay: `${delay ?? 0}s` }}
    >
      {icon}
      <span className="leading-tight">
        <span className="block font-display text-[1.05rem] font-semibold tracking-[-0.025em] text-bb-ink">{title}</span>
        <span className="mt-0.5 block text-[0.84rem] text-bb-mute">{sub}</span>
      </span>
    </div>
  );
}

const SHORT_LABEL: Record<string, string> = {
  pos: 'Counter',
  invoicing: 'Invoices',
  inventory: 'Stock',
  parties: 'Udhaar',
  'gst-reports': 'GST',
  'offline-sync': 'Offline',
  'smart-pricing': 'Pricing',
  'whatsapp-ai': 'AI',
};

function Hero() {
  const tiles = ['pos', 'invoicing', 'inventory', 'parties', 'gst-reports', 'offline-sync', 'smart-pricing', 'whatsapp-ai']
    .map((slug) => FEATURES.find((f) => f.slug === slug)!)
    .filter(Boolean);
  const [active, setActive] = useState(0);
  const strip = [
    { icon: 'wifi-off', t: 'Works offline', d: 'Every bill is saved on the device first and syncs when you are back online.' },
    { icon: 'receipt', t: 'GST done right', d: 'CGST, SGST and IGST are applied for you, with invoices numbered in sequence.' },
    { icon: 'users', t: 'Know who owes you', d: 'A live ledger for every customer, with a WhatsApp reminder one tap away.' },
  ];
  return (
    <section className="px-3 pt-[5.5rem] sm:px-5 sm:pt-[6.5rem]">
      <div className="relative mx-auto max-w-[88rem] overflow-hidden rounded-[2rem] bg-white shadow-[0_30px_70px_-50px_rgb(50_26_143/35%)] max-sm:flex max-sm:flex-col max-sm:gap-3 max-sm:overflow-visible max-sm:rounded-none max-sm:bg-transparent max-sm:shadow-none sm:rounded-[2.75rem]">
        <div
          aria-hidden
          className="absolute inset-x-0 top-0 h-[34rem] bg-[radial-gradient(55%_70%_at_50%_0%,rgb(139_106_232/14%),transparent_70%),radial-gradient(35%_45%_at_0%_30%,rgb(90_200_250/12%),transparent_70%)] max-sm:hidden"
        />

        {/* Headline block */}
        <div className="bb-container relative z-10 flex flex-col items-center px-4 pb-4 pt-14 text-center max-sm:overflow-hidden max-sm:rounded-[2rem] max-sm:bg-white max-sm:pb-4 max-sm:pt-16 max-sm:shadow-[0_30px_60px_-44px_rgb(50_26_143/35%)] sm:pt-20 lg:pt-24">
          <div
            aria-hidden
            className="absolute inset-0 -z-10 bg-[radial-gradient(70%_45%_at_50%_0%,rgb(139_106_232/18%),transparent_72%),radial-gradient(50%_35%_at_0%_20%,rgb(90_200_250/14%),transparent_70%),radial-gradient(45%_30%_at_100%_8%,rgb(255_179_32/14%),transparent_70%)] sm:hidden"
          />
          {/* Phone-only floating objects around the headline */}
          <div aria-hidden className="absolute left-4 top-4 z-10 animate-float sm:hidden" style={{ ['--r' as string]: '-12deg' }}>
            <Tile tone="linear-gradient(160deg,#ffd45e,#ff9a1f)" shadow="rgb(255 154 31 / 55%)" size={46}>
              <span className="bb-num text-[1.5rem] font-bold leading-none text-white drop-shadow-[0_2px_0_rgb(0_0_0/15%)]">₹</span>
            </Tile>
          </div>
          <div aria-hidden className="absolute right-4 top-3 z-10 animate-float sm:hidden" style={{ ['--r' as string]: '10deg', animationDelay: '1.1s' }}>
            <Tile tone="linear-gradient(160deg,#58e08a,#18a24a)" shadow="rgb(24 162 74 / 55%)" size={42}>
              <WhatsappLogo weight="fill" className="size-6" />
            </Tile>
          </div>
          <Orbit className="left-[7%] top-[16%]" rotate={-12}>
            <Tile tone="linear-gradient(160deg,#ffd45e,#ff9a1f)" shadow="rgb(255 154 31 / 55%)" size={86}>
              <span className="bb-num text-[2.6rem] font-bold leading-none text-white drop-shadow-[0_2px_0_rgb(0_0_0/15%)]">₹</span>
            </Tile>
          </Orbit>
          <Orbit className="right-[8%] top-[13%]" rotate={10} delay={1.1}>
            <Tile tone="linear-gradient(160deg,#58e08a,#18a24a)" shadow="rgb(24 162 74 / 55%)" size={78}>
              <WhatsappLogo weight="fill" className="size-10" />
            </Tile>
          </Orbit>
          <Orbit className="left-[5%] top-[64%] xl:left-[10%] xl:top-[60%]" rotate={8} delay={2}>
            <Tile tone="linear-gradient(160deg,#4a4170,#15112b)" shadow="rgb(21 17 43 / 55%)" size={64}>
              <Barcode weight="bold" className="size-8" />
            </Tile>
          </Orbit>
          <Orbit className="right-[5%] top-[64%] xl:right-[8%] xl:top-[60%]" rotate={-7} delay={0.6}>
            <div className="w-[7.4rem] rounded-2xl bg-white p-3 shadow-[0_24px_40px_-20px_rgb(50_26_143/45%)] ring-1 ring-bb-ink/5">
              <div className="h-1.5 w-10 rounded bg-bb-v200" />
              <div className="mt-2 h-1.5 w-full rounded bg-bb-paper-2" />
              <div className="mt-1.5 h-1.5 w-4/5 rounded bg-bb-paper-2" />
              <div className="mt-3 flex items-end justify-between">
                <span className="bb-num text-[0.95rem] font-bold">₹4,250</span>
                <span className="bb-stamp -rotate-12 !text-[0.7rem]">Paid</span>
              </div>
            </div>
          </Orbit>

          <Reveal className="hidden sm:block">
            <Link
              to="/download"
              className="group inline-flex items-center gap-2 rounded-full border border-bb-ink/10 bg-white py-1.5 pl-1.5 pr-4 text-[0.88rem] font-medium text-bb-ink-2 shadow-[0_1px_2px_rgb(21_17_43/6%)] transition-colors hover:border-bb-v400"
            >
              <span className="rounded-full bg-bb-v600 px-2.5 py-1 text-[0.72rem] font-bold uppercase tracking-wider text-white">New</span>
              <span className="text-left">Now on Windows, Mac, Android and iPhone</span>
              <ArrowUpRight weight="bold" className="size-3.5 shrink-0 text-bb-mute transition-transform group-hover:-translate-y-0.5 group-hover:translate-x-0.5" />
            </Link>
          </Reveal>
          <Reveal delay={0.06}>
            <h1 className="bb-h1 max-w-[15ch] text-balance text-bb-ink sm:mt-7">
              The billing app that never goes offline.
            </h1>
          </Reveal>
          <Reveal delay={0.12}>
            <p className="bb-lede mx-auto mt-6 max-w-xl text-pretty sm:mt-7">
              <span className="sm:hidden">Offline-first GST billing, POS and stock for Indian stores.</span>
              <span className="hidden sm:inline">
                GST invoices, POS, stock and udhaar in one app for Indian stores. It keeps working when the internet doesn’t, and syncs when it’s back.
              </span>
            </p>
          </Reveal>
          <Reveal
            delay={0.18}
            className="mt-8 flex w-full max-w-sm flex-col items-stretch gap-3 sm:mt-9 sm:w-auto sm:max-w-none sm:flex-row sm:flex-wrap sm:items-center sm:justify-center"
          >
            <PrimaryDownload variant="ink" className="w-full sm:w-auto" />
            <Btn to="#showcase" variant="white" size="lg" arrow={false} className="border border-bb-ink/10 max-sm:hidden sm:w-auto">
              See it in action
            </Btn>
          </Reveal>

          {/* Phone-only product stage */}
          <Reveal y={30} delay={0.24} className="mt-9 w-full sm:hidden">
            <div className="bb-stage relative mx-auto h-[22rem] w-full overflow-hidden rounded-[1.75rem]">
              <div
                aria-hidden
                className="pointer-events-none absolute inset-x-0 bottom-[-0.1em] select-none text-center font-display text-[5.4rem] font-bold leading-[0.8] tracking-[-0.06em] text-white/60"
              >
                BILLING
              </div>
              <div className="absolute left-1/2 top-9 w-[10.75rem] -translate-x-1/2">
                <PhoneFrame>
                  <MobileDashboard />
                </PhoneFrame>
              </div>
              <FloatChip className="left-2 top-5 !gap-2 !px-2.5 !py-2 !text-[0.72rem]" rotate={-5}>
                <span className="grid size-6 place-items-center rounded-full bg-[#fff3e0] text-[#b45309]">
                  <WifiSlash weight="bold" className="size-3.5" />
                </span>
                <span className="text-left leading-tight">
                  Offline · 3 bills saved
                  <span className="block text-[0.62rem] font-normal text-bb-mute">Syncs when online</span>
                </span>
              </FloatChip>
              <FloatChip className="right-2 top-[40%] !gap-2 !px-2.5 !py-2 !text-[0.72rem]" delay={1.2} rotate={5}>
                <span className="grid size-6 place-items-center rounded-full bg-[#25d366] text-white">
                  <WhatsappLogo weight="fill" className="size-3.5" />
                </span>
                <span className="text-left leading-tight">
                  Reminder sent
                  <span className="block text-[0.62rem] font-normal text-bb-mute">₹5,000 · Sharma</span>
                </span>
              </FloatChip>
              <FloatChip className="bottom-6 left-3 !gap-2 !px-2.5 !py-2 !text-[0.72rem]" delay={2.1} rotate={-3}>
                <span className="grid size-6 place-items-center rounded-full bg-bb-v100 text-bb-v700">
                  <Receipt weight="fill" className="size-3.5" />
                </span>
                <span className="text-left leading-tight">
                  INV-2042 · Paid
                  <span className="block text-[0.62rem] font-normal text-bb-mute">₹4,250 · UPI</span>
                </span>
              </FloatChip>
            </div>
          </Reveal>
        </div>

        {/* Dock + panel */}
        <div className="relative z-10 px-3 pb-3 max-sm:rounded-[2rem] max-sm:bg-white max-sm:pb-4 max-sm:pt-1 max-sm:shadow-[0_30px_60px_-44px_rgb(50_26_143/30%)] sm:px-6 sm:pb-6">
          {/* Mobile: every feature in a tidy grid, no scrolling */}
          <div className="mx-auto mt-6 sm:hidden">
            <p className="bb-eyebrow mb-3 text-center text-bb-mute">Everything in one app</p>
            <div className="grid grid-cols-4 gap-x-1 gap-y-4 rounded-[1.75rem] border border-bb-ink/5 bg-white px-2 py-4 shadow-[0_20px_40px_-26px_rgb(50_26_143/35%)]">
              {tiles.map((f) => (
                <Link
                  key={f.slug}
                  to={`/features/${f.slug}`}
                  aria-label={f.title}
                  className="relative flex flex-col items-center gap-2 rounded-2xl py-1 transition-transform active:scale-95"
                >
                  <Tile tone={f.tone} shadow={f.shadow} size={52}>
                    <FeatureIcon name={f.icon} className="size-6" />
                  </Tile>
                  {f.soon && (
                    <span className="absolute right-0.5 top-0 rounded-full bg-bb-marigold px-1.5 py-0.5 text-[0.56rem] font-bold uppercase tracking-wider text-bb-ink shadow-sm">
                      Soon
                    </span>
                  )}
                  <span className="text-[0.75rem] font-medium leading-none text-bb-ink-2">{SHORT_LABEL[f.slug] ?? f.title}</span>
                </Link>
              ))}
            </div>
          </div>

          <div className="relative z-20 mx-auto -mb-8 mt-20 hidden w-fit max-w-full flex-col items-center sm:mt-28 sm:flex">
            <span className="mb-2 rounded-full border border-bb-ink/10 bg-white px-3 py-1.5 text-[0.78rem] font-medium text-bb-ink-2 shadow-[0_6px_14px_-8px_rgb(21_17_43/30%)]">
              {tiles[active].title}
              {tiles[active].soon ? ' · Coming soon' : ''}
            </span>
            <div className="scrollbar-none flex max-w-full gap-2.5 overflow-x-auto rounded-[1.75rem] border border-bb-ink/5 bg-white p-2.5 shadow-[0_20px_40px_-24px_rgb(50_26_143/35%)] sm:gap-3">
              {tiles.map((f, i) => (
                <Link
                  key={f.slug}
                  to={`/features/${f.slug}`}
                  onMouseEnter={() => setActive(i)}
                  onFocus={() => setActive(i)}
                  aria-label={f.title}
                  className={cn(
                    'relative shrink-0 rounded-[1.3rem] p-1 transition-all duration-200 hover:-translate-y-1',
                    i === active ? 'bg-bb-v50 ring-1 ring-bb-v200' : '',
                  )}
                >
                  <Tile tone={f.tone} shadow={f.shadow} size={58}>
                    <FeatureIcon name={f.icon} className="size-7" />
                  </Tile>
                  {f.soon && (
                    <span className="absolute -right-1.5 -top-2 rounded-full bg-bb-marigold px-1.5 py-0.5 text-[0.6rem] font-bold uppercase tracking-wider text-bb-ink shadow-sm">
                      Soon
                    </span>
                  )}
                </Link>
              ))}
            </div>
          </div>

          <Reveal y={40} delay={0.1} className="mt-5 sm:mt-0">
            <div className="relative mx-auto max-w-[78rem] overflow-hidden rounded-[1.75rem] bg-[linear-gradient(135deg,#f6f8ff_0%,#eef4ff_48%,#f5f0ff_100%)] ring-1 ring-bb-ink/5 sm:rounded-[2.5rem]">
              <div className="grid grid-cols-1 lg:grid-cols-[0.9fr_1.1fr]">
                {/* Copy */}
                <div className="relative z-10 flex flex-col items-start gap-5 px-6 pb-6 pt-8 sm:px-12 sm:pb-16 sm:pt-28">
                  <span className="rounded-full border border-bb-ink/10 bg-white px-3.5 py-1.5 text-[0.82rem] font-medium text-bb-ink-2">
                    Billing Baba · Counter
                  </span>
                  <h2 className="bb-display text-[clamp(1.9rem,3.6vw,3rem)] text-balance text-bb-ink">
                    Turning every walk-in into a GST invoice in seconds.
                  </h2>
                  <p className="max-w-md text-[1.02rem] leading-relaxed text-bb-mute max-sm:hidden">
                    Scan, tap, charge. Stock, ledger and tax update by themselves, so month-end is a report, not a project.
                  </p>
                  <Btn to="/features/pos" variant="ink" className="w-full sm:w-auto">
                    Explore the counter
                  </Btn>
                </div>

                {/* Visual */}
                <div className="relative flex flex-col gap-4 overflow-hidden px-5 pb-8 pt-2 sm:px-8 lg:block lg:min-h-[31rem] lg:p-0">
                  <div
                    aria-hidden
                    className="absolute -right-10 top-12 w-[125%] opacity-[0.3] blur-[1.5px] lg:opacity-[0.5] [mask-image:radial-gradient(110%_95%_at_78%_45%,#000_18%,transparent_62%)] sm:w-[112%]"
                  >
                    <Scaled width={1000} height={620}>
                      <DashboardScreen />
                    </Scaled>
                  </div>
                  <RupeeMark className="pointer-events-none absolute -bottom-[6%] -right-[6%] w-[58%] opacity-60 lg:-bottom-[16%] lg:right-[4%] lg:w-[min(20rem,62%)] lg:opacity-95" />
                  <GlassNote
                    className="self-start lg:left-[5%] lg:top-[17%]"
                    rotate={-6}
                    icon={
                      <Tile tone="linear-gradient(160deg,#9b8cff,#6338e0)" shadow="rgb(99 56 224 / 55%)" size={46}>
                        <Receipt weight="fill" className="size-6" />
                      </Tile>
                    }
                    title="INV-2042 · Paid"
                    sub="₹4,250 · Ramesh Kirana · UPI"
                  />
                  <GlassNote
                    className="self-end lg:right-[3%] lg:top-[44%]"
                    rotate={7}
                    delay={1.2}
                    icon={
                      <Tile tone="linear-gradient(160deg,#58e08a,#18a24a)" shadow="rgb(24 162 74 / 55%)" size={46}>
                        <WhatsappLogo weight="fill" className="size-6" />
                      </Tile>
                    }
                    title="Reminder sent"
                    sub="₹5,000 due · Sharma Jewellers"
                  />
                  <GlassNote
                    className="self-start max-sm:hidden sm:ml-6 lg:bottom-[8%] lg:left-[9%] lg:ml-0"
                    rotate={-3}
                    delay={2.2}
                    icon={
                      <Tile tone="linear-gradient(160deg,#ffd45e,#ff9a1f)" shadow="rgb(255 154 31 / 55%)" size={46}>
                        <WifiSlash weight="bold" className="size-6" />
                      </Tile>
                    }
                    title="Offline · 3 bills saved"
                    sub="Syncing the moment you reconnect"
                  />
                </div>
              </div>
            </div>
          </Reveal>

          <div className="mx-auto mt-8 grid max-w-[78rem] grid-cols-1 gap-6 px-2 pb-4 sm:mt-10 sm:px-6 md:grid-cols-3 md:gap-0">
            {strip.map((x, i) => (
              <Reveal key={x.t} delay={i * 0.07} className={cn('flex flex-row items-start gap-4 max-sm:items-center md:flex-col md:gap-3 md:px-8', i > 0 && 'md:border-l md:border-bb-ink/10')}>
                <span className="grid size-11 shrink-0 place-items-center rounded-full bg-white text-bb-v600 shadow-[0_6px_14px_-6px_rgb(21_17_43/25%)] ring-1 ring-bb-ink/5">
                  <FeatureIcon name={x.icon} className="size-5" />
                </span>
                <div className="flex flex-col gap-1.5 md:gap-3">
                  <h3 className="font-display text-[1.1rem] font-semibold tracking-[-0.025em]">{x.t}</h3>
                  <p className="text-[0.95rem] leading-relaxed text-bb-mute max-sm:hidden">{x.d}</p>
                </div>
              </Reveal>
            ))}
          </div>
        </div>
      </div>
    </section>
  );
}

/* ───────── Platform strip + capability marquee ───────── */

function PlatformStrip() {
  return (
    <section className="bb-container pt-8 sm:pt-10">
      <div className="flex flex-col items-center justify-between gap-5 sm:flex-row">
        <p className="bb-eyebrow text-bb-mute">One account · four platforms</p>
        <ul className="flex flex-wrap items-center justify-center gap-2.5">
          {PLATFORMS.map((p) => (
            <li key={p.id}>
              <Link
                to={`/download/${p.slug}`}
                className="group flex min-h-11 items-center gap-2 rounded-full border border-bb-ink/10 bg-white px-4 py-2.5 font-display text-[0.95rem] font-semibold tracking-[-0.02em] transition-all hover:-translate-y-0.5 hover:border-bb-v400 hover:shadow-[0_14px_24px_-16px_rgb(99_56_224/60%)]"
              >
                <PlatformIcon id={p.id} className="size-[1.15rem] text-bb-v600" />
                {p.name}
                <ArrowUpRight weight="bold" className="size-3.5 text-bb-mute transition-transform group-hover:translate-x-0.5 group-hover:-translate-y-0.5" />
              </Link>
            </li>
          ))}
        </ul>
      </div>
    </section>
  );
}

const WORDS = [
  'GST invoices',
  'Barcode billing',
  'Udhaar ledger',
  'Low-stock alerts',
  'Works offline',
  'WhatsApp AI, soon',
  'Tier pricing',
  'WhatsApp reminders',
  'GST reports',
  'Cloud backup',
  'Day book',
  'Multi-unit stock',
  'Price history',
];

function CapabilityMarquee() {
  return (
    <section className="py-10 sm:py-14" aria-label="What it does">
      <Marquee slow>
        {WORDS.map((w) => (
          <span
            key={w}
            className="flex items-center gap-4 whitespace-nowrap font-display text-[1.6rem] font-semibold tracking-[-0.04em] text-bb-ink/80 sm:text-[2.2rem]"
          >
            {w}
            <Star weight="fill" className="size-5 text-bb-marigold" />
          </span>
        ))}
      </Marquee>
    </section>
  );
}

/* ───────── Offline story ───────── */

function OfflineStory() {
  return (
    <section className="px-3 max-sm:hidden sm:px-5" id="offline">
      <div className="bb-mesh-dusk bb-grain relative mx-auto max-w-[88rem] overflow-hidden rounded-[2rem] sm:rounded-[2.75rem]">
        <div className="bb-container relative z-10 grid grid-cols-1 items-center gap-12 py-16 lg:grid-cols-[1fr_1.05fr] lg:py-24">
          <div className="flex flex-col items-start gap-6 text-white">
            <Eyebrow dark>Offline-first</Eyebrow>
            <h2 className="bb-h2 text-balance">
              Pull the plug. <span className="text-bb-marigold">Keep selling.</span>
            </h2>
            <p className="max-w-lg text-lg leading-relaxed text-white/70">
              Cloud-only billing stops the moment your router does. Billing Baba keeps a full database on every device,
              so power cuts, patchy 4G and dead zones are somebody else’s problem. Everything catches up on its own.
            </p>
            <ul className="mt-1 flex flex-col gap-3 text-white/85">
              {[
                'Every bill is saved on the device first',
                'Syncs to the cloud and your other devices when you are back online',
                'A status light always tells you where you stand',
              ].map((t) => (
                <li key={t} className="flex items-start gap-3">
                  <CheckCircle weight="fill" className="mt-0.5 size-5 shrink-0 text-bb-marigold" />
                  {t}
                </li>
              ))}
            </ul>
            <Btn to="/features/offline-sync" variant="white">
              How sync works
            </Btn>
          </div>
          <Reveal y={30}>
            <OfflineDemo />
          </Reveal>
        </div>
      </div>
    </section>
  );
}

/* ───────── Feature bento ───────── */

function Bento() {
  const [pos, parties, invoicing, inventory, gst] = ['pos', 'parties', 'invoicing', 'inventory', 'gst-reports'].map(
    (s) => FEATURES.find((f) => f.slug === s)!,
  );
  const Head = ({ f, dark }: { f: (typeof FEATURES)[number]; dark?: boolean }) => (
    <div className="flex flex-col gap-3">
      <Tile tone={f.tone} shadow={f.shadow} size={48}>
        <FeatureIcon name={f.icon} className="size-6" />
      </Tile>
      <h3 className={cn('bb-h3', dark && 'text-white')}>{f.title}</h3>
      <p className={cn('max-w-md text-[0.98rem] leading-relaxed max-sm:hidden', dark ? 'text-white/70' : 'text-bb-mute')}>{f.summary}</p>
    </div>
  );
  const More = ({ slug, dark }: { slug: string; dark?: boolean }) => (
    <Link
      to={`/features/${slug}`}
      className={cn(
        'mt-3 inline-flex min-h-11 items-center gap-1.5 font-display text-[0.95rem] font-semibold tracking-[-0.01em]',
        dark ? 'text-bb-marigold' : 'text-bb-v700',
      )}
    >
      Learn more <ArrowUpRight weight="bold" className="size-4" />
    </Link>
  );

  return (
    <section className="bb-section" id="features">
      <div className="bb-container">
        <SectionHead
          eyebrow="Everything the counter needs"
          title={
            <>
              One app for the <span className="bb-hl">whole store</span>.
            </>
          }
          lede="Billing, stock, udhaar and GST were never meant to live in four different tools. Here they are in one, and it all works offline."
        />
        <div className="mt-12 grid grid-cols-1 gap-4 lg:grid-cols-6">
          <Reveal className="lg:col-span-4">
            <div className="bb-sheet relative flex h-full flex-col overflow-hidden p-6 sm:p-8">
              <Head f={pos} />
              <More slug={pos.slug} />
              <div className="relative mt-6 -mb-16 translate-x-[8%] max-sm:hidden sm:-mb-24">
                <DesktopWindow>
                  <PosScreen />
                </DesktopWindow>
              </div>
            </div>
          </Reveal>
          <Reveal className="lg:col-span-2" delay={0.08}>
            <div className="bb-sheet relative flex h-full flex-col overflow-hidden bg-[linear-gradient(180deg,#fff_0%,#f5f1ff_100%)] p-6 sm:p-8">
              <Head f={parties} />
              <More slug={parties.slug} />
              <div className="mx-auto mt-6 -mb-28 w-[72%] max-w-[16rem]">
                <PhoneFrame>
                  <MobileParties />
                </PhoneFrame>
              </div>
            </div>
          </Reveal>

          <Reveal className="lg:col-span-2" delay={0.04}>
            <div className="bb-sheet h-full p-6 sm:p-8">
              <Head f={invoicing} />
              <More slug={invoicing.slug} />
              <div className="mt-6 flex flex-wrap gap-2 max-sm:hidden">
                {['Tax invoice', 'Estimate', 'Challan', 'Credit note'].map((c) => (
                  <span key={c} className="rounded-full bg-bb-paper px-3 py-1.5 text-[0.82rem] font-semibold text-bb-ink-2">
                    {c}
                  </span>
                ))}
              </div>
            </div>
          </Reveal>
          <Reveal className="lg:col-span-2" delay={0.08}>
            <div className="bb-sheet h-full p-6 sm:p-8">
              <Head f={inventory} />
              <More slug={inventory.slug} />
              <div className="mt-6 flex items-center gap-3 rounded-2xl bg-bb-marigold-soft/60 p-3.5 text-[0.9rem] font-semibold text-[#8a5a00] max-sm:hidden">
                <span className="bb-stamp !text-[0.8rem] !text-bb-vermilion">Low</span>
                Aashirvaad Atta 10kg is running out
              </div>
            </div>
          </Reveal>
          <Reveal className="lg:col-span-2" delay={0.12}>
            <div className="bb-mesh-violet bb-grain relative h-full overflow-hidden rounded-[2rem] p-6 text-white sm:rounded-[2.75rem] sm:p-8">
              <Head f={gst} dark />
              <More slug={gst.slug} dark />
              <div className="bb-num mt-6 text-[2.6rem] font-bold leading-none tracking-[-0.05em]">₹69,053</div>
              <div className="mt-1 text-[0.85rem] text-white/70">tax collected this month, traced to every invoice</div>
            </div>
          </Reveal>
        </div>
        <div className="mt-8 flex justify-center">
          <Btn to="/features" variant="ink" size="lg">
            Explore all features
          </Btn>
        </div>
      </div>
    </section>
  );
}

/* ───────── WhatsApp AI (coming soon) ───────── */

function AiSection() {
  return (
    <section className="px-3 sm:mt-16 sm:px-5 lg:mt-28" id="whatsapp-ai">
      <div className="bb-mesh-dusk bb-grain relative mx-auto max-w-[88rem] overflow-hidden rounded-[2rem] sm:rounded-[2.75rem]">
        <div
          aria-hidden
          className="absolute inset-0 bg-[radial-gradient(45%_55%_at_88%_55%,rgb(37_211_102/22%),transparent_70%),radial-gradient(35%_45%_at_5%_0%,rgb(37_211_102/10%),transparent_70%)]"
        />
        <div className="bb-container relative z-10 grid grid-cols-1 items-center gap-12 py-16 lg:grid-cols-[1fr_1.05fr] lg:py-24">
          <div className="flex flex-col items-start gap-6 text-white">
            <span className="inline-flex items-center gap-2 rounded-full border border-[#25d366]/40 bg-[#25d366]/10 px-3 py-1.5 font-mono text-[0.72rem] font-medium uppercase tracking-[0.1em] text-[#7df0a8]">
              <Sparkle weight="fill" className="size-3.5" /> Coming soon
            </span>
            <h2 className="bb-h2 text-balance">
              Run your store from a <span className="text-[#25d366]">WhatsApp</span> chat.
            </h2>
            <p className="max-w-lg text-lg leading-relaxed text-white/70 max-sm:hidden">
              Snap a purchase bill. Ask how today went. Check who still owes you. Just message Billing Baba AI the way you
              message a person, and it does the work in your app.
            </p>
            <ul className="flex flex-col gap-3 text-white/85">
              {[
                'Upload a purchase bill and it fills in the items for you',
                'Ask for reports in plain Hindi or English',
                'Nothing is saved until you confirm',
              ].map((t) => (
                <li key={t} className="flex items-start gap-3">
                  <CheckCircle weight="fill" className="mt-0.5 size-5 shrink-0 text-[#25d366]" />
                  {t}
                </li>
              ))}
            </ul>
            <div className="flex flex-wrap items-center gap-3">
              <Btn href={aiNotifyHref} variant="marigold" size="lg" arrow={false} className="max-sm:w-full" icon={<Sparkle weight="fill" className="size-5" />}>
                Notify me when it’s live
              </Btn>
              <Btn to="/features/whatsapp-ai" variant="ink" size="lg" className="border border-white/15 max-sm:hidden">
                How it will work
              </Btn>
            </div>
          </div>
          <Reveal y={30}>
            <WhatsAppDemo dark />
          </Reveal>
        </div>
      </div>
    </section>
  );
}

/* ───────── Smart pricing ───────── */

function SmartPricing() {
  return (
    <section className="bb-section pt-0">
      <div className="bb-container grid grid-cols-1 items-center gap-12 lg:grid-cols-[1fr_1.05fr]">
        <div className="flex flex-col items-start gap-6">
          <Eyebrow>Only in Billing Baba</Eyebrow>
          <h2 className="bb-h2 text-balance">
            End the “but last time it was <span className="bb-hl">cheaper</span>” argument.
          </h2>
          <p className="bb-lede max-w-lg max-sm:hidden">
            Give each kind of customer their own price. Billing Baba applies it automatically, logs every change, and
            warns your staff when a bill does not match what that customer paid before.
          </p>
          <ul className="flex flex-col gap-3 text-bb-ink-2 max-sm:hidden">
            {['Tier prices for walk-ins, regulars and wholesalers', 'Price history you can show a complaining customer', 'A guard that stops two different rates for one customer'].map((t) => (
              <li key={t} className="flex items-start gap-3">
                <CheckCircle weight="fill" className="mt-0.5 size-5 shrink-0 text-bb-v600" />
                {t}
              </li>
            ))}
          </ul>
          <Btn to="/features/smart-pricing" variant="ink" className="max-sm:hidden">
            See smart pricing
          </Btn>
        </div>
        <Reveal y={30}>
          <PriceGuardDemo />
        </Reveal>
      </div>
    </section>
  );
}

/* ───────── Tabbed showcase ───────── */

const TABS = [
  { id: 'pos', label: 'Counter', blurb: 'Scan, tap, charge. A checkout your staff can run without looking.' },
  { id: 'inventory', label: 'Stock', blurb: 'Units, locations and low-stock alerts, always up to date.' },
  { id: 'parties', label: 'Udhaar', blurb: 'Every ledger, every due, one tap to send a reminder.' },
  { id: 'gst', label: 'GST', blurb: 'Return-ready reports built from the bills you already made.' },
  { id: 'reports', label: 'Reports', blurb: 'Profit, day book and stock value without a spreadsheet.' },
] as const;

function Showcase() {
  const [tab, setTab] = useState<(typeof TABS)[number]['id']>('pos');
  const Screen = SCREENS[tab];
  return (
    <section className="px-3 max-sm:hidden sm:px-5" id="showcase">
      <div className="bb-sheet relative mx-auto max-w-[88rem] overflow-hidden py-14 sm:py-20">
        <div className="bb-container">
          <SectionHead
            eyebrow="See it in action"
            title={
              <>
                Built for the rush hour.
              </>
            }
            lede="Pick a part of your day and see how Billing Baba handles it."
          />
          <div className="mt-10 flex flex-wrap justify-center gap-2" role="tablist">
            {TABS.map((t) => (
              <button
                key={t.id}
                role="tab"
                aria-selected={tab === t.id}
                type="button"
                onClick={() => setTab(t.id)}
                className={cn(
                  'rounded-full px-5 py-2.5 font-display text-[1rem] font-semibold tracking-[-0.02em] transition-all',
                  tab === t.id
                    ? 'bg-bb-ink text-white shadow-[0_14px_26px_-14px_rgb(21_17_43/70%)]'
                    : 'bg-bb-paper text-bb-ink-2 hover:bg-bb-v50',
                )}
              >
                {t.label}
              </button>
            ))}
          </div>
          <p className="mx-auto mt-5 max-w-lg text-center text-bb-mute">{TABS.find((t) => t.id === tab)!.blurb}</p>
          <div className="bb-mesh-soft mx-auto mt-10 max-w-[62rem] rounded-[2rem] p-3 sm:p-8">
            <AnimatePresence mode="wait">
              <motion.div
                key={tab}
                initial={{ opacity: 0, y: 14, scale: 0.985 }}
                animate={{ opacity: 1, y: 0, scale: 1 }}
                exit={{ opacity: 0, y: -8 }}
                transition={{ duration: 0.28 }}
              >
                <DesktopWindow>
                  <Screen />
                </DesktopWindow>
              </motion.div>
            </AnimatePresence>
          </div>
        </div>
      </div>
    </section>
  );
}

/* ───────── How it works ───────── */

function HowItWorks() {
  const steps = [
    { n: '01', t: 'Download and sign in', d: 'Install on your counter PC or Mac, or grab the phone app. One account works everywhere.' },
    { n: '02', t: 'Bring in your catalogue', d: 'Import items and customers from Excel, set your tax details and add your logo.' },
    { n: '03', t: 'Start billing', d: 'Create your first GST invoice, share it, and watch the ledger update by itself.' },
  ];
  return (
    <section className="bb-section max-sm:hidden">
      <div className="bb-container">
        <SectionHead eyebrow="Getting started" title={<>Up and billing in an afternoon.</>} />
        <ol className="mt-12 grid gap-4 lg:grid-cols-3">
          {steps.map((s, i) => (
            <Reveal as="li" key={s.n} delay={i * 0.08}>
              <div className="bb-card relative h-full overflow-hidden p-7">
                <span className="bb-num absolute -right-2 -top-6 select-none text-[8rem] font-bold leading-none text-bb-v100/80">
                  {s.n}
                </span>
                <div className="relative">
                  <div className="bb-num text-sm font-semibold text-bb-v600">STEP {s.n}</div>
                  <h3 className="bb-h3 mt-14">{s.t}</h3>
                  <p className="mt-3 text-bb-mute">{s.d}</p>
                </div>
              </div>
            </Reveal>
          ))}
        </ol>
      </div>
    </section>
  );
}

/* ───────── Industries ───────── */

function Industries() {
  return (
    <section className="bb-section pt-0">
      <div className="bb-container">
        <SectionHead
          eyebrow="Who it’s for"
          title={<>Whatever you sell, it bills.</>}
          lede="From a corner kirana to a wholesale godown, the counter looks different but the problems do not."
        />
        <div className="mt-10 grid grid-cols-2 gap-3 sm:mt-12 sm:gap-4 lg:grid-cols-4">
          {INDUSTRIES.map((i, idx) => (
            <Reveal key={i.slug} delay={idx * 0.06}>
              <Link
                to={`/for/${i.slug}`}
                className="bb-card group flex h-full flex-col gap-3 p-4 transition-all sm:gap-4 sm:p-6 duration-300 hover:-translate-y-1 hover:shadow-[0_30px_50px_-30px_rgb(99_56_224/45%)]"
              >
                <span className="grid size-14 place-items-center rounded-2xl bg-bb-paper text-3xl">{i.emoji}</span>
                <div>
                  <h3 className="bb-h3 max-sm:!text-[1.05rem]">{i.name}</h3>
                  <p className="mt-2 text-[0.95rem] leading-relaxed text-bb-mute max-sm:hidden">{i.headline}</p>
                </div>
                <div className="mt-auto flex flex-wrap gap-1.5 max-sm:hidden">
                  {i.uses.slice(0, 3).map((u) => (
                    <span key={u} className="rounded-full bg-bb-v50 px-2.5 py-1 text-[0.74rem] font-semibold text-bb-v700">
                      {u}
                    </span>
                  ))}
                </div>
              </Link>
            </Reveal>
          ))}
        </div>
      </div>
    </section>
  );
}

/* ───────── Page ───────── */

export function HomePage() {
  return (
    <>
      <Hero />
      <PlatformStrip />
      <CapabilityMarquee />
      <OfflineStory />
      <AiSection />
      <Bento />
      <SmartPricing />
      <Showcase />
      <HowItWorks />
      <Industries />

      <section className="bb-section pt-0" id="download">
        <div className="bb-container">
          <SectionHead
            eyebrow="Download"
            title={<>Put it on every device.</>}
            lede="Install on the counter, the godown and your pocket. Sign in once and your data follows you."
          />
          <div className="mt-12">
            <PlatformGrid />
          </div>
        </div>
      </section>

      <section className="bb-section pt-0" id="pricing">
        <div className="bb-container">
          <SectionHead
            eyebrow="Pricing"
            title={<>Pay for the time you need. Save on longer.</>}
            lede="Simple plans by duration. The longer you commit, the less you pay each month."
          />
          <div className="mt-12">
            <PricingCards compact />
          </div>
          <div className="mt-8 flex justify-center">
            <Btn to="/pricing" variant="outline" size="lg">
              See pricing details
            </Btn>
          </div>
        </div>
      </section>

      <section className="bb-section pt-0" id="faq">
        <div className="bb-container">
          <SectionHead eyebrow="FAQ" title="Questions, answered." />
          <div className="mx-auto mt-10 max-w-4xl">
            <FaqList mobileLimit={4} />
          </div>
        </div>
      </section>

      <FinalCta />
      <div className="h-3 sm:h-5" />
    </>
  );
}
