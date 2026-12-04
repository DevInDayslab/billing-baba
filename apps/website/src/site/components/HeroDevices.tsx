import { CheckCircle, WifiSlash } from '@phosphor-icons/react';
import { motion, useReducedMotion } from 'motion/react';
import type { ReactNode } from 'react';
import { cn } from '@/lib/utils';
import { HeroDashboardScreen, MonitorFrame, PhoneFrame, Scaled } from '../mocks';
import { MobileDashboard } from '../mocks/Screens';

const EASE = [0.2, 0.7, 0.2, 1] as const;

/** One entrance per piece, staggered so the stage assembles once on load. */
function Piece({
  children,
  className,
  delay,
  from,
  style,
}: {
  children: ReactNode;
  className?: string;
  delay: number;
  from: { x?: number; y?: number; rotate?: number };
  style?: React.CSSProperties;
}) {
  const reduce = useReducedMotion();
  return (
    <motion.div
      className={cn('absolute', className)}
      style={style}
      initial={reduce ? false : { opacity: 0, x: from.x ?? 0, y: from.y ?? 0 }}
      animate={{ opacity: 1, x: 0, y: 0 }}
      transition={{ duration: 0.9, delay, ease: EASE }}
    >
      {children}
    </motion.div>
  );
}

/** A4-style GST invoice with a PAID stamp. 320×420 canvas. */
function InvoiceSheet() {
  const rows = [
    ['Aashirvaad Atta 5kg', '2', '₹536'],
    ['Fortune Oil 1L', '6', '₹912'],
    ['Tata Salt 1kg', '10', '₹280'],
    ['Surf Excel 1kg', '4', '₹840'],
    ['Amul Butter 500g', '5', '₹1,425'],
  ];
  return (
    <div className="relative h-[420px] w-[320px] bg-white px-6 py-6 text-left font-sans text-[#212121]">
      <div className="flex items-start justify-between">
        <div>
          <div className="text-[15px] font-bold tracking-tight">Sharma Stores</div>
          <div className="mt-0.5 text-[9px] leading-snug text-[#757575]">
            12, Station Road, Jaipur
            <br />
            GSTIN 08ABCDE1234F1Z5
          </div>
        </div>
        <div className="text-right">
          <div className="text-[17px] font-extrabold tracking-tight text-[#6338e0]">TAX INVOICE</div>
          <div className="text-[9px] text-[#757575]">INV-2042 · 04 Dec 2026</div>
        </div>
      </div>
      <div className="mt-4 rounded-md bg-[#f5f1ff] px-3 py-2 text-[9.5px]">
        <span className="text-[#757575]">Bill to </span>
        <span className="font-semibold">Ramesh Kirana</span>
      </div>
      <div className="mt-3 grid grid-cols-[1fr_36px_60px] bg-[#6338e0] px-2 py-1.5 text-[9px] font-semibold text-white">
        <span>Item</span>
        <span className="text-right">Qty</span>
        <span className="text-right">Amount</span>
      </div>
      {rows.map(([n, q, a]) => (
        <div key={n} className="grid grid-cols-[1fr_36px_60px] border-b border-[#eef0f4] px-2 py-1.5 text-[9.5px]">
          <span>{n}</span>
          <span className="text-right text-[#757575]">{q}</span>
          <span className="text-right font-medium">{a}</span>
        </div>
      ))}
      <div className="ml-auto mt-3 w-[150px] text-[9.5px]">
        {[
          ['Taxable', '₹3,598'],
          ['CGST 9%', '₹324'],
          ['SGST 9%', '₹324'],
        ].map(([l, v]) => (
          <div key={l} className="flex justify-between py-0.5 text-[#616161]">
            <span>{l}</span>
            <span>{v}</span>
          </div>
        ))}
        <div className="mt-1 flex justify-between border-t-2 border-[#212121] pt-1.5 text-[12px] font-bold">
          <span>Total</span>
          <span>₹4,250</span>
        </div>
      </div>
      <span className="bb-stamp absolute bottom-12 left-8 -rotate-[14deg] text-[22px]">Paid</span>
      <div className="absolute inset-x-6 bottom-4 text-[8.5px] text-[#9e9e9e]">Paid by UPI · Thank you for shopping with us</div>
    </div>
  );
}

