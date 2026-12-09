import { lazy, Suspense } from 'react';
import { Route, Routes } from 'react-router-dom';
import { MainLayout } from '../layouts/MainLayout';
import { AcceptedPage } from '../pages/AcceptedPage';
import { InvitePage } from '../pages/InvitePage';
import { InvoicePage } from '../pages/InvoicePage';
import { RejectedPage } from '../pages/RejectedPage';
import { SiteLayout } from '../site/layout/SiteLayout';
import { HomePage } from '../site/pages/Home';
import { useSeo } from '../site/lib/meta';

const lazyNamed = <T extends Record<string, React.ComponentType>>(
  loader: () => Promise<T>,
  name: keyof T,
) => lazy(() => loader().then((m) => ({ default: m[name] })));

const company = () => import('../site/pages/Company');
const AboutPage = lazyNamed(company, 'AboutPage');
const ChangelogPage = lazyNamed(company, 'ChangelogPage');
const ComparePage = lazyNamed(company, 'ComparePage');
const ContactPage = lazyNamed(company, 'ContactPage');
const SiteNotFound = lazyNamed(company, 'SiteNotFound');
const SupportPage = lazyNamed(company, 'SupportPage');
const download = () => import('../site/pages/Download');
const DownloadHubPage = lazyNamed(download, 'DownloadHubPage');
const PlatformPage = lazyNamed(download, 'PlatformPage');
const PricingPage = lazyNamed(() => import('../site/pages/Pricing'), 'PricingPage');
const ReferralPage = lazyNamed(() => import('../site/pages/Referral'), 'ReferralPage');
const legal = () => import('../site/pages/Legal');
const LegalHubPage = lazy(() => legal().then((m) => ({ default: m.LegalHubPage })));
const LegalDocPage = lazy(() => legal().then((m) => ({ default: m.LegalDocPage })));
const features = () => import('../site/pages/Features');
const FeaturePage = lazyNamed(features, 'FeaturePage');
const FeaturesHubPage = lazyNamed(features, 'FeaturesHubPage');
const IndustryPage = lazyNamed(features, 'IndustryPage');

export function AppRoutes() {
  return (
    <Suspense fallback={<div className="min-h-screen bg-bb-paper" />}>
      <RoutesInner />
    </Suspense>
  );
}

function RoutesInner() {
  useSeo();
  return (
    <Routes>
      <Route element={<SiteLayout />}>
        <Route path="/" element={<HomePage />} />
        <Route path="/features" element={<FeaturesHubPage />} />
        <Route path="/features/:slug" element={<FeaturePage />} />
        <Route path="/for/:slug" element={<IndustryPage />} />
        <Route path="/pricing" element={<PricingPage />} />
        <Route path="/compare" element={<ComparePage />} />
        <Route path="/download" element={<DownloadHubPage />} />
        <Route path="/download/:slug" element={<PlatformPage />} />
        <Route path="/changelog" element={<ChangelogPage />} />
        <Route path="/about" element={<AboutPage />} />
        <Route path="/contact" element={<ContactPage />} />
        <Route path="/support" element={<SupportPage />} />
        <Route path="/legal" element={<LegalHubPage />} />
        <Route path="/terms" element={<LegalDocPage slug="terms" />} />
        <Route path="/privacy" element={<LegalDocPage slug="privacy" />} />
        <Route path="/refund-policy" element={<LegalDocPage slug="refund-policy" />} />
        <Route path="/cookie-policy" element={<LegalDocPage slug="cookie-policy" />} />
        <Route path="/acceptable-use" element={<LegalDocPage slug="acceptable-use" />} />
        <Route path="/dpa" element={<LegalDocPage slug="dpa" />} />
        <Route path="/grievance" element={<LegalDocPage slug="grievance" />} />
        <Route path="/r/:code" element={<ReferralPage />} />
        <Route path="/reset-password" element={<SupportPage />} />
        <Route path="/verify-email" element={<SupportPage />} />
      </Route>

      <Route element={<MainLayout subtitle="Team invitation" />}>
        <Route path="/invite/:token" element={<InvitePage />} />
        <Route path="/invite/:token/accepted" element={<AcceptedPage />} />
        <Route path="/invite/:token/rejected" element={<RejectedPage />} />
      </Route>

      <Route element={<MainLayout subtitle="Shared invoice" maxWidthClassName="max-w-3xl" />}>
        <Route path="/invoice/:token" element={<InvoicePage />} />
      </Route>

      <Route element={<SiteLayout />}>
        <Route path="*" element={<SiteNotFound />} />
      </Route>
    </Routes>
  );
}
