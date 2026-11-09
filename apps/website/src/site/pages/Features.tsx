import { ArrowUpRight, CheckCircle } from '@phosphor-icons/react';
import { Link, Navigate, useParams } from 'react-router-dom';
import { cn } from '@/lib/utils';
import { WhatsAppDemo } from '../components/WhatsAppDemo';
import { PrimaryDownload } from '../components/DownloadCta';
import { FeatureIcon } from '../components/icons';
import { PageHero } from '../components/PageHero';
import { FaqList, FinalCta } from '../components/sections';
import { Btn, Reveal, SectionHead, Tile } from '../components/ui';
import { FEATURES, INDUSTRIES, INDUSTRY_DETAIL, aiNotifyHref, featureBySlug, industryBySlug } from '../data';
import { DesktopWindow, FloatChip } from '../mocks';
import { SCREENS } from '../mocks';

/* ───────── Hub ───────── */

export function FeaturesHubPage() {
  return (
    <>
      <PageHero
        eyebrow="Features"
        title={
          <>
            Everything the counter needs. Nothing it doesn’t.
          </>
        }
        lede="Modules that share one database, so a sale updates your stock, your ledger and your GST report in a single stroke."
        actions={<PrimaryDownload />}
      />
      <section className="bb-section">
        <div className="bb-container grid gap-4 sm:grid-cols-2 lg:grid-cols-3">
          {FEATURES.map((f, i) => (
            <Reveal key={f.slug} delay={(i % 3) * 0.06}>
              <Link
                to={`/features/${f.slug}`}
                className="bb-sheet group relative flex h-full flex-col gap-5 overflow-hidden p-7 transition-all duration-300 hover:-translate-y-1 hover:shadow-[0_40px_60px_-36px_rgb(99_56_224/50%)]"
              >
                <div
                  aria-hidden
                  className="absolute -right-10 -top-10 size-40 rounded-full opacity-15 blur-3xl transition-opacity group-hover:opacity-35"
                  style={{ background: f.tone }}
                />
                <Tile tone={f.tone} shadow={f.shadow} size={56}>
                  <FeatureIcon name={f.icon} className="size-7" />
                </Tile>
                <div>
                  <div className={cn('bb-eyebrow', f.soon ? 'text-[#128c4a]' : 'text-bb-mute')}>{f.kicker}</div>
                  <h3 className="bb-h3 mt-1.5">{f.title}</h3>
                  <p className="mt-3 text-[0.98rem] leading-relaxed text-bb-mute">{f.summary}</p>
                </div>
                <span className="mt-auto inline-flex items-center gap-1.5 font-display text-[0.95rem] font-semibold text-bb-v700">
                  Explore <ArrowUpRight weight="bold" className="size-4 transition-transform group-hover:-translate-y-0.5 group-hover:translate-x-0.5" />
                </span>
              </Link>
            </Reveal>
          ))}
        </div>
      </section>
      <section className="bb-container pb-16 lg:pb-24">
        <div className="bb-mesh-dusk bb-grain relative overflow-hidden rounded-[2rem] p-8 text-white sm:rounded-[2.75rem] sm:p-14">
          <SectionHead
            dark
            eyebrow="And the small things"
            title="The details that save you an hour a day."
            lede="HSN and SAC lookup, a recycle bin, shareable invoice links, bulk import, WhatsApp reminders, loyalty points, a to-do list on your dashboard and a sync light you can trust."
          />
        </div>
      </section>
      <FinalCta />
      <div className="h-3 sm:h-5" />
    </>
  );
}

/* ───────── Detail ───────── */

export function FeaturePage() {
  const { slug } = useParams();
  const f = featureBySlug(slug);
  if (!f) return <Navigate to="/features" replace />;
  return <FeatureDetail slug={f.slug} />;
}

