import type { ReactNode } from "react";
import { Link } from "react-router-dom";
import {
  ArrowRight,
  Barcode,
  Check,
  CloudOff,
  Hash,
  IndianRupee,
  Laptop,
  Monitor,
  Printer,
  ReceiptText,
  Smartphone,
  TabletSmartphone,
  TriangleAlert,
  WifiOff,
} from "lucide-react";

import { Button } from "@/components/ui/button";
import {
  Accordion,
  AccordionContent,
  AccordionItem,
  AccordionTrigger,
} from "@/components/ui/accordion";
import { AudienceList, TrustStrip } from "./Audience";
import { FeatureShowcase } from "./FeatureShowcase";
import { Logo } from "./Logo";
import { ProductMock } from "./ProductMock";
import { SyncStory } from "./SyncStory";

/** App routes + contact (SPA). Platform cards use /download; legal uses placeholder routes. */
export const LINKS = {
  windows: "/download",
  macos: "/download",
  android: "/download",
  ios: "/download",
  salesEmail: "mailto:hello@billingbaba.com",
  privacy: "/privacy",
  terms: "/terms",
};

function SectionHeading({
  eyebrow,
  title,
  lede,
  inverse = false,
  id,
}: {
  eyebrow: string;
  title: ReactNode;
  lede?: ReactNode;
  inverse?: boolean;
  id: string;
}) {
  return (
    <div className="measure">
      <p className={`text-eyebrow ${inverse ? "text-ink-muted" : "text-primary"}`}>{eyebrow}</p>
      <h2 id={id} className={`text-h2 mt-4 ${inverse ? "text-ink-foreground" : "text-foreground"}`}>
        {title}
      </h2>
      {lede && (
        <p className={`text-lede mt-5 ${inverse ? "text-ink-muted" : "text-muted-foreground"}`}>
          {lede}
        </p>
      )}
    </div>
  );
}

/* ---------------------------------------------------------------- Hero */

const HERO_FACTS = [
  { icon: WifiOff, text: "Bills with no internet" },
  { icon: ReceiptText, text: "GST invoices with HSN-wise tax" },
  { icon: IndianRupee, text: "Cash, UPI, card and credit" },
  { icon: Monitor, text: "Windows, macOS, Android, iOS" },
];

