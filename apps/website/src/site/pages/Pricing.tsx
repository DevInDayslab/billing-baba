import { ArrowUpRight, CheckCircle } from '@phosphor-icons/react';
import { Link } from 'react-router-dom';
import { cn } from '@/lib/utils';
import { FeatureIcon } from '../components/icons';
import { PageHero } from '../components/PageHero';
import { FaqList, PricingCards } from '../components/sections';
import { Reveal, SectionHead, Tile } from '../components/ui';
import { FEATURES, PRICING, PRICING_FAQS, SITE, finalPrice, inr, perMonth } from '../data';
import { LEGAL } from '../legal';

const tail = <div className="h-3 sm:h-5" />;

/** Plain facts about how buying works. Mirrors the Terms and Refund Policy. */
const FACTS = [
  { t: 'You see the price first', d: 'The price, discount and dates are shown before you pay. There are no extra steps after.' },
  { t: 'Tax is shown at checkout', d: 'Any GST that applies is added on the checkout screen. Add your GSTIN and your invoice is in your business name.' },
  { t: 'A fixed period, not a subscription trap', d: 'A plan runs for the period you chose. It does not renew automatically unless we clearly tell you at checkout.' },
  { t: 'An invoice for every purchase', d: 'You get a proper invoice for your records, the same way you would from any supplier.' },
  { t: 'Prices do not move on you', d: 'If prices change later, it applies to future purchases only. Your paid plan keeps its price and dates.' },
  { t: `A ${LEGAL.refundWindowDays}-day window on your first purchase`, d: 'If it is not for you, ask for a full refund in the first week. Duplicate or wrongly charged payments are always refunded.' },
];

const FIT: Record<number, { who: string; note: string }> = {
  1: { who: 'Trying it on your real counter', note: 'A short, low-commitment way to see how it fits your day, or for a seasonal need.' },
  3: { who: 'Getting properly set up', note: 'Long enough to run a full GST cycle and get your team comfortable.' },
  6: { who: 'Settled in', note: 'You have been using it, you know your way around, and want a lower monthly cost.' },
  12: { who: 'Sure you will stay', note: 'The lowest price per month, for a store that already knows it will keep using it.' },
};

const included = FEATURES.filter((f) => !f.soon);

