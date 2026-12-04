import { useEffect, useRef, useState, type ReactNode } from 'react';
import { cn } from '@/lib/utils';

/**
 * Renders children at a fixed design size, then scales the whole thing to the
 * width of its container. Keeps product mock-ups pixel-perfect at any size.
 */
export function Scaled({
  width,
  height,
  children,
  className,
}: {
  width: number;
  height: number;
  children: ReactNode;
  className?: string;
}) {
  const ref = useRef<HTMLDivElement>(null);
  const [scale, setScale] = useState(0.5);

  useEffect(() => {
    const el = ref.current;
    if (!el) return;
    const update = () => setScale(el.clientWidth / width);
    update();
    const ro = new ResizeObserver(update);
    ro.observe(el);
    return () => ro.disconnect();
  }, [width]);

  return (
    <div
      ref={ref}
      aria-hidden
      className={cn('relative w-full overflow-hidden', className)}
      style={{ height: height * scale }}
    >
      <div
        style={{
          width,
          height,
          transform: `scale(${scale})`,
          transformOrigin: 'top left',
        }}
      >
        {children}
      </div>
    </div>
  );
}

/** macOS-style window chrome. Content is expected to be 1000×620. */
export function DesktopWindow({
  children,
  title = 'Billing Baba',
  className,
}: {
  children: ReactNode;
  title?: string;
  className?: string;
}) {
  return (
    <div
      className={cn(
        'overflow-hidden rounded-[1.1rem] bg-white shadow-[0_0_0_1px_rgb(21_17_43/10%),0_50px_90px_-40px_rgb(50_26_143/60%),0_20px_40px_-24px_rgb(21_17_43/40%)]',
        className,
      )}
    >
      <div className="flex h-8 items-center gap-2 border-b border-bb-ink/5 bg-[#f6f4fb] px-3.5">
        <span className="size-2.5 rounded-full bg-[#ff5f57]" />
        <span className="size-2.5 rounded-full bg-[#febc2e]" />
        <span className="size-2.5 rounded-full bg-[#28c840]" />
        <span className="mx-auto -translate-x-4 text-[11px] font-medium text-bb-mute">{title}</span>
      </div>
      <Scaled width={1000} height={620}>
        {children}
      </Scaled>
    </div>
  );
}

/** All-in-one desktop monitor with a stand. Content is expected to be 1000×620. */
export function MonitorFrame({ children, className }: { children: ReactNode; className?: string }) {
  return (
    <div className={cn('relative', className)}>
      <div className="relative rounded-[1.1rem] bg-[linear-gradient(180deg,#2a2545,#15112b)] p-[1.4%] pb-0 shadow-[0_0_0_1px_rgb(255_255_255/8%)_inset,0_60px_90px_-40px_rgb(50_26_143/55%),0_24px_40px_-24px_rgb(21_17_43/45%)]">
        <div className="overflow-hidden rounded-[0.45rem] bg-white">
          <Scaled width={1000} height={620}>
            {children}
          </Scaled>
        </div>
        {/* Chin */}
        <div className="flex aspect-[60/1] items-center justify-center">
          <span className="h-1 w-1 rounded-full bg-white/25" />
        </div>
        {/* Screen glare */}
        <div
          aria-hidden
          className="pointer-events-none absolute inset-0 rounded-[1.1rem] bg-[linear-gradient(115deg,rgb(255_255_255/10%)_0%,transparent_38%)]"
        />
      </div>
      {/* Stand */}
      <div aria-hidden className="mx-auto aspect-[2.4/1] w-[15%] bg-[linear-gradient(90deg,#c9c6d6,#f1f0f6_45%,#b7b3c7)] [clip-path:polygon(12%_0,88%_0,100%_100%,0_100%)]" />
      <div aria-hidden className="mx-auto aspect-[40/1] w-[30%] rounded-t-sm rounded-b-[0.6rem] bg-[linear-gradient(180deg,#e9e7f1,#b9b5c9)] shadow-[0_16px_24px_-10px_rgb(21_17_43/45%)]" />
    </div>
  );
}

/** Phone chrome with a dynamic island. Content is expected to be 390×800. */
export function PhoneFrame({
  children,
  className,
  dark,
}: {
  children: ReactNode;
  className?: string;
  dark?: boolean;
}) {
  // Corners and bezel scale with the phone's own width (cqw), so a small phone
  // keeps the same proportions as a large one instead of turning into a pill.
  return (
    <div className={cn('@container', className)}>
      <div
        className={cn(
          'relative rounded-[min(2.6rem,15cqw)] p-[min(7px,2.4cqw)] shadow-[0_0_0_1.5px_rgb(21_17_43/90%),0_0_0_min(5px,1.6cqw)_rgb(21_17_43/8%),0_50px_80px_-30px_rgb(50_26_143/65%)]',
          dark ? 'bg-[#0b0820]' : 'bg-bb-ink',
        )}
      >
        <div className="relative overflow-hidden rounded-[min(2.1rem,12.6cqw)] bg-white">
          <Scaled width={390} height={800}>
            {children}
          </Scaled>
          <span className="absolute left-1/2 top-[2.2%] h-[2.6%] w-[28%] -translate-x-1/2 rounded-full bg-bb-ink" />
        </div>
      </div>
    </div>
  );
}

/** Floating glass chip that sits over a mock-up, like the reference designs. */
export function FloatChip({
  children,
  className,
  delay = 0,
  rotate = 0,
}: {
  children: ReactNode;
  className?: string;
  delay?: number;
  rotate?: number;
}) {
  return (
    <div
      className={cn(
        'bb-glass absolute z-20 flex animate-float items-center gap-2.5 rounded-2xl px-3.5 py-2.5 text-[0.82rem] font-medium text-bb-ink sm:text-[0.9rem]',
        className,
      )}
      style={{ animationDelay: `${delay}s`, ['--r' as string]: `${rotate}deg` }}
    >
      {children}
    </div>
  );
}
