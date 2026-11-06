import { useEffect } from 'react';
import { Link } from 'react-router-dom';
import { ArrowRight } from 'lucide-react';
import { Button } from '@/components/ui/button';
import { MarketingPageShell } from '../../components/marketing/MarketingPageShell';

const PAGE_TITLE = 'Features — Billing Baba';
const PAGE_DESCRIPTION =
  'Offline-first POS, billing, inventory and GST for Indian businesses. See the full overview on the homepage.';

export function FeaturesPage() {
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
      eyebrow="Product"
      title="Feature overview"
      lede="The marketing site keeps one detailed walkthrough on the homepage — POS, stock, parties, offline sync and platforms."
    >
      <div className="mx-auto max-w-xl text-center">
        <p className="text-lede text-muted-foreground">
          Jump to the homepage and scroll the feature section, or open the full page from the link below.
        </p>
        <Button asChild size="xl" className="group mt-8">
          <Link to="/#features">
            View features on the homepage
            <ArrowRight
              aria-hidden="true"
              className="transition-transform duration-200 group-hover:translate-x-0.5"
            />
          </Link>
        </Button>
      </div>
    </MarketingPageShell>
  );
}
