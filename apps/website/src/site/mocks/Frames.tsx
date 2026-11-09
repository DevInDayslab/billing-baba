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
  return (
    <div
      className={cn(
        'relative rounded-[2.6rem] p-[7px] shadow-[0_0_0_1.5px_rgb(21_17_43/90%),0_0_0_5px_rgb(21_17_43/8%),0_50px_80px_-30px_rgb(50_26_143/65%)]',
        dark ? 'bg-[#0b0820]' : 'bg-bb-ink',
        className,
      )}
    >
      <div className="relative overflow-hidden rounded-[2.1rem] bg-white">
        <Scaled width={390} height={800}>
          {children}
        </Scaled>
        <span className="absolute left-1/2 top-[2.2%] h-[2.6%] w-[28%] -translate-x-1/2 rounded-full bg-bb-ink" />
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
