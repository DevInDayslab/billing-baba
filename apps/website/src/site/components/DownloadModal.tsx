import { CheckCircle, DownloadSimple, FolderOpen, RocketLaunch, ShieldCheck, UserCircle, X } from '@phosphor-icons/react';
import { useCallback, useEffect, useRef, useState, type ReactNode } from 'react';
import { createPortal } from 'react-dom';
import { Btn } from './ui';

/** Duration of the progress animation. Browsers expose no progress for a plain file download, so this is a visual cue. */
const DURATION_MS = 3600;

type Props = {
  href: string;
  /** Product name shown in the modal title, e.g. "Billing Baba for Windows". */
  name: string;
  variant?: 'violet' | 'ink' | 'white' | 'marigold';
  size?: 'md' | 'lg';
  icon?: ReactNode;
  className?: string;
  children: ReactNode;
};

const STEPS = [
  { icon: FolderOpen, title: 'Open & Install', body: 'Open the setup file in your downloads folder.' },
  { icon: UserCircle, title: 'Sign in', body: 'Log in with your phone number or email.' },
  { icon: RocketLaunch, title: 'Start billing', body: 'Add your business and send your first GST invoice.' },
];

/** Starts the real file download, then shows a progress modal with install steps. */
export function DownloadButton({ href, name, variant = 'violet', size = 'md', icon, className, children }: Props) {
  const [open, setOpen] = useState(false);
  const [progress, setProgress] = useState(0);
  const raf = useRef(0);

  const start = useCallback(() => {
    const a = document.createElement('a');
    a.href = href;
    a.rel = 'noopener noreferrer';
    a.download = '';
    document.body.appendChild(a);
    a.click();
    a.remove();

    setProgress(0);
    setOpen(true);
    const t0 = performance.now();
    const tick = (now: number) => {
      const t = Math.min((now - t0) / DURATION_MS, 1);
      setProgress(Math.round((1 - Math.pow(1 - t, 2.2)) * 100));
      if (t < 1) raf.current = requestAnimationFrame(tick);
    };
    cancelAnimationFrame(raf.current);
    raf.current = requestAnimationFrame(tick);
  }, [href]);

  const close = useCallback(() => {
    cancelAnimationFrame(raf.current);
    setOpen(false);
  }, []);

  useEffect(() => {
    if (!open) return;
    const onKey = (e: KeyboardEvent) => e.key === 'Escape' && close();
    document.addEventListener('keydown', onKey);
    const prev = document.body.style.overflow;
    document.body.style.overflow = 'hidden';
    return () => {
      document.removeEventListener('keydown', onKey);
      document.body.style.overflow = prev;
    };
  }, [open, close]);

  useEffect(() => () => cancelAnimationFrame(raf.current), []);

  const done = progress >= 100;

  return (
    <>
      <Btn onClick={start} variant={variant} size={size} icon={icon} arrow={false} className={className}>
        {children}
      </Btn>
      {open &&
        createPortal(
          <div
            className="fixed inset-0 z-[100] flex items-center justify-center bg-bb-ink/55 p-4 backdrop-blur-sm"
            onClick={close}
            role="presentation"
          >
            <div
              role="dialog"
              aria-modal="true"
              aria-label={`Downloading ${name}`}
              onClick={(e) => e.stopPropagation()}
              className="relative w-full max-w-2xl overflow-hidden rounded-3xl bg-white p-6 shadow-2xl sm:p-9"
            >
              <button
                type="button"
                onClick={close}
                aria-label="Close"
                className="absolute right-4 top-4 grid size-9 place-items-center rounded-full text-bb-mute hover:bg-bb-v50"
              >
                <X weight="bold" className="size-5" />
              </button>

              <div className="text-center">
                <div className="mx-auto grid size-14 place-items-center rounded-2xl bg-bb-v50 text-bb-v700">
                  {done ? <CheckCircle weight="fill" className="size-7" /> : <DownloadSimple weight="bold" className="size-7" />}
                </div>
                <h2 className="mt-4 font-display text-2xl font-bold tracking-[-0.03em] sm:text-3xl">
                  {done ? 'Download started' : 'Thank you for downloading'}
                </h2>
                <p className="font-display text-xl font-semibold text-bb-v700">{name}</p>
              </div>

              <div className="mt-6 rounded-2xl border border-bb-ink/10 p-4">
                <div className="flex items-center justify-between font-display font-bold">
                  <span className="flex items-center gap-2 text-sm uppercase tracking-wider">
                    <DownloadSimple weight="bold" className="size-4 text-bb-v700" />
                    {done ? 'Complete' : 'Downloading…'}
                  </span>
                  <span className="text-lg text-bb-v700" aria-live="polite">
                    {progress}%
                  </span>
                </div>
                <div
                  className="mt-3 h-2 overflow-hidden rounded-full bg-bb-ink/10"
                  role="progressbar"
                  aria-valuemin={0}
                  aria-valuemax={100}
                  aria-valuenow={progress}
                >
                  <div className="h-full rounded-full bg-bb-v700" style={{ width: `${progress}%` }} />
                </div>
              </div>

              <div className="mt-3 flex items-center justify-center gap-2 rounded-xl bg-emerald-50 px-4 py-2.5 text-sm text-emerald-800">
                <ShieldCheck weight="fill" className="size-4" />
                Official Billing Baba installer
              </div>

              <div className="mt-7 flex items-center gap-4 text-xs font-bold uppercase tracking-[0.18em] text-bb-v700">
                <span className="h-px flex-1 bg-bb-ink/10" />
                How to install
                <span className="h-px flex-1 bg-bb-ink/10" />
              </div>
              <ol className="mt-5 grid gap-5 sm:grid-cols-3">
                {STEPS.map((s, i) => (
                  <li key={s.title} className="flex gap-3">
                    <span className="grid size-11 shrink-0 place-items-center rounded-xl bg-bb-v50 text-bb-v700">
                      <s.icon weight="bold" className="size-5" />
                    </span>
                    <div>
                      <div className="text-[0.7rem] font-bold uppercase tracking-wider text-bb-v700">Step 0{i + 1}</div>
                      <div className="font-display font-semibold">{s.title}</div>
                      <p className="text-sm text-bb-mute">{s.body}</p>
                    </div>
                  </li>
                ))}
              </ol>

              <p className="mt-6 text-center text-xs text-bb-mute">
                Download didn’t start?{' '}
                <a href={href} className="font-semibold text-bb-v700 underline-offset-4 hover:underline">
                  Try again
                </a>
              </p>
            </div>
          </div>,
          document.body,
        )}
    </>
  );
}
