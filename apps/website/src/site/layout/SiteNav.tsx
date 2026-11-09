import { CaretDown, List, X } from '@phosphor-icons/react';
import { AnimatePresence, motion } from 'motion/react';
import { useEffect, useRef, useState } from 'react';
import { Link, NavLink, useLocation } from 'react-router-dom';
import { cn } from '@/lib/utils';
import { FeatureIcon, PlatformIcon } from '../components/icons';
import { Tile } from '../components/ui';
import { FEATURES, INDUSTRIES, NAV_LINKS, PLATFORMS } from '../data';
import { PrimaryDownload } from '../components/DownloadCta';

export function Logo({ className, light }: { className?: string; light?: boolean }) {
  return (
    <Link to="/" className={cn('flex items-center gap-2.5', className)} aria-label="Billing Baba home">
      <span className="grid size-10 place-items-center overflow-hidden rounded-[0.85rem] bg-white shadow-[0_6px_14px_-6px_rgb(21_17_43/45%)] ring-1 ring-bb-ink/10">
        <img src="/brand/logo.png" alt="" width={40} height={40} className="size-full scale-[1.12] object-contain" />
      </span>
      <span
        className={cn(
          'font-display text-[1.28rem] font-bold tracking-[-0.04em]',
          light ? 'text-white' : 'text-bb-ink',
        )}
      >
        Billing Baba
      </span>
    </Link>
  );
}

type MenuId = 'features' | 'industries' | 'download';

function Panel({ id, onNavigate }: { id: MenuId; onNavigate: () => void }) {
  if (id === 'features') {
    return (
      <div className="grid w-[min(52rem,92vw)] grid-cols-2 gap-1 p-3">
        {FEATURES.map((f) => (
          <Link
            key={f.slug}
            to={`/features/${f.slug}`}
            onClick={onNavigate}
            className="group flex items-start gap-3 rounded-2xl p-3 transition-colors hover:bg-bb-v50"
          >
            <Tile tone={f.tone} shadow={f.shadow} size={40}>
              <FeatureIcon name={f.icon} className="size-5" />
            </Tile>
            <span className="flex flex-col">
              <span className="flex items-center gap-2 font-display text-[0.98rem] font-semibold tracking-[-0.02em] text-bb-ink">
                {f.title}
                {f.soon && (
                  <span className="rounded-full bg-bb-marigold-soft px-2 py-0.5 font-sans text-[0.62rem] font-bold uppercase tracking-wider text-[#8a5a00]">
                    Soon
                  </span>
                )}
              </span>
              <span className="line-clamp-2 text-[0.82rem] leading-snug text-bb-mute">{f.summary}</span>
            </span>
          </Link>
        ))}
      </div>
    );
  }
  if (id === 'industries') {
    return (
      <div className="grid w-[min(30rem,92vw)] gap-1 p-3">
        {INDUSTRIES.map((i) => (
          <Link
            key={i.slug}
            to={`/for/${i.slug}`}
            onClick={onNavigate}
            className="flex items-center gap-3 rounded-2xl p-3 transition-colors hover:bg-bb-v50"
          >
            <span className="grid size-10 place-items-center rounded-xl bg-bb-paper text-xl">{i.emoji}</span>
            <span className="flex flex-col">
              <span className="font-display font-semibold tracking-[-0.02em] text-bb-ink">{i.name}</span>
              <span className="text-[0.82rem] leading-snug text-bb-mute">{i.headline}</span>
            </span>
          </Link>
        ))}
      </div>
    );
  }
  return (
    <div className="grid w-[min(34rem,92vw)] grid-cols-2 gap-1 p-3">
      {PLATFORMS.map((p) => (
        <Link
          key={p.id}
          to={`/download/${p.slug}`}
          onClick={onNavigate}
          className="flex items-center gap-3 rounded-2xl p-3 transition-colors hover:bg-bb-v50"
        >
          <Tile tone={p.tone} shadow={p.shadow} size={44}>
            <PlatformIcon id={p.id} className="size-6" />
          </Tile>
          <span className="flex flex-col">
            <span className="font-display font-semibold tracking-[-0.02em] text-bb-ink">{p.name}</span>
            <span className="text-[0.8rem] text-bb-mute">{p.kind}</span>
          </span>
        </Link>
      ))}
      <Link
        to="/download"
        onClick={onNavigate}
        className="col-span-2 mt-1 rounded-2xl bg-bb-ink px-4 py-3 text-center font-display text-sm font-semibold text-white"
      >
        See all downloads
      </Link>
    </div>
  );
}