export function Hero() {
  return (
    <section id="top" aria-labelledby="hero-title" className="overflow-hidden">
      <div className="container-page pt-12 pb-16 lg:pt-20 lg:pb-20">
        <div className="grid gap-10 lg:grid-cols-12 lg:items-end lg:gap-12">
          <div className="animate-rise lg:col-span-7">
            <p className="inline-flex items-center gap-2 rounded-full border border-border bg-card px-3 py-1 text-xs text-muted-foreground shadow-soft">
              <span className="size-1.5 rounded-full bg-primary" aria-hidden="true" />
              Offline-first POS, billing & inventory
            </p>
            <h1 id="hero-title" className="text-display mt-6 text-foreground">
              Bill fast. Keep stock honest. Know who <em className="italic text-primary">owes&nbsp;you.</em>
            </h1>
          </div>

          <div className="animate-rise lg:col-span-5 lg:pb-2 [animation-delay:120ms]">
            <p className="text-lede text-muted-foreground">
              Billing Baba runs your counter, stock and party accounts from one app — and keeps
              working when the internet doesn’t. Everything syncs to the cloud once you’re back
              online.
            </p>
            <div className="mt-8 flex flex-col gap-3 sm:flex-row">
              <Button asChild size="xl" className="group">
                <Link to="/download">
                  Download the app
                  <ArrowRight
                    aria-hidden="true"
                    className="transition-transform duration-200 group-hover:translate-x-0.5"
                  />
                </Link>
              </Button>
              <Button asChild size="xl" variant="quiet">
                <Link to="/#features">See how it works</Link>
              </Button>
            </div>
            <p className="mt-5 text-sm text-muted-foreground">
              Setting up several counters?{" "}
              <Link to="/contact" className="font-medium text-primary underline-offset-4 hover:underline">
                Talk to sales
              </Link>
            </p>
          </div>
        </div>

        {/* Product stage */}
        <div className="relative mt-12 rounded-2xl border border-border bg-paper-deep p-2 sm:p-4 lg:mt-16 lg:p-10">
          <div
            aria-hidden="true"
            className="stage-grid pointer-events-none absolute inset-0 rounded-2xl opacity-70 [mask-image:radial-gradient(ellipse_at_center,black_30%,transparent_80%)]"
          />
          <div className="relative grid gap-6 xl:grid-cols-[minmax(0,1fr)_14.5rem]">
            <ProductMock />

            {/* Companion cards — large screens only; the same details appear in later sections */}
            <div aria-hidden="true" className="hidden flex-col gap-4 xl:flex">
              <div className="rounded-lg border border-border bg-card p-4 shadow-float">
                <p className="flex items-center gap-1.5 text-xs font-medium text-due">
                  <TriangleAlert className="size-3.5" />
                  Low stock · 2 items
                </p>
                <ul className="mt-3 space-y-2 text-[0.76rem]">
                  <li className="flex justify-between gap-2">
                    <span className="text-foreground">Sunflower Oil 1 L</span>
                    <span className="tabular text-due">6 btl</span>
                  </li>
                  <li className="flex justify-between gap-2">
                    <span className="text-foreground">Bath Soap 4×100 g</span>
                    <span className="tabular text-due">4 pk</span>
                  </li>
                </ul>
              </div>

              <div className="rounded-lg border border-border bg-card p-4 shadow-soft">
                <p className="flex items-center gap-1.5 text-xs text-muted-foreground">
                  <CloudOff className="size-3.5" />
                  Waiting to sync
                </p>
                <ul className="tabular mt-3 space-y-1.5 text-[0.72rem] text-foreground">
                  <li className="flex justify-between"><span>INV-2041</span><span className="text-muted-foreground">6:42 pm</span></li>
                  <li className="flex justify-between"><span>INV-2042</span><span className="text-muted-foreground">6:47 pm</span></li>
                  <li className="flex justify-between"><span>Payment</span><span className="text-muted-foreground">6:51 pm</span></li>
                </ul>
              </div>

              <div className="mt-auto rounded-2xl border border-border bg-card p-2 shadow-float">
                <div className="rounded-xl bg-ink p-4 text-ink-foreground">
                  <p className="flex items-center gap-1.5 text-[0.7rem] text-ink-muted">
                    <Smartphone className="size-3.5" />
                    Owner’s phone
                  </p>
                  <p className="mt-3 text-[0.7rem] text-ink-muted">Today · all counters</p>
                  <p className="tabular mt-0.5 text-xl font-medium">₹24,180</p>
                  <p className="mt-3 flex items-center gap-1.5 text-[0.7rem] text-ink-muted">
                    <Check className="size-3.5" />
                    Updates when Counter 1 syncs
                  </p>
                </div>
              </div>
            </div>
          </div>
        </div>

        <ul className="mt-8 grid grid-cols-2 gap-x-6 gap-y-4 border-t border-border pt-8 text-sm text-foreground lg:grid-cols-4">
          {HERO_FACTS.map((f) => (
            <li key={f.text} className="flex items-center gap-2.5">
              <f.icon className="size-4 shrink-0 text-primary" strokeWidth={1.75} aria-hidden="true" />
              {f.text}
            </li>
          ))}
        </ul>
      </div>
    </section>
  );
}

/* ---------------------------------------------------- Problem → solution */

