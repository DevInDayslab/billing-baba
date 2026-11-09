import { Check, EnvelopeSimple, Minus, Question, Rocket, WifiSlash, Wrench } from '@phosphor-icons/react';
import type { ReactNode } from 'react';
import { Link } from 'react-router-dom';
import { cn } from '@/lib/utils';
import { PrimaryDownload } from '../components/DownloadCta';
import { PageHero } from '../components/PageHero';
import { FaqList, FinalCta, PricingCards } from '../components/sections';
import { Btn, Reveal, SectionHead, Tile } from '../components/ui';
import { COMPARE_ROWS, PRICING, PRICING_FAQS, SITE, finalPrice, inr, perMonth } from '../data';
import { useWindowsRelease } from '../lib/release';

const tail = <div className="h-3 sm:h-5" />;

/* ───────── Pricing ───────── */

export function PricingPage() {
  return (
    <>
      <PageHero
        eyebrow="Pricing"
        title={
          <>
            Pay for the time you need. Save on longer.
          </>
        }
        lede="Pick how long you want to run Billing Baba. The longer you commit, the less each month costs."
      />
      <section className="bb-section">
        <div className="bb-container">
          <PricingCards />
          <p className="mx-auto mt-8 max-w-2xl text-center text-sm text-bb-mute">
            Prices in Indian rupees. Need several counters or a custom setup?{' '}
            <a className="inline-block py-2 font-semibold text-bb-v700 underline-offset-4 hover:underline" href={`mailto:${SITE.salesEmail}`}>
              Talk to us
            </a>
            .
          </p>
        </div>
      </section>

      <section className="bb-container pb-16 lg:pb-24">
        <div className="bb-card overflow-hidden">
          <div className="grid grid-cols-4 border-b border-bb-ink/5 bg-bb-paper/60 px-4 py-3 font-display text-sm font-semibold sm:px-6 sm:text-base">
            <span>Plan</span>
            <span className="text-right">List price</span>
            <span className="text-right">Discount</span>
            <span className="text-right">You pay</span>
          </div>
          {PRICING.map((t) => (
            <div
              key={t.months}
              className={cn(
                'grid grid-cols-4 items-center border-b border-bb-ink/5 px-4 py-4 last:border-0 sm:px-6',
                t.highlight && 'bg-bb-v50',
              )}
            >
              <span className="font-display font-semibold tracking-[-0.02em]">{t.label}</span>
              <span className="bb-num text-right text-bb-mute">{inr(t.original)}</span>
              <span className="bb-num text-right">{t.discountPct}%</span>
              <span className="text-right">
                <span className="bb-num font-bold">{inr(finalPrice(t))}</span>
                <span className="block text-xs text-bb-mute">{inr(perMonth(t))}/mo</span>
              </span>
            </div>
          ))}
        </div>
      </section>

      <section className="bb-section pt-0">
        <div className="bb-container">
          <SectionHead eyebrow="FAQ" title="Pricing questions." />
          <div className="mx-auto mt-10 max-w-4xl">
            <FaqList items={PRICING_FAQS} />
          </div>
        </div>
      </section>
      <FinalCta />
      {tail}
    </>
  );
}

/* ───────── Compare ───────── */

function Cell({ v, hero }: { v: boolean | string; hero?: boolean }) {
  if (typeof v === 'string') return <span className="text-sm font-medium text-bb-mute">{v}</span>;
  return v ? (
    <span className={cn('grid size-7 place-items-center rounded-full', hero ? 'bg-bb-v600 text-white' : 'bg-bb-leaf-soft text-bb-leaf')}>
      <Check weight="bold" className="size-4" />
    </span>
  ) : (
    <span className="grid size-7 place-items-center rounded-full bg-bb-paper text-bb-mute">
      <Minus weight="bold" className="size-4" />
    </span>
  );
}

