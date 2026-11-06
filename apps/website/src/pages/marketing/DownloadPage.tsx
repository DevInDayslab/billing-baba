import { useEffect } from 'react';
import { Link } from 'react-router-dom';
import { DownloadButton } from '../../components/marketing/DownloadButton';
import { MarketingPageShell } from '../../components/marketing/MarketingPageShell';

const PAGE_TITLE = 'Download Billing Baba for Windows';
const PAGE_DESCRIPTION =
  'Download the latest Billing Baba Windows desktop app. Offline-first billing, inventory, and GST for Indian retail.';

export function DownloadPage() {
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
      eyebrow="Download"
      title="Windows desktop app"
      lede="Get the latest build. The installer is fetched from your published release manifest at build time and refreshed when you open this page."
    >
      <div className="mx-auto max-w-3xl">
        <DownloadButton />
        <p className="mt-10 text-center text-sm text-muted-foreground">
          Need help?{' '}
          <Link to="/contact" className="font-medium text-primary underline-offset-4 hover:underline">
            Contact us
          </Link>
        </p>
      </div>
    </MarketingPageShell>
  );
}
