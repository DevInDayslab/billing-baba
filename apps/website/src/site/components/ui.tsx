import { ArrowRight, ArrowUpRight } from '@phosphor-icons/react';
import { motion, useReducedMotion } from 'motion/react';
import type { ReactNode } from 'react';
import { Link } from 'react-router-dom';
import { cn } from '@/lib/utils';

/* ───────── Reveal ───────── */

export function Reveal({
  children,
  delay = 0,
  y = 22,
  className,
  as = 'div',
}: {
  children: ReactNode;
  delay?: number;
  y?: number;
  className?: string;
  as?: 'div' | 'li' | 'section';
}) {
  const reduce = useReducedMotion();
  const Comp = motion[as];
  return (
    <Comp
      className={className}
      initial={reduce ? false : { opacity: 0, y }}
      whileInView={{ opacity: 1, y: 0 }}
      viewport={{ once: true, margin: '-8% 0px' }}
      transition={{ duration: 0.8, delay, ease: [0.2, 0.7, 0.2, 1] }}
    >
      {children}
    </Comp>
  );
}

/* ───────── Button ───────── */

type BtnProps = {
  to?: string;
  href?: string;
  onClick?: () => void;
  variant?: 'violet' | 'ink' | 'white' | 'outline' | 'marigold';
  size?: 'md' | 'lg';
  arrow?: 'right' | 'up' | false;
  icon?: ReactNode;
  className?: string;
  children: ReactNode;
  external?: boolean;
  disabled?: boolean;
};

const VARIANTS: Record<NonNullable<BtnProps['variant']>, string> = {
  violet:
    'text-white bg-[linear-gradient(180deg,#7a55f0_0%,#6338e0_55%,#4a27c0_100%)] shadow-[0_1px_0_rgb(255_255_255/35%)_inset,0_-2px_0_rgb(0_0_0/18%)_inset,0_14px_28px_-12px_rgb(99_56_224/75%)] hover:brightness-110',
  ink: 'text-white bg-[linear-gradient(180deg,#2d2552_0%,#15112b_100%)] shadow-[0_1px_0_rgb(255_255_255/16%)_inset,0_14px_26px_-14px_rgb(21_17_43/70%)] hover:brightness-125',
  white:
    'text-bb-ink bg-white shadow-[0_1px_0_#fff_inset,0_10px_24px_-14px_rgb(21_17_43/45%)] hover:bg-bb-v50',
  outline:
    'text-bb-ink bg-transparent border border-bb-ink/15 hover:border-bb-ink/40 hover:bg-white/60',
  marigold:
    'text-bb-ink bg-[linear-gradient(180deg,#ffc94d_0%,#ffb320_100%)] shadow-[0_1px_0_rgb(255_255_255/60%)_inset,0_12px_26px_-12px_rgb(255_179_32/80%)] hover:brightness-105',
};

export function Btn({
  to,
  href,
  onClick,
  variant = 'violet',
  size = 'md',
  arrow = 'right',
  icon,
  className,
  children,
  external,
  disabled,
}: BtnProps) {
  const cls = cn(
    'group inline-flex items-center justify-center gap-2.5 rounded-full font-display font-semibold tracking-[-0.01em] transition-all duration-200 active:translate-y-px whitespace-nowrap',
    size === 'lg' ? 'h-14 px-7 text-[1.05rem]' : 'h-11 px-5 text-[0.95rem]',
    VARIANTS[variant],
    disabled && 'pointer-events-none opacity-50',
    className,
  );
  const inner = (
    <>
      {icon}
      <span>{children}</span>
      {arrow === 'right' && (
        <ArrowRight
          weight="bold"
          className="size-4 transition-transform duration-200 group-hover:translate-x-0.5"
        />
      )}
      {arrow === 'up' && (
        <ArrowUpRight
          weight="bold"
          className="size-4 transition-transform duration-200 group-hover:-translate-y-0.5 group-hover:translate-x-0.5"
        />
      )}
    </>
  );
  if (to) {
    return (
      <Link to={to} className={cls}>
        {inner}
      </Link>
    );
  }
  if (href) {
    return (
      <a
        href={href}
        className={cls}
        {...(external ? { target: '_blank', rel: 'noopener noreferrer' } : { rel: 'noopener noreferrer' })}
      >
        {inner}
      </a>
    );
  }
  return (
    <button type="button" onClick={onClick} className={cls} disabled={disabled}>
      {inner}
    </button>
  );
}

/* ───────── Section head ───────── */

export function Eyebrow({ children, dark, className }: { children: ReactNode; dark?: boolean; className?: string }) {
  return (
    <span
      className={cn(
        'bb-eyebrow inline-flex items-center gap-2 rounded-full border px-3 py-1.5',
        dark
          ? 'border-white/15 bg-white/5 text-white/80'
          : 'border-bb-ink/10 bg-white/70 text-bb-ink-3',
        className,
      )}
    >
      <span className={cn('size-1.5 rounded-full', dark ? 'bg-bb-marigold' : 'bg-bb-v600')} />
      {children}
    </span>
  );
}

export function SectionHead({
  eyebrow,
  title,
  lede,
  align = 'center',
  dark,
  className,
  ledeMobile,
}: {
  eyebrow?: string;
  title: ReactNode;
  lede?: ReactNode;
  align?: 'center' | 'left';
  dark?: boolean;
  className?: string;
  /** Show the lede on phones too (hidden by default to keep mobile light). */
  ledeMobile?: boolean;
}) {
  return (
    <div
      className={cn(
        'flex flex-col gap-5',
        align === 'center' ? 'mx-auto max-w-3xl items-center text-center' : 'max-w-3xl items-start',
        className,
      )}
    >
      {eyebrow && <Eyebrow dark={dark}>{eyebrow}</Eyebrow>}
      <h2 className={cn('bb-h2 text-balance', dark ? 'text-white' : 'text-bb-ink')}>{title}</h2>
      {lede && (
        <p className={cn('bb-lede max-w-2xl text-pretty', dark && '!text-white/70', !ledeMobile && 'max-sm:hidden')}>{lede}</p>
      )}
    </div>
  );
}

/* ───────── Marquee ───────── */

export function Marquee({
  children,
  slow,
  reverse,
  className,
}: {
  children: ReactNode;
  slow?: boolean;
  reverse?: boolean;
  className?: string;
}) {
  return (
    <div
      className={cn(
        'relative overflow-hidden [mask-image:linear-gradient(90deg,transparent,#000_8%,#000_92%,transparent)]',
        className,
      )}
    >
      <div
        className={cn(
          'flex w-max gap-4 hover:[animation-play-state:paused]',
          slow ? 'animate-marquee-slow' : 'animate-marquee',
          reverse && '[animation-direction:reverse]',
        )}
      >
        {children}
        <div aria-hidden className="flex gap-4">
          {children}
        </div>
      </div>
    </div>
  );
}

/* ───────── Glossy icon tile ───────── */

export function Tile({
  children,
  tone,
  shadow,
  size = 56,
  className,
}: {
  children: ReactNode;
  tone: string;
  shadow?: string;
  size?: number;
  className?: string;
}) {
  return (
    <span
      className={cn('bb-tile shrink-0', className)}
      style={{
        width: size,
        height: size,
        background: tone,
        ['--tile-shadow' as string]: shadow,
        borderRadius: size * 0.3,
      }}
    >
      <span className="relative z-10 grid place-items-center">{children}</span>
    </span>
  );
}
