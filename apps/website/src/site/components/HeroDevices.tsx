import { WifiSlashIcon } from '@phosphor-icons/react';
import { motion, useReducedMotion } from 'motion/react';
import type { ReactNode } from 'react';
import { cn } from '@/lib/utils';
import { HeroDashboardScreen, MonitorFrame, PhoneFrame } from '../mocks';
import { MobileDashboard } from '../mocks/Screens';

const EASE = [0.2, 0.7, 0.2, 1] as const;

/** One entrance per piece, staggered so the stage assembles once on load. */
function Piece({
  children,
  className,
  delay,
  from,
}: {
  children: ReactNode;
  className?: string;
  delay: number;
  from: { x?: number; y?: number };
}) {
  const reduce = useReducedMotion();
  return (
    <motion.div
      className={cn('absolute', className)}
      initial={reduce ? false : { opacity: 0, x: from.x ?? 0, y: from.y ?? 0 }}
      animate={{ opacity: 1, x: 0, y: 0 }}
      transition={{ duration: 0.9, delay, ease: EASE }}
    >
      {children}
    </motion.div>
  );
}

/**
 * Hero stage: the desktop app on a monitor with the phone app in front of it,
 * plus a single offline status note. Built from the product's own screens.
 */
export function HeroDevices({ className }: { className?: string }) {
  return (
    <div className={cn('relative aspect-[1.28/1] w-full', className)} aria-hidden>
      {/* Soft violet floor the devices stand on */}
      <div className="absolute inset-x-[6%] bottom-[2%] top-[20%] rounded-[50%] bg-[radial-gradient(closest-side,rgb(139_106_232/22%),transparent)] blur-2xl" />

      <Piece className="left-[0%] top-[6%] z-10 w-[88%]" delay={0.1} from={{ y: 40 }}>
        <MonitorFrame>
          <HeroDashboardScreen />
        </MonitorFrame>
      </Piece>

      <Piece className="bottom-[0%] right-[0%] z-20 w-[27%] sm:w-[23%]" delay={0.45} from={{ x: 40 }}>
        <PhoneFrame>
          <MobileDashboard />
        </PhoneFrame>
      </Piece>

      <Piece className="bottom-[10%] left-[3%] z-30 max-sm:hidden" delay={0.8} from={{ y: 16 }}>
        <div className="bb-glass flex items-center gap-2.5 rounded-2xl px-3.5 py-2.5 text-[0.85rem] font-medium text-bb-ink">
          <span className="grid size-7 place-items-center rounded-full bg-[#fff3e0] text-[#b45309]">
            <WifiSlashIcon weight="bold" className="size-4" />
          </span>
          <span className="leading-tight">
            Offline · 3 bills saved
            <span className="block text-[0.72rem] font-normal text-bb-mute">Syncs when you’re back online</span>
          </span>
        </div>
      </Piece>
    </div>
  );
}