const PROBLEMS: { problem: string; answer: string; snippet: ReactNode }[] = [
  {
    problem: "The network drops right when the evening rush starts.",
    answer:
      "Billing runs on the device itself, so bills, payments and stock changes save instantly. They sync on their own when the connection comes back.",
    snippet: (
      <>
        <span className="flex items-center gap-1.5 text-due">
          <CloudOff className="size-3.5" aria-hidden="true" />
          No connection
        </span>
        <span className="mt-2 flex items-center justify-between gap-2 text-foreground">
          <span className="tabular">INV-2042 · ₹1,162</span>
          <span className="flex items-center gap-1 text-primary">
            <Check className="size-3.5" aria-hidden="true" />
            Saved
          </span>
        </span>
        <span className="mt-1 block text-muted-foreground">Will sync when you’re online</span>
      </>
    ),
  },
  {
    problem: "Stock on the shelf never matches stock in the register.",
    answer:
      "Every sale, purchase and return moves stock automatically. Low-stock items are flagged before a customer asks for them.",
    snippet: (
      <>
        <span className="text-muted-foreground">Sunflower Oil 1 L</span>
        <span className="tabular mt-2 flex items-baseline gap-2 text-foreground">
          <span className="text-muted-foreground line-through decoration-border">9</span>
          <ArrowRight className="size-3.5 self-center text-muted-foreground" aria-hidden="true" />
          <span className="text-base font-medium text-due">6 btl</span>
        </span>
        <span className="mt-1 block text-muted-foreground">Sale · INV-2041 · below reorder level</span>
      </>
    ),
  },
  {
    problem: "The queue grows while bills are written and totalled by hand.",
    answer:
      "Search or scan, set the quantity, take cash, UPI or credit. A GST-ready bill is printed or shared in a few taps.",
    snippet: (
      <>
        <span className="grid grid-cols-4 gap-1.5">
          {[
            { icon: Barcode, t: "Scan" },
            { icon: Hash, t: "Qty" },
            { icon: IndianRupee, t: "UPI" },
            { icon: Printer, t: "Print" },
          ].map((k, i) => (
            <span
              key={k.t}
              className="flex flex-col items-center gap-1 rounded-md border border-input bg-background py-2 text-foreground shadow-soft"
            >
              <k.icon className="size-3.5 text-muted-foreground" aria-hidden="true" />
              <span>
                <span className="tabular text-muted-foreground">{i + 1}</span> {k.t}
              </span>
            </span>
          ))}
        </span>
        <span className="mt-2 block text-muted-foreground">Four steps from scan to printed bill</span>
      </>
    ),
  },
];

export function ProblemSolution() {
  return (
    <section aria-labelledby="problems-title" className="border-t border-border bg-paper-deep">
      <div className="container-page section-y grid gap-12 lg:grid-cols-12">
        <div className="lg:col-span-4">
          <div className="lg:sticky lg:top-28">
            <SectionHeading
              id="problems-title"
              eyebrow="Why shops switch"
              title="Made for the way a counter actually runs."
              lede="Three things that slow a shop down every day — and what Billing Baba does about each."
            />
          </div>
        </div>

        <ol className="lg:col-span-8">
          {PROBLEMS.map((p, i) => (
            <li
              key={p.problem}
              className="grid gap-4 border-t border-border py-8 first:border-t-0 first:pt-0 sm:grid-cols-[3rem_1fr] lg:py-10"
            >
              <span className="tabular text-sm text-muted-foreground">0{i + 1}</span>
              <div>
                <p className="font-display text-[1.45rem] leading-snug text-foreground [font-variation-settings:'opsz'_48]">
                  {p.problem}
                </p>
                <div className="mt-5 grid gap-5 md:grid-cols-[1fr_17.5rem] md:gap-8">
                  <p className="leading-relaxed text-muted-foreground">
                    <span className="mb-1.5 block text-eyebrow text-primary">With Billing Baba</span>
                    {p.answer}
                  </p>
                  <div className="self-start rounded-lg border border-border bg-card p-4 text-[0.78rem] shadow-soft">
                    {p.snippet}
                  </div>
                </div>
              </div>
            </li>
          ))}
        </ol>
      </div>
    </section>
  );
}

/* ------------------------------------------------------------ Features */

