import { Check, EnvelopeSimple, Minus, Question, Rocket, WifiSlash, Wrench } from '@phosphor-icons/react';
import type { ReactNode } from 'react';
import { Link } from 'react-router-dom';
import { cn } from '@/lib/utils';
import { PrimaryDownload } from '../components/DownloadCta';
import { PageHero } from '../components/PageHero';
import { FaqList, FinalCta } from '../components/sections';
import { Btn, Eyebrow, Reveal, SectionHead, Tile } from '../components/ui';
import { COMPARE_ROWS, FEATURES, INDUSTRIES, PLATFORMS, SITE } from '../data';
import { LEGAL } from '../legal';
import { useWindowsRelease } from '../lib/release';

const tail = <div className="h-3 sm:h-5" />;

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
        <div className="bb-container mt-4">
          <Reveal delay={0.12}>
            <div className="bb-card flex flex-col gap-2 p-7 sm:flex-row sm:items-start sm:justify-between sm:gap-10 sm:p-8">
              <div>
                <div className="bb-eyebrow text-bb-mute">Registered office</div>
                <p className="mt-2 font-display text-[1.25rem] font-semibold tracking-[-0.03em]">{LEGAL.entity}</p>
                <p className="mt-1 max-w-xl text-bb-mute">{LEGAL.address}</p>
              </div>
              <p className="max-w-sm text-sm text-bb-mute max-sm:hidden">
                We handle most things by email. If you need to send us a formal notice by post, use this address.
              </p>
            </div>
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
  const principles = [
    { t: 'Offline is the default', d: 'Stores do not get to pause for a bad connection, so neither does the software. Everything is saved on the device first.' },
    { t: 'Built for the counter', d: 'Fast, keyboard-friendly and familiar, so a new hire can bill on day one without a training week.' },
    { t: 'Made for how India trades', d: 'Udhaar ledgers, GST invoices, rupees, tier prices and WhatsApp reminders are part of the product, not add-ons.' },
    { t: 'Your data, your device', d: 'Your records live on your devices and are backed up to the cloud. You can always get your data out.' },
    { t: 'Honest by default', d: 'Clear plans, clear prices, and when a feature is not ready we say “coming soon” instead of pretending.' },
  ];
  const shipped = FEATURES.filter((f) => !f.soon);
  const stats = [
    { n: String(PLATFORMS.length), l: 'platforms, one account', d: 'Windows, Mac, Android and iPhone' },
    { n: String(shipped.length), l: 'connected modules', d: 'POS, invoicing, stock, ledgers and more' },
    { n: '0', l: 'bars of signal needed', d: 'to bill, record payments or manage stock' },
  ];
  const how = [
    { t: 'A database on every device', d: 'Each device keeps its own full database, so the app never waits on a server to save a bill.' },
    { t: 'Sync in the background', d: 'When you are online, changes sync to the cloud and to your other devices, and a small status light tells you where you stand.' },
    { t: 'Backup and restore', d: 'Your data is backed up to the cloud. Sign in on a new device and your records come back.' },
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

      {/* Story */}
      <section className="bb-section">
        <div className="bb-container grid grid-cols-1 items-start gap-10 lg:grid-cols-[0.9fr_1.1fr] lg:gap-16">
          <div className="flex flex-col items-start gap-5">
            <Eyebrow>Why we built it</Eyebrow>
            <h2 className="bb-h2 text-balance">Billing software shouldn’t need the internet.</h2>
          </div>
          <div className="flex flex-col gap-5 text-[1.08rem] leading-[1.8] text-bb-ink-2">
            <p>
              Walk into a kirana store at peak hour, a wholesale godown or a hardware shop, and you will see the same
              thing: a counter that cannot afford to stop. Yet a lot of billing software does the moment the router
              blinks, because it lives in the cloud and the shop is where the signal is weakest.
            </p>
            <p className="max-sm:hidden">
              We built Billing Baba the other way round. Every device keeps its own database, so a bill is saved the
              instant it is created. The cloud is there for backup and for keeping your phone, your counter PC and your
              godown laptop in step, not as a dependency for doing business.
            </p>
            <p className="max-sm:hidden">
              And because Indian trade has its own habits, we built those in too: udhaar ledgers, GST-ready invoices,
              tier pricing for different kinds of buyers, and reminders that go out on WhatsApp.
            </p>
          </div>
        </div>
      </section>

      {/* Stats */}
      <section className="bb-container pb-16 lg:pb-24">
        <div className="grid grid-cols-1 gap-4 md:grid-cols-3">
          {stats.map((st, i) => (
            <Reveal key={st.l} delay={i * 0.07}>
              <div className="bb-sheet h-full p-7 sm:p-8">
                <div className="bb-num text-[3.6rem] font-bold leading-none tracking-[-0.06em] text-bb-v600">{st.n}</div>
                <div className="mt-3 font-display text-[1.2rem] font-semibold tracking-[-0.03em]">{st.l}</div>
                <p className="mt-1 text-bb-mute max-sm:hidden">{st.d}</p>
              </div>
            </Reveal>
          ))}
        </div>
      </section>

      {/* Principles */}
      <section className="bb-container pb-16 lg:pb-24">
        <SectionHead eyebrow="What we believe" title="Five ideas behind every screen." />
        <div className="mt-10 grid grid-cols-1 gap-4 sm:mt-12 md:grid-cols-2 lg:grid-cols-6">
          {principles.map((v, i) => (
            <Reveal key={v.t} delay={(i % 3) * 0.06} className={cn('lg:col-span-2', i >= 3 && 'lg:col-span-3')}>
              <div className="bb-sheet h-full p-7 sm:p-8">
                <span className="bb-num text-sm font-semibold text-bb-v600">0{i + 1}</span>
                <h3 className="bb-h3 mt-3">{v.t}</h3>
                <p className="mt-3 text-bb-mute max-sm:hidden">{v.d}</p>
              </div>
            </Reveal>
          ))}
        </div>
      </section>

      {/* Under the hood */}
      <section className="px-3 pb-16 max-sm:hidden sm:px-5 lg:pb-24">
        <div className="bb-mesh-dusk bb-grain relative mx-auto max-w-[88rem] overflow-hidden rounded-[2rem] sm:rounded-[2.75rem]">
          <div className="bb-container relative z-10 py-14 lg:py-20">
            <SectionHead
              dark
              eyebrow="Under the hood"
              title="How offline-first works."
              lede="Without the jargon: your device does the work, and the cloud keeps everything safe and in step."
              ledeMobile
            />
            <ol className="mt-12 grid grid-cols-1 gap-4 md:grid-cols-3">
              {how.map((h, i) => (
                <li key={h.t} className="bb-glass-dark rounded-3xl p-7 text-white">
                  <span className="bb-num text-sm font-semibold text-bb-marigold">0{i + 1}</span>
                  <h3 className="mt-3 font-display text-[1.3rem] font-semibold tracking-[-0.03em]">{h.t}</h3>
                  <p className="mt-2 text-white/70">{h.d}</p>
                </li>
              ))}
            </ol>
            <div className="mt-10 flex justify-center">
              <Btn to="/features/offline-sync" variant="white">
                Read about offline sync
              </Btn>
            </div>
          </div>
        </div>
      </section>

      {/* Who it's for */}
      <section className="bb-container pb-16 lg:pb-24">
        <SectionHead eyebrow="Who it’s for" title="Counters of every kind." />
        <div className="mt-10 grid grid-cols-2 gap-3 sm:mt-12 sm:gap-4 lg:grid-cols-4">
          {INDUSTRIES.map((i) => (
            <Link
              key={i.slug}
              to={`/for/${i.slug}`}
              className="bb-card group flex flex-col gap-3 p-4 transition-all hover:-translate-y-1 sm:p-6"
            >
              <span className="grid size-12 place-items-center rounded-2xl bg-bb-paper text-2xl">{i.emoji}</span>
              <span className="font-display text-[1.15rem] font-semibold leading-tight tracking-[-0.03em]">{i.name}</span>
              <span className="text-[0.92rem] text-bb-mute max-sm:hidden">{i.headline}</span>
            </Link>
          ))}
        </div>
      </section>

      {/* What's next */}
      <section className="bb-container pb-16 lg:pb-24">
        <div className="bb-sheet grid grid-cols-1 items-center gap-6 p-7 sm:p-12 lg:grid-cols-[1fr_auto]">
          <div>
            <Eyebrow>What’s next</Eyebrow>
            <h2 className="bb-h2 mt-5 text-balance">Run your store from a WhatsApp chat.</h2>
            <p className="mt-4 max-w-xl text-bb-mute max-sm:hidden">
              We are working on an assistant that lets you upload a purchase bill, ask for reports and check dues by
              messaging on WhatsApp. It is not live yet, and you can ask to be told when it is.
            </p>
          </div>
          <Btn to="/features/whatsapp-ai" variant="ink" size="lg">
            See what’s coming
          </Btn>
        </div>
      </section>

      {/* Powered by */}
      <section className="bb-container pb-16 lg:pb-24">
        <div className="bb-card flex flex-col items-start gap-4 p-7 sm:flex-row sm:items-center sm:justify-between sm:p-10">
          <div>
            <h2 className="font-display text-[1.6rem] font-semibold tracking-[-0.035em]">Powered by DevInDays</h2>
            <p className="mt-2 max-w-xl text-bb-mute">
              Billing Baba is a product of {LEGAL.entity}, Jabalpur, built and maintained by{' '}
              <a
                href="https://www.devindays.com"
                target="_blank"
                rel="noopener noreferrer"
                className="font-semibold text-bb-ink underline decoration-bb-v300 underline-offset-4 hover:text-bb-v700"
              >
                DevInDays
              </a>
              . Questions, partnerships or feedback? We read everything.
            </p>
          </div>
          <Btn href={`mailto:${SITE.salesEmail}`} variant="outline" arrow={false}>
            {SITE.salesEmail}
          </Btn>
        </div>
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