export function SiteNav() {
  const [open, setOpen] = useState<MenuId | null>(null);
  const [mobile, setMobile] = useState(false);
  const [scrolled, setScrolled] = useState(false);
  const closeTimer = useRef<number | undefined>(undefined);
  const { pathname } = useLocation();

  useEffect(() => {
    setOpen(null);
    setMobile(false);
  }, [pathname]);

  useEffect(() => {
    const on = () => setScrolled(window.scrollY > 12);
    on();
    window.addEventListener('scroll', on, { passive: true });
    return () => window.removeEventListener('scroll', on);
  }, []);

  useEffect(() => {
    document.body.style.overflow = mobile ? 'hidden' : '';
    return () => {
      document.body.style.overflow = '';
    };
  }, [mobile]);

  const hold = (id: MenuId) => {
    window.clearTimeout(closeTimer.current);
    setOpen(id);
  };
  const release = () => {
    closeTimer.current = window.setTimeout(() => setOpen(null), 140);
  };

  return (
    <header className="fixed inset-x-0 top-0 z-50 px-3 pt-3 sm:px-5 sm:pt-4">
      <nav
        aria-label="Primary"
        className={cn(
          'relative mx-auto flex h-16 max-w-[68rem] items-center justify-between rounded-full border border-white/70 pl-3 pr-2.5 transition-all duration-300 sm:pl-4',
          scrolled
            ? 'bg-white/85 shadow-[0_20px_44px_-22px_rgb(50_26_143/45%)] backdrop-blur-xl'
            : 'bg-white/70 shadow-[0_10px_30px_-20px_rgb(50_26_143/30%)] backdrop-blur-lg',
        )}
      >
        <Logo />

        <ul className="hidden items-center gap-0.5 lg:flex">
          {NAV_LINKS.map((l) => (
            <li
              key={l.label}
              className="relative"
              onMouseEnter={() => l.menu && hold(l.menu)}
              onMouseLeave={release}
            >
              {l.menu ? (
                <button
                  type="button"
                  aria-expanded={open === l.menu}
                  onClick={() => setOpen(open === l.menu ? null : l.menu!)}
                  className={cn(
                    'flex items-center gap-1 rounded-full px-3.5 py-2 text-[0.94rem] font-medium text-bb-ink-2 transition-colors hover:bg-bb-v50 hover:text-bb-v700',
                    open === l.menu && 'bg-bb-v50 text-bb-v700',
                  )}
                >
                  {l.label}
                  <CaretDown
                    weight="bold"
                    className={cn('size-3 transition-transform', open === l.menu && 'rotate-180')}
                  />
                </button>
              ) : (
                <NavLink
                  to={l.to}
                  className={({ isActive }) =>
                    cn(
                      'block rounded-full px-3.5 py-2 text-[0.94rem] font-medium text-bb-ink-2 transition-colors hover:bg-bb-v50 hover:text-bb-v700',
                      isActive && 'bg-bb-v50 text-bb-v700',
                    )
                  }
                >
                  {l.label}
                </NavLink>
              )}
              <AnimatePresence>
                {l.menu && open === l.menu && (
                  <motion.div
                    initial={{ opacity: 0, y: 8, scale: 0.98 }}
                    animate={{ opacity: 1, y: 0, scale: 1 }}
                    exit={{ opacity: 0, y: 6, scale: 0.98 }}
                    transition={{ duration: 0.16 }}
                    className="absolute left-1/2 top-full z-10 -translate-x-1/2 pt-3"
                  >
                    <div className="rounded-[1.75rem] border border-bb-ink/5 bg-white shadow-[0_40px_80px_-30px_rgb(50_26_143/45%)]">
                      <Panel id={l.menu} onNavigate={() => setOpen(null)} />
                    </div>
                  </motion.div>
                )}
              </AnimatePresence>
            </li>
          ))}
        </ul>

        <div className="flex items-center gap-2">
          <div className="hidden sm:block">
            <PrimaryDownload size="md" short />
          </div>
          <button
            type="button"
            className="grid size-11 place-items-center rounded-full bg-bb-ink text-white lg:hidden"
            aria-label={mobile ? 'Close menu' : 'Open menu'}
            aria-expanded={mobile}
            onClick={() => setMobile((v) => !v)}
          >
            {mobile ? <X weight="bold" className="size-5" /> : <List weight="bold" className="size-5" />}
          </button>
        </div>
      </nav>

      <AnimatePresence>
        {mobile && (
          <motion.div
            initial={{ opacity: 0, y: -10 }}
            animate={{ opacity: 1, y: 0 }}
            exit={{ opacity: 0, y: -10 }}
            transition={{ duration: 0.2 }}
            className="mx-auto mt-2 max-h-[calc(100dvh-6rem)] max-w-[68rem] overflow-y-auto rounded-[2rem] border border-white/70 bg-white p-4 shadow-[0_30px_60px_-30px_rgb(50_26_143/50%)] lg:hidden"
          >
            <PrimaryDownload size="lg" className="mb-4 w-full" />
            <p className="bb-eyebrow px-2 pb-2 pt-1 text-bb-mute">All platforms</p>
            <div className="grid grid-cols-2 gap-2">
              {PLATFORMS.map((p) => (
                <Link
                  key={p.id}
                  to={`/download/${p.slug}`}
                  className="flex items-center gap-2.5 rounded-2xl bg-bb-paper p-3"
                >
                  <Tile tone={p.tone} shadow={p.shadow} size={36}>
                    <PlatformIcon id={p.id} className="size-5" />
                  </Tile>
                  <span className="font-display text-[0.95rem] font-semibold tracking-[-0.02em]">{p.short}</span>
                </Link>
              ))}
            </div>
            <p className="bb-eyebrow px-2 pb-2 pt-5 text-bb-mute">Explore</p>
            <ul className="flex flex-col">
              {[
                ['Features', '/features'],
                ['Who it’s for', '/for/retail'],
                ['Pricing', '/pricing'],
                ['Compare', '/compare'],
                ['Support', '/support'],
                ['Contact', '/contact'],
              ].map(([label, to]) => (
                <li key={to}>
                  <Link
                    to={to}
                    className="flex items-center justify-between rounded-xl px-2 py-3 font-display text-xl font-semibold tracking-[-0.03em] text-bb-ink active:bg-bb-v50"
                  >
                    {label}
                  </Link>
                </li>
              ))}
            </ul>
          </motion.div>
        )}
      </AnimatePresence>
    </header>
  );
}
