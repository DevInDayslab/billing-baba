import { Route, Routes } from 'react-router-dom';
import { MainLayout } from '../layouts/MainLayout';
import { MarketingLayout } from '../layouts/MarketingLayout';
import { AcceptedPage } from '../pages/AcceptedPage';
import { InvitePage } from '../pages/InvitePage';
import { InvoicePage } from '../pages/InvoicePage';
import { NotFoundPage } from '../pages/NotFoundPage';
import { RejectedPage } from '../pages/RejectedPage';
import { ContactPage } from '../pages/marketing/ContactPage';
import { DownloadPage } from '../pages/marketing/DownloadPage';
import { FeaturesPage } from '../pages/marketing/FeaturesPage';
import { LandingPage } from '../pages/marketing/LandingPage';
import { MarketingComingSoonPage } from '../pages/marketing/MarketingComingSoonPage';
import { PricingPage } from '../pages/marketing/PricingPage';

export function AppRoutes() {
  return (
    <Routes>
      <Route element={<MarketingLayout />}>
        <Route path="/" element={<LandingPage />} />
        <Route path="/pricing" element={<PricingPage />} />
        <Route path="/features" element={<FeaturesPage />} />
        <Route path="/download" element={<DownloadPage />} />
        <Route path="/contact" element={<ContactPage />} />
        <Route path="/privacy" element={<MarketingComingSoonPage kind="privacy" />} />
        <Route path="/terms" element={<MarketingComingSoonPage kind="terms" />} />
        <Route path="/support" element={<MarketingComingSoonPage kind="support" />} />
        <Route path="/reset-password" element={<MarketingComingSoonPage kind="reset-password" />} />
        <Route path="/verify-email" element={<MarketingComingSoonPage kind="verify-email" />} />
      </Route>

      <Route element={<MainLayout subtitle="Team invitation" />}>
        <Route path="/invite/:token" element={<InvitePage />} />
        <Route path="/invite/:token/accepted" element={<AcceptedPage />} />
        <Route path="/invite/:token/rejected" element={<RejectedPage />} />
      </Route>

      <Route element={<MainLayout subtitle="Shared invoice" maxWidthClassName="max-w-3xl" />}>
        <Route path="/invoice/:token" element={<InvoicePage />} />
      </Route>

      <Route path="*" element={<NotFoundPage />} />
    </Routes>
  );
}