function FeatureDetail({ slug }: { slug: string }) {
  const f = featureBySlug(slug)!;
  const Screen = SCREENS[f.mock];
  const related = FEATURES.filter((x) => x.slug !== f.slug).slice(0, 3);
  return (
    <>
      <PageHero
        eyebrow={f.kicker}
        title={f.headline}
        lede={f.lede}
        actions={
          f.soon ? (
            <>
              <Btn href={aiNotifyHref} variant="marigold" size="lg" arrow={false}>
                Notify me when it’s live
              </Btn>
              <Btn to="/features" variant="outline" size="lg" arrow={false}>
                All features
              </Btn>
            </>
          ) : (
            <>
              <PrimaryDownload />
              <Btn to="/features" variant="outline" size="lg" arrow={false}>
                All features
              </Btn>
            </>
          )
        }
        visual={
          f.mock === 'ai' ? (
            <WhatsAppDemo />
          ) : (
            <div className="relative mx-auto w-full max-w-xl">
              <DesktopWindow>
                <Screen />
              </DesktopWindow>
              <FloatChip className="-left-3 top-[14%] hidden sm:flex" rotate={-3}>
                <Tile tone={f.tone} shadow={f.shadow} size={30}>
                  <FeatureIcon name={f.icon} className="size-4" />
                </Tile>
                {f.title}
              </FloatChip>
            </div>
          )
        }
      />

      <section className="bb-section">
        <div className="bb-container">
          <SectionHead
            eyebrow="What you get"
            title={
              <>
                {f.title}, in detail.
              </>
            }
          />
          <div className="mt-12 grid gap-4 sm:grid-cols-2">
            {f.points.map((pt, i) => (
              <Reveal key={pt.title} delay={(i % 2) * 0.07}>
                <div className="bb-card flex h-full gap-4 p-6">
                  <CheckCircle weight="fill" className="mt-1 size-6 shrink-0 text-bb-v600" />
                  <div>
                    <h3 className="flex flex-wrap items-center gap-2 font-display text-[1.25rem] font-semibold tracking-[-0.03em]">
                      {pt.title}
                      {pt.soon && (
                        <span className="rounded-full bg-bb-marigold-soft px-2.5 py-0.5 font-sans text-[0.7rem] font-bold uppercase tracking-wider text-[#8a5a00]">
                          Soon
                        </span>
                      )}
                    </h3>
                    <p className="mt-1.5 text-bb-mute">{pt.body}</p>
                  </div>
                </div>
              </Reveal>
            ))}
          </div>
        </div>
      </section>

      {f.mock === 'ai' && (
        <section className="bb-container pb-16 lg:pb-24">
          <div className="bb-sheet p-7 sm:p-12">
            <SectionHead
              eyebrow="How it will work"
              title={<>Three steps, no new app to learn.</>}
              lede="This is the planned flow. Details may change before launch."
              ledeMobile
            />
            <ol className="mt-10 grid grid-cols-1 gap-4 md:grid-cols-3">
              {[
                ['Connect WhatsApp', 'Link the WhatsApp number you use for your business to your Billing Baba account.'],
                ['Send a message or a bill', 'Type a question, send a voice note or snap a photo of a supplier bill.'],
                ['Review and confirm', 'Check what the assistant understood, tap to confirm, and it appears in your app.'],
              ].map(([t, d], i) => (
                <li key={t} className="rounded-3xl bg-bb-paper p-6">
                  <span className="bb-num text-sm font-semibold text-[#128c4a]">STEP 0{i + 1}</span>
                  <h3 className="bb-h3 mt-3">{t}</h3>
                  <p className="mt-2 text-bb-mute">{d}</p>
                </li>
              ))}
            </ol>
            <p className="mt-8 text-center text-sm text-bb-mute">
              Want to be first to try it?{' '}
              <a className="inline-block py-2 font-semibold text-bb-v700 underline-offset-4 hover:underline" href={aiNotifyHref}>
                Tell us and we’ll email you at launch.
              </a>
            </p>
          </div>
        </section>
      )}

      <section className="bb-container pb-16 max-sm:hidden lg:pb-24">
        <h2 className="bb-h3 mb-6">More from Billing Baba</h2>
        <div className="grid gap-4 md:grid-cols-3">
          {related.map((r) => (
            <Link key={r.slug} to={`/features/${r.slug}`} className="bb-card group flex flex-col gap-4 p-6 transition-transform hover:-translate-y-1">
              <Tile tone={r.tone} shadow={r.shadow} size={48}>
                <FeatureIcon name={r.icon} className="size-6" />
              </Tile>
              <div>
                <h3 className="font-display text-xl font-semibold tracking-[-0.03em]">{r.title}</h3>
                <p className="mt-1.5 text-[0.95rem] text-bb-mute">{r.summary}</p>
              </div>
            </Link>
          ))}
        </div>
      </section>
      <FinalCta />
      <div className="h-3 sm:h-5" />
    </>
  );
}

