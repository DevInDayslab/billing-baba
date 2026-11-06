import { useEffect } from 'react';
import { Link } from 'react-router-dom';
import { ArrowLeft } from 'lucide-react';
import { Button } from '@/components/ui/button';
import { MarketingPageShell } from '../../components/marketing/MarketingPageShell';

const CONFIG = {
  privacy: {
    title: 'Privacy policy',
    eyebrow: 'Legal',
    description: 'Privacy policy — Billing Baba',
    lede: 'We are preparing a dedicated privacy policy for this website and product. It will describe what we collect, why we collect it, and your choices.',
  },
  terms: {
    title: 'Terms of service',
    eyebrow: 'Legal',
    description: 'Terms of service — Billing Baba',
    lede: 'Terms of service will be published here. They will govern use of Billing Baba and related services once finalized.',
  },
  support: {
    title: 'Support center',
    eyebrow: 'Help',
    description: 'Support — Billing Baba',
    lede: 'A support center with guides and answers is not live on this site yet. For now, contact us by email.',
  },
  'reset-password': {
    title: 'Password reset',
    eyebrow: 'Account',
    description: 'Password reset — Billing Baba',
    lede: 'Self-serve password reset from the marketing site is not available yet. Use the app or contact support if you are locked out.',
  },
  'verify-email': {
    title: 'Email verification',
    eyebrow: 'Account',
    description: 'Email verification — Billing Baba',
    lede: 'Email verification flows are handled inside the product. This page is a placeholder for future links from email.',
  },
} as const;

export type MarketingPlaceholderKind = keyof typeof CONFIG;

type MarketingComingSoonPageProps = {
  kind: MarketingPlaceholderKind;
};

export function MarketingComingSoonPage({ kind }: MarketingComingSoonPageProps) {
  const copy = CONFIG[kind];

  useEffect(() => {
    document.title = `${copy.title} — Billing Baba`;
    let meta = document.querySelector('meta[name="description"]');
    if (!meta) {
      meta = document.createElement('meta');
      meta.setAttribute('name', 'description');
      document.head.appendChild(meta);
    }
    meta.setAttribute('content', copy.description);
  }, [copy.description, copy.title]);

  return (
    <MarketingPageShell eyebrow={copy.eyebrow} title={copy.title} lede={copy.lede}>
      <div className="mx-auto max-w-xl rounded-2xl border border-dashed border-border bg-paper-deep p-8 text-center">
        <p className="text-sm text-muted-foreground">
          This page is a placeholder until the final content is approved. Nothing here constitutes legal or product advice.
        </p>
        <Button asChild variant="outline" className="mt-8 border-border">
          <Link to="/">
            <ArrowLeft className="size-4" aria-hidden="true" />
            Back to home
          </Link>
        </Button>
        <p className="mt-6 text-sm text-muted-foreground">
          Questions?{' '}
          <Link to="/contact" className="font-medium text-primary underline-offset-4 hover:underline">
            Contact
          </Link>
        </p>
      </div>
    </MarketingPageShell>
  );
}
