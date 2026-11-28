import type { ReactNode } from 'react';
import { cn } from '@/lib/utils';
import { Eyebrow, Reveal } from './ui';

/** Rounded mesh "sheet" that opens every inner page. */
export function PageHero({
  eyebrow,
  title,
  lede,
  actions,
  visual,
  tone = 'soft',
  className,
}: {
  eyebrow?: string;
  title: ReactNode;
  lede?: ReactNode;
  actions?: ReactNode;
  visual?: ReactNode;
  tone?: 'soft' | 'violet' | 'dusk';
  className?: string;
}) {
  const dark = tone !== 'soft';
  return (
    <section className="px-3 pt-[5.5rem] sm:px-5 sm:pt-[6.5rem]">
      <div
        className={cn(
          'relative mx-auto max-w-[88rem] overflow-hidden rounded-[2rem] sm:rounded-[2.75rem]',
          tone !== 'soft' && 'bb-grain',
          tone === 'soft' && 'bb-mesh-soft',
          tone === 'violet' && 'bb-mesh-violet text-white',
          tone === 'dusk' && 'bb-mesh-dusk text-white',
          className,
        )}
      >
        <div className="bb-container relative z-10 py-14 sm:py-20 lg:py-24">
          <div className={cn('grid grid-cols-1 items-center gap-10', visual && 'lg:grid-cols-[1.05fr_1fr] lg:gap-14')}>
            <div className="flex flex-col items-start gap-6">
              {eyebrow && (
                <Reveal>
                  <Eyebrow dark={dark}>{eyebrow}</Eyebrow>
                </Reveal>
              )}
              <Reveal delay={0.05}>
                <h1 className={cn('bb-h1 !text-[clamp(2.6rem,6.4vw,5.4rem)] text-balance', dark ? 'text-white' : 'text-bb-ink')}>
                  {title}
                </h1>
              </Reveal>
              {lede && (
                <Reveal delay={0.1}>
                  <p className={cn('bb-lede max-w-xl text-pretty', dark && '!text-white/75')}>{lede}</p>
                </Reveal>
              )}
              {actions && (
                <Reveal delay={0.15} className="flex flex-wrap items-center gap-3">
                  {actions}
                </Reveal>
              )}
            </div>
            {visual && (
              <Reveal delay={0.12} y={30}>
                {visual}
              </Reveal>
            )}
          </div>
        </div>
      </div>
    </section>
  );
}