/* ───────── Industry ───────── */

export function IndustryPage() {
  const { slug } = useParams();
  const ind = industryBySlug(slug);
  if (!ind) return <Navigate to="/features" replace />;
  return <IndustryDetail slug={ind.slug} />;
}

function IndustryDetail({ slug }: { slug: string }) {
  const ind = industryBySlug(slug)!;
  const detail = INDUSTRY_DETAIL[ind.slug];
  return (
    <>
      <PageHero
        eyebrow={ind.name}
        title={ind.headline}
        lede={ind.lede}
        actions={
          <>
            <PrimaryDownload />
            <Btn to="/pricing" variant="outline" size="lg" arrow={false}>
              See pricing
            </Btn>
          </>
        }
        visual={
          <div className="relative mx-auto w-full max-w-xl">
            <DesktopWindow>
              {ind.slug === 'wholesale' ? <SCREENS.parties /> : ind.slug === 'hardware-electrical' ? <SCREENS.pricing /> : ind.slug === 'services' ? <SCREENS.invoice /> : <SCREENS.pos />}
            </DesktopWindow>
          </div>
        }
      />

      <section className="bb-section">
        <div className="bb-container">
          <SectionHead eyebrow="The usual headaches" title={<>Sound familiar? We fixed these.</>} />
          <div className="mt-12 grid gap-4 md:grid-cols-3">
            {ind.pains.map((p, i) => (
              <Reveal key={p.title} delay={i * 0.07}>
                <div className="bb-sheet h-full p-7">
                  <span className="bb-num text-sm font-semibold text-bb-v600">0{i + 1}</span>
                  <h3 className="bb-h3 mt-3">{p.title}</h3>
                  <p className="mt-3 text-bb-mute">{p.body}</p>
                </div>
              </Reveal>
            ))}
          </div>
          <div className="mt-10 flex flex-wrap justify-center gap-2">
            {ind.uses.map((u) => (
              <span key={u} className="rounded-full bg-white px-4 py-2 font-display text-[0.95rem] font-semibold tracking-[-0.02em] shadow-[0_1px_2px_rgb(21_17_43/8%)]">
                {u}
              </span>
            ))}
          </div>
        </div>
      </section>

      {detail && (
        <>
          {/* A day at the counter */}
          <section className="px-3 pb-16 sm:px-5 lg:pb-24">
            <div className="bb-mesh-dusk bb-grain relative mx-auto max-w-[88rem] overflow-hidden rounded-[2rem] sm:rounded-[2.75rem]">
              <div className="bb-container relative z-10 grid grid-cols-1 gap-8 py-14 lg:grid-cols-[0.8fr_1.2fr] lg:gap-16 lg:py-20">
                <div className="flex flex-col items-start gap-4 text-white">
                  <h2 className="bb-h2 text-balance">{detail.story.title}</h2>
                </div>
                <div className="flex flex-col gap-5 text-[1.05rem] leading-[1.75] text-white/75">
                  {detail.story.body.map((para, i) => (
                    <p key={i} className={cn(i > 0 && 'max-sm:hidden')}>
                      {para}
                    </p>
                  ))}
                </div>
              </div>
            </div>
          </section>

          {/* How Billing Baba fits */}
          <section className="bb-container pb-16 lg:pb-24">
            <SectionHead
              eyebrow="How Billing Baba fits"
              title={<>The parts of the app you’ll use most.</>}
              lede={`Everything below works offline, on Windows, Mac, Android and iPhone.`}
            />
            <div className="mt-10 grid grid-cols-1 gap-4 sm:grid-cols-2 sm:mt-12">
              {detail.fit.map((f, i) => {
                const feat = featureBySlug(f.feature);
                return (
                  <Reveal key={f.title} delay={(i % 2) * 0.07}>
                    <Link
                      to={`/features/${f.feature}`}
                      className="bb-sheet group flex h-full gap-5 p-6 transition-all duration-300 hover:-translate-y-1 hover:shadow-[0_40px_60px_-36px_rgb(99_56_224/45%)] sm:p-8"
                    >
                      {feat && (
                        <Tile tone={feat.tone} shadow={feat.shadow} size={52}>
                          <FeatureIcon name={feat.icon} className="size-6" />
                        </Tile>
                      )}
                      <span className="flex flex-col">
                        <span className="bb-h3">{f.title}</span>
                        <span className="mt-2 text-[0.98rem] leading-relaxed text-bb-mute max-sm:hidden">{f.body}</span>
                        <span className="mt-3 inline-flex items-center gap-1.5 font-display text-[0.95rem] font-semibold text-bb-v700">
                          {feat?.title ?? 'Learn more'}
                          <ArrowUpRight weight="bold" className="size-4 transition-transform group-hover:-translate-y-0.5 group-hover:translate-x-0.5" />
                        </span>
                      </span>
                    </Link>
                  </Reveal>
                );
              })}
            </div>
          </section>

          {/* Setup */}
          <section className="bb-container pb-16 max-sm:hidden lg:pb-24">
            <div className="bb-sheet p-8 sm:p-12">
              <SectionHead
                align="left"
                eyebrow="Getting started"
                title={<>Up and billing in a day.</>}
                lede="A practical order to set things up, whether you are on one counter or several."
                ledeMobile
              />
              <ol className="mt-10 grid grid-cols-1 gap-4 md:grid-cols-2 lg:grid-cols-4">
                {detail.setup.map((step, i) => (
                  <li key={step} className="rounded-3xl bg-bb-paper p-6">
                    <span className="bb-num text-sm font-semibold text-bb-v600">STEP 0{i + 1}</span>
                    <p className="mt-3 font-display text-[1.15rem] font-semibold leading-snug tracking-[-0.03em]">{step}</p>
                  </li>
                ))}
              </ol>
            </div>
          </section>

          {/* FAQ */}
          <section className="bb-container pb-16 lg:pb-24">
            <SectionHead eyebrow="Questions" title={<>Common questions from {ind.name.toLowerCase()}.</>} />
            <div className="mx-auto mt-10 max-w-4xl">
              <FaqList items={detail.faqs} />
            </div>
          </section>
        </>
      )}

      <section className="bb-container pb-16 lg:pb-24">
        <h2 className="bb-h3 mb-6">Other businesses we serve</h2>
        <div className="grid gap-3 sm:grid-cols-3">
          {INDUSTRIES.filter((i) => i.slug !== ind.slug).map((i) => (
            <Link key={i.slug} to={`/for/${i.slug}`} className="bb-card flex items-center gap-4 p-4 transition-transform hover:-translate-y-0.5">
              <span className="grid size-12 place-items-center rounded-2xl bg-bb-paper text-2xl">{i.emoji}</span>
              <span className="font-display text-lg font-semibold tracking-[-0.03em]">{i.name}</span>
            </Link>
          ))}
        </div>
      </section>
      <FinalCta />
      <div className="h-3 sm:h-5" />
    </>
  );
}