/** WhatsApp chat card: the payment reminder a shop sends from Billing Baba. 300×200 canvas. */
function WhatsAppReminder() {
  return (
    <div className="h-[200px] w-[300px] overflow-hidden bg-[#efeae2] text-left font-sans">
      <div className="flex items-center gap-2.5 bg-[#008069] px-3.5 py-2.5 text-white">
        <span className="grid size-8 place-items-center overflow-hidden rounded-full bg-white">
          <img src="/brand/logo.png" alt="" className="size-full object-contain" />
        </span>
        <span className="leading-tight">
          <span className="block text-[13px] font-semibold">Sharma Stores</span>
          <span className="block text-[10px] text-white/75">Business account</span>
        </span>
      </div>
      <div className="px-3 pt-3">
        <div className="relative max-w-[250px] rounded-xl rounded-tl-none bg-white px-3 py-2.5 shadow-[0_1px_1px_rgb(0_0_0/8%)]">
          <div className="text-[11px] leading-snug text-[#111b21]">
            Namaste Verma ji, a payment of <b>₹5,000</b> is pending for INV-2039.
          </div>
          <div className="mt-2 flex items-center justify-center gap-1.5 rounded-lg bg-[#e7f8ee] py-1.5 text-[11px] font-semibold text-[#008069]">
            Pay ₹5,000 via UPI
          </div>
          <div className="mt-1 text-right text-[9px] text-[#667781]">
            8:09 pm <span className="text-[#53bdeb]">✓✓</span>
          </div>
        </div>
      </div>
    </div>
  );
}

/**
 * Hero stage: the desktop app on a monitor, the phone app in front of it, a printed
 * GST invoice behind, and a WhatsApp reminder on top. Everything is built from the
 * product's own screens, so it stays true to what customers install.
 */
export function HeroDevices({ className }: { className?: string }) {
  return (
    <div className={cn('relative aspect-[1.12/1] w-full', className)} aria-hidden>
      {/* Soft violet floor the devices stand on */}
      <div className="absolute inset-x-[4%] bottom-[2%] top-[18%] rounded-[50%] bg-[radial-gradient(closest-side,rgb(139_106_232/26%),transparent)] blur-2xl" />

      <Piece className="right-[1%] top-[0%] z-0 w-[33%]" delay={0.35} from={{ y: -30 }}>
        <div className="rotate-[7deg] overflow-hidden rounded-md shadow-[0_30px_50px_-24px_rgb(21_17_43/50%),0_0_0_1px_rgb(21_17_43/6%)]">
          <Scaled width={320} height={420}>
            <InvoiceSheet />
          </Scaled>
        </div>
      </Piece>

      <Piece className="left-[9%] top-[13%] z-10 w-[84%]" delay={0.1} from={{ y: 40 }}>
        <MonitorFrame>
          <HeroDashboardScreen />
        </MonitorFrame>
      </Piece>

      <Piece className="bottom-[3%] left-[0%] z-20 w-[23%]" delay={0.5} from={{ x: -40 }}>
        <PhoneFrame>
          <MobileDashboard />
        </PhoneFrame>
      </Piece>

      <Piece className="bottom-[7%] right-[0%] z-30 w-[34%]" delay={0.75} from={{ y: 30 }}>
        <div className="-rotate-[3deg] overflow-hidden rounded-2xl shadow-[0_30px_50px_-22px_rgb(0_80_60/45%),0_0_0_1px_rgb(21_17_43/6%)]">
          <Scaled width={300} height={200}>
            <WhatsAppReminder />
          </Scaled>
        </div>
      </Piece>

      <Piece className="left-[3%] top-[3%] z-30 max-sm:hidden" delay={0.95} from={{ y: -16 }}>
        <div className="bb-glass flex items-center gap-2.5 rounded-2xl px-3.5 py-2.5 text-[0.85rem] font-medium text-bb-ink">
          <span className="grid size-7 place-items-center rounded-full bg-[#fff3e0] text-[#b45309]">
            <WifiSlash weight="bold" className="size-4" />
          </span>
          <span className="leading-tight">
            Offline · 3 bills saved
            <span className="block text-[0.72rem] font-normal text-bb-mute">Syncs when you’re back online</span>
          </span>
        </div>
      </Piece>

      <Piece className="right-[2%] top-[54%] z-30 max-sm:hidden" delay={1.1} from={{ y: 16 }}>
        <div className="bb-glass flex items-center gap-2 rounded-full py-1.5 pl-1.5 pr-3.5 text-[0.8rem] font-semibold text-bb-ink">
          <CheckCircle weight="fill" className="size-6 text-bb-leaf" />
          ₹4,250 received via UPI
        </div>
      </Piece>
    </div>
  );
}
