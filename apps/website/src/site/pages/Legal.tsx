import { ArrowUpRight, CheckCircle } from '@phosphor-icons/react';
import { Link, Navigate } from 'react-router-dom';
import { PageHero } from '../components/PageHero';
import { Reveal } from '../components/ui';
import { SITE } from '../data';
import { LEGAL, LEGAL_DOCS, legalDocBySlug, type Block } from '../legal';

function Blocks({ blocks }: { blocks: Block[] }) {
  return (
    <>
      {blocks.map((b, i) =>
        typeof b === 'string' ? (
          <p key={i} className="mt-4 text-[1.02rem] leading-[1.75] text-bb-ink-2 first:mt-0">
            {b}
          </p>
        ) : 'list' in b ? (
          <ul key={i} className="mt-4 flex flex-col gap-2.5 pl-1 text-[1.02rem] leading-[1.7] text-bb-ink-2">
            {b.list.map((li) => (
              <li key={li} className="flex gap-3">
                <span className="mt-[0.7rem] size-1.5 shrink-0 rounded-full bg-bb-v400" />
                <span>{li}</span>
              </li>
            ))}
          </ul>
        ) : 'table' in b ? (
          <div key={i} className="mt-5 overflow-x-auto rounded-2xl border border-bb-ink/10">
            <table className="w-full min-w-[34rem] border-collapse text-left text-[0.95rem]">
              <thead>
                <tr className="bg-bb-paper">
                  {b.table.head.map((h) => (
                    <th key={h} className="px-4 py-3 font-display text-[0.9rem] font-semibold tracking-[-0.01em] text-bb-ink">
                      {h}
                    </th>
                  ))}
                </tr>
              </thead>
              <tbody>
                {b.table.rows.map((r) => (
                  <tr key={r[0]} className="border-t border-bb-ink/[0.07] align-top">
                    {r.map((c, ci) => (
                      <td key={ci} className={ci === 0 ? 'px-4 py-3 font-semibold text-bb-ink' : 'px-4 py-3 leading-relaxed text-bb-ink-2'}>
                        {c}
                      </td>
                    ))}
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        ) : (
          <p key={i} className="mt-4 rounded-2xl bg-bb-marigold-soft/60 px-4 py-3 text-[0.95rem] text-[#7a5200]">
            {b.note}
          </p>
        ),
      )}
    </>
  );
}

export function LegalDocPage({ slug }: { slug: string }) {
  const doc = legalDocBySlug(slug);
  if (!doc) return <Navigate to="/legal" replace />;
  const others = LEGAL_DOCS.filter((d) => d.slug !== doc.slug);

  return (
    <>
      <PageHero eyebrow="Legal" title={doc.title} lede={`Version ${LEGAL.version} · Effective ${LEGAL.effective}. ${doc.short}`} />

      <section className="bb-section pt-10 lg:pt-16">
        <div className="bb-container grid grid-cols-1 gap-8 lg:grid-cols-[17rem_1fr] lg:gap-14">
          {/* Table of contents */}
          <aside className="max-lg:hidden">
            <nav aria-label="On this page" className="sticky top-28 max-h-[calc(100vh-9rem)] overflow-y-auto pr-2 scrollbar-none">
              <p className="bb-eyebrow mb-4 text-bb-mute">On this page</p>
              <ol className="flex flex-col border-l border-bb-ink/10">
                {doc.sections.map((s, i) => (
                  <li key={s.id}>
                    <a
                      href={`#${s.id}`}
                      className="-ml-px block border-l-2 border-transparent py-1.5 pl-4 text-[0.92rem] text-bb-mute transition-colors hover:border-bb-v600 hover:text-bb-v700"
                    >
                      <span className="bb-num mr-2 text-[0.78rem] opacity-60">{String(i + 1).padStart(2, '0')}</span>
                      {s.title}
                    </a>
                  </li>
                ))}
              </ol>
            </nav>
          </aside>

          <article className="min-w-0">
            {/* In short */}
            <div className="rounded-[1.75rem] bg-bb-v50 p-6 ring-1 ring-bb-v200/60 sm:p-8">
              <p className="bb-eyebrow text-bb-v700">In short</p>
              <ul className="mt-4 flex flex-col gap-3">
                {doc.summary.map((s) => (
                  <li key={s} className="flex items-start gap-3 text-[1.02rem] leading-relaxed text-bb-ink-2">
                    <CheckCircle weight="fill" className="mt-1 size-5 shrink-0 text-bb-v600" />
                    {s}
                  </li>
                ))}
              </ul>
              <p className="mt-5 text-[0.85rem] text-bb-mute">
                This summary is a convenience. The full text below is what applies.
              </p>
            </div>

            <div className="bb-sheet mt-8 divide-y divide-bb-ink/[0.07] px-6 sm:px-10">
              {doc.sections.map((s, i) => (
                <section key={s.id} id={s.id} className="py-8 sm:py-10">
                  <h2 className="flex items-baseline gap-3 font-display text-[1.45rem] font-semibold leading-tight tracking-[-0.03em] text-bb-ink sm:text-[1.7rem]">
                    <span className="bb-num text-[0.95rem] font-medium text-bb-v500">{String(i + 1).padStart(2, '0')}</span>
                    {s.title}
                  </h2>
                  <div className="mt-4">
                    <Blocks blocks={s.body} />
                  </div>
                </section>
              ))}
            </div>

            <p className="mt-6 text-sm text-bb-mute">
              Questions? Email{' '}
              <a className="font-semibold text-bb-v700 underline-offset-4 hover:underline" href={`mailto:${SITE.supportEmail}`}>
                {SITE.supportEmail}
              </a>
              . {LEGAL.product} is operated by {LEGAL.entity}, {LEGAL.address}. GSTIN {LEGAL.gstin}.
            </p>
          </article>
        </div>
      </section>

      <section className="bb-container pb-16 lg:pb-24">
        <h2 className="bb-h3 mb-6">Other policies</h2>
        <div className="grid grid-cols-1 gap-3 sm:grid-cols-2 lg:grid-cols-3">
          {others.map((o) => (
            <Link
              key={o.slug}
              to={o.path}
              className="bb-card group flex items-center justify-between gap-4 p-5 transition-transform hover:-translate-y-0.5"
            >
              <span>
                <span className="block font-display text-[1.1rem] font-semibold tracking-[-0.025em]">{o.title}</span>
                <span className="mt-0.5 block text-sm text-bb-mute max-sm:hidden">{o.short}</span>
              </span>
              <ArrowUpRight weight="bold" className="size-4 shrink-0 text-bb-mute transition-transform group-hover:-translate-y-0.5 group-hover:translate-x-0.5" />
            </Link>
          ))}
        </div>
      </section>
      <div className="h-3 sm:h-5" />
    </>
  );
}

export function LegalHubPage() {
  return (
    <>
      <PageHero
        eyebrow="Legal"
        title="Policies and terms."
        lede="Plain-English summaries on top, full legal text below. Everything about how Billing Baba works with you and your data."
      />
      <section className="bb-section">
        <div className="bb-container grid grid-cols-1 gap-4 md:grid-cols-2 lg:grid-cols-3">
          {LEGAL_DOCS.map((d, i) => (
            <Reveal key={d.slug} delay={(i % 3) * 0.06}>
              <Link
                to={d.path}
                className="bb-sheet group flex h-full flex-col gap-3 p-7 transition-all duration-300 hover:-translate-y-1 hover:shadow-[0_40px_60px_-36px_rgb(99_56_224/45%)]"
              >
                <h2 className="bb-h3">{d.title}</h2>
                <p className="text-[0.98rem] leading-relaxed text-bb-mute">{d.short}</p>
                <span className="mt-auto inline-flex items-center gap-1.5 pt-2 font-display text-[0.95rem] font-semibold text-bb-v700">
                  Read <ArrowUpRight weight="bold" className="size-4 transition-transform group-hover:-translate-y-0.5 group-hover:translate-x-0.5" />
                </span>
              </Link>
            </Reveal>
          ))}
        </div>
        <p className="bb-container mt-10 text-center text-sm text-bb-mute">
          Effective {LEGAL.effective}. Questions? Email{' '}
          <a className="font-semibold text-bb-v700 underline-offset-4 hover:underline" href={`mailto:${SITE.supportEmail}`}>
            {SITE.supportEmail}
          </a>
          .
        </p>
      </section>
      <div className="h-3 sm:h-5" />
    </>
  );
}
