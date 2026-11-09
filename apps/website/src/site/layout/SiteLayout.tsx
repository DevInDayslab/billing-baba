import { ArrowUp } from '@phosphor-icons/react';
import { useEffect, useState } from 'react';
import { Outlet, useLocation } from 'react-router-dom';
import { cn } from '@/lib/utils';
import { SiteFooter } from './SiteFooter';
import { SiteNav } from './SiteNav';

function ScrollManager() {
  const { pathname, hash } = useLocation();
  useEffect(() => {
    if (hash) {
      const el = document.getElementById(hash.slice(1));
      if (el) {
        el.scrollIntoView({ behavior: 'smooth' });
        return;
      }
    }
    window.scrollTo({ top: 0, behavior: 'instant' as ScrollBehavior });
  }, [pathname, hash]);
  return null;
}

function FloatingActions() {
  const [showTop, setShowTop] = useState(false);
  useEffect(() => {
    const on = () => setShowTop(window.scrollY > 900);
    on();
    window.addEventListener('scroll', on, { passive: true });
    return () => window.removeEventListener('scroll', on);
  }, []);
  return (
    <>
      <button
        type="button"
        onClick={() => window.scrollTo({ top: 0, behavior: 'smooth' })}
        aria-label="Scroll to top"
        className={cn(
          'fixed bottom-4 right-4 z-40 flex h-12 items-center gap-2 rounded-full border border-white/80 bg-white/90 px-4 font-display text-[0.92rem] font-semibold text-bb-ink shadow-[0_18px_36px_-16px_rgb(21_17_43/55%)] backdrop-blur-md transition-all sm:bottom-5 sm:right-5',
          showTop ? 'translate-y-0 opacity-100' : 'pointer-events-none translate-y-3 opacity-0',
        )}
      >
        <ArrowUp weight="bold" className="size-4" />
        <span className="hidden sm:inline">Scroll to top</span>
      </button>
    </>
  );
}

export function SiteLayout() {
  return (
    <div className="min-h-screen bg-bb-paper font-sans text-bb-ink">
      <ScrollManager />
      <SiteNav />
      <main>
        <Outlet />
      </main>
      <SiteFooter />
      <FloatingActions />
    </div>
  );
}