export function PricingPage() {
  return (
    <>
      <PageHero
        eyebrow="Pricing"
        title="Pay for the time you need. Save on longer."
        lede="Pick how long you want to run Billing Baba. The longer the plan, the less each month costs."
        actions={
          <ul className="flex flex-wrap gap-2 text-[0.9rem] text-bb-ink-2">
            {[
              'Price shown before you pay',
              'No auto-renewal unless stated',
              `${LEGAL.refundWindowDays}-day refund on your first purchase`,
            ].map((t) => (
              <li key={t} className="flex items-center gap-2 rounded-full border border-bb-ink/10 bg-white px-3.5 py-2">
                <CheckCircle weight="fill" className="size-4 text-bb-v600" />
                {t}
              </li>
            ))}
          </ul>
        }
      />

      {/* Plans */}
      <section className="bb-section">
        <div className="bb-container">
          <PricingCards />
          <p className="mx-auto mt-8 max-w-2xl text-center text-sm text-bb-mute">
            Prices are in Indian rupees. Tax, where it applies, is shown at checkout.
          </p>
        </div>
      </section>

      {/* Which duration */}
      <section className="bb-container pb-16 lg:pb-24">
        <SectionHead
          eyebrow="Choosing a plan"
          title="Which length suits you?"
          lede="There is no wrong answer. The only difference between the plans is how long they run and what each month costs."
        />
        <div className="mt-10 grid grid-cols-1 gap-4 sm:mt-12 sm:grid-cols-2 lg:grid-cols-4">
          {PRICING.map((t, i) => (
            <Reveal key={t.months} delay={i * 0.06}>
              <div className="bb-sheet flex h-full flex-col p-6 sm:p-7">
                <span className="bb-num text-sm font-semibold text-bb-v600">{t.label}</span>
                <h3 className="bb-h3 mt-3 max-sm:!text-[1.2rem]">{FIT[t.months].who}</h3>
                <p className="mt-3 text-[0.95rem] leading-relaxed text-bb-mute max-sm:hidden">{FIT[t.months].note}</p>
                <div className="bb-num mt-auto pt-6 text-[1.05rem] font-semibold">
                  {inr(perMonth(t))}
                  <span className="font-sans text-[0.85rem] font-normal text-bb-mute"> a month</span>
                </div>
              </div>
            </Reveal>
          ))}
        </div>
      </section>

      {/* The numbers */}
      <section className="bb-container pb-16 lg:pb-24">
        <SectionHead align="left" eyebrow="The numbers" title="What each plan works out to." className="mb-8 sm:mb-10" />
        <div className="bb-sheet overflow-x-auto">
          <table className="w-full min-w-[34rem] border-collapse text-left">
            <thead>
              <tr className="border-b border-bb-ink/[0.07] text-[0.78rem] uppercase tracking-wider text-bb-mute">
                {['Plan', 'List price', 'You pay', 'Per month', 'Per day'].map((h, i) => (
                  <th key={h} className={cn('px-5 py-4 font-medium sm:px-6', i > 0 && 'text-right')}>
                    {h}
                  </th>
                ))}
              </tr>
            </thead>
            <tbody>
              {PRICING.map((t) => (
                <tr key={t.months} className={cn('border-b border-bb-ink/[0.06] last:border-0', t.highlight && 'bg-bb-v50')}>
                  <td className="px-5 py-5 font-display text-[1.05rem] font-semibold tracking-[-0.02em] sm:px-6">{t.label}</td>
                  <td className="bb-num px-5 py-5 text-right text-bb-mute sm:px-6">{inr(t.original)}</td>
                  <td className="bb-num px-5 py-5 text-right font-bold sm:px-6">{inr(finalPrice(t))}</td>
                  <td className="bb-num px-5 py-5 text-right sm:px-6">{inr(perMonth(t))}</td>
                  <td className="bb-num px-5 py-5 text-right text-bb-mute sm:px-6">about {inr(Math.round(finalPrice(t) / (t.months * 30.4)))}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
        <p className="mt-4 text-sm text-bb-mute">Per-day figures are rounded.</p>
      </section>

      {/* What's in a plan */}
      <section className="bb-container pb-16 lg:pb-24">
        <SectionHead
          eyebrow="What you are paying for"
          title="One product, every module."
          lede="Plans differ only in length. These are the parts of Billing Baba you can use."
        />
        <div className="mt-10 grid grid-cols-1 gap-3 sm:mt-12 sm:grid-cols-2 lg:grid-cols-3">
          {included.map((f, i) => (
            <Reveal key={f.slug} delay={(i % 3) * 0.05}>
              <Link
                to={`/features/${f.slug}`}
                className="bb-card group flex h-full items-start gap-4 p-5 transition-transform hover:-translate-y-0.5"
              >
                <Tile tone={f.tone} shadow={f.shadow} size={44}>
                  <FeatureIcon name={f.icon} className="size-5" />
                </Tile>
                <span className="flex-1">
                  <span className="block font-display text-[1.1rem] font-semibold tracking-[-0.025em]">{f.title}</span>
                  <span className="mt-1 block text-[0.9rem] leading-snug text-bb-mute max-sm:hidden">{f.kicker}</span>
                </span>
                <ArrowUpRight weight="bold" className="size-4 shrink-0 text-bb-mute transition-transform group-hover:-translate-y-0.5 group-hover:translate-x-0.5" />
              </Link>
            </Reveal>
          ))}
        </div>
        <p className="mt-6 text-sm text-bb-mute">
          Works offline on Windows, Mac, Android and iPhone, with cloud backup and sync across your devices.
        </p>
      </section>

      {/* How buying works */}
      <section className="bb-container pb-16 lg:pb-24">
        <SectionHead eyebrow="How buying works" title="No surprises, in plain words." />
        <div className="mt-10 grid grid-cols-1 gap-4 sm:mt-12 md:grid-cols-2 lg:grid-cols-3">
          {FACTS.map((f, i) => (
            <Reveal key={f.t} delay={(i % 3) * 0.06}>
              <div className="bb-card h-full p-6 sm:p-7">
                <span className="bb-num text-sm font-semibold text-bb-v600">0{i + 1}</span>
                <h3 className="mt-3 font-display text-[1.2rem] font-semibold leading-snug tracking-[-0.03em]">{f.t}</h3>
                <p className="mt-2 text-[0.95rem] leading-relaxed text-bb-mute max-sm:hidden">{f.d}</p>
              </div>
            </Reveal>
          ))}
        </div>
        <p className="mt-6 text-sm text-bb-mute">
          The full detail is in our{' '}
          <Link to="/refund-policy" className="font-semibold text-bb-v700 underline-offset-4 hover:underline">
            Refund and Cancellation Policy
          </Link>{' '}
          and{' '}
          <Link to="/terms" className="font-semibold text-bb-v700 underline-offset-4 hover:underline">
            Terms of Use
          </Link>
          .
        </p>
      </section>

      {/* FAQ */}
      <section className="bb-section pt-0">
        <div className="bb-container">
          <SectionHead eyebrow="Questions" title="Things people ask before buying." />
          <div className="mx-auto mt-10 max-w-4xl">
            <FaqList items={PRICING_FAQS} mobileLimit={5} />
          </div>
        </div>
      </section>

      {/* Quiet contact card instead of a hard sell */}
      <section className="bb-container pb-16 lg:pb-24">
        <div className="bb-sheet flex flex-col items-start gap-5 p-7 sm:flex-row sm:items-center sm:justify-between sm:p-10">
          <div>
            <h2 className="bb-h3">Still not sure? Ask us.</h2>
            <p className="mt-2 max-w-xl text-bb-mute">
              Tell us what you sell and how many counters you run, and we will tell you honestly what fits, even if that is
              the shortest plan.
            </p>
          </div>
          <a
            href={`mailto:${SITE.salesEmail}?subject=${encodeURIComponent('Pricing question')}`}
            className="inline-flex h-11 shrink-0 items-center rounded-full bg-bb-ink px-5 font-display text-[0.95rem] font-semibold text-white"
          >
            {SITE.salesEmail}
          </a>
        </div>
      </section>
      {tail}
    </>
  );
}