export function ComparePage() {
  return (
    <>
      <PageHero
        eyebrow="Compare"
        title={
          <>
            Why stores pick offline-first.
          </>
        }
        lede="Cloud-only apps stop when the internet does. A paper khata never stops, but it cannot file your GST. Billing Baba is built to do both."
        actions={<PrimaryDownload />}
      />
      <section className="bb-section">
        <div className="bb-container">
          <div className="bb-sheet overflow-x-auto">
            <table className="w-full min-w-[40rem] text-left">
              <thead>
                <tr className="border-b border-bb-ink/5">
                  <th className="px-6 py-5 font-display text-lg font-semibold tracking-[-0.02em]">What matters at the counter</th>
                  <th className="bg-bb-v50 px-6 py-5 text-center font-display text-lg font-semibold tracking-[-0.02em] text-bb-v700">Billing Baba</th>
                  <th className="px-6 py-5 text-center font-display text-lg font-semibold tracking-[-0.02em]">Cloud-only apps</th>
                  <th className="px-6 py-5 text-center font-display text-lg font-semibold tracking-[-0.02em]">Paper khata</th>
                </tr>
              </thead>
              <tbody>
                {COMPARE_ROWS.map((r) => (
                  <tr key={r.label} className="border-b border-bb-ink/5 last:border-0">
                    <td className="px-6 py-4 font-medium">{r.label}</td>
                    <td className="bg-bb-v50 px-6 py-4"><div className="flex justify-center"><Cell v={r.bb} hero /></div></td>
                    <td className="px-6 py-4"><div className="flex justify-center"><Cell v={r.cloud} /></div></td>
                    <td className="px-6 py-4"><div className="flex justify-center"><Cell v={r.paper} /></div></td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
          <p className="mx-auto mt-6 max-w-2xl text-center text-sm text-bb-mute">
            “Cloud-only apps” describes the general category of billing software that needs a live connection to work.
            Individual products vary.
          </p>
        </div>
      </section>
      <FinalCta />
      {tail}
    </>
  );
}

/* ───────── Contact ───────── */

function ContactCard({ icon, title, body, href, cta }: { icon: ReactNode; title: string; body: string; href: string; cta: string }) {
  return (
    <div className="bb-sheet flex h-full flex-col gap-4 p-7">
      <Tile tone="linear-gradient(160deg,#9b8cff,#6338e0)" shadow="rgb(99 56 224 / 55%)" size={52}>
        {icon}
      </Tile>
      <h3 className="bb-h3">{title}</h3>
      <p className="text-bb-mute">{body}</p>
      <Btn href={href} variant="ink" className="mt-auto self-start">
        {cta}
      </Btn>
    </div>
  );
}

export function ContactPage() {
  return (
    <>
      <PageHero
        eyebrow="Contact"
        title={
          <>
            Talk to a human.
          </>
        }
        lede="Questions about setup, pricing or a feature you need? Write to us and we will get back to you."
      />
      <section className="bb-section">
        <div className="bb-container grid gap-4 md:grid-cols-2">
          <Reveal>
            <ContactCard
              icon={<Wrench weight="duotone" className="size-7" />}
              title="Support"
              body="Stuck on installation, sync or a report? Tell us what you see and we will help you fix it."
              href={`mailto:${SITE.supportEmail}`}
              cta={SITE.supportEmail}
            />
          </Reveal>
          <Reveal delay={0.07}>
            <ContactCard
              icon={<Rocket weight="duotone" className="size-7" />}
              title="Sales and teams"
              body="Setting up several counters, a chain or a distribution business? Let’s plan the right setup together."
              href={`mailto:${SITE.salesEmail}`}
              cta={SITE.salesEmail}
            />
          </Reveal>
        </div>
      </section>
      {tail}
    </>
  );
}

/* ───────── Support ───────── */

const HELP = [
  {
    icon: <Rocket weight="duotone" className="size-6" />,
    title: 'Getting started',
    items: ['Install on your platform', 'Sign in and set up your business', 'Import items and customers from Excel', 'Create your first invoice'],
    to: '/download',
  },
  {
    icon: <WifiSlash weight="duotone" className="size-6" />,
    title: 'Offline and sync',
    items: ['How offline billing works', 'What the sync light means', 'Restoring data on a new device', 'Using more than one device'],
    to: '/features/offline-sync',
  },
  {
    icon: <Question weight="duotone" className="size-6" />,
    title: 'GST and reports',
    items: ['Tax invoice or bill of supply', 'CGST, SGST and IGST', 'Sharing reports with your CA', 'HSN and SAC codes'],
    to: '/features/gst-reports',
  },
];

export function SupportPage() {
  const release = useWindowsRelease();
  return (
    <>
      <PageHero
        eyebrow="Support"
        title={
          <>
            We’ve got your back.
          </>
        }
        lede="Find quick answers below, or write to us and a real person will reply."
        actions={
          <Btn href={`mailto:${SITE.supportEmail}`} size="lg" icon={<EnvelopeSimple weight="bold" className="size-5" />} arrow={false}>
            {SITE.supportEmail}
          </Btn>
        }
      />
      <section className="bb-section">
        <div className="bb-container grid gap-4 md:grid-cols-3">
          {HELP.map((h, i) => (
            <Reveal key={h.title} delay={i * 0.07}>
              <Link to={h.to} className="bb-sheet group flex h-full flex-col gap-5 p-7 transition-transform hover:-translate-y-1">
                <Tile tone="linear-gradient(160deg,#9b8cff,#6338e0)" shadow="rgb(99 56 224 / 55%)" size={48}>
                  {h.icon}
                </Tile>
                <h3 className="bb-h3">{h.title}</h3>
                <ul className="flex flex-col gap-2 text-bb-mute">
                  {h.items.map((x) => (
                    <li key={x} className="flex items-start gap-2.5">
                      <Check weight="bold" className="mt-1 size-4 shrink-0 text-bb-v600" />
                      {x}
                    </li>
                  ))}
                </ul>
              </Link>
            </Reveal>
          ))}
        </div>
        {release.ok && (
          <p className="bb-container mt-6 text-center text-sm text-bb-mute">
            Latest Windows version: v{release.release.manifest.latest_version}
          </p>
        )}
      </section>
      <section className="bb-section pt-0">
        <div className="bb-container">
          <SectionHead eyebrow="FAQ" title="Common questions." />
          <div className="mx-auto mt-10 max-w-4xl">
            <FaqList />
          </div>
        </div>
      </section>
      <FinalCta />
      {tail}
    </>
  );
}

/* ───────── About ───────── */

export function AboutPage() {
  const values = [
    { t: 'Offline is the default', d: 'Stores do not get to pause for a bad connection, so neither does the software.' },
    { t: 'Built for the counter', d: 'Fast, keyboard-friendly and familiar, so a new hire can bill on day one.' },
    { t: 'Your data, your device', d: 'Everything is stored on your device first, then backed up to the cloud.' },
  ];
  return (
    <>
      <PageHero
        tone="dusk"
        eyebrow="About"
        title={
          <>
            Software for the <span className="text-bb-marigold">Indian counter</span>.
          </>
        }
        lede="Billing Baba started with a simple observation: the businesses that keep India running work in places where the internet comes and goes. Their billing software should not."
      />
      <section className="bb-section">
        <div className="bb-container grid gap-4 md:grid-cols-3">
          {values.map((v, i) => (
            <Reveal key={v.t} delay={i * 0.07}>
              <div className="bb-sheet h-full p-8">
                <span className="bb-num text-sm font-semibold text-bb-v600">0{i + 1}</span>
                <h3 className="bb-h3 mt-3">{v.t}</h3>
                <p className="mt-3 text-bb-mute">{v.d}</p>
              </div>
            </Reveal>
          ))}
        </div>
        <p className="bb-container mt-10 text-center text-bb-mute">
          Billing Baba is powered by{' '}
          <a
            href="https://www.devindays.com"
            target="_blank"
            rel="noopener noreferrer"
            className="font-bold text-bb-ink underline decoration-bb-v300 underline-offset-4 hover:text-bb-v700"
          >
            DevInDays
          </a>
          .
        </p>
      </section>
      <FinalCta />
      {tail}
    </>
  );
}

/* ───────── Changelog ───────── */

export function ChangelogPage() {
  const release = useWindowsRelease();
  return (
    <>
      <PageHero eyebrow="Changelog" title={<>What’s new.</>} lede="The latest builds and what changed in them." />
      <section className="bb-section">
        <div className="bb-container max-w-3xl">
          {release.ok ? (
            <div className="bb-sheet p-8">
              <div className="flex items-center gap-3">
                <span className="rounded-full bg-bb-v600 px-3 py-1 font-display text-sm font-semibold text-white">
                  v{release.release.manifest.latest_version}
                </span>
                <span className="text-sm text-bb-mute">
                  Windows{release.release.publishedAt ? ` · ${release.release.publishedAt.toLocaleDateString('en-IN', { dateStyle: 'long' })}` : ''}
                </span>
              </div>
              <p className="mt-5 whitespace-pre-wrap text-bb-ink-2">{release.release.manifest.release_notes}</p>
            </div>
          ) : (
            <div className="bb-sheet p-8 text-bb-mute">Release notes will appear here as soon as the next build is published.</div>
          )}
        </div>
      </section>
      {tail}
    </>
  );
}

/* ───────── Legal ───────── */

function LegalShell({ title, updated, children }: { title: string; updated: string; children: ReactNode }) {
  return (
    <>
      <PageHero eyebrow="Legal" title={title} lede={`Last updated ${updated}.`} />
      <section className="bb-section">
        <div className="bb-container max-w-3xl">
          <div className="bb-sheet space-y-8 p-7 sm:p-12 [&_h2]:font-display [&_h2]:text-2xl [&_h2]:font-semibold [&_h2]:tracking-[-0.03em] [&_p]:mt-3 [&_p]:leading-relaxed [&_p]:text-bb-ink-2 [&_ul]:mt-3 [&_ul]:list-disc [&_ul]:space-y-1.5 [&_ul]:pl-5 [&_ul]:text-bb-ink-2">
            {children}
          </div>
        </div>
      </section>
      {tail}
    </>
  );
}

export function PrivacyPage() {
  return (
    <LegalShell title="Privacy policy" updated="November 2026">
      <div>
        <h2>The short version</h2>
        <p>
          Billing Baba stores your business data on your own device first. When you are online, it is backed up to the
          cloud so you can restore it and use it across your devices. We do not sell your data.
        </p>
      </div>
      <div>
        <h2>What we collect</h2>
        <ul>
          <li>Account details you give us, such as your name, phone number or email and business name.</li>
          <li>Business data you create in the app, such as items, parties, invoices and payments.</li>
          <li>Basic technical information needed to keep the app working, such as app version and device type.</li>
        </ul>
      </div>
      <div>
        <h2>How we use it</h2>
        <ul>
          <li>To run Billing Baba, including cloud backup and sync across your devices.</li>
          <li>To provide support when you ask for it.</li>
          <li>To keep the service secure and fix problems.</li>
        </ul>
      </div>
      <div>
        <h2>Sharing</h2>
        <p>
          We share data only with the service providers needed to run Billing Baba, or when the law requires it. When
          you share an invoice link, anyone with that link can view that invoice.
        </p>
      </div>
      <div>
        <h2>Your choices</h2>
        <p>
          You can ask us to access, correct or delete your data at any time by writing to{' '}
          <a className="font-semibold text-bb-v700" href={`mailto:${SITE.supportEmail}`}>
            {SITE.supportEmail}
          </a>
          .
        </p>
      </div>
    </LegalShell>
  );
}

export function TermsPage() {
  return (
    <LegalShell title="Terms of use" updated="November 2026">
      <div>
        <h2>Using Billing Baba</h2>
        <p>
          By installing or using Billing Baba you agree to these terms. Please use the software lawfully and keep your
          account details secure.
        </p>
      </div>
      <div>
        <h2>Your data</h2>
        <p>
          You own the business data you create. You are responsible for the accuracy of the invoices, tax details and
          records you produce with the software, and for keeping your own backups where you need them.
        </p>
      </div>
      <div>
        <h2>Plans and payment</h2>
        <p>
          Paid plans are billed for the duration you choose. Prices and discounts are shown on the pricing page and may
          change for future purchases.
        </p>
      </div>
      <div>
        <h2>Availability</h2>
        <p>
          We work hard to keep Billing Baba reliable, but we cannot promise uninterrupted service. The app is designed to
          keep working offline when our servers or your connection are unavailable.
        </p>
      </div>
      <div>
        <h2>Contact</h2>
        <p>
          Questions about these terms? Write to{' '}
          <a className="font-semibold text-bb-v700" href={`mailto:${SITE.supportEmail}`}>
            {SITE.supportEmail}
          </a>
          .
        </p>
      </div>
    </LegalShell>
  );
}

export function SiteNotFound() {
  return (
    <>
      <PageHero
        eyebrow="404"
        title={
          <>
            This page went offline.
          </>
        }
        lede="The link may be old or mistyped. Good news: Billing Baba itself keeps working."
        actions={
          <>
            <Btn to="/" size="lg">
              Back to home
            </Btn>
            <Btn to="/download" variant="outline" size="lg" arrow={false}>
              Download
            </Btn>
          </>
        }
      />
      {tail}
    </>
  );
}
