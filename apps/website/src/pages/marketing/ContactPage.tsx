import { useEffect } from 'react';
import { Mail } from 'lucide-react';
import { Button } from '@/components/ui/button';
import { MarketingPageShell } from '../../components/marketing/MarketingPageShell';

const SUPPORT_EMAIL = 'support@billingbaba.com';
const PAGE_TITLE = 'Contact — Billing Baba';
const PAGE_DESCRIPTION = 'Get in touch with Billing Baba support.';

export function ContactPage() {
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
      eyebrow="Company"
      title="Contact"
      lede="Reach the team by email. We do not publish a phone number or postal address on this site."
    >
      <div className="mx-auto max-w-lg">
        <div className="rounded-2xl border border-border bg-card p-8 shadow-float">
          <p className="text-sm font-medium text-foreground">Email</p>
          <a
            href={`mailto:${SUPPORT_EMAIL}`}
            className="mt-2 inline-block text-lg font-medium text-primary underline-offset-4 hover:underline"
          >
            {SUPPORT_EMAIL}
          </a>
          <p className="mt-6 text-sm leading-relaxed text-muted-foreground">
            For sales and plan questions, you can also write to{' '}
            <a
              href="mailto:hello@billingbaba.com"
              className="font-medium text-primary underline-offset-4 hover:underline"
            >
              hello@billingbaba.com
            </a>
            .
          </p>
          <Button asChild size="xl" className="mt-8 w-full sm:w-auto">
            <a href={`mailto:${SUPPORT_EMAIL}`}>
              <Mail className="size-4" aria-hidden="true" />
              Send an email
            </a>
          </Button>
        </div>
      </div>
    </MarketingPageShell>
  );
}