export function Features() {
  return (
    <section id="features" aria-labelledby="features-title" className="container-page section-y">
      <div className="flex flex-col justify-between gap-6 lg:flex-row lg:items-end">
        <SectionHeading
          id="features-title"
          eyebrow="What it does"
          title="Four jobs, done properly."
          lede="Billing Baba covers the daily work of a retail shop, distributor or service business — without asking you to learn accounting software."
        />
        <p className="max-w-xs text-sm text-muted-foreground lg:pb-2">
          Pick an area to see the screen your team would use.
        </p>
      </div>
      <FeatureShowcase />
    </section>
  );
}

/* --------------------------------------------------------- Offline sync */

export function OfflineSync() {
  return (
    <section id="sync" aria-labelledby="sync-title" className="bg-ink text-ink-foreground">
      <div className="container-page section-y">
        <div className="grid gap-8 lg:grid-cols-12 lg:items-end">
          <div className="lg:col-span-7">
            <SectionHeading
              inverse
              id="sync-title"
              eyebrow="Offline-first, cloud-synced"
              title="Works on the counter first. Syncs when it can."
              lede="Your data lives on the device, so the app stays quick even on a weak connection. The cloud keeps a backup and keeps every device in step."
            />
          </div>
          <p className="text-sm leading-relaxed text-ink-muted lg:col-span-4 lg:col-start-9 lg:pb-2">
            Follow one evening at Sharma General Store: the network drops at 6:40 pm, billing
            carries on, and the owner’s phone is up to date by 6:58 pm.
          </p>
        </div>
        <SyncStory />
      </div>
    </section>
  );
}

/* ------------------------------------------------------------ Platforms */

const PLATFORMS = [
  {
    name: "Windows",
    note: "For the counter PC",
    use: "Bill at speed with a barcode scanner and a thermal or A4 printer.",
    icon: Monitor,
    href: LINKS.windows,
  },
  {
    name: "macOS",
    note: "For the owner’s desk",
    use: "Check reports, stock and party balances from the back office.",
    icon: Laptop,
    href: LINKS.macos,
  },
  {
    name: "Android",
    note: "Phones and tablets",
    use: "A second counter on a tablet, or billing on the move.",
    icon: Smartphone,
    href: LINKS.android,
  },
  {
    name: "iOS",
    note: "iPhone and iPad",
    use: "Today’s sales and who owes you, wherever you are.",
    icon: TabletSmartphone,
    href: LINKS.ios,
  },
];

export function Platforms() {
  return (
    <section id="download" aria-labelledby="download-title" className="border-t border-border">
      <div className="container-page section-y">
        <div className="flex flex-col justify-between gap-6 md:flex-row md:items-end">
          <SectionHeading
            id="download-title"
            eyebrow="Download"
            title="Native apps for the devices you already have."
          />
          <p className="max-w-sm text-muted-foreground md:pb-1">
            Start on one device and add more any time. Sign in on a new one and your items,
            parties and bills are already there.
          </p>
        </div>

        <ul className="mt-12 grid gap-4 sm:grid-cols-2 lg:grid-cols-4">
          {PLATFORMS.map((p) => (
            <li key={p.name}>
              <a
                href={p.href}
                className="group flex h-full flex-col rounded-xl border border-border bg-card p-6 shadow-soft transition-[border-color,box-shadow,transform] duration-200 hover:-translate-y-0.5 hover:border-primary/40 hover:shadow-lift focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring focus-visible:ring-offset-2 focus-visible:ring-offset-background"
              >
                <span className="flex items-center justify-between">
                  <span className="grid size-11 place-items-center rounded-lg bg-accent text-primary">
                    <p.icon className="size-5" aria-hidden="true" strokeWidth={1.5} />
                  </span>
                  <span className="text-xs text-muted-foreground">{p.note}</span>
                </span>
                <span className="text-h3 mt-6 block text-foreground">{p.name}</span>
                <span className="mt-2 mb-6 block text-sm leading-relaxed text-muted-foreground">{p.use}</span>
                <span className="mt-auto flex h-10 items-center justify-between rounded-md border border-border px-3.5 text-sm font-medium text-primary transition-colors duration-200 group-hover:border-primary group-hover:bg-primary group-hover:text-primary-foreground">
                  Download for {p.name}
                  <ArrowRight
                    className="size-4 transition-transform duration-200 group-hover:translate-x-0.5"
                    aria-hidden="true"
                  />
                </span>
              </a>
            </li>
          ))}
        </ul>
      </div>
    </section>
  );
}

