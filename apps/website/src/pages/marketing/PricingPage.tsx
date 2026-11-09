import { useEffect } from 'react';
import { Link } from 'react-router-dom';
import { ArrowRight, Mail } from 'lucide-react';
import { Button } from '@/components/ui/button';
import { MarketingPageShell } from '../../components/marketing/MarketingPageShell';
import { LINKS } from '../../components/landing/sections';

const PAGE_TITLE = 'Pricing — Billing Baba';
const PAGE_DESCRIPTION =
  'Plans scale with your team and devices. Contact sales for pricing tailored to your business.';

export function PricingPage() {
  useEffect(() => {
    document.title = PAGE_TITLE;
    let meta = document.querySelector('meta[name="description"]');
    if (!meta) {
      meta = document.createElement('meta');
      meta.setAttribute('name', 'description');
      document.head.appendChild(meta);
    }
    meta.setAttribute('content', PAGE_DESCRIPTION);
  }, []);

  return (
    <MarketingPageShell
      eyebrow="Pricing"
      title="Plans that fit how you work"
      lede="Pricing depends on the number of devices and people on your account. We will share numbers when they are ready for self-serve checkout."
    >
      <div className="grid gap-8 lg:grid-cols-12 lg:gap-12">
        <div className="rounded-2xl border border-border bg-card p-6 shadow-soft lg:col-span-7 lg:p-8">
          <p className="text-eyebrow text-primary">What to expect</p>
          <ul className="mt-6 space-y-4 text-muted-foreground">
            <li className="flex gap-3">
              <span className="mt-1.5 size-1.5 shrink-0 rounded-full bg-primary" aria-hidden="true" />
              <span>
                Subscriptions are built around real shops: counters, staff, and sync — not feature
                gates that get in the way of billing during a rush.
              </span>
            </li>
            <li className="flex gap-3">
              <span className="mt-1.5 size-1.5 shrink-0 rounded-full bg-primary" aria-hidden="true" />
              <span>
                You can start on one device and add Windows, macOS, Android or iOS later; the same
                account keeps data in sync.
              </span>
            </li>
            <li className="flex gap-3">
              <span className="mt-1.5 size-1.5 shrink-0 rounded-full bg-primary" aria-hidden="true" />
              <span>
                When public price lists and checkout are available, they will appear here. Until
                then, sales can scope the right plan with you.
              </span>
            </li>
          </ul>
        </div>
        <aside className="flex flex-col justify-between gap-6 rounded-2xl border border-border bg-paper-deep p-6 lg:col-span-5 lg:p-8">
          <div>
            <p className="text-eyebrow text-primary">Talk to us</p>
            <p className="text-lede mt-4 text-foreground">
              Tell us how many counters and team members you run — we will follow up with next
              steps.
            </p>
          </div>
          <div className="flex flex-col gap-3">
            <Button asChild size="xl" className="group w-full">
              <a href={LINKS.salesEmail}>
                <Mail className="size-4" aria-hidden="true" />
                Email sales
              </a>
            </Button>
            <Button asChild size="xl" variant="quiet" className="group w-full">
              <Link to="/download">
                Download the app
                <ArrowRight
                  aria-hidden="true"
                  className="transition-transform duration-200 group-hover:translate-x-0.5"
                />
              </Link>
            </Button>
            <p className="text-center text-xs text-muted-foreground">
              You can also use the{' '}
              <Link to="/contact" className="font-medium text-primary underline-offset-4 hover:underline">
                contact page
              </Link>
              .
            </p>
          </div>
        </aside>
      </div>
    </MarketingPageShell>
  );
}
