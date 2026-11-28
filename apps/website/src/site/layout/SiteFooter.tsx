import { EnvelopeSimple } from '@phosphor-icons/react';
import { Link } from 'react-router-dom';
import { FEATURES, INDUSTRIES, PLATFORMS, SITE } from '../data';
import { LEGAL } from '../legal';

function Col({ title, children, className }: { title: string; children: React.ReactNode; className?: string }) {
  return (
    <div className={className}>
      <h3 className="bb-eyebrow mb-4 text-white/45">{title}</h3>
      <ul className="flex flex-col gap-2.5 text-[0.96rem]">{children}</ul>
    </div>
  );
}

const linkCls = 'text-white/80 transition-colors hover:text-bb-marigold';

export function SiteFooter() {
  return (
    <footer className="px-3 pb-3 sm:px-5 sm:pb-5">
      <div className="bb-mesh-dusk relative mx-auto max-w-[88rem] overflow-hidden rounded-[2rem] text-white sm:rounded-[2.75rem]">
        <div className="bb-container relative z-10 grid gap-12 pb-10 pt-14 lg:grid-cols-[1.2fr_2fr] lg:pt-20">
          <div className="flex flex-col items-start gap-5">
            <p className="bb-display max-w-sm text-[2rem] text-balance sm:text-[2.4rem]">
              Close the khata on slow billing.
            </p>
            <p className="max-w-sm text-white/60 max-sm:hidden">
              Offline-first GST billing, POS and inventory for Indian businesses, on Windows, Mac, Android and iPhone.
            </p>
            <a
              href={`mailto:${SITE.salesEmail}`}
              className="inline-flex items-center gap-2 rounded-full border border-white/15 bg-white/5 px-4 py-2.5 text-sm text-white/90 transition-colors hover:bg-white/10"
            >
              <EnvelopeSimple weight="duotone" className="size-4" />
              {SITE.salesEmail}
            </a>
          </div>

          <div className="grid grid-cols-2 gap-x-6 gap-y-10 sm:grid-cols-4">
            <Col title="Product" className="max-sm:hidden">
              {FEATURES.slice(0, 6).map((f) => (
                <li key={f.slug}>
                  <Link to={`/features/${f.slug}`} className={linkCls}>
                    {f.title}
                  </Link>
                </li>
              ))}
              <li>
                <Link to="/features" className="text-bb-marigold">
                  All features →
                </Link>
              </li>
            </Col>
            <Col title="Who it’s for" className="max-sm:hidden">
              {INDUSTRIES.map((i) => (
                <li key={i.slug}>
                  <Link to={`/for/${i.slug}`} className={linkCls}>
                    {i.name}
                  </Link>
                </li>
              ))}
              <li>
                <Link to="/compare" className={linkCls}>
                  Compare
                </Link>
              </li>
            </Col>
            <Col title="Download">
              {PLATFORMS.map((p) => (
                <li key={p.id}>
                  <Link to={`/download/${p.slug}`} className={linkCls}>
                    {p.name}
                  </Link>
                </li>
              ))}
              <li>
                <Link to="/changelog" className={linkCls}>
                  What’s new
                </Link>
              </li>
            </Col>
            <Col title="Company">
              <li>
                <Link to="/pricing" className={linkCls}>
                  Pricing
                </Link>
              </li>
              <li>
                <Link to="/about" className={linkCls}>
                  About
                </Link>
              </li>
              <li>
                <Link to="/support" className={linkCls}>
                  Support
                </Link>
              </li>
              <li>
                <Link to="/contact" className={linkCls}>
                  Contact
                </Link>
              </li>
              <li>
                <Link to="/legal" className={linkCls}>
                  Legal
                </Link>
              </li>
            </Col>
          </div>
        </div>

        <div className="bb-container relative z-10 flex flex-col gap-4 border-t border-white/10 py-5 text-sm text-white/45">
          <nav aria-label="Legal" className="flex flex-wrap gap-x-5 gap-y-2">
            {[
              ['Terms', '/terms'],
              ['Privacy', '/privacy'],
              ['Refunds', '/refund-policy'],
              ['Cookies', '/cookie-policy'],
              ['Acceptable use', '/acceptable-use'],
              ['DPA', '/dpa'],
              ['Grievance', '/grievance'],
            ].map(([l, to]) => (
              <Link key={to} to={to} className="text-white/60 transition-colors hover:text-bb-marigold">
                {l}
              </Link>
            ))}
          </nav>
          <div className="flex flex-col gap-1 sm:flex-row sm:items-center sm:justify-between">
            <span>© {new Date().getFullYear()} {LEGAL.entity}. Billing Baba is made for the Indian counter.</span>
            <span>
              Powered by{' '}
              <a
                href="https://www.devindays.com"
                target="_blank"
                rel="noopener noreferrer"
                className="font-medium text-white/80 underline decoration-white/30 underline-offset-4 transition-colors hover:text-bb-marigold hover:decoration-bb-marigold"
              >
                DevInDays
              </a>
            </span>
          </div>
        </div>

        <div
          aria-hidden
          className="pointer-events-none relative z-0 -mb-[0.16em] select-none overflow-hidden text-center font-display font-bold leading-[0.8] tracking-[-0.06em] text-[clamp(4rem,17.5vw,17rem)]"
          style={{
            backgroundImage: 'linear-gradient(180deg, rgb(255 255 255 / 22%), rgb(255 255 255 / 0%) 85%)',
            WebkitBackgroundClip: 'text',
            backgroundClip: 'text',
            color: 'transparent',
          }}
        >
          Billing Baba
        </div>
      </div>
    </footer>
  );
}