/* --------------------------------------------------------- Who it's for */

export function Audience() {
  return (
    <section id="who" aria-labelledby="who-title" className="border-t border-border bg-paper-deep">
      <div className="container-page section-y">
        <SectionHeading
          id="who-title"
          eyebrow="Who it’s for"
          title="One app, three very different counters."
          lede="Billing Baba is shaped around the daily work of Indian small businesses — here’s what that looks like for each."
        />
        <AudienceList />
        <TrustStrip />
      </div>
    </section>
  );
}

/* ------------------------------------------------------------------- FAQ */

const FAQS = [
  {
    q: "Does Billing Baba work without internet?",
    a: "Yes. Billing, stock, parties and reports all work on the device. You only need a connection to sync, back up, use more than one device, or send invoice links.",
  },
  {
    q: "What if two devices make changes while offline?",
    a: "Each bill and payment is its own record, so sales made on different counters simply add up when they sync. If the same item or party is edited on two devices, the changes are reconciled during sync so every device ends up with one consistent version.",
  },
  {
    q: "Can I make GST invoices?",
    a: "Yes. Add your GSTIN, set tax rates and HSN codes on items, and invoices show the tax breakup. Your CA can use the reports when filing returns.",
  },
  {
    q: "Is my data backed up?",
    a: "Whenever you’re online, your data syncs to the cloud under your business account. If a phone is lost or a PC is replaced, sign in on the new device and your data comes back.",
  },
  {
    q: "Which devices can I use?",
    a: "Windows, macOS, Android and iOS. Use one, or run the counter PC, a tablet and your own phone together — they stay in sync.",
  },
  {
    q: "Can my staff use it with their own logins?",
    a: "Yes. Invite team members by link from the app. They sign in with their own account and join your business.",
  },
];

export function Faq() {
  return (
    <section id="faq" aria-labelledby="faq-title" className="border-t border-border">
      <div className="container-page section-y grid gap-12 lg:grid-cols-12">
        <div className="lg:col-span-4">
          <SectionHeading id="faq-title" eyebrow="FAQ" title="Questions owners ask us." />
          <p className="mt-5 text-sm text-muted-foreground">
            Something else?{" "}
            <a href={LINKS.salesEmail} className="font-medium text-primary underline-offset-4 hover:underline">
              Write to us
            </a>
          </p>
        </div>
        <Accordion type="single" collapsible className="border-t border-border lg:col-span-8">
          {FAQS.map((f, i) => (
            <AccordionItem key={f.q} value={`q${i}`} className="border-border">
              <AccordionTrigger className="py-6 text-base font-medium text-foreground transition-colors duration-200 hover:text-primary hover:no-underline">
                {f.q}
              </AccordionTrigger>
              <AccordionContent className="measure pb-6 text-[0.975rem] leading-relaxed text-muted-foreground">
                {f.a}
              </AccordionContent>
            </AccordionItem>
          ))}
        </Accordion>
      </div>
    </section>
  );
}

/* ------------------------------------------------- Closing CTA + footer */

export function ClosingCta() {
  return (
    <section id="pricing" aria-labelledby="pricing-title" className="bg-ink text-ink-foreground">
      <div id="contact" className="container-page section-y">
        <div className="grid gap-12 lg:grid-cols-12 lg:items-end">
          <div className="lg:col-span-7">
            <p className="text-eyebrow text-ink-muted">Pricing</p>
            <h2 id="pricing-title" className="text-display mt-5 text-[clamp(2.3rem,5vw,4rem)] text-ink-foreground">
              Plans for one counter or a whole team.
            </h2>
            <p className="text-lede mt-6 measure text-ink-muted">
              Subscriptions grow with the devices and people you add. Tell us how your business
              runs and we’ll suggest the plan that fits.
            </p>
          </div>
          <div className="flex flex-col gap-3 lg:col-span-4 lg:col-start-9">
            <Button asChild size="xl" variant="inverse" className="group">
              <Link to="/download">
                Get Billing Baba
                <ArrowRight
                  aria-hidden="true"
                  className="transition-transform duration-200 group-hover:translate-x-0.5"
                />
              </Link>
            </Button>
            <Button asChild size="xl" variant="inverse-outline">
              <Link to="/contact">Contact sales</Link>
            </Button>
            <p className="mt-1 text-sm text-ink-muted">
              We can help with devices, staff logins and GST setup.
            </p>
          </div>
        </div>

        <ul className="mt-14 grid grid-cols-2 gap-px overflow-hidden rounded-lg border border-ink-border bg-ink-border sm:grid-cols-4">
          {PLATFORMS.map((p) => (
            <li key={p.name}>
              <a
                href={p.href}
                className="group flex h-full items-center gap-3 bg-ink px-4 py-4 text-sm transition-colors duration-200 hover:bg-ink-raised focus-visible:bg-ink-raised focus-visible:outline-none"
              >
                <p.icon className="size-4 text-ink-muted" aria-hidden="true" strokeWidth={1.75} />
                <span className="flex-1">{p.name}</span>
                <ArrowRight
                  className="size-4 text-ink-muted transition-transform duration-200 group-hover:translate-x-0.5"
                  aria-hidden="true"
                />
              </a>
            </li>
          ))}
        </ul>
      </div>
    </section>
  );
}

export function SiteFooter() {
  const link = "transition-colors duration-200 hover:text-ink-foreground";
  return (
    <footer className="border-t border-ink-border bg-ink text-ink-muted">
      <div className="container-page grid gap-12 py-14 md:grid-cols-12">
        <div className="md:col-span-5">
          <Link to="/" className="inline-block" aria-label="Billing Baba home">
            <Logo inverse />
          </Link>
          <p className="mt-4 max-w-xs text-sm leading-relaxed">
            Offline-first POS, billing and inventory for retail shops, distributors and service
            businesses in India.
          </p>
        </div>
        <nav aria-label="Footer" className="grid grid-cols-2 gap-8 text-sm sm:grid-cols-3 md:col-span-7">
          <div>
            <p className="text-eyebrow">Product</p>
            <ul className="mt-4 space-y-3 text-ink-foreground/85">
              <li><Link className={link} to="/#features">Features</Link></li>
              <li><Link className={link} to="/#sync">Offline & sync</Link></li>
              <li><Link className={link} to="/pricing">Pricing</Link></li>
              <li><Link className={link} to="/download">Download</Link></li>
            </ul>
          </div>
          <div>
            <p className="text-eyebrow">Company</p>
            <ul className="mt-4 space-y-3 text-ink-foreground/85">
              <li><Link className={link} to="/contact">Contact</Link></li>
              <li><Link className={link} to="/#who">Who it’s for</Link></li>
              <li><Link className={link} to="/#faq">FAQ</Link></li>
            </ul>
          </div>
          <div>
            <p className="text-eyebrow">Legal</p>
            <ul className="mt-4 space-y-3 text-ink-foreground/85">
              <li><Link className={link} to={LINKS.privacy}>Privacy</Link></li>
              <li><Link className={link} to={LINKS.terms}>Terms</Link></li>
            </ul>
          </div>
        </nav>
      </div>
      <div className="border-t border-ink-border">
        <div className="container-page flex flex-col justify-between gap-2 py-6 text-xs sm:flex-row">
          <p>© {new Date().getFullYear()} Billing Baba. All rights reserved.</p>
          <p>Made for Indian businesses.</p>
        </div>
      </div>
    </footer>
  );
}
